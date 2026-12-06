import Foundation

/// A ready-made format plus settings. Built-ins ship with the app; the ones
/// a person saves live in the database with the same shape.
public struct PresetRecipe: Identifiable, Hashable, Sendable {
    public let name: String
    public let profileID: String
    public let summary: String
    public let settings: TranscodeSettings

    public var id: String { name }

    public init(name: String, profileID: String, summary: String, settings: TranscodeSettings) {
        self.name = name
        self.profileID = profileID
        self.summary = summary
        self.settings = settings
    }
}

/// The presets shown on the Presets page before anyone saves their own.
public enum BuiltinPresets {
    public static let all: [PresetRecipe] = [
        PresetRecipe(
            name: "Web · 1080p H.264",
            profileID: "mp4-h264",
            summary: "Balanced quality for sharing online, plays in any browser.",
            settings: TranscodeSettings(quality: 55)
        ),
        PresetRecipe(
            name: "Apple TV · 4K HEVC",
            profileID: "mp4-hevc",
            summary: "High quality HEVC with AAC audio for Apple devices.",
            settings: TranscodeSettings(quality: 75, speed: .best)
        ),
        PresetRecipe(
            name: "Archive · MKV HEVC",
            profileID: "mkv-hevc",
            summary: "Keep the source resolution and lean on HEVC for size.",
            settings: TranscodeSettings(quality: 85, speed: .best)
        ),
        PresetRecipe(
            name: "Dolby Digital 5.1 · 448k",
            profileID: "ac3-51",
            summary: "Standard Dolby Digital surround track from any source.",
            settings: TranscodeSettings(channels: .surround)
        ),
        PresetRecipe(
            name: "Dolby Digital Plus 5.1 · 640k",
            profileID: "eac3-51",
            summary: "Higher bitrate Dolby Digital Plus surround track.",
            settings: TranscodeSettings(channels: .surround)
        ),
        PresetRecipe(
            name: "Lossless audio · FLAC",
            profileID: "flac",
            summary: "Bit-perfect FLAC, multichannel preserved.",
            settings: TranscodeSettings()
        ),
    ]
}
