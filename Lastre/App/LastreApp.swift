import SwiftUI

@main
struct LastreApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: { PDFFileDocument() }) { configuration in
            DocumentWindow(document: configuration.document, fileURL: configuration.fileURL)
        }
        .defaultSize(width: 1280, height: 820)
        .commands {
            // A PDF viewer does not create blank documents.
            CommandGroup(replacing: .newItem) {}
            ViewerCommands()
        }

        Settings {
            SettingsView()
        }
    }
}
