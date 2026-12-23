import SwiftUI

extension FocusedValues {
    @Entry var viewer: ViewerModel?
}

struct ViewerCommands: Commands {
    @FocusedValue(\.viewer) private var viewer

    var body: some Commands {
        CommandGroup(replacing: .printItem) {
            Button("Stampa…") { viewer?.printDocument() }
                .keyboardShortcut("p")
                .disabled(viewer == nil)
        }

        CommandGroup(after: .textEditing) {
            Divider()
            Button("Trova successivo") { viewer?.nextResult() }
                .keyboardShortcut("g")
                .disabled(viewer?.searchResults.isEmpty ?? true)
            Button("Trova precedente") { viewer?.previousResult() }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(viewer?.searchResults.isEmpty ?? true)
        }

        CommandMenu("Vista PDF") {
            ForEach(Array(PageLayout.allCases.enumerated()), id: \.element) { index, layout in
                Button(layout.title) { viewer?.layout = layout }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [.command, .option])
            }
            Divider()
            Button("Ingrandisci") { viewer?.zoomIn() }
                .keyboardShortcut("+")
            Button("Riduci") { viewer?.zoomOut() }
                .keyboardShortcut("-")
            Button("Dimensioni reali") { viewer?.actualSize() }
                .keyboardShortcut("0")
            Button("Adatta alla pagina") { viewer?.fitPage() }
                .keyboardShortcut("9")
            Button("Adatta alla larghezza") { viewer?.fitWidth() }
                .keyboardShortcut("8")
        }

        CommandMenu("Ispezione") {
            Button(viewer?.isInspecting == true ? "Esci dall'ispezione" : "Ispeziona pagina") {
                viewer?.toggleInspection()
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])
            Button("Rendi di nuovo la pagina") { viewer?.inspectCurrentPage() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(viewer?.isInspecting != true)
            Button("Mostra tutte le lastre") { viewer?.inspection.showAll() }
                .disabled(viewer?.isInspecting != true)
            Button("Annulla rendering") { viewer?.inspection.cancel() }
                .keyboardShortcut(".", modifiers: [.command])
                .disabled(viewer?.inspection.isWorking != true)
        }

        CommandMenu("Vai") {
            Button("Pagina precedente") { viewer?.previousPage() }
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
            Button("Pagina successiva") { viewer?.nextPage() }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            Divider()
            Button("Prima pagina") { viewer?.firstPage() }
                .keyboardShortcut(.home, modifiers: [.command])
            Button("Ultima pagina") { viewer?.lastPage() }
                .keyboardShortcut(.end, modifiers: [.command])
        }

        CommandMenu("Strumenti") {
            ForEach(AnnotationTool.allCases) { tool in
                Button(tool.title) { viewer?.tool = tool }
            }
            Divider()
            Button("Evidenzia selezione") { viewer?.highlightCurrentSelection() }
                .keyboardShortcut("e", modifiers: [.command, .control])
            Button("Nuova firma…") {
                viewer?.pendingSignaturePlacement = nil
                viewer?.showSignaturePad = true
            }
        }
    }
}
