import Foundation

/// A small append-only log in Application Support, shown from Help > Show Log.
enum Log {
    static var url: URL {
        URL.applicationSupportDirectory
            .appending(path: "OpenAtmos", directoryHint: .isDirectory)
            .appending(path: "OpenAtmos.log")
    }

    static func write(_ message: String, to destination: URL = Log.url) {
        try? FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        let stamp = Date.now.formatted(date: .numeric, time: .standard)
        guard let data = "\(stamp)  \(message)\n".data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: destination) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: destination)
        }
    }

    /// The last `lines` lines, or a note when nothing was written yet.
    static func tail(_ lines: Int = 200, at source: URL = Log.url) -> String {
        guard let text = try? String(contentsOf: source, encoding: .utf8) else {
            return "No log yet at \(source.path)"
        }
        return text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .suffix(lines)
            .joined(separator: "\n")
    }
}
