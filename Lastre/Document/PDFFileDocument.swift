import SwiftUI
@preconcurrency import PDFKit
import UniformTypeIdentifiers

/// A PDF on disk, edited in place through PDFKit (annotations are written back on save).
final class PDFFileDocument: ReferenceFileDocument, @unchecked Sendable {
    nonisolated static var readableContentTypes: [UTType] { [.pdf] }
    nonisolated static var writableContentTypes: [UTType] { [.pdf] }

    let pdf: PDFDocument

    init() {
        pdf = PDFDocument()
    }

    nonisolated init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let document = PDFDocument(data: data) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        pdf = document
    }

    func snapshot(contentType: UTType) throws -> Data {
        guard let data = pdf.dataRepresentation() else {
            throw CocoaError(.fileWriteUnknown)
        }
        return data
    }

    nonisolated func fileWrapper(snapshot: Data, configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: snapshot)
    }
}
