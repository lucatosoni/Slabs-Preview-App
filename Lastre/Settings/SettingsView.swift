import SwiftUI

enum SettingsKey {
    static let ghostscriptPath = "ghostscriptPath"
    static let defaultDPI = "defaultDPI"
    static let tacThreshold = "tacThreshold"
}

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("Generali", systemImage: "gearshape") {
                GeneralSettings()
            }
        }
        .frame(width: 520)
    }
}

private struct GeneralSettings: View {
    var body: some View {
        Form {
            Text("Lastre — visualizzatore PDF con ispezione di stampa.")
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .padding()
    }
}
