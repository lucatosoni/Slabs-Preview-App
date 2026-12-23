import AppKit
import PDFKit

/// A hand-drawn signature stored as vector strokes in a unit-less coordinate space
/// (origin top-left, y grows downwards, as captured by the drawing pad).
struct Signature: Codable, Equatable {
    var strokes: [[CGPoint]]

    var isEmpty: Bool { strokes.allSatisfy { $0.count < 2 } }

    var bounds: CGRect {
        let points = strokes.flatMap { $0 }
        guard let first = points.first else { return .zero }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for p in points {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        return CGRect(x: minX, y: minY, width: max(maxX - minX, 1), height: max(maxY - minY, 1))
    }

    /// Builds an ink annotation (vector, saved in the PDF) of the given width centred at `point`
    /// in page space (origin bottom-left).
    func inkAnnotation(width: CGFloat, centeredAt point: CGPoint) -> PDFAnnotation? {
        guard !isEmpty else { return nil }
        let source = bounds
        let scale = width / source.width
        let height = source.height * scale
        let lineWidth: CGFloat = 1.6
        let pad = lineWidth * 2
        let annotationBounds = CGRect(x: point.x - width / 2 - pad,
                                      y: point.y - height / 2 - pad,
                                      width: width + pad * 2,
                                      height: height + pad * 2)
        let annotation = PDFAnnotation(bounds: annotationBounds, forType: .ink, withProperties: nil)
        annotation.color = NSColor(calibratedRed: 0.05, green: 0.1, blue: 0.35, alpha: 1)
        let border = PDFBorder()
        border.lineWidth = lineWidth
        annotation.border = border

        // Ink paths are expressed relative to the annotation's origin.
        for stroke in strokes where stroke.count >= 2 {
            let path = NSBezierPath()
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            for (i, p) in stroke.enumerated() {
                let x = (p.x - source.minX) * scale + pad
                let y = (source.maxY - p.y) * scale + pad   // flip to PDF space
                if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.line(to: CGPoint(x: x, y: y)) }
            }
            annotation.add(path)
        }
        return annotation
    }
}

/// Persists the user's signature so it can be reused across documents.
@MainActor
final class SignatureStore {
    static let shared = SignatureStore()
    private let key = "savedSignature"

    var signature: Signature? {
        get {
            guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
            return try? JSONDecoder().decode(Signature.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
    }
}
