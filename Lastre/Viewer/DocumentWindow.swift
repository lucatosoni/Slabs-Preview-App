import SwiftUI
import PDFKit

struct DocumentWindow: View {
    let document: PDFFileDocument
    let fileURL: URL?

    @State private var model: ViewerModel
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openDocument) private var openDocument
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    init(document: PDFFileDocument, fileURL: URL?) {
        self.document = document
        self.fileURL = fileURL
        _model = State(initialValue: ViewerModel(document: document.pdf, fileURL: fileURL))
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            ThumbnailSidebar(model: model)
        } detail: {
            detail
        }
        .navigationTitle(fileURL?.lastPathComponent ?? "Documento PDF")
        .navigationSubtitle(subtitle)
        .toolbar { ViewerToolbar(model: model) }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: "Cerca nel PDF")
        .onSubmit(of: .search) { model.runSearch() }
        .onChange(of: model.searchText) { _, text in
            if text.isEmpty { model.clearSearch() }
        }
        .sheet(item: $model.textEntry) { request in
            TextEntrySheet(request: request) { model.completeTextEntry(request, text: $0) }
        }
        .sheet(isPresented: $model.showSignaturePad, onDismiss: { model.pendingSignaturePlacement = nil }) {
            SignaturePadView { model.signatureSaved($0) }
        }
        .focusedSceneValue(\.viewer, model)
        .onAppear {
            model.undoManager = undoManager
            #if DEBUG
            // Smoke-test hook: LASTRE_AUTOINSPECT=1 opens inspection mode automatically.
            if ProcessInfo.processInfo.environment["LASTRE_AUTOINSPECT"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { model.toggleInspection() }
            }
            #endif
        }
        .onChange(of: undoManager) { _, manager in model.undoManager = manager }
        .frame(minWidth: 720, minHeight: 480)
    }

    private var subtitle: String {
        guard model.pageCount > 0 else { return "" }
        var parts = ["Pagina \(model.currentPageIndex + 1) di \(model.pageCount)"]
        if !model.searchResults.isEmpty {
            parts.append("Risultato \(model.searchIndex + 1) di \(model.searchResults.count)")
        } else if !model.searchText.isEmpty {
            parts.append("Premi Invio per cercare")
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var detail: some View {
        ZStack {
            // The PDF view stays alive while inspecting so its position is kept.
            PDFKitView(model: model, openFiles: open)
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .bottom) {
                    PageControls(model: model)
                        .padding(.bottom, 18)
                }
                .overlay(alignment: .top) {
                    if let hint = model.tool.hint {
                        ToolHint(text: hint) { model.tool = .none }
                            .padding(.top, 12)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .opacity(model.isInspecting ? 0 : 1)
                .allowsHitTesting(!model.isInspecting)

            if model.isInspecting {
                InspectionView(inspection: model.inspection, retry: model.inspectCurrentPage)
                    .background(Color(nsColor: .underPageBackgroundColor))
                    .transition(.opacity)
            }
        }
        .animation(.snappy, value: model.tool)
        .animation(.easeInOut(duration: 0.2), value: model.isInspecting)
        .inspector(isPresented: inspectorBinding) {
            InspectionPanel(inspection: model.inspection,
                            pageNumber: model.currentPageIndex + 1,
                            rerender: model.inspectCurrentPage)
        }
        .onChange(of: model.currentPageIndex) { _, _ in model.inspectCurrentPage() }
    }

    private var inspectorBinding: Binding<Bool> {
        Binding(get: { model.isInspecting },
                set: { if !$0 && model.isInspecting { model.toggleInspection() } })
    }

    private func open(_ urls: [URL]) {
        for url in urls {
            Task { try? await openDocument(at: url) }
        }
    }
}

/// Floating page navigation in a Liquid Glass capsule.
private struct PageControls: View {
    @Bindable var model: ViewerModel

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 4) {
                Button { model.previousPage() } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 28, height: 28)
                }
                .help("Pagina precedente")
                .disabled(model.currentPageIndex == 0)

                Text("\(model.currentPageIndex + 1) / \(model.pageCount)")
                    .monospacedDigit()
                    .font(.callout.weight(.medium))
                    .frame(minWidth: 64)

                Button { model.nextPage() } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 28, height: 28)
                }
                .help("Pagina successiva")
                .disabled(model.currentPageIndex >= model.pageCount - 1)

                Divider().frame(height: 16)

                Text("\(model.scalePercent)%")
                    .monospacedDigit()
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 48)
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
    }
}

private struct ToolHint: View {
    let text: String
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(text).font(.callout)
            Button("Fine", action: onClose)
                .buttonStyle(.glass)
                .controlSize(.small)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .glassEffect(.regular, in: .capsule)
    }
}
