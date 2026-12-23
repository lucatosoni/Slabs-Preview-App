import Foundation
import CryptoKit

/// On-disk cache of rendered plates, one directory per (file version, page, dpi).
/// The file version is the path, size and modification date, so editing the PDF invalidates it.
public struct RenderCache: Sendable {
    public let root: URL
    static let completeMarker = ".complete"

    public init(root: URL) {
        self.root = root
    }

    /// `~/Library/Caches/<bundle id>/Renders` (or a temporary folder if unavailable).
    public static func standard(bundleIdentifier: String = Bundle.main.bundleIdentifier ?? "InspectionEngine") -> RenderCache {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return RenderCache(root: base.appending(path: bundleIdentifier).appending(path: "Renders"))
    }

    public static func fileKey(for url: URL) -> String {
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let stamp = "\(url.standardizedFileURL.path)|\(values?.fileSize ?? -1)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        let digest = SHA256.hash(data: Data(stamp.utf8))
        return digest.prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    public func directory(for request: RenderRequest) -> URL {
        root.appending(path: Self.fileKey(for: request.pdfURL))
            .appending(path: "p\(request.pageIndex + 1)-\(request.dpi)dpi")
    }

    public func isComplete(_ request: RenderRequest) -> Bool {
        FileManager.default.fileExists(atPath: directory(for: request).appending(path: Self.completeMarker).path)
    }

    /// Creates an empty directory for a new render, removing any partial leftovers.
    public func prepare(_ request: RenderRequest) throws -> URL {
        let dir = directory(for: request)
        try? FileManager.default.removeItem(at: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public func markComplete(_ request: RenderRequest) throws {
        try Data().write(to: directory(for: request).appending(path: Self.completeMarker))
    }

    public func discard(_ request: RenderRequest) {
        try? FileManager.default.removeItem(at: directory(for: request))
    }

    public func clear() throws {
        if FileManager.default.fileExists(atPath: root.path) {
            try FileManager.default.removeItem(at: root)
        }
    }

    /// Total size in bytes of the cache.
    public func size() -> Int64 {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }
}
