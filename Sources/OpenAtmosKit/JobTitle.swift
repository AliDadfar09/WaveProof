import Foundation

/// Rules for job titles. Logic lives in this library so tests can run it
/// without the app. Put parsers, date rules, and data rules here too.
public enum JobTitle {
    /// Trims spaces and line breaks, collapses inner runs of spaces, and
    /// falls back to "New Job" for an empty title.
    public static func clean(_ text: String) -> String {
        let words = text.split(whereSeparator: \.isWhitespace)
        return words.isEmpty ? "New Job" : words.joined(separator: " ")
    }
}
