import Foundation

/// Which files the app treats as media, and how a drop expands into a list.
/// The extension only decides what to *show*; FFprobe decides what a file
/// really is.
public enum MediaFiles {
    public static let extensions: Set<String> = [
        "mkv", "mp4", "mov", "m4v", "avi", "webm", "ts", "m2ts", "wmv",
        "wav", "flac", "aiff", "aif", "alac", "m4a", "aac", "mp3", "opus",
        "ogg", "ac3", "eac3", "thd", "dts", "mka",
    ]

    public static func isMedia(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }

    /// Expands folders into the media files inside them, drops anything that
    /// is not media, and keeps one copy of each path (first wins).
    public static func expand(_ urls: [URL]) -> [URL] {
        var result: [URL] = []
        var seen = Set<String>()

        func add(_ url: URL) {
            let key = url.standardizedFileURL.path
            guard seen.insert(key).inserted else { return }
            result.append(url)
        }

        for url in urls {
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDirectory {
                let enumerator = FileManager.default.enumerator(
                    at: url,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                )
                while let child = enumerator?.nextObject() as? URL {
                    if isMedia(child) { add(child) }
                }
            } else if isMedia(url) {
                add(url)
            }
        }
        return result
    }
}
