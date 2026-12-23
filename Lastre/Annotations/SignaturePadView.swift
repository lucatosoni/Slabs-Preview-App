import SwiftUI

/// Sheet for drawing a signature with the trackpad or mouse (click and drag).
struct SignaturePadView: View {
    var onSave: (Signature) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var strokes: [[CGPoint]] = []
    @State private var current: [CGPoint] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Firma")
                .font(.title2.bold())
            Text("Tieni premuto sul trackpad (o sul mouse) e trascina per firmare. La firma viene salvata e riutilizzata.")
                .font(.callout)
                .foregroundStyle(.secondary)

            Canvas { context, _ in
                for stroke in strokes + [current] where stroke.count > 1 {
                    var path = Path()
                    path.addLines(stroke)
                    context.stroke(path, with: .color(.primary),
                                   style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                }
            }
            .frame(width: 480, height: 200)
            .background(.background, in: .rect(cornerRadius: 12))
            .overlay(alignment: .bottom) {
                Rectangle().fill(.tertiary).frame(height: 1).padding(.horizontal, 32).padding(.bottom, 48)
            }
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in current.append(value.location) }
                    .onEnded { _ in
                        if current.count > 1 { strokes.append(current) }
                        current = []
                    }
            )
            .accessibilityLabel("Area di disegno della firma")

            HStack {
                Button("Cancella") { strokes = []; current = [] }
                    .disabled(strokes.isEmpty)
                Button("Annulla tratto") { _ = strokes.popLast() }
                    .disabled(strokes.isEmpty)
                Spacer()
                Button("Annulla", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Salva firma") {
                    onSave(Signature(strokes: strokes))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.glassProminent)
                .disabled(Signature(strokes: strokes).isEmpty)
            }
        }
        .padding(24)
    }
}
