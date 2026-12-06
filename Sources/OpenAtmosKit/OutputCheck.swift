import Foundation

/// What FFprobe says about a finished output file.
public struct OutputFacts: Sendable, Hashable {
    public var exists: Bool
    public var size: Int
    public var hasVideo: Bool
    public var hasAudio: Bool
    public var duration: Double?

    public init(exists: Bool, size: Int, hasVideo: Bool, hasAudio: Bool, duration: Double?) {
        self.exists = exists
        self.size = size
        self.hasVideo = hasVideo
        self.hasAudio = hasAudio
        self.duration = duration
    }
}

/// The rules for trusting a finished conversion.
public enum OutputCheck {
    /// Everything wrong with a finished output. Empty means it is usable.
    /// FFmpeg can exit 0 after writing a truncated or unreadable file, so
    /// every output is read back before it is reported as done.
    public static func problems(
        profile: TargetProfile,
        output: OutputFacts,
        sourceDuration: Double?
    ) -> [String] {
        var problems: [String] = []
        if !output.exists {
            problems.append("The output was not written.")
        } else if output.size == 0 {
            problems.append("The output is empty.")
        }
        if profile.isVideo && !output.hasVideo {
            problems.append("The output has no video stream.")
        }
        if profile.audioCodec != nil && !output.hasAudio {
            problems.append("The output has no audio stream.")
        }
        if let sourceDuration, sourceDuration > 0, let duration = output.duration {
            let tolerance = max(2.0, sourceDuration * 0.1)
            if sourceDuration - duration > tolerance {
                problems.append(
                    "The output is \(Int(duration))s long but the source is "
                        + "\(Int(sourceDuration))s: it is truncated."
                )
            }
        }
        return problems
    }
}
