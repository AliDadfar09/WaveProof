import Foundation
import OpenAtmosKit

/// What happened to one FFmpeg run.
struct TranscodeResult: Sendable {
    let exitCode: Int32
    let stderrTail: String
    let cancelled: Bool
}

/// Runs one FFmpeg conversion. Blocking: call it off the main actor.
nonisolated final class TranscodeProcess: @unchecked Sendable {
    private let process = Process()
    private let lock = NSLock()
    private var cancelled = false

    var wasCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    /// Streams stdout (`-progress pipe:1` lines) to `onLine`, keeps stderr in a
    /// temporary file, and returns when FFmpeg exits.
    func run(_ command: [String], onLine: @escaping @Sendable (String) -> Void) throws -> TranscodeResult {
        let errorFile = FileManager.default.temporaryDirectory
            .appending(path: "openatmos-ffmpeg-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: errorFile.path, contents: nil)
        let errorHandle = try FileHandle(forWritingTo: errorFile)
        defer {
            try? errorHandle.close()
            try? FileManager.default.removeItem(at: errorFile)
        }

        process.executableURL = URL(fileURLWithPath: command[0])
        process.arguments = Array(command.dropFirst())
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = errorHandle
        try process.run()

        let handle = pipe.fileHandleForReading
        var buffer = Data()
        while true {
            let data = handle.availableData
            if data.isEmpty { break }
            buffer.append(data)
            while let newline = buffer.firstIndex(of: 0x0A) {
                let lineData = buffer[buffer.startIndex..<newline]
                buffer.removeSubrange(buffer.startIndex...newline)
                if let line = String(data: lineData, encoding: .utf8) {
                    onLine(line)
                }
            }
        }
        process.waitUntilExit()

        let stderr = (try? String(contentsOf: errorFile, encoding: .utf8)) ?? ""
        let tail = stderr
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .suffix(3)
            .joined(separator: "\n")

        return TranscodeResult(
            exitCode: process.terminationStatus,
            stderrTail: tail,
            cancelled: wasCancelled
        )
    }

    /// Asks FFmpeg to stop; it exits on its own and the pipe closes.
    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
        if process.isRunning {
            process.terminate()
        }
    }
}

/// The encoders this FFmpeg build offers. Probing takes a few milliseconds and
/// runs once at launch.
nonisolated enum EncoderCatalog {
    static func available() -> Set<String> {
        guard let ffmpeg = FFmpeg.ffmpegPath else { return [] }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpeg)
        process.arguments = ["-hide_banner", "-encoders"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return []
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return EncoderList.parse(String(data: data, encoding: .utf8) ?? "")
    }
}
