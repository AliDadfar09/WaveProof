import Foundation

/// One line of FFmpeg's `-progress pipe:1` output. Each line carries one field,
/// so the caller merges them into a running picture.
public struct ProgressUpdate: Hashable, Sendable {
    public var outTimeSeconds: Double?
    public var speed: Double?
    public var totalSize: Int64?
    public var isEnd: Bool = false
}

public enum ProgressLines {
    public static func parse(_ line: String) -> ProgressUpdate? {
        let parts = line.split(separator: "=", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        let key = parts[0].trimmingCharacters(in: .whitespaces)
        let value = parts[1].trimmingCharacters(in: .whitespaces)

        switch key {
        case "out_time_us":
            // Microseconds.
            return Double(value).map { ProgressUpdate(outTimeSeconds: $0 / 1_000_000) }
        case "out_time_ms":
            // FFmpeg calls it milliseconds but writes microseconds.
            return Double(value).map { ProgressUpdate(outTimeSeconds: $0 / 1_000_000) }
        case "speed":
            return Double(value.replacingOccurrences(of: "x", with: ""))
                .map { ProgressUpdate(speed: $0) }
        case "total_size":
            return Int64(value).map { ProgressUpdate(totalSize: $0) }
        case "progress":
            return ProgressUpdate(isEnd: value == "end")
        default:
            return nil
        }
    }
}
