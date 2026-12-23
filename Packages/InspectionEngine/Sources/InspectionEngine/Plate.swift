import Foundation

/// A grayscale raster at one resolution level. Values are ink coverage: 0 = no ink, 255 = 100%.
public struct PlateLevel: Sendable {
    public let width: Int
    public let height: Int
    public let pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height, "pixel buffer size mismatch")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    @inline(__always)
    public subscript(x: Int, y: Int) -> UInt8 { pixels[y * width + x] }

    /// Box-filtered half-size level (each output pixel averages up to 2×2 input pixels).
    func halved() -> PlateLevel {
        let w = (width + 1) / 2
        let h = (height + 1) / 2
        var out = [UInt8](repeating: 0, count: w * h)
        pixels.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { dst in
                for oy in 0..<h {
                    let y0 = oy * 2
                    let y1 = min(y0 + 1, height - 1)
                    let row0 = y0 * width
                    let row1 = y1 * width
                    let outRow = oy * w
                    for ox in 0..<w {
                        let x0 = ox * 2
                        let x1 = min(x0 + 1, width - 1)
                        let sum = Int(src[row0 + x0]) + Int(src[row0 + x1]) + Int(src[row1 + x0]) + Int(src[row1 + x1])
                        dst[outRow + ox] = UInt8((sum + 2) / 4)
                    }
                }
            }
        }
        return PlateLevel(width: w, height: h, pixels: out)
    }
}

/// One separation of a rendered page, with a resolution pyramid for zoomed-out display.
/// Level 0 is the full Ghostscript resolution and is the only level used for measuring.
public final class Plate: Sendable, Identifiable {
    public let ink: Ink
    public let levels: [PlateLevel]
    /// Fraction of pixels carrying any ink.
    public let coveredFraction: Double
    /// Highest coverage on the plate (0...255).
    public let maxCoverage: UInt8

    public var id: String { ink.name }
    public var width: Int { levels[0].width }
    public var height: Int { levels[0].height }
    public var full: PlateLevel { levels[0] }
    public var isEmpty: Bool { maxCoverage == 0 }

    /// - Parameter minimumLevelSize: the pyramid stops once both sides are at most this size.
    public init(ink: Ink, width: Int, height: Int, coverage: [UInt8], minimumLevelSize: Int = 256) {
        let base = PlateLevel(width: width, height: height, pixels: coverage)
        var levels = [base]
        while let last = levels.last, max(last.width, last.height) > minimumLevelSize {
            levels.append(last.halved())
        }
        self.ink = ink
        self.levels = levels

        var covered = 0
        var maxValue: UInt8 = 0
        coverage.withUnsafeBufferPointer { buffer in
            for v in buffer where v != 0 {
                covered += 1
                if v > maxValue { maxValue = v }
            }
        }
        self.coveredFraction = coverage.isEmpty ? 0 : Double(covered) / Double(coverage.count)
        self.maxCoverage = maxValue
    }

    /// Pyramid level whose scale is closest to (not coarser than) `stride` full-res pixels per sample.
    public func level(forStride stride: Int) -> (level: PlateLevel, scale: Int) {
        var index = 0
        var scale = 1
        while index + 1 < levels.count, scale * 2 <= stride {
            index += 1
            scale *= 2
        }
        return (levels[index], scale)
    }
}

/// All plates of one rendered page.
public struct PlateSet: Sendable {
    public let width: Int
    public let height: Int
    public let dpi: Int
    public let pageIndex: Int
    public let plates: [Plate]

    public init(width: Int, height: Int, dpi: Int, pageIndex: Int, plates: [Plate]) {
        self.width = width
        self.height = height
        self.dpi = dpi
        self.pageIndex = pageIndex
        self.plates = plates
    }

    public var inks: [Ink] { plates.map(\.ink) }

    public func plate(named name: String) -> Plate? {
        plates.first { $0.ink.name == name }
    }
}
