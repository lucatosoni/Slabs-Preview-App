import AppKit
import SwiftUI
import InspectionEngine

/// Tiled layer that composites plates on demand, tile by tile, on CATiledLayer's background
/// threads. One rendered pixel maps to one *device* pixel at magnification 1 (100 %).
nonisolated final class PlateTiledLayer: CATiledLayer, @unchecked Sendable {
    private let lock = NSLock()
    private var plateSet: PlateSet?
    private var options = CompositeOptions()
    /// Rendered pixels per layer point (= backing scale factor).
    private var pixelsPerPoint: CGFloat = 2

    override class func fadeDuration() -> CFTimeInterval { 0 }

    override init() {
        super.init()
        tileSize = CGSize(width: 512, height: 512)
        levelsOfDetail = 12          // down to 1/2048
        levelsOfDetailBias = 5       // up to 32× for pixel peeping
        backgroundColor = NSColor.white.cgColor
        needsDisplayOnBoundsChange = false
    }

    override init(layer: Any) {
        super.init(layer: layer)
        if let other = layer as? PlateTiledLayer {
            let state = other.snapshot()
            plateSet = state.set
            options = state.options
            pixelsPerPoint = state.ppp
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(set: PlateSet?, options: CompositeOptions, pixelsPerPoint: CGFloat) {
        lock.withLock {
            self.plateSet = set
            self.options = options
            self.pixelsPerPoint = pixelsPerPoint
        }
    }

    func update(options: CompositeOptions) {
        lock.withLock { self.options = options }
    }

    private func snapshot() -> (set: PlateSet?, options: CompositeOptions, ppp: CGFloat) {
        lock.withLock { (plateSet, options, pixelsPerPoint) }
    }

    override func draw(in ctx: CGContext) {
        let (set, options, ppp) = snapshot()
        guard let set else { return }
        let clip = ctx.boundingBoxOfClipPath
        let deviceScale = max(abs(ctx.ctm.a), 0.0001)          // device px per point for this tile
        let stride = max(1, Int((ppp / deviceScale) + 0.001))   // rendered px per device px

        let pageHeightPoints = CGFloat(set.height) / ppp
        let x0 = max(0, Int(floor(clip.minX * ppp)))
        let x1 = min(set.width, Int(ceil(clip.maxX * ppp)))
        let top = max(0, Int(floor((pageHeightPoints - clip.maxY) * ppp)))
        let bottom = min(set.height, Int(ceil((pageHeightPoints - clip.minY) * ppp)))
        guard x1 > x0, bottom > top else { return }

        let rect = PixelRect(x: x0, y: top, width: x1 - x0, height: bottom - top)
        let buffer = Compositor.render(set, rect: rect, stride: stride, options: options)
        guard let image = Compositor.makeImage(buffer) else { return }

        let coveredWidth = min(CGFloat(buffer.width * stride), CGFloat(rect.width))
        let coveredHeight = min(CGFloat(buffer.height * stride), CGFloat(rect.height))
        let destination = CGRect(x: CGFloat(x0) / ppp,
                                 y: pageHeightPoints - (CGFloat(top) + coveredHeight) / ppp,
                                 width: coveredWidth / ppp,
                                 height: coveredHeight / ppp)
        ctx.interpolationQuality = stride == 1 ? .none : .medium
        ctx.draw(image, in: destination)
    }
}

/// Layer-hosting document view; reports the hovered rendered pixel.
final class PlateCanvasView: NSView {
    let tiledLayer = PlateTiledLayer()
    var onHover: ((Int, Int)?) -> Void = { _ in }
    private(set) var plateSet: PlateSet?
    private var pixelsPerPoint: CGFloat = 2

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = tiledLayer
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isOpaque: Bool { true }

    func show(_ set: PlateSet?, options: CompositeOptions, backingScale: CGFloat) {
        plateSet = set
        pixelsPerPoint = backingScale
        tiledLayer.contentsScale = backingScale
        tiledLayer.configure(set: set, options: options, pixelsPerPoint: backingScale)
        if let set {
            setFrameSize(NSSize(width: CGFloat(set.width) / backingScale, height: CGFloat(set.height) / backingScale))
        } else {
            setFrameSize(.zero)
        }
        tiledLayer.setNeedsDisplay()
    }

    func update(options: CompositeOptions) {
        tiledLayer.update(options: options)
        tiledLayer.setNeedsDisplay()
    }

    // MARK: Densitometer hover

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                       owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        guard let set = plateSet else { return }
        let p = convert(event.locationInWindow, from: nil)
        let x = Int(floor(p.x * pixelsPerPoint))
        let y = Int(floor((bounds.height - p.y) * pixelsPerPoint))
        if x >= 0, y >= 0, x < set.width, y < set.height {
            onHover((x, y))
        } else {
            onHover(nil)
        }
    }

    override func mouseExited(with event: NSEvent) {
        onHover(nil)
    }
}

/// Keeps a document smaller than the viewport centred.
final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        guard let documentView else { return rect }
        let doc = documentView.frame
        if rect.width > doc.width { rect.origin.x = (doc.width - rect.width) / 2 }
        if rect.height > doc.height { rect.origin.y = (doc.height - rect.height) / 2 }
        return rect
    }
}

/// Scroll view with pinch / ⌘± magnification around the plate canvas.
final class PlateScrollView: NSScrollView {
    let canvas = PlateCanvasView(frame: .zero)
    var onMagnificationChange: (CGFloat) -> Void = { _ in }
    private var observers: [NSObjectProtocol] = []
    /// Keeps the page fitted while the viewport resizes, until the user zooms by hand.
    var autoFit = true

    override init(frame: NSRect) {
        super.init(frame: frame)
        contentView = CenteringClipView()
        documentView = canvas
        hasVerticalScroller = true
        hasHorizontalScroller = true
        autohidesScrollers = true
        allowsMagnification = true
        minMagnification = 1.0 / 64
        maxMagnification = 32
        backgroundColor = .underPageBackgroundColor
        drawsBackground = true
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSScrollView.didEndLiveMagnifyNotification, object: self, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.autoFit = false
                self?.reportMagnification()
            }
        })
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    isolated deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    var backingScale: CGFloat { window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2 }

    func reportMagnification() { onMagnificationChange(magnification) }

    override func tile() {
        super.tile()
        if autoFit { fitToWindow() }
    }

    func setZoom(_ value: CGFloat) {
        autoFit = false
        let clamped = min(max(value, minMagnification), maxMagnification)
        let center = NSPoint(x: contentView.bounds.midX, y: contentView.bounds.midY)
        setMagnification(clamped, centeredAt: center)
        reportMagnification()
    }

    func zoomIn() { setZoom(magnification * 2) }
    func zoomOut() { setZoom(magnification / 2) }
    /// 100 %: one rendered pixel per screen pixel.
    func actualPixels() { setZoom(1) }

    /// Fits the page and re-enables automatic fitting on resize.
    func fitAndFollow() {
        autoFit = true
        fitToWindow()
    }

    func fitToWindow() {
        let doc = canvas.frame.size
        guard doc.width > 0, doc.height > 0 else { return }
        let available = contentSize
        let fit = min((available.width - 32) / doc.width, (available.height - 32) / doc.height)
        let target = min(max(fit, minMagnification), maxMagnification)
        if abs(target - magnification) > 0.0001 { magnification = target }
        canvas.scroll(NSPoint(x: 0, y: doc.height))
        reportMagnification()
    }
}

struct PlateCanvas: NSViewRepresentable {
    let model: InspectionModel
    /// Passed explicitly so SwiftUI updates the view whenever they change.
    let result: InspectionResult?
    let options: CompositeOptions

    func makeNSView(context: Context) -> PlateScrollView {
        let view = PlateScrollView(frame: .zero)
        view.canvas.onHover = { [weak model] point in
            guard let model else { return }
            model.hover(at: point)
        }
        view.onMagnificationChange = { [weak model] value in
            model?.zoomPercent = Int((value * 100).rounded())
        }
        model.scrollView = view
        return view
    }

    func updateNSView(_ view: PlateScrollView, context: Context) {
        let set = result?.plates
        let coordinator = context.coordinator
        let identity = result.map { "\($0.request.pdfURL.path)|\($0.request.pageIndex)|\($0.request.dpi)" }
        if coordinator.shownIdentity != identity {
            coordinator.shownIdentity = identity
            coordinator.shownOptions = options
            view.canvas.show(set, options: options, backingScale: view.backingScale)
            DispatchQueue.main.async { view.fitAndFollow() }
        } else if coordinator.shownOptions != options {
            coordinator.shownOptions = options
            view.canvas.update(options: options)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var shownIdentity: String?
        var shownOptions: CompositeOptions?
    }
}
