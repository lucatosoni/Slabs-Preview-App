import Foundation

/// Stages reported while a page is being inspected.
public enum InspectionStage: Sendable, Equatable {
    /// Ghostscript is rendering (no fraction available).
    case rendering
    /// Plates are being decoded (0...1).
    case loadingPlates(Double)
    /// Overprint analysis is running.
    case analyzing
}

public struct InspectionResult: Sendable {
    public let request: RenderRequest
    public let plates: PlateSet
    public let overprint: [SpotOverprintAnalysis]
    public let fromCache: Bool

    public func overprintAnalysis(for inkName: String) -> SpotOverprintAnalysis? {
        overprint.first { $0.inkName == inkName }
    }
}

/// Loads a previously rendered directory: decode plates and analyse overprint.
public enum InspectionLoader {
    public static func load(directory: URL, request: RenderRequest, fromCache: Bool,
                            progress: @Sendable (InspectionStage) -> Void = { _ in }) throws -> InspectionResult {
        let plates = try PlateLoader.loadPlateSet(directory: directory, baseName: GhostscriptArguments.baseName,
                                                  dpi: request.dpi, pageIndex: request.pageIndex) {
            progress(.loadingPlates($0))
        }
        try Task.checkCancellation()
        progress(.analyzing)
        let analysis = OverprintAnalyzer.analyze(plates)
        return InspectionResult(request: request, plates: plates, overprint: analysis, fromCache: fromCache)
    }
}

#if os(macOS)
/// Render (or reuse from cache) → load plates → analyse. Cancel the task to stop it.
public struct InspectionPipeline: Sendable {
    public let runner: GhostscriptRunner
    public let cache: RenderCache

    public init(runner: GhostscriptRunner, cache: RenderCache) {
        self.runner = runner
        self.cache = cache
    }

    public func inspect(_ request: RenderRequest,
                        progress: @escaping @Sendable (InspectionStage) -> Void = { _ in }) async throws -> InspectionResult {
        if cache.isComplete(request) {
            do {
                return try InspectionLoader.load(directory: cache.directory(for: request), request: request,
                                                 fromCache: true, progress: progress)
            } catch is CancellationError {
                throw InspectionError.cancelled
            } catch {
                cache.discard(request)   // corrupted entry: render again
            }
        }

        progress(.rendering)
        let directory = try cache.prepare(request)
        let output: GhostscriptRunner.Output
        do {
            output = try await runner.run(GhostscriptArguments.tiffsep(for: request, outputDirectory: directory))
        } catch {
            cache.discard(request)
            throw error
        }
        guard output.status == 0 else {
            cache.discard(request)
            let message = (output.standardError + "\n" + output.standardOutput)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw InspectionError.ghostscriptFailed(status: output.status, message: String(message.suffix(2000)))
        }
        // `-dPrintSpotCMYK` writes the %%SeparationColor lines to stderr; keep both streams.
        try (output.standardOutput + "\n" + output.standardError).write(to: directory.appending(path: PlateLoader.outputLogName),
                                        atomically: true, encoding: .utf8)
        // The composite page.tif is not needed: the app composes plates itself.
        try? FileManager.default.removeItem(at: directory.appending(path: "\(GhostscriptArguments.baseName).tif"))

        do {
            let result = try InspectionLoader.load(directory: directory, request: request, fromCache: false, progress: progress)
            try cache.markComplete(request)
            return result
        } catch is CancellationError {
            cache.discard(request)
            throw InspectionError.cancelled
        } catch {
            cache.discard(request)
            throw error
        }
    }
}
#endif
