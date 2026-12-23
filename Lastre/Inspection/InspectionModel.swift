import SwiftUI
import InspectionEngine

/// Per-window state of the print inspection mode.
@Observable
final class InspectionModel {
    enum Phase: Equatable {
        case idle
        case working(InspectionStage)
        case ready
        case failed(String)
        case ghostscriptMissing(searched: [String])
        case unsavedDocument
    }

    static let resolutions = [150, 300, 600]

    private(set) var phase: Phase = .idle
    private(set) var result: InspectionResult?
    private(set) var ghostscriptVersion: String?

    var hiddenInks: Set<String> = []
    var tacHighlight = false
    var tacLimit: Double = UserDefaults.standard.object(forKey: SettingsKey.tacThreshold) as? Double ?? 300
    var dpi: Int = {
        let stored = UserDefaults.standard.integer(forKey: SettingsKey.defaultDPI)
        return resolutions.contains(stored) ? stored : 300
    }()

    private(set) var reading: DensitometerReading?
    var zoomPercent = 100

    @ObservationIgnored weak var scrollView: PlateScrollView?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var memoryCache: [RenderRequest: InspectionResult] = [:]
    @ObservationIgnored private var memoryOrder: [RenderRequest] = []
    @ObservationIgnored private let memoryLimit = 4
    @ObservationIgnored private let diskCache = RenderCache.standard()

    var options: CompositeOptions {
        CompositeOptions(hiddenInks: hiddenInks, tacLimit: tacHighlight ? tacLimit : nil)
    }

    var isWorking: Bool {
        if case .working = phase { return true }
        return false
    }

    // MARK: - Rendering

    func inspect(fileURL: URL?, pageIndex: Int) {
        cancel()
        reading = nil
        guard let fileURL else {
            phase = .unsavedDocument
            result = nil
            return
        }
        let customPath = UserDefaults.standard.string(forKey: SettingsKey.ghostscriptPath)
        guard let gs = GhostscriptLocator.locate(customPath: customPath) else {
            phase = .ghostscriptMissing(searched: GhostscriptLocator.candidates(customPath: customPath))
            result = nil
            return
        }

        let request = RenderRequest(pdfURL: fileURL, pageIndex: pageIndex, dpi: dpi)
        if let cached = memoryCache[request] {
            show(cached)
            return
        }

        phase = .working(.rendering)
        let pipeline = InspectionPipeline(runner: GhostscriptRunner(executable: gs), cache: diskCache)
        let progress: @Sendable (InspectionStage) -> Void = { [weak self] stage in
            let model = self
            Task { @MainActor in model?.updateStage(stage) }
        }
        task = Task { [weak self] in
            let work = Task.detached(priority: .userInitiated) {
                try await pipeline.inspect(request, progress: progress)
            }
            let outcome = await withTaskCancellationHandler {
                await work.result
            } onCancel: {
                work.cancel()
            }
            guard let self, !Task.isCancelled else { return }
            switch outcome {
            case .success(let result):
                self.remember(result)
                self.show(result)
            case .failure(InspectionError.cancelled), .failure(is CancellationError):
                self.phase = .idle
            case .failure(let error):
                self.phase = .failed(error.localizedDescription)
            }
            if self.ghostscriptVersion == nil {
                self.ghostscriptVersion = try? await GhostscriptRunner(executable: gs).version()
            }
        }
    }

    private func updateStage(_ stage: InspectionStage) {
        guard isWorking else { return }
        phase = .working(stage)
    }

    func cancel() {
        task?.cancel()
        task = nil
        if isWorking { phase = .idle }
    }

    private func show(_ result: InspectionResult) {
        self.result = result
        phase = .ready
    }

    private func remember(_ result: InspectionResult) {
        memoryCache[result.request] = result
        memoryOrder.removeAll { $0 == result.request }
        memoryOrder.append(result.request)
        while memoryOrder.count > memoryLimit {
            memoryCache[memoryOrder.removeFirst()] = nil
        }
    }

    func clearMemoryCache() {
        memoryCache.removeAll()
        memoryOrder.removeAll()
    }

    // MARK: - Plates

    func isVisible(_ ink: Ink) -> Bool { !hiddenInks.contains(ink.name) }

    func setVisible(_ visible: Bool, ink: Ink) {
        if visible { hiddenInks.remove(ink.name) } else { hiddenInks.insert(ink.name) }
    }

    func showAll() { hiddenInks.removeAll() }

    func hideAll() {
        hiddenInks = Set(result?.plates.inks.map(\.name) ?? [])
    }

    /// Shows only the given ink (⌥-click behaviour).
    func solo(_ ink: Ink) {
        hiddenInks = Set((result?.plates.inks.map(\.name) ?? []).filter { $0 != ink.name })
    }

    // MARK: - Densitometer

    func hover(at point: (Int, Int)?) {
        guard let point, let set = result?.plates else {
            reading = nil
            return
        }
        reading = Densitometer.read(set, x: point.0, y: point.1)
    }

    /// Hovered position in millimetres from the page's top-left corner.
    var readingPositionMM: (x: Double, y: Double)? {
        guard let reading, let dpi = result?.plates.dpi else { return nil }
        return (Double(reading.x) / Double(dpi) * 25.4, Double(reading.y) / Double(dpi) * 25.4)
    }

    // MARK: - Zoom

    func zoomIn() { scrollView?.zoomIn() }
    func zoomOut() { scrollView?.zoomOut() }
    func actualPixels() { scrollView?.actualPixels() }
    func fitToWindow() { scrollView?.fitAndFollow() }
}
