import Foundation

/// Video, Audio, or Dolby: the groups the format list is shown in.
public enum MediaCategory: String, CaseIterable, Sendable {
    case video = "Video"
    case audio = "Audio"
    case dolby = "Dolby"
}

/// A user-facing output format: container plus codecs, and what it can carry.
public struct TargetProfile: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let subtitle: String
    public let category: MediaCategory
    public let fileExtension: String
    public let videoCodec: String?
    public let audioCodec: String?
    public let maxChannels: Int?
    public let defaultAudioBitrate: Int?
    public let maxAudioBitrate: Int?
    public let usesQuality: Bool
    /// Encoder names that must exist in this FFmpeg build.
    public let requires: [String]

    public var isVideo: Bool { videoCodec != nil }
    public var isRemux: Bool { videoCodec == "copy" }
    public var isAudioOnly: Bool { !isVideo }
    public var isLossless: Bool {
        ["flac", "pcm_s24le", "alac", "truehd"].contains(audioCodec ?? "")
    }
}

public enum Profiles {
    public static let all: [TargetProfile] = [
        // Video
        TargetProfile(id: "mp4-h264", label: "MP4 · H.264", subtitle: "Plays everywhere",
                      category: .video, fileExtension: "mp4",
                      videoCodec: "libx264", audioCodec: "aac",
                      maxChannels: nil, defaultAudioBitrate: 192_000, maxAudioBitrate: 512_000,
                      usesQuality: true, requires: ["libx264", "aac"]),
        TargetProfile(id: "mp4-hevc", label: "MP4 · HEVC", subtitle: "Half the size, Apple-friendly",
                      category: .video, fileExtension: "mp4",
                      videoCodec: "libx265", audioCodec: "aac",
                      maxChannels: nil, defaultAudioBitrate: 192_000, maxAudioBitrate: 512_000,
                      usesQuality: true, requires: ["libx265", "aac"]),
        TargetProfile(id: "mkv-hevc", label: "MKV · HEVC", subtitle: "Compact high-quality archive",
                      category: .video, fileExtension: "mkv",
                      videoCodec: "libx265", audioCodec: "aac",
                      maxChannels: nil, defaultAudioBitrate: 256_000, maxAudioBitrate: 512_000,
                      usesQuality: true, requires: ["libx265", "aac"]),
        TargetProfile(id: "remux-mp4", label: "MP4 · Remux", subtitle: "Copy streams, instant",
                      category: .video, fileExtension: "mp4",
                      videoCodec: "copy", audioCodec: "copy",
                      maxChannels: nil, defaultAudioBitrate: nil, maxAudioBitrate: nil,
                      usesQuality: false, requires: []),
        TargetProfile(id: "remux-mkv", label: "MKV · Remux", subtitle: "Copy streams, instant",
                      category: .video, fileExtension: "mkv",
                      videoCodec: "copy", audioCodec: "copy",
                      maxChannels: nil, defaultAudioBitrate: nil, maxAudioBitrate: nil,
                      usesQuality: false, requires: []),
        // Audio
        TargetProfile(id: "m4a-aac", label: "M4A · AAC", subtitle: "Efficient everyday audio",
                      category: .audio, fileExtension: "m4a",
                      videoCodec: nil, audioCodec: "aac",
                      maxChannels: nil, defaultAudioBitrate: 256_000, maxAudioBitrate: 512_000,
                      usesQuality: false, requires: ["aac"]),
        TargetProfile(id: "mp3", label: "MP3", subtitle: "Universal, 320 kbps",
                      category: .audio, fileExtension: "mp3",
                      videoCodec: nil, audioCodec: "libmp3lame",
                      maxChannels: 2, defaultAudioBitrate: 320_000, maxAudioBitrate: 320_000,
                      usesQuality: false, requires: ["libmp3lame"]),
        TargetProfile(id: "flac", label: "FLAC", subtitle: "Lossless, 24-bit",
                      category: .audio, fileExtension: "flac",
                      videoCodec: nil, audioCodec: "flac",
                      maxChannels: 8, defaultAudioBitrate: nil, maxAudioBitrate: nil,
                      usesQuality: false, requires: ["flac"]),
        TargetProfile(id: "wav", label: "WAV", subtitle: "Uncompressed 24-bit PCM",
                      category: .audio, fileExtension: "wav",
                      videoCodec: nil, audioCodec: "pcm_s24le",
                      maxChannels: 8, defaultAudioBitrate: nil, maxAudioBitrate: nil,
                      usesQuality: false, requires: ["pcm_s24le"]),
        // Dolby
        TargetProfile(id: "ac3-51", label: "Dolby Digital · AC-3", subtitle: "5.1 surround · 448 kbps",
                      category: .dolby, fileExtension: "ac3",
                      videoCodec: nil, audioCodec: "ac3",
                      maxChannels: 6, defaultAudioBitrate: 448_000, maxAudioBitrate: 640_000,
                      usesQuality: false, requires: ["ac3"]),
        TargetProfile(id: "eac3-51", label: "Dolby Digital Plus · E-AC-3", subtitle: "5.1 surround · 640 kbps",
                      category: .dolby, fileExtension: "eac3",
                      videoCodec: nil, audioCodec: "eac3",
                      maxChannels: 6, defaultAudioBitrate: 640_000, maxAudioBitrate: 6_144_000,
                      usesQuality: false, requires: ["eac3"]),
        TargetProfile(id: "truehd-51", label: "Dolby TrueHD", subtitle: "5.1 lossless · experimental",
                      category: .dolby, fileExtension: "mkv",
                      videoCodec: nil, audioCodec: "truehd",
                      maxChannels: 6, defaultAudioBitrate: nil, maxAudioBitrate: nil,
                      usesQuality: false, requires: ["truehd"]),
    ]

    public static func byID(_ id: String) -> TargetProfile? {
        all.first { $0.id == id }
    }

    /// The profiles this FFmpeg build can actually produce.
    public static func available(encoders: Set<String>) -> [TargetProfile] {
        all.filter { $0.requires.allSatisfy(encoders.contains) }
    }
}

/// Parses `ffmpeg -encoders` output.
public enum EncoderList {
    public static func parse(_ output: String) -> Set<String> {
        var names = Set<String>()
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 2 else { continue }
            let flags = parts[0]
            guard flags.count == 6, let first = flags.first, "VAS".contains(first) else { continue }
            // The legend line is " V..... = Video"; real entries name an encoder.
            guard parts[1] != "=" else { continue }
            names.insert(String(parts[1]))
        }
        return names
    }
}

/// Stereo, 5.1, or whatever the source has.
public enum ChannelTarget: String, CaseIterable, Identifiable, Sendable, Codable {
    case source, stereo, surround

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .source: "Source layout"
        case .stereo: "Stereo"
        case .surround: "5.1 surround"
        }
    }
    /// nil means "let the profile decide from the source".
    public var channels: Int? {
        switch self {
        case .source: nil
        case .stereo: 2
        case .surround: 6
        }
    }
}

public enum Speed: String, CaseIterable, Identifiable, Sendable, Codable {
    case fast, balanced, best

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .fast: "Fast"
        case .balanced: "Balanced"
        case .best: "Best quality"
        }
    }
}

/// What to do with the extra knobs. The defaults match the Convert page.
public struct TranscodeSettings: Hashable, Sendable, Codable {
    public var quality: Int
    /// 0 means the profile's default.
    public var audioBitrate: Int
    public var channels: ChannelTarget
    public var frameRate: String
    public var speed: Speed
    public var keepSubtitles: Bool
    public var keepMetadata: Bool
    public var audioTracks: String
    /// EBU R128 target in LUFS ("off", "-14", "-16", "-18", "-23").
    public var loudness: String

    public init(
        quality: Int = 60,
        audioBitrate: Int = 0,
        channels: ChannelTarget = .source,
        frameRate: String = "source",
        speed: Speed = .balanced,
        keepSubtitles: Bool = true,
        keepMetadata: Bool = true,
        audioTracks: String = "first",
        loudness: String = "off"
    ) {
        self.quality = quality
        self.audioBitrate = audioBitrate
        self.channels = channels
        self.frameRate = frameRate
        self.speed = speed
        self.keepSubtitles = keepSubtitles
        self.keepMetadata = keepMetadata
        self.audioTracks = audioTracks
        self.loudness = loudness
    }

    private enum CodingKeys: String, CodingKey {
        case quality, audioBitrate, channels, frameRate, speed
        case keepSubtitles, keepMetadata, audioTracks, loudness
    }

    /// Reads old preset files, which predate newer fields like loudness.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            quality: try values.decodeIfPresent(Int.self, forKey: .quality) ?? 60,
            audioBitrate: try values.decodeIfPresent(Int.self, forKey: .audioBitrate) ?? 0,
            channels: try values.decodeIfPresent(ChannelTarget.self, forKey: .channels) ?? .source,
            frameRate: try values.decodeIfPresent(String.self, forKey: .frameRate) ?? "source",
            speed: try values.decodeIfPresent(Speed.self, forKey: .speed) ?? .balanced,
            keepSubtitles: try values.decodeIfPresent(Bool.self, forKey: .keepSubtitles) ?? true,
            keepMetadata: try values.decodeIfPresent(Bool.self, forKey: .keepMetadata) ?? true,
            audioTracks: try values.decodeIfPresent(String.self, forKey: .audioTracks) ?? "first",
            loudness: try values.decodeIfPresent(String.self, forKey: .loudness) ?? "off"
        )
    }
}

/// What to do when the output file already exists.
public enum ExistingPolicy: String, CaseIterable, Identifiable, Sendable {
    case rename, replace, skip

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .rename: "Keep Both"
        case .replace: "Replace"
        case .skip: "Skip"
        }
    }
}

/// The source facts the command depends on, so building needs no app types.
public struct SourceFacts: Hashable, Sendable {
    public var hasVideo: Bool
    public var hasAudio: Bool
    public var hasSubtitles: Bool
    public var audioChannels: Int?
    public var audioSampleRate: Int?
    public var hasAtmos: Bool

    public init(
        hasVideo: Bool,
        hasAudio: Bool,
        hasSubtitles: Bool = false,
        audioChannels: Int? = nil,
        audioSampleRate: Int? = nil,
        hasAtmos: Bool = false
    ) {
        self.hasVideo = hasVideo
        self.hasAudio = hasAudio
        self.hasSubtitles = hasSubtitles
        self.audioChannels = audioChannels
        self.audioSampleRate = audioSampleRate
        self.hasAtmos = hasAtmos
    }
}

/// What a conversion will change about the audio, worked out before it runs.
/// Every transformation here is disclosed; none happens silently.
public struct TranscodePlan: Hashable, Sendable {
    public var channels: Int?
    public var sampleRate: Int?
    /// Human lines like "Downmix 8 → 6 channels".
    public var requiredTransforms: [String]
    public var warnings: [String]
    /// True when the source has more channels than the format takes.
    public var needsDownmixConfirmation: Bool
}

public enum TranscodeError: LocalizedError, Equatable {
    case noVideoStream(String)
    case noAudioStream(String)

    public var errorDescription: String? {
        switch self {
        case .noVideoStream(let name):
            "“\(name)” has no video stream. Choose an audio format instead."
        case .noAudioStream(let name):
            "“\(name)” has no audio stream to convert."
        }
    }
}

public enum Transcode {
    /// Maps the 0-100 quality slider onto an x264/x265 CRF value.
    public static func crf(quality: Int) -> Int {
        let q = max(0, min(100, quality))
        return Int((34.0 - Double(q) / 100.0 * 20.0).rounded())
    }

    public static func preset(for codec: String, speed: Speed) -> String {
        switch (codec, speed) {
        case ("libx264", .fast): "veryfast"
        case ("libx264", .balanced): "medium"
        case ("libx264", .best): "slow"
        case ("libx265", .fast): "veryfast"
        case ("libx265", .balanced): "medium"
        case ("libx265", .best): "slow"
        default: "medium"
        }
    }

    /// The channel count the encoder will receive, after the profile's cap.
    public static func targetChannels(
        profile: TargetProfile,
        settings: TranscodeSettings,
        sourceChannels: Int?
    ) -> Int? {
        guard profile.audioCodec != nil else { return nil }
        var want: Int?
        if let chosen = settings.channels.channels {
            want = chosen
        } else if profile.maxChannels != nil {
            want = sourceChannels ?? 2
        }
        if let maxChannels = profile.maxChannels, let current = want {
            want = min(current, maxChannels)
        }
        return want
    }

    public static func audioBitrate(profile: TargetProfile, settings: TranscodeSettings) -> Int? {
        var bitrate = settings.audioBitrate != 0 ? settings.audioBitrate : profile.defaultAudioBitrate
        if let current = bitrate, let maximum = profile.maxAudioBitrate {
            bitrate = min(current, maximum)
        }
        return bitrate
    }

    /// The highest sample rate a codec accepts, when it is limited.
    static func maxSampleRate(for codec: String?) -> Int? {
        switch codec {
        case "ac3", "eac3": 48_000
        case "truehd": 192_000
        default: nil
        }
    }

    /// Works out the channel count, sample rate, and every disclosed change.
    public static func plan(
        profile: TargetProfile,
        settings: TranscodeSettings,
        facts: SourceFacts
    ) -> TranscodePlan {
        var transforms: [String] = []
        var warnings: [String] = []
        var needsDownmix = false

        let channels = targetChannels(
            profile: profile, settings: settings, sourceChannels: facts.audioChannels
        )
        if let channels, let source = facts.audioChannels, channels < source {
            transforms.append("Downmix \(source) → \(channels) channels")
            needsDownmix = true
        }

        var sampleRate = facts.audioSampleRate
        if let source = facts.audioSampleRate,
           let maximum = maxSampleRate(for: profile.audioCodec), source > maximum {
            sampleRate = maximum
            transforms.append("Resample \(source / 1000) kHz → \(maximum / 1000) kHz")
        }

        if facts.hasAtmos, profile.audioCodec != nil, profile.audioCodec != "copy" {
            warnings.append("Atmos will be lost: \(profile.label) re-encodes the audio.")
        }
        if profile.audioCodec == "truehd" {
            warnings.append("TrueHD encoding is experimental and not Dolby-certified.")
        }

        return TranscodePlan(
            channels: channels,
            sampleRate: sampleRate,
            requiredTransforms: transforms,
            warnings: warnings,
            needsDownmixConfirmation: needsDownmix
        )
    }

    /// The loudnorm target in LUFS, or nil when loudness is off.
    public static func loudnormTarget(_ loudness: String) -> String? {
        ["-14", "-16", "-18", "-23"].contains(loudness) ? loudness : nil
    }

    /// The output size when it can be known before encoding, in bytes.
    /// Quality-based video has no honest estimate, so it returns nil.
    public static func estimatedSize(
        profile: TargetProfile,
        settings: TranscodeSettings,
        facts: SourceFacts,
        duration: Double?,
        sourceSize: Int?
    ) -> Int? {
        guard let duration, duration > 0 else { return nil }
        if !profile.isVideo {
            if let bitrate = audioBitrate(profile: profile, settings: settings), !profile.isLossless {
                return Int(Double(bitrate) / 8 * duration)
            }
            return nil
        }
        if profile.isRemux {
            return sourceSize
        }
        return nil
    }

    /// A short human summary of a format plus settings, for preset rows.
    public static func describe(_ profile: TargetProfile, _ settings: TranscodeSettings) -> String {
        var parts = [profile.label]
        if profile.isVideo && !profile.isRemux {
            if profile.usesQuality {
                parts.append("CRF \(crf(quality: settings.quality))")
            }
            parts.append(settings.speed.title)
        }
        if profile.audioCodec != nil && profile.audioCodec != "copy" {
            if let bitrate = audioBitrate(profile: profile, settings: settings), !profile.isLossless {
                parts.append("\(bitrate / 1000) kbps")
            } else {
                parts.append("lossless")
            }
        }
        if settings.channels != .source {
            parts.append(settings.channels.title)
        }
        return parts.joined(separator: " · ")
    }

    /// The complete FFmpeg argument array. Never a shell string.
    public static func buildCommand(
        ffmpeg: String,
        source: URL,
        output: URL,
        profile: TargetProfile,
        settings: TranscodeSettings,
        facts: SourceFacts
    ) throws -> [String] {
        if profile.isVideo && !facts.hasVideo {
            throw TranscodeError.noVideoStream(source.lastPathComponent)
        }
        if profile.audioCodec != nil && !facts.hasAudio {
            throw TranscodeError.noAudioStream(source.lastPathComponent)
        }

        var cmd = [ffmpeg, "-hide_banner", "-nostdin", "-y", "-i", source.path]

        // Stream selection.
        if profile.isVideo {
            cmd += ["-map", "0:v:0"]
            if profile.audioCodec != nil {
                cmd += settings.audioTracks == "all" ? ["-map", "0:a?"] : ["-map", "0:a:0?"]
            }
            if settings.keepSubtitles && facts.hasSubtitles {
                cmd += ["-map", "0:s?"]
            }
        } else {
            cmd += ["-map", "0:a:0", "-vn", "-sn"]
        }

        // Video.
        if let codec = profile.videoCodec {
            if codec == "copy" {
                cmd += ["-c:v", "copy"]
            } else {
                cmd += ["-c:v", codec]
                if profile.usesQuality {
                    cmd += ["-preset", preset(for: codec, speed: settings.speed)]
                    cmd += ["-crf", "\(crf(quality: settings.quality))"]
                }
                if codec == "libx264" {
                    cmd += ["-pix_fmt", "yuv420p", "-profile:v", "high"]
                } else {
                    cmd += ["-pix_fmt", "yuv420p"]
                }
                if settings.frameRate != "source" {
                    cmd += ["-r", settings.frameRate]
                }
            }
        }

        // Audio.
        let plan = plan(profile: profile, settings: settings, facts: facts)
        if let codec = profile.audioCodec {
            if codec == "copy" {
                cmd += ["-c:a", "copy"]
            } else {
                cmd += ["-c:a", codec]
                if let channels = plan.channels {
                    cmd += ["-ac", "\(channels)"]
                }
                // Only when the codec cannot take the source rate (Dolby caps).
                if let rate = plan.sampleRate, rate != facts.audioSampleRate {
                    cmd += ["-ar", "\(rate)"]
                }
                if let bitrate = audioBitrate(profile: profile, settings: settings), !profile.isLossless {
                    cmd += ["-b:a", "\(bitrate)"]
                }
                if let target = loudnormTarget(settings.loudness) {
                    cmd += ["-af", "loudnorm=I=\(target):TP=-1.5:LRA=11"]
                }
                if codec == "truehd" {
                    cmd += ["-strict", "experimental"]
                }
                if codec == "flac" {
                    cmd += ["-sample_fmt", "s32"]
                }
            }
        } else {
            cmd += ["-an"]
        }

        // Subtitles.
        if profile.isVideo && settings.keepSubtitles && facts.hasSubtitles {
            switch profile.fileExtension {
            case "mp4", "mov": cmd += ["-c:s", "mov_text"]
            case "mkv": cmd += ["-c:s", "copy"]
            default: break
            }
        }

        // Container and metadata.
        if ["mp4", "mov"].contains(profile.fileExtension) {
            cmd += ["-movflags", "+faststart"]
        }
        if settings.keepMetadata {
            cmd += ["-map_metadata", "0", "-map_chapters", "0"]
        }

        cmd += ["-progress", "pipe:1", "-nostats", output.path]
        return cmd
    }

    /// The deepest folder that contains every file's folder.
    public static func commonAncestor(of urls: [URL]) -> URL? {
        let parents = urls.map { $0.deletingLastPathComponent().standardizedFileURL.pathComponents }
        guard var common = parents.first else { return nil }
        for components in parents.dropFirst() {
            common = Array(zip(common, components).prefix { $0 == $1 }.map(\.0))
        }
        guard !common.isEmpty else { return nil }
        return URL(fileURLWithPath: NSString.path(withComponents: common))
    }

    /// Where the output goes: next to the source, or under `directory`.
    /// With a `root`, the source's folder relative to it is mirrored under
    /// `directory`. Never the source itself. Returns nil only when the file
    /// exists and the policy is `.skip`.
    public static func outputURL(
        source: URL,
        profile: TargetProfile,
        directory: URL? = nil,
        root: URL? = nil,
        policy: ExistingPolicy = .rename
    ) -> URL? {
        var base = directory ?? source.deletingLastPathComponent()
        if let directory, let root {
            let folder = source.deletingLastPathComponent().standardizedFileURL
            let rootPath = root.standardizedFileURL.pathComponents
            let folderPath = folder.pathComponents
            if folderPath.starts(with: rootPath), folderPath.count > rootPath.count {
                let relative = folderPath.dropFirst(rootPath.count).joined(separator: "/")
                base = directory.appending(path: relative)
            }
        }
        let stem = source.deletingPathExtension().lastPathComponent
        var candidate = base.appending(path: "\(stem).\(profile.fileExtension)")

        if candidate.standardizedFileURL.path == source.standardizedFileURL.path {
            candidate = base.appending(path: "\(stem) (converted).\(profile.fileExtension)")
        }

        if FileManager.default.fileExists(atPath: candidate.path) {
            switch policy {
            case .replace: return candidate
            case .skip: return nil
            case .rename: break
            }
        }

        var unique = candidate
        var counter = 1
        while FileManager.default.fileExists(atPath: unique.path) {
            unique = base.appending(path: "\(stem) (\(counter)).\(profile.fileExtension)")
            counter += 1
        }
        return unique
    }
}
