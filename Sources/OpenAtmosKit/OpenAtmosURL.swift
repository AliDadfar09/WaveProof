import Foundation

/// The app's own URL scheme, so Shortcuts, the terminal, and other apps can
/// hand media to OpenAtmos:
///
///     open openatmos://convert?path=/Users/me/Movie.mkv
///
/// Several `path` values are allowed in one URL.
public enum OpenAtmosURL {
    public static let scheme = "openatmos"

    /// The media files an OpenAtmos URL names, in order.
    public static func mediaPaths(in url: URL) -> [URL] {
        guard url.scheme?.lowercased() == scheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return []
        }
        return (components.queryItems ?? [])
            .filter { $0.name == "path" }
            .compactMap(\.value)
            .filter { !$0.isEmpty }
            .map { URL(fileURLWithPath: $0) }
    }
}
