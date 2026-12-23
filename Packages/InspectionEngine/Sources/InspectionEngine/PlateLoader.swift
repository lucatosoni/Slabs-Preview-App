import Foundation
import CoreGraphics
import ImageIO

/// Reads the `tiffsep` output of one page into a `PlateSet`.
public enum PlateLoader {
    /// File name of the Ghostscript stdout saved next to the plates.
    public static let outputLogName = "gs-output.txt"

    /// Decodes an 8-bit grayscale separation TIFF into ink coverage (0 = none, 255 = 100%).
    /// `tiffsep` writes BlackIsZero samples where 0 means full ink, so values are inverted.
    public static func coverage(fromTIFF url: URL) throws -> (width: Int, height: Int, pixels: [UInt8]) {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
              let image = CGImageSourceCreateImageAtIndex(source, 0, options) else {
            throw InspectionError.unreadablePlate(url.lastPathComponent)
        }
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height)

        if image.bitsPerComponent == 8, image.bitsPerPixel == 8,
           image.colorSpace?.model == .monochrome,
           let data = image.dataProvider?.data,
           let bytes = CFDataGetBytePtr(data) {
            let bytesPerRow = image.bytesPerRow
            pixels.withUnsafeMutableBufferPointer { dst in
                for y in 0..<height {
                    let row = bytes + y * bytesPerRow
                    let out = y * width
                    for x in 0..<width {
                        dst[out + x] = 255 &- row[x]
                    }
                }
            }
        } else {
            // Generic path: draw into an 8-bit DeviceGray buffer, then invert.
            let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
                guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                              bitsPerComponent: 8, bytesPerRow: width,
                                              space: CGColorSpaceCreateDeviceGray(),
                                              bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard drawn else { throw InspectionError.unreadablePlate(url.lastPathComponent) }
            for i in pixels.indices { pixels[i] = 255 &- pixels[i] }
        }
        return (width, height, pixels)
    }

    /// Loads every `base(Name).tif` in `directory`.
    /// - Parameter progress: called with 0...1 while plates are decoded.
    public static func loadPlateSet(directory: URL, baseName: String, dpi: Int, pageIndex: Int,
                                    progress: (Double) -> Void = { _ in }) throws -> PlateSet {
        let fileManager = FileManager.default
        let files = try fileManager.contentsOfDirectory(atPath: directory.path)
        var fileForName: [String: String] = [:]
        for file in files {
            if let name = GhostscriptOutputParser.separationName(fromFileName: file, baseName: baseName) {
                fileForName[name] = file
            }
        }
        guard !fileForName.isEmpty else { throw InspectionError.noSeparationsProduced }

        let log = (try? String(contentsOf: directory.appending(path: outputLogName), encoding: .utf8)) ?? ""
        let colors = GhostscriptOutputParser.separationColors(in: log)
        let inks = GhostscriptOutputParser.inks(separationFiles: Array(fileForName.keys), colors: colors)

        var plates: [Plate] = []
        var size: (Int, Int)?
        for (index, ink) in inks.enumerated() {
            try Task.checkCancellation()
            guard let file = fileForName[ink.name] else { continue }
            let decoded = try coverage(fromTIFF: directory.appending(path: file))
            if let size, size != (decoded.width, decoded.height) {
                throw InspectionError.inconsistentPlateSize(ink.name)
            }
            size = (decoded.width, decoded.height)
            plates.append(Plate(ink: ink, width: decoded.width, height: decoded.height, coverage: decoded.pixels))
            progress(Double(index + 1) / Double(inks.count))
        }
        guard let size else { throw InspectionError.noSeparationsProduced }
        return PlateSet(width: size.0, height: size.1, dpi: dpi, pageIndex: pageIndex, plates: plates)
    }
}
