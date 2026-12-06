import Foundation

/// Short strings for durations and sizes, shown in lists and details.
public enum MediaDisplay {
    /// "1:15", "1:02:05", or a dash when unknown.
    public static func duration(_ seconds: Double?) -> String {
        guard let seconds, seconds > 0 else { return "—" }
        let total = Int(seconds.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, secs) }
        return String(format: "%d:%02d", minutes, secs)
    }

    /// "999 B", "1.5 KB", "11.5 GB", or a dash when unknown.
    public static func bytes(_ count: Int?) -> String {
        guard let count, count > 0 else { return "—" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var size = Double(count)
        var unit = 0
        while size >= 1024 && unit < units.count - 1 {
            size /= 1024
            unit += 1
        }
        if unit == 0 { return String(format: "%.0f %@", size, units[unit]) }
        var text = String(format: "%.1f", size)
        if text.hasSuffix(".0") { text.removeLast(2) }
        return "\(text) \(units[unit])"
    }
}
