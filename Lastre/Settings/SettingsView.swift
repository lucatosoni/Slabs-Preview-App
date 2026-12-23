import SwiftUI
import InspectionEngine

enum SettingsKey {
    static let ghostscriptPath = "ghostscriptPath"
    static let defaultDPI = "defaultDPI"
    static let tacThreshold = "tacThreshold"
}

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("Ispezione", systemImage: "square.3.layers.3d") {
                InspectionSettings()
            }
        }
        .frame(width: 560)
    }
}

private struct InspectionSettings: View {
    @AppStorage(SettingsKey.ghostscriptPath) private var ghostscriptPath = ""
    @AppStorage(SettingsKey.defaultDPI) private var defaultDPI = 300
    @AppStorage(SettingsKey.tacThreshold) private var tacThreshold = 300.0

    @State private var status: GhostscriptStatus = .checking
    @State private var cacheSize: Int64 = 0
    private let cache = RenderCache.standard()

    enum GhostscriptStatus: Equatable {
        case checking
        case found(path: String, version: String)
        case missing
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField("Percorso di gs", text: $ghostscriptPath,
                              prompt: Text(GhostscriptLocator.defaultPaths.joined(separator: " oppure ")))
                    Button("Scegli…", action: choose)
                }
                statusView
            } header: {
                Text("Ghostscript")
            } footer: {
                Text("Lascia vuoto per usare \(GhostscriptLocator.defaultPaths[0]) o \(GhostscriptLocator.defaultPaths[1]).")
            }

            Section("Rendering") {
                Picker("Risoluzione predefinita", selection: $defaultDPI) {
                    ForEach(InspectionModel.resolutions, id: \.self) { Text("\($0) dpi").tag($0) }
                }
                LabeledContent("Limite TAC predefinito") {
                    HStack {
                        TextField("TAC", value: $tacThreshold, format: .number)
                            .labelsHidden()
                            .frame(width: 60)
                            .multilineTextAlignment(.trailing)
                        Text("%")
                    }
                }
            }

            Section("Cache") {
                LabeledContent("Lastre in cache", value: ByteCountFormatter.string(fromByteCount: cacheSize, countStyle: .file))
                Button("Svuota cache") {
                    try? cache.clear()
                    refreshCache()
                }
            }
        }
        .formStyle(.grouped)
        .task(id: ghostscriptPath) { await checkGhostscript() }
        .onAppear(perform: refreshCache)
    }

    @ViewBuilder
    private var statusView: some View {
        switch status {
        case .checking:
            Label("Verifica in corso…", systemImage: "hourglass")
                .foregroundStyle(.secondary)
        case .found(let path, let version):
            Label("Ghostscript \(version) — \(path)", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .missing:
            VStack(alignment: .leading, spacing: 6) {
                Label("Ghostscript non trovato.", systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                Text("Installalo dal Terminale con: brew install ghostscript")
                    .textSelection(.enabled)
                    .font(.callout)
            }
        }
    }

    private func checkGhostscript() async {
        status = .checking
        guard let url = GhostscriptLocator.locate(customPath: ghostscriptPath) else {
            status = .missing
            return
        }
        let version = (try? await GhostscriptRunner(executable: url).version()) ?? "?"
        status = .found(path: url.path, version: version)
    }

    private func refreshCache() {
        let cache = cache
        Task.detached {
            let size = cache.size()
            await MainActor.run { cacheSize = size }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin")
        panel.message = "Seleziona l'eseguibile gs"
        if panel.runModal() == .OK, let url = panel.url {
            ghostscriptPath = url.path
        }
    }
}
