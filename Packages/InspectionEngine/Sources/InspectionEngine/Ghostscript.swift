import Foundation

/// Where to look for the `gs` executable.
public enum GhostscriptLocator {
    public static let defaultPaths = ["/opt/homebrew/bin/gs", "/usr/local/bin/gs"]

    /// The custom path (if any and executable) wins; otherwise the default Homebrew locations.
    public static func candidates(customPath: String?) -> [String] {
        var paths: [String] = []
        if let customPath, !customPath.trimmingCharacters(in: .whitespaces).isEmpty {
            paths.append((customPath as NSString).expandingTildeInPath)
        }
        paths.append(contentsOf: defaultPaths.filter { !paths.contains($0) })
        return paths
    }

    public static func locate(customPath: String?) -> URL? {
        candidates(customPath: customPath)
            .first { FileManager.default.isExecutableFile(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }
}

/// Parameters of one page render.
public struct RenderRequest: Sendable, Hashable {
    public var pdfURL: URL
    /// Zero-based page index.
    public var pageIndex: Int
    public var dpi: Int

    public init(pdfURL: URL, pageIndex: Int, dpi: Int) {
        self.pdfURL = pdfURL
        self.pageIndex = pageIndex
        self.dpi = dpi
    }
}

public enum GhostscriptArguments {
    /// Base name of the files written by `tiffsep` (`page.tif`, `page(Cyan).tif`, …).
    public static let baseName = "page"

    /// `tiffsep` writes one 8-bit plate per ink (process + every spot, with its real name).
    /// - `-dOverprint=/simulate`: overprint honoured (tiffsep handles it natively as a separation device).
    /// - `-dPrintSpotCMYK`: prints each spot's alternate CMYK, used for its on-screen colour.
    /// - `-dMaxSpots=58`: Ghostscript's maximum number of spot colourants.
    /// - `-dUseCropBox`: same visible area as the PDFKit viewer.
    public static func tiffsep(for request: RenderRequest, outputDirectory: URL) -> [String] {
        let page = request.pageIndex + 1
        return [
            "-q", "-dNOPAUSE", "-dBATCH", "-dSAFER",
            "-sDEVICE=tiffsep",
            "-r\(request.dpi)",
            "-dFirstPage=\(page)", "-dLastPage=\(page)",
            "-dOverprint=/simulate",
            "-dPrintSpotCMYK",
            "-dMaxSpots=58",
            "-dUseCropBox",
            "-sOutputFile=\(outputDirectory.appending(path: "\(baseName).tif").path)",
            request.pdfURL.path,
        ]
    }
}

#if os(macOS)
/// Runs Ghostscript as an external process. Cancelling the calling task terminates it.
public struct GhostscriptRunner: Sendable {
    public let executable: URL

    public init(executable: URL) {
        self.executable = executable
    }

    public struct Output: Sendable {
        public let status: Int32
        public let standardOutput: String
        public let standardError: String
    }

    public func version() async throws -> String {
        let output = try await run(["--version"])
        return GhostscriptOutputParser.version(from: output.standardOutput) ?? "?"
    }

    public func run(_ arguments: [String]) async throws -> Output {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let stdout = Pipe(), stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        process.standardInput = FileHandle.nullDevice

        let box = ProcessBox(process)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Output, Error>) in
                // Drain both pipes concurrently so a chatty Ghostscript never blocks on a full pipe.
                let outReader = PipeReader(stdout.fileHandleForReading)
                let errReader = PipeReader(stderr.fileHandleForReading)
                process.terminationHandler = { finished in
                    let out = outReader.finish()
                    let err = errReader.finish()
                    if box.wasCancelled {
                        continuation.resume(throwing: InspectionError.cancelled)
                    } else {
                        continuation.resume(returning: Output(status: finished.terminationStatus,
                                                              standardOutput: out, standardError: err))
                    }
                }
                do {
                    try process.run()
                } catch {
                    process.terminationHandler = nil
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            box.cancel()
        }
    }
}

private final class ProcessBox: @unchecked Sendable {
    private let process: Process
    private let lock = NSLock()
    private var cancelled = false

    init(_ process: Process) { self.process = process }

    var wasCancelled: Bool { lock.withLock { cancelled } }

    func cancel() {
        lock.withLock { cancelled = true }
        if process.isRunning { process.terminate() }
    }
}

private final class PipeReader: @unchecked Sendable {
    private let handle: FileHandle
    private let lock = NSLock()
    private var data = Data()
    private let done = DispatchSemaphore(value: 0)

    init(_ handle: FileHandle) {
        self.handle = handle
        DispatchQueue.global(qos: .utility).async { [self] in
            let chunk = handle.readDataToEndOfFile()
            lock.withLock { data.append(chunk) }
            done.signal()
        }
    }

    func finish() -> String {
        done.wait()
        return lock.withLock { String(decoding: data, as: UTF8.self) }
    }
}
#endif
