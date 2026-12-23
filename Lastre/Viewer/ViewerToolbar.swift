import SwiftUI

struct ViewerToolbar: ToolbarContent {
    @Bindable var model: ViewerModel

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Menu {
                Picker("Vista", selection: $model.layout) {
                    ForEach(PageLayout.allCases) { layout in
                        Label(layout.title, systemImage: layout.systemImage).tag(layout)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                Label(model.layout.title, systemImage: model.layout.systemImage)
                    .labelStyle(.iconOnly)
            }
            .help("Modalità di vista: \(model.layout.title)")
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Button { model.zoomOut() } label: { Label("Riduci", systemImage: "minus.magnifyingglass") }
                .help("Riduci (⌘−)")
            Button { model.zoomIn() } label: { Label("Ingrandisci", systemImage: "plus.magnifyingglass") }
                .help("Ingrandisci (⌘+)")
            Menu {
                Button("Dimensioni reali") { model.actualSize() }
                Button("Adatta alla pagina") { model.fitPage() }
                Button("Adatta alla larghezza") { model.fitWidth() }
            } label: {
                Label("Adatta", systemImage: "arrow.up.left.and.arrow.down.right")
            }
            .help("Adatta alla finestra")
        }

        ToolbarSpacer(.fixed, placement: .primaryAction)

        ToolbarItem(placement: .primaryAction) {
            Menu {
                Picker("Strumento", selection: $model.tool) {
                    ForEach(AnnotationTool.allCases) { tool in
                        Label(tool.title, systemImage: tool.systemImage).tag(tool)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                Label(model.tool.title, systemImage: model.tool.systemImage)
                    .labelStyle(.iconOnly)
            }
            .help("Strumento di annotazione: \(model.tool.title)")
            .disabled(model.isInspecting)
            .onChange(of: model.tool) { _, tool in
                if tool == .highlight, model.pdfView?.currentSelection != nil {
                    model.highlightCurrentSelection()
                }
            }
        }

        ToolbarSpacer(.fixed, placement: .primaryAction)

        ToolbarItem(placement: .primaryAction) {
            Toggle(isOn: Binding(get: { model.isInspecting }, set: { _ in model.toggleInspection() })) {
                Label("Ispeziona", systemImage: "square.3.layers.3d")
            }
            .help("Ispezione di stampa: lastre, sovrastampa e densitometro (⇧⌘I)")
        }

        if !model.searchResults.isEmpty {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { model.previousResult() } label: { Label("Risultato precedente", systemImage: "chevron.up") }
                Button { model.nextResult() } label: { Label("Risultato successivo", systemImage: "chevron.down") }
            }
        }
    }
}
