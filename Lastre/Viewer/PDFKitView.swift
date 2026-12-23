import SwiftUI
import PDFKit

/// `PDFView` subclass that routes clicks to the active annotation tool,
/// accepts dropped PDF files and offers a context menu to delete annotations.
final class AnnotatingPDFView: PDFView {
    var toolProvider: () -> AnnotationTool = { .none }
    var onToolClick: (PDFPage, CGPoint) -> Void = { _, _ in }
    var onSelectionFinished: () -> Void = {}
    var onDeleteAnnotation: (PDFAnnotation, PDFPage) -> Void = { _, _ in }
    var onOpenFiles: ([URL]) -> Void = { _ in }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.fileURL])
    }

    override func mouseDown(with event: NSEvent) {
        let tool = toolProvider()
        switch tool {
        case .note, .text, .signature:
            let location = convert(event.locationInWindow, from: nil)
            if let page = page(for: location, nearest: false) {
                onToolClick(page, convert(location, to: page))
            }
        case .none, .highlight:
            super.mouseDown(with: event)
        }
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        if toolProvider() == .highlight, currentSelection != nil {
            onSelectionFinished()
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        let location = convert(event.locationInWindow, from: nil)
        if let page = page(for: location, nearest: false),
           let annotation = page.annotation(at: convert(location, to: page)),
           annotation.type != "Link", annotation.type != "Widget" {
            let item = NSMenuItem(title: "Elimina annotazione", action: #selector(deleteAnnotationFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = (annotation, page)
            menu.insertItem(.separator(), at: 0)
            menu.insertItem(item, at: 0)
        }
        return menu
    }

    @objc private func deleteAnnotationFromMenu(_ sender: NSMenuItem) {
        guard let (annotation, page) = sender.representedObject as? (PDFAnnotation, PDFPage) else { return }
        onDeleteAnnotation(annotation, page)
    }

    // MARK: Drag & drop of PDF files onto the window

    private func pdfURLs(from info: NSDraggingInfo) -> [URL] {
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return urls.filter { $0.pathExtension.lowercased() == "pdf" }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        pdfURLs(from: sender).isEmpty ? super.draggingEntered(sender) : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        pdfURLs(from: sender).isEmpty ? super.draggingUpdated(sender) : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = pdfURLs(from: sender)
        guard !urls.isEmpty else { return super.performDragOperation(sender) }
        onOpenFiles(urls)
        return true
    }
}

struct PDFKitView: NSViewRepresentable {
    let model: ViewerModel
    let openFiles: ([URL]) -> Void

    func makeNSView(context: Context) -> AnnotatingPDFView {
        let view = AnnotatingPDFView()
        view.document = model.document
        view.autoScales = true
        view.displaysPageBreaks = true
        view.pageShadowsEnabled = true
        view.backgroundColor = .underPageBackgroundColor
        view.displayBox = .cropBox

        let model = model
        view.toolProvider = { model.tool }
        view.onToolClick = { page, point in model.handleToolClick(page: page, point: point) }
        view.onSelectionFinished = { model.highlightCurrentSelection() }
        view.onDeleteAnnotation = { annotation, page in model.remove(annotation, from: page) }
        view.onOpenFiles = openFiles

        context.coordinator.observe(view, model: model)
        model.attach(view)
        return view
    }

    func updateNSView(_ view: AnnotatingPDFView, context: Context) {
        view.onOpenFiles = openFiles
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        private var tokens: [NSObjectProtocol] = []

        func observe(_ view: PDFView, model: ViewerModel) {
            let center = NotificationCenter.default
            for name in [Notification.Name.PDFViewPageChanged, .PDFViewScaleChanged, .PDFViewDisplayModeChanged] {
                tokens.append(center.addObserver(forName: name, object: view, queue: .main) { _ in
                    MainActor.assumeIsolated { model.syncFromView() }
                })
            }
        }

        isolated deinit {
            tokens.forEach(NotificationCenter.default.removeObserver)
        }
    }
}
