import SwiftUI
import PDFKit

enum PageLayout: String, CaseIterable, Identifiable {
    case single, continuous, twoUp, spread

    var id: String { rawValue }

    var title: String {
        switch self {
        case .single: "Pagina singola"
        case .continuous: "Continua"
        case .twoUp: "Due pagine"
        case .spread: "Spread (prima pagina singola)"
        }
    }

    var systemImage: String {
        switch self {
        case .single: "doc"
        case .continuous: "doc.text"
        case .twoUp: "book.pages"
        case .spread: "book"
        }
    }
}

enum AnnotationTool: String, CaseIterable, Identifiable {
    case none, highlight, note, text, signature

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Selezione"
        case .highlight: "Evidenziatore"
        case .note: "Nota"
        case .text: "Testo"
        case .signature: "Firma"
        }
    }

    var systemImage: String {
        switch self {
        case .none: "cursorarrow"
        case .highlight: "highlighter"
        case .note: "note.text"
        case .text: "textformat"
        case .signature: "signature"
        }
    }

    var hint: String? {
        switch self {
        case .none: nil
        case .highlight: "Seleziona del testo per evidenziarlo"
        case .note: "Fai clic sulla pagina per aggiungere una nota"
        case .text: "Fai clic sulla pagina per aggiungere un testo"
        case .signature: "Fai clic sulla pagina per apporre la firma"
        }
    }
}

/// A pending request to type text for an annotation placed at a page point.
struct TextEntryRequest: Identifiable {
    enum Kind { case note, freeText }
    let id = UUID()
    let kind: Kind
    let page: PDFPage
    let point: CGPoint
}

/// Per-window state of the viewer. Owns the commands that act on the `PDFView`.
@Observable
final class ViewerModel {
    let document: PDFDocument
    let fileURL: URL?

    weak var pdfView: PDFView?
    var undoManager: UndoManager?

    var currentPageIndex = 0
    var layout: PageLayout = .continuous { didSet { applyLayout() } }
    var tool: AnnotationTool = .none
    var scalePercent = 100

    // Search
    var searchText = ""
    var searchResults: [PDFSelection] = []
    var searchIndex = 0

    // Annotation UI
    var textEntry: TextEntryRequest?
    var showSignaturePad = false
    var pendingSignaturePlacement: (page: PDFPage, point: CGPoint)?

    // Inspection
    let inspection = InspectionModel()
    var isInspecting = false

    func toggleInspection() {
        isInspecting.toggle()
        if isInspecting {
            tool = .none
            inspectCurrentPage()
        } else {
            inspection.cancel()
        }
    }

    func inspectCurrentPage() {
        guard isInspecting else { return }
        inspection.inspect(fileURL: fileURL, pageIndex: currentPageIndex)
    }

    init(document: PDFDocument, fileURL: URL?) {
        self.document = document
        self.fileURL = fileURL
    }

    var pageCount: Int { document.pageCount }

    var currentPage: PDFPage? { document.page(at: currentPageIndex) }

    // MARK: - Layout

    func attach(_ view: PDFView) {
        pdfView = view
        applyLayout()
    }

    private func applyLayout() {
        guard let view = pdfView else { return }
        let page = view.currentPage
        switch layout {
        case .single:
            view.displayMode = .singlePage
            view.displaysAsBook = false
        case .continuous:
            view.displayMode = .singlePageContinuous
            view.displaysAsBook = false
        case .twoUp:
            view.displayMode = .twoUpContinuous
            view.displaysAsBook = false
        case .spread:
            view.displayMode = .twoUpContinuous
            view.displaysAsBook = true
        }
        if let page { view.go(to: page) }
    }

    // MARK: - Navigation

    func go(toPage index: Int) {
        guard let page = document.page(at: max(0, min(index, pageCount - 1))) else { return }
        pdfView?.go(to: page)
        currentPageIndex = document.index(for: page)
    }

    func nextPage() {
        guard let view = pdfView else { return }
        if view.canGoToNextPage { view.goToNextPage(nil) }
    }

    func previousPage() {
        guard let view = pdfView else { return }
        if view.canGoToPreviousPage { view.goToPreviousPage(nil) }
    }

    func firstPage() { go(toPage: 0) }
    func lastPage() { go(toPage: pageCount - 1) }

    func syncFromView() {
        guard let view = pdfView else { return }
        if let page = view.currentPage {
            currentPageIndex = document.index(for: page)
        }
        scalePercent = Int((view.scaleFactor * 100).rounded())
    }

    // MARK: - Zoom

    func zoomIn() {
        if isInspecting { inspection.zoomIn(); return }
        pdfView?.autoScales = false
        pdfView?.zoomIn(nil)
    }

    func zoomOut() {
        if isInspecting { inspection.zoomOut(); return }
        pdfView?.autoScales = false
        pdfView?.zoomOut(nil)
    }

    func actualSize() {
        if isInspecting { inspection.actualPixels(); return }
        pdfView?.autoScales = false
        pdfView?.scaleFactor = 1
    }

    func fitPage() {
        if isInspecting { inspection.fitToWindow(); return }
        fit(width: false)
    }

    func fitWidth() {
        if isInspecting { inspection.fitToWindow(); return }
        fit(width: true)
    }

    private func fit(width fitWidthOnly: Bool) {
        guard let view = pdfView, let page = view.currentPage else { return }
        view.autoScales = false
        let box = page.bounds(for: view.displayBox)
        let rotated = page.rotation % 180 != 0
        var pageSize = rotated ? CGSize(width: box.height, height: box.width) : box.size
        if view.displayMode == .twoUp || view.displayMode == .twoUpContinuous {
            pageSize.width *= 2
        }
        let available = view.documentView?.enclosingScrollView?.contentSize ?? view.bounds.size
        let margin: CGFloat = 24
        let scaleX = (available.width - margin) / max(pageSize.width, 1)
        let scaleY = (available.height - margin) / max(pageSize.height, 1)
        view.scaleFactor = max(view.minScaleFactor, fitWidthOnly ? scaleX : min(scaleX, scaleY))
        view.go(to: page)
        syncFromView()
    }

    // MARK: - Search

    func runSearch() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { clearSearch(); return }
        searchResults = document.findString(query, withOptions: [.caseInsensitive, .diacriticInsensitive])
        searchIndex = 0
        pdfView?.highlightedSelections = searchResults
        showCurrentResult()
    }

    func nextResult() {
        guard !searchResults.isEmpty else { return }
        searchIndex = (searchIndex + 1) % searchResults.count
        showCurrentResult()
    }

    func previousResult() {
        guard !searchResults.isEmpty else { return }
        searchIndex = (searchIndex - 1 + searchResults.count) % searchResults.count
        showCurrentResult()
    }

    func clearSearch() {
        searchResults = []
        searchIndex = 0
        pdfView?.highlightedSelections = nil
        pdfView?.clearSelection()
    }

    private func showCurrentResult() {
        guard let view = pdfView, searchResults.indices.contains(searchIndex) else { return }
        let selection = searchResults[searchIndex]
        view.setCurrentSelection(selection, animate: true)
        view.go(to: selection)
        syncFromView()
    }

    // MARK: - Print

    func printDocument() {
        guard let view = pdfView else { return }
        let info = NSPrintInfo.shared
        info.horizontalPagination = .fit
        info.verticalPagination = .fit
        view.print(with: info, autoRotate: true)
    }

    // MARK: - Annotations

    /// Adds an annotation and registers undo, which also marks the document as edited.
    func add(_ annotation: PDFAnnotation, to page: PDFPage) {
        page.addAnnotation(annotation)
        undoManager?.registerUndo(withTarget: self) { model in
            model.remove(annotation, from: page)
        }
        undoManager?.setActionName("Aggiungi \(annotationName(annotation))")
    }

    func remove(_ annotation: PDFAnnotation, from page: PDFPage) {
        page.removeAnnotation(annotation)
        undoManager?.registerUndo(withTarget: self) { model in
            model.add(annotation, to: page)
        }
        undoManager?.setActionName("Elimina \(annotationName(annotation))")
    }

    private func annotationName(_ annotation: PDFAnnotation) -> String {
        switch annotation.type {
        case "Highlight": "evidenziazione"
        case "Text": "nota"
        case "FreeText": "testo"
        case "Ink": "firma"
        default: "annotazione"
        }
    }

    func highlightCurrentSelection() {
        guard let selection = pdfView?.currentSelection else { return }
        let color = NSColor.systemYellow.withAlphaComponent(0.45)
        for line in selection.selectionsByLine() {
            for page in line.pages {
                let bounds = line.bounds(for: page)
                guard bounds.width > 0.5, bounds.height > 0.5 else { continue }
                let highlight = PDFAnnotation(bounds: bounds, forType: .highlight, withProperties: nil)
                highlight.color = color
                add(highlight, to: page)
            }
        }
        pdfView?.clearSelection()
    }

    /// Handles a click on a page while an annotation tool is active.
    func handleToolClick(page: PDFPage, point: CGPoint) {
        switch tool {
        case .note:
            textEntry = TextEntryRequest(kind: .note, page: page, point: point)
        case .text:
            textEntry = TextEntryRequest(kind: .freeText, page: page, point: point)
        case .signature:
            if let signature = SignatureStore.shared.signature {
                placeSignature(signature, on: page, at: point)
            } else {
                pendingSignaturePlacement = (page, point)
                showSignaturePad = true
            }
        case .none, .highlight:
            break
        }
    }

    func completeTextEntry(_ request: TextEntryRequest, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        switch request.kind {
        case .note:
            let size: CGFloat = 24
            let bounds = CGRect(x: request.point.x - size / 2, y: request.point.y - size / 2, width: size, height: size)
            let note = PDFAnnotation(bounds: bounds, forType: .text, withProperties: nil)
            note.contents = trimmed
            note.color = .systemYellow
            note.iconType = .comment
            add(note, to: request.page)
        case .freeText:
            let font = NSFont.systemFont(ofSize: 14)
            let attributes: [NSAttributedString.Key: Any] = [.font: font]
            let measured = (trimmed as NSString).boundingRect(
                with: CGSize(width: 320, height: 2000),
                options: [.usesLineFragmentOrigin],
                attributes: attributes)
            let bounds = CGRect(x: request.point.x,
                                y: request.point.y - ceil(measured.height) - 6,
                                width: ceil(measured.width) + 12,
                                height: ceil(measured.height) + 6)
            let annotation = PDFAnnotation(bounds: bounds, forType: .freeText, withProperties: nil)
            annotation.contents = trimmed
            annotation.font = font
            annotation.fontColor = .black
            annotation.color = .clear
            let border = PDFBorder()
            border.lineWidth = 0
            annotation.border = border
            add(annotation, to: request.page)
        }
    }

    func placeSignature(_ signature: Signature, on page: PDFPage, at point: CGPoint) {
        let targetWidth: CGFloat = 160
        guard let annotation = signature.inkAnnotation(width: targetWidth, centeredAt: point) else { return }
        add(annotation, to: page)
    }

    func signatureSaved(_ signature: Signature) {
        SignatureStore.shared.signature = signature
        if let placement = pendingSignaturePlacement {
            placeSignature(signature, on: placement.page, at: placement.point)
        }
        pendingSignaturePlacement = nil
    }
}
