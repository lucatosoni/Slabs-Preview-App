import SwiftUI
import InspectionEngine

/// Inspector column of inspection mode: plates, overprint warnings, densitometer, TAC.
struct InspectionPanel: View {
    @Bindable var inspection: InspectionModel
    let pageNumber: Int
    let rerender: () -> Void

    var body: some View {
        Form {
            Section {
                Picker("Risoluzione", selection: $inspection.dpi) {
                    ForEach(InspectionModel.resolutions, id: \.self) { Text("\($0) dpi").tag($0) }
                }
                .onChange(of: inspection.dpi) { _, _ in rerender() }
                if inspection.isWorking {
                    Button("Annulla rendering", role: .cancel) { inspection.cancel() }
                } else {
                    Button("Rendi di nuovo la pagina", action: rerender)
                }
            } header: {
                Text("Pagina \(pageNumber)")
            } footer: {
                if let result = inspection.result {
                    Text("\(result.plates.width) × \(result.plates.height) px · \(result.fromCache ? "dalla cache" : "appena renderizzata")"
                         + (inspection.ghostscriptVersion.map { " · Ghostscript \($0)" } ?? ""))
                }
            }

            if let result = inspection.result {
                warnings(for: result)
                plates(for: result)
                tac
            }
        }
        .formStyle(.grouped)
        .inspectorColumnWidth(min: 260, ideal: 300, max: 420)
    }

    // MARK: Plates

    @ViewBuilder
    private func plates(for result: InspectionResult) -> some View {
        Section {
            ForEach(result.plates.plates) { plate in
                PlateRow(plate: plate,
                         isVisible: Binding(get: { inspection.isVisible(plate.ink) },
                                            set: { inspection.setVisible($0, ink: plate.ink) }),
                         percent: inspection.reading?.percent(of: plate.ink.name),
                         solo: { inspection.solo(plate.ink) })
            }
            HStack {
                Button("Mostra tutte") { inspection.showAll() }
                Button("Nascondi tutte") { inspection.hideAll() }
            }
            .controlSize(.small)
        } header: {
            Text("Lastre (\(result.plates.plates.count))")
        } footer: {
            Text("Spunta per mostrare o nascondere una lastra. Il composito si ricalcola subito, senza rilanciare Ghostscript. Menu contestuale: «Mostra solo questa».")
        }
    }

    // MARK: Overprint

    @ViewBuilder
    private func warnings(for result: InspectionResult) -> some View {
        let spots = result.plates.plates.filter { $0.ink.kind == .spot }
        let fallbacks = spots.filter { $0.ink.usesFallbackColor }
        if !spots.isEmpty {
            Section("Sovrastampa") {
                ForEach(spots) { plate in
                    if let analysis = result.overprintAnalysis(for: plate.ink.name) {
                        OverprintBadge(analysis: analysis)
                    } else {
                        Label("«\(plate.ink.name)»: lastra vuota su questa pagina", systemImage: "circle.dashed")
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(fallbacks) { plate in
                    Label("«\(plate.ink.name)»: colore alternativo non trovato, uso un verde di riferimento.",
                          systemImage: "paintpalette")
                        .foregroundStyle(.orange)
                }
            }
        } else {
            Section("Colori spot") {
                Label("Nessun colore spot su questa pagina: tutto è in quadricromia.", systemImage: "info.circle")
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: TAC

    private var tac: some View {
        Section {
            Toggle("Evidenzia TAC oltre il limite", isOn: $inspection.tacHighlight)
            HStack {
                Text("Limite")
                Spacer()
                TextField("Limite", value: $inspection.tacLimit, format: .number)
                    .frame(width: 60)
                    .multilineTextAlignment(.trailing)
                    .labelsHidden()
                Text("%")
                Stepper("Limite TAC", value: $inspection.tacLimit, in: 100...400, step: 10)
                    .labelsHidden()
            }
        } header: {
            Text("Copertura totale (TAC)")
        } footer: {
            Text("Le aree che superano il limite vengono colorate di magenta. Il calcolo somma tutte le lastre, anche quelle nascoste.")
        }
    }
}

private struct PlateRow: View {
    let plate: Plate
    @Binding var isVisible: Bool
    let percent: Double?
    let solo: () -> Void

    var body: some View {
        Toggle(isOn: $isVisible) {
            HStack(spacing: 8) {
                InkSwatch(ink: plate.ink)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(plate.ink.name).lineLimit(1)
                        if plate.ink.usesFallbackColor {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .help("Colore alternativo non trovato nel PDF: uso un colore di riferimento")
                        }
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let percent {
                    Text(Densitometer.display(percent))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .toggleStyle(.checkbox)
        .contextMenu {
            Button("Mostra solo questa", action: solo)
        }
        .accessibilityLabel("\(plate.ink.name), \(isVisible ? "visibile" : "nascosta")")
    }

    private var subtitle: String {
        let kind = plate.ink.kind == .process ? "Quadricromia" : "Spot"
        if plate.isEmpty { return "\(kind) · vuota" }
        return "\(kind) · \(Int((plate.coveredFraction * 100).rounded(.up)))% della pagina"
    }
}

private struct OverprintBadge: View {
    let analysis: SpotOverprintAnalysis

    var body: some View {
        switch analysis.verdict {
        case .knockout:
            warningBox
        case .overprint:
            Label("«\(analysis.inkName)» è in sovrastampa: sotto la grafica resta intatta.",
                  systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
        case .mixed:
            Label("«\(analysis.inkName)»: in parte sovrastampa, in parte foratura. Controlla nascondendo la lastra.",
                  systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(.yellow)
        case .undetermined:
            Label("«\(analysis.inkName)»: sovrastampa non determinabile (sotto non c'è quadricromia). Usa la vista lastre.",
                  systemImage: "questionmark.circle")
                .foregroundStyle(.secondary)
        }
    }

    private var warningBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Attenzione: l'oggetto spot «\(analysis.inkName)» è in foratura, non in sovrastampa.",
                  systemImage: "exclamationmark.triangle.fill")
                .font(.callout.bold())
            Text("Nascondendo la lastra resta un buco bianco. Rilevamento automatico sui bordi (\(analysis.knockoutSamples) punti): verifica nascondendo la lastra.")
                .font(.caption)
        }
        .foregroundStyle(.white)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.gradient, in: .rect(cornerRadius: 10))
    }
}
