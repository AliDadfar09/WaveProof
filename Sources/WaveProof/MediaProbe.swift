import Foundation
import WaveProofKit

/// Finds FFmpeg's tools: an explicit path first, then common installs, then PATH.
nonisolated enum FFmpeg {
    static func tool(_ name: String) -> String? {
        var candidates: [String] = []
        if let explicit = ProcessInfo.processInfo.environment["\(name.uppercased())_PATH"] {
            candidates.append(explicit)
        }
        // A path chosen in Settings.
        if let saved = UserDefaults.standard.string(forKey: "\(name).path"), !saved.isEmpty {
            candidates.append(saved)
        }
        candidates += ["/opt/homebrew/bin/\(name)", "/usr/local/bin/\(name)", "/usr/bin/\(name)"]
        if let path = ProcessInfo.processInfo.environment["PATH"] {
            candidates += path.split(separator: ":").map { "\($0)/\(name)" }
        }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static var ffmpegPath: String? { tool("ffmpeg") }
    static var ffprobePath: String? { tool("ffprobe") }

    /// Runs the tool and returns its combined output, or nil when it cannot start.
    static func run(_ path: String, _ arguments: [String]) -> String? {
        guard FileManager.default.isExecutableFile(atPath: path) else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8)
    }

    /// "✓ FFmpeg 9.1 · 198 encoders", or why it is not usable.
    static func summary(at path: String) -> String {
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return "✗ No FFmpeg at this path"
        }
        guard let versionText = run(path, ["-version"]) else {
            return "✗ FFmpeg could not be started"
        }
        let first = versionText.split(separator: "\n").first.map(String.init) ?? ""
        var version = "unknown"
        let parts = first.split(separator: " ")
        if let index = parts.firstIndex(of: "version"), index + 1 < parts.count {
            version = String(parts[index + 1])
        }
        let encoders = run(path, ["-encoders"]).map { EncoderList.parse($0).count } ?? 0
        return "✓ FFmpeg \(version) · \(encoders) encoders"
    }
}

/// One stream as FFprobe reports it. Only the fields the app shows are decoded.
nonisolated struct MediaStream: Decodable, Hashable, Sendable {
    let codecType: String?
    let codecName: String?
    let channels: Int?
    let channelLayout: String?
    let width: Int?
    let height: Int?
    let pixFmt: String?
    let colorTransfer: String?
    let sampleRate: String?
    let avgFrameRate: String?
    /// "Dolby Digital Plus + Dolby Atmos" and the like, for Atmos detection.
    var profile: String? = nil

    enum CodingKeys: String, CodingKey {
        case codecType = "codec_type"
        case codecName = "codec_name"
        case channels
        case channelLayout = "channel_layout"
        case width, height, profile
        case pixFmt = "pix_fmt"
        case colorTransfer = "color_transfer"
        case sampleRate = "sample_rate"
        case avgFrameRate = "avg_frame_rate"
    }
}

/// The JSON shape of `ffprobe -show_entries stream=... -show_entries format=...`.
nonisolated struct ProbeOutput: Decodable {
    struct FormatInfo: Decodable {
        let duration: String?
        let size: String?
        let formatName: String?

        enum CodingKeys: String, CodingKey {
            case duration, size
            case formatName = "format_name"
        }
    }

    let streams: [MediaStream]
    let format: FormatInfo
}

/// One analyzed source file: the real streams, duration, and size.
nonisolated struct MediaSummary: Identifiable, Hashable, Sendable {
    let url: URL
    let duration: Double?
    let size: Int?
    let streams: [MediaStream]

    var id: String { url.path }
    var video: MediaStream? { streams.first { $0.codecType == "video" } }
    var audio: MediaStream? { streams.first { $0.codecType == "audio" } }
    var audioSampleRate: Int? { audio?.sampleRate.flatMap(Int.init) }
    /// True when any stream reports an Atmos profile.
    var hasAtmos: Bool {
        streams.contains { ($0.profile ?? "").lowercased().contains("atmos") }
    }

    /// The facts the planner and the command builder read.
    var sourceFacts: SourceFacts {
        SourceFacts(
            hasVideo: video != nil,
            hasAudio: audio != nil,
            hasSubtitles: streams.contains { $0.codecType == "subtitle" },
            audioChannels: audio?.channels,
            audioSampleRate: audioSampleRate,
            hasAtmos: hasAtmos
        )
    }

    var isHDR: Bool {
        guard let transfer = video?.colorTransfer?.lowercased() else { return false }
        return transfer == "smpte2084" || transfer == "arib-std-b67"
    }

    var isTenBit: Bool {
        guard let fmt = video?.pixFmt else { return false }
        return fmt.contains("10") || fmt.contains("12")
    }
}

nonisolated enum ProbeError: LocalizedError {
    case ffprobeMissing
    case ffprobeFailed(String)

    var errorDescription: String? {
        switch self {
        case .ffprobeMissing:
            "FFprobe was not found. Install FFmpeg, or set its path in Settings."
        case .ffprobeFailed(let message):
            message.isEmpty ? "FFprobe could not read this file." : message
        }
    }
}

nonisolated enum MediaProbe {
    /// Reads a file with FFprobe. Blocking: call it off the main actor.
    nonisolated static func analyze(_ url: URL) throws -> MediaSummary {
        guard let ffprobe = FFmpeg.ffprobePath else { throw ProbeError.ffprobeMissing }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffprobe)
        process.arguments = [
            "-v", "error",
            "-show_entries",
            "stream=codec_type,codec_name,profile,channels,channel_layout,width,height,pix_fmt,color_transfer,sample_rate,avg_frame_rate",
            "-show_entries", "format=duration,size,format_name",
            "-of", "json", url.path,
        ]
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let message = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw ProbeError.ffprobeFailed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        let output = try JSONDecoder().decode(ProbeOutput.self, from: data)
        return MediaSummary(
            url: url,
            duration: output.format.duration.flatMap(Double.init),
            size: output.format.size.flatMap(Int.init),
            streams: output.streams
        )
    }
}
