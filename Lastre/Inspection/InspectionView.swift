import SwiftUI
import InspectionEngine

/// Main area of inspection mode: the composited plates plus floating Liquid Glass controls.
struct InspectionView: View {
    @Bindable var inspection: InspectionModel
    let retry: () -> Void

    var body: some View {
        ZStack {
            PlateCanvas(model: inspection, result: inspection.result, options: inspection.options)
                .opacity(inspection.result == nil ? 0 : 1)

            statusOverlay
        }
        .overlay(alignment: .topLeading) {
            if let reading = inspection.reading {
                DensitometerHUD(reading: reading,
                                positionMM: inspection.readingPositionMM,
                                tacLimit: inspection.tacLimit,
                                hiddenInks: inspection.hiddenInks)
                    .padding(14)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if inspection.result != nil {
                ZoomControls(inspection: inspection)
                    .padding(.bottom, 18)
            }
        }
        .overlay(alignment: .top) {
            if inspection.isWorking, inspection.result != nil {
                RenderProgress(inspection: inspection)
                    .padding(.top, 12)
            }
        }
    }

    @ViewBuilder
    private var statusOverlay: some View {
        switch inspection.phase {
        case .working where inspection.result == nil:
            RenderProgress(inspection: inspection)
        case .failed(let message):
            MessageCard(systemImage: "exclamationmark.triangle.fill", tint: .orange,
                        title: "Rendering non riuscito", message: message) {
                Button("Riprova", action: retry).buttonStyle(.glassProminent)
            }
        case .ghostscriptMissing(let searched):
            MessageCard(systemImage: "shippingbox", tint: .blue,
                        title: "Ghostscript non trovato",
                        message: "L'ispezione di stampa usa Ghostscript per separare le lastre. Installalo dal Terminale con:") {
                VStack(spacing: 10) {
                    Text("brew install ghostscript")
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.quaternary, in: .rect(cornerRadius: 6))
                    Text("Percorsi cercati: \(searched.joined(separator: ", "))")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        SettingsLink { Text("Imposta percorso…") }
                        Button("Riprova", action: retry).buttonStyle(.glassProminent)
                    }
                }
            }
        case .unsavedDocument:
            MessageCard(systemImage: "doc.badge.ellipsis", tint: .secondary,
                        title: "Salva il documento",
                        message: "L'ispezione lavora sul file PDF su disco. Salva il documento e riprova.") {
                Button("Riprova", action: retry).buttonStyle(.glassProminent)
            }
        case .idle where inspection.result == nil:
            MessageCard(systemImage: "square.3.layers.3d", tint: .secondary,
                        title: "Ispezione annullata", message: "Il rendering è stato interrotto.") {
                Button("Rendi la pagina", action: retry).buttonStyle(.glassProminent)
            }
        default:
            EmptyView()
        }
    }
}

private struct RenderProgress: View {
    let inspection: InspectionModel

    var body: some View {
        HStack(spacing: 12) {
            switch inspection.phase {
            case .working(.loadingPlates(let fraction)):
                ProgressView(value: fraction).frame(width: 160)
                Text("Caricamento lastre…")
            case .working(.analyzing):
                ProgressView().controlSize(.small)
                Text("Analisi sovrastampa…")
            default:
                ProgressView().controlSize(.small)
                Text("Separazione con Ghostscript a \(inspection.dpi) dpi…")
            }
            Button("Annulla", role: .cancel) { inspection.cancel() }
                .buttonStyle(.glass)
                .keyboardShortcut(.cancelAction)
        }
        .font(.callout)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
    }
}

private struct MessageCard<Actions: View>: View {
    let systemImage: String
    let tint: Color
    let title: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 36))
                .foregroundStyle(tint)
            Text(title).font(.title3.bold())
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: 420)
            actions
        }
        .padding(28)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .padding()
    }
}

private struct ZoomControls: View {
    @Bindable var inspection: InspectionModel

    var body: some View {
        HStack(spacing: 4) {
            Button { inspection.zoomOut() } label: {
                Image(systemName: "minus").frame(width: 26, height: 26)
            }
            .help("Riduci")
            Text("\(inspection.zoomPercent)%")
                .monospacedDigit()
                .frame(minWidth: 56)
            Button { inspection.zoomIn() } label: {
                Image(systemName: "plus").frame(width: 26, height: 26)
            }
            .help("Ingrandisci")
            Divider().frame(height: 16)
            Button("1:1") { inspection.actualPixels() }
                .help("100%: un pixel renderizzato per pixel dello schermo")
            Button { inspection.fitToWindow() } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 26, height: 26)
            }
            .help("Adatta alla finestra")
        }
        .buttonStyle(.borderless)
        .font(.callout)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}

/// Floating readout of the ink percentages under the pointer.
struct DensitometerHUD: View {
    let reading: DensitometerReading
    let positionMM: (x: Double, y: Double)?
    let tacLimit: Double
    let hiddenInks: Set<String>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let positionMM {
                Text(String(format: "x %.1f mm  y %.1f mm", positionMM.x, positionMM.y))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ForEach(reading.values) { value in
                HStack(spacing: 6) {
                    InkSwatch(ink: value.ink, size: 10)
                    Text(value.ink.name)
                        .lineLimit(1)
                        .foregroundStyle(hiddenInks.contains(value.ink.name) ? .secondary : .primary)
                    Spacer(minLength: 12)
                    Text(Densitometer.display(value.percent))
                        .monospacedDigit()
                }
            }
            Divider()
            HStack {
                Text("TAC").bold()
                Spacer()
                Text(Densitometer.display(reading.totalAreaCoverage))
                    .monospacedDigit().bold()
                    .foregroundStyle(reading.totalAreaCoverage > tacLimit ? .red : .primary)
            }
        }
        .font(.callout)
        .frame(width: 210)
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}

struct InkSwatch: View {
    let ink: Ink
    var size: CGFloat = 14

    var body: some View {
        RoundedRectangle(cornerRadius: size / 4)
            .fill(Color(.sRGB, red: ink.displayColor.r, green: ink.displayColor.g, blue: ink.displayColor.b))
            .overlay(RoundedRectangle(cornerRadius: size / 4).strokeBorder(.black.opacity(0.2), lineWidth: 0.5))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
