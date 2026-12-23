import Foundation
import CoreGraphics

/// A rectangle in full-resolution plate pixels (origin top-left).
public struct PixelRect: Sendable, Hashable {
    public var x, y, width, height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }

    public func clamped(width maxWidth: Int, height maxHeight: Int) -> PixelRect {
        let x0 = max(0, min(x, maxWidth)), y0 = max(0, min(y, maxHeight))
        let x1 = max(x0, min(x + width, maxWidth)), y1 = max(y0, min(y + height, maxHeight))
        return PixelRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }
}

public struct CompositeOptions: Sendable, Hashable {
    /// Names of inks that are switched off.
    public var hiddenInks: Set<String>
    /// When set, pixels whose total area coverage (all inks, in %) exceeds this are highlighted.
    public var tacLimit: Double?
    public var tacHighlight: RGB

    public init(hiddenInks: Set<String> = [], tacLimit: Double? = nil,
                tacHighlight: RGB = RGB(r: 1.0, g: 0.15, b: 0.85)) {
        self.hiddenInks = hiddenInks
        self.tacLimit = tacLimit
        self.tacHighlight = tacHighlight
    }
}

/// 8-bit RGBX pixels (alpha byte unused, always 255).
public struct RGBABuffer: Sendable {
    public let width: Int
    public let height: Int
    public var bytes: [UInt8]

    public func pixel(x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
        let i = (y * width + x) * 4
        return (bytes[i], bytes[i + 1], bytes[i + 2])
    }
}

/// Recombines the visible plates into an on-screen composite, entirely in the app
/// (no Ghostscript round-trip), using the subtractive model of `InkColorModel`.
public enum Compositor {
    /// Renders `rect` of the page. `stride` is the number of full-resolution pixels per
    /// output pixel (1 = 1:1, 2 = half size, …); coarser strides use the plates' box-filtered
    /// pyramid so thin lines stay visible when zoomed out.
    public static func render(_ set: PlateSet, rect requested: PixelRect, stride requestedStride: Int = 1,
                              options: CompositeOptions = CompositeOptions()) -> RGBABuffer {
        let stride = max(1, requestedStride)
        let rect = requested.clamped(width: set.width, height: set.height)
        let outW = (rect.width + stride - 1) / stride
        let outH = (rect.height + stride - 1) / stride
        guard outW > 0, outH > 0 else { return RGBABuffer(width: 0, height: 0, bytes: []) }

        let count = outW * outH
        var red = [Float](repeating: 1, count: count)
        var green = [Float](repeating: 1, count: count)
        var blue = [Float](repeating: 1, count: count)
        var total = options.tacLimit == nil ? [] : [UInt16](repeating: 0, count: count)

        for plate in set.plates {
            let visible = !options.hiddenInks.contains(plate.ink.name)
            if !visible && options.tacLimit == nil { continue }
            if plate.isEmpty { continue }

            let (level, scale) = plate.level(forStride: stride)
            let color = plate.ink.displayColor
            var lutR = [Float](repeating: 1, count: 256)
            var lutG = [Float](repeating: 1, count: 256)
            var lutB = [Float](repeating: 1, count: 256)
            for v in 0..<256 {
                let t = Float(v) / 255
                lutR[v] = 1 - t * (1 - Float(color.r))
                lutG[v] = 1 - t * (1 - Float(color.g))
                lutB[v] = 1 - t * (1 - Float(color.b))
            }

            // Sample column/row of the chosen level for each output pixel. When the stride is
            // coarser than the pyramid's top level, the remaining factor is box-averaged too.
            let factor = max(1, stride / scale)
            let columns = (0..<outW).map { min((rect.x + $0 * stride) / scale, level.width - 1) }
            let tacEnabled = options.tacLimit != nil
            let lw = level.width, lh = level.height

            level.pixels.withUnsafeBufferPointer { src in
                red.withUnsafeMutableBufferPointer { r in
                green.withUnsafeMutableBufferPointer { g in
                blue.withUnsafeMutableBufferPointer { b in
                total.withUnsafeMutableBufferPointer { tot in
                    for oy in 0..<outH {
                        let ly = min((rect.y + oy * stride) / scale, lh - 1)
                        let row = ly * lw
                        let out = oy * outW
                        for ox in 0..<outW {
                            var v: Int
                            if factor == 1 {
                                v = Int(src[row + columns[ox]])
                            } else {
                                let x0 = columns[ox]
                                let x1 = min(x0 + factor, lw), y1 = min(ly + factor, lh)
                                var sum = 0
                                for yy in ly..<y1 {
                                    let base = yy * lw
                                    for xx in x0..<x1 { sum += Int(src[base + xx]) }
                                }
                                let n = (x1 - x0) * (y1 - ly)
                                v = n > 0 ? (sum + n / 2) / n : 0
                            }
                            if v == 0 { continue }
                            if tacEnabled { tot[out + ox] &+= UInt16(v) }
                            if visible {
                                r[out + ox] *= lutR[v]
                                g[out + ox] *= lutG[v]
                                b[out + ox] *= lutB[v]
                            }
                        }
                    }
                }}}}
            }
        }

        var bytes = [UInt8](repeating: 255, count: count * 4)
        let limit = options.tacLimit.map { UInt16(min(max($0, 0), 6400) / 100 * 255) }
        let hi = options.tacHighlight
        bytes.withUnsafeMutableBufferPointer { dst in
            for i in 0..<count {
                var rr = red[i], gg = green[i], bb = blue[i]
                if let limit, total[i] > limit {
                    rr = rr * 0.3 + Float(hi.r) * 0.7
                    gg = gg * 0.3 + Float(hi.g) * 0.7
                    bb = bb * 0.3 + Float(hi.b) * 0.7
                }
                dst[i * 4] = UInt8(min(max(rr * 255 + 0.5, 0), 255))
                dst[i * 4 + 1] = UInt8(min(max(gg * 255 + 0.5, 0), 255))
                dst[i * 4 + 2] = UInt8(min(max(bb * 255 + 0.5, 0), 255))
            }
        }
        return RGBABuffer(width: outW, height: outH, bytes: bytes)
    }

    /// Wraps a buffer as an sRGB `CGImage`.
    public static func makeImage(_ buffer: RGBABuffer) -> CGImage? {
        guard buffer.width > 0, buffer.height > 0,
              let provider = CGDataProvider(data: Data(buffer.bytes) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: buffer.width, height: buffer.height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: buffer.width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
