#if DEBUG
import AppKit

/// Debug-only automation for smoke tests and documentation screenshots, driven by
/// environment variables (never active in Release builds):
/// - `LASTRE_AUTOINSPECT=1`: open inspection mode after launch.
/// - `LASTRE_HIDE=Name1,Name2`: hide these plates once inspecting.
/// - `LASTRE_SNAPSHOT_DIR=/path`: write `viewer.png` and, with AUTOINSPECT, `inspection.png`
///   by drawing the app's own window (no screen-recording permission needed).
enum DebugAutomation {
    static func run(for model: ViewerModel) {
        let env = ProcessInfo.processInfo.environment
        let snapshotDir = env["LASTRE_SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0) }
        let inspect = env["LASTRE_AUTOINSPECT"] == "1"

        after(2.5) {
            if let snapshotDir { snapshot(to: snapshotDir.appending(path: "viewer.png")) }
            guard inspect else { return }
            model.toggleInspection()
            if let hide = env["LASTRE_HIDE"] {
                after(2.5) {
                    model.inspection.hiddenInks = Set(hide.split(separator: ",").map(String.init))
                }
            }
            if let snapshotDir {
                after(5) { snapshot(to: snapshotDir.appending(path: "inspection.png")) }
            }
        }
    }

    private static func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated(work) }
    }

    private static func log(_ line: String) {
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }

    /// Prints every table/collection view with its row count and frame (debugging blank lists).
    private static func dumpTables(in view: NSView) {
        if let table = view as? NSTableView {
            log("TABLE \(type(of: table)) rows=\(table.numberOfRows) frame=\(table.convert(table.bounds, to: nil)) hidden=\(table.isHiddenOrHasHiddenAncestor)")
        } else if let collection = view as? NSCollectionView {
            log("COLLECTION items=\(collection.numberOfItems(inSection: 0)) frame=\(collection.convert(collection.bounds, to: nil))")
        }
        view.subviews.forEach(dumpTables)
    }

    private static func snapshot(to url: URL) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.isKind(of: NSWindow.self) && $0.contentView != nil }),
              let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if ProcessInfo.processInfo.environment["LASTRE_DUMP_TABLES"] == "1" {
            dumpTables(in: view)
        }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
