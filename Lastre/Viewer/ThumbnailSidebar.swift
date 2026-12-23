import SwiftUI
import PDFKit

struct ThumbnailSidebar: View {
    @Bindable var model: ViewerModel

    var body: some View {
        ScrollViewReader { proxy in
            List(selection: selection) {
                ForEach(0..<model.pageCount, id: \.self) { index in
                    ThumbnailCell(document: model.document, index: index)
                        .tag(index)
                        .id(index)
                }
            }
            .listStyle(.sidebar)
            .onChange(of: model.currentPageIndex) { _, index in
                withAnimation(.snappy) { proxy.scrollTo(index, anchor: .center) }
            }
        }
        .navigationSplitViewColumnWidth(min: 140, ideal: 170, max: 260)
    }

    private var selection: Binding<Int?> {
        Binding(
            get: { model.currentPageIndex },
            set: { if let index = $0, index != model.currentPageIndex { model.go(toPage: index) } }
        )
    }
}

private struct ThumbnailCell: View {
    let document: PDFDocument
    let index: Int
    @State private var image: NSImage?

    var body: some View {
        VStack(spacing: 6) {
            Group {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else {
                    Rectangle()
                        .fill(.quaternary)
                        .aspectRatio(0.75, contentMode: .fit)
                }
            }
            .frame(maxWidth: 120, maxHeight: 160)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 1)

            Text("\(index + 1)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pagina \(index + 1)")
        .task(id: index) {
            guard image == nil, let page = document.page(at: index) else { return }
            image = page.thumbnail(of: CGSize(width: 240, height: 320), for: .cropBox)
        }
    }
}
