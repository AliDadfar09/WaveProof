import Foundation
import WaveProofKit

/// Quality control for a finished conversion: a short report comparing the
/// output with its source, plus the proof that a copied stream is untouched.
enum QC {
    /// One readable report for the Queue detail.
    static func report(
        source: MediaSummary,
        output: MediaSummary?,
        problems: [String],
        copiedStreamIdentical: Bool?
    ) -> String {
        var lines: [String] = []
        if problems.isEmpty {
            lines.append("✓ Output reads back cleanly.")
        } else {
            lines.append(contentsOf: problems.map { "✗ \($0)" })
        }

        if let output {
            if let inDuration = source.duration, let outDuration = output.duration, inDuration > 0 {
                lines.append(String(
                    format: "Duration: %.1f s → %.1f s (%+.2f s)",
                    inDuration, outDuration, outDuration - inDuration
                ))
            }
            if let audio = output.audio {
                let layout = audio.channelLayout ?? "\(audio.channels ?? 0) ch"
                lines.append(
                    "Audio: \(audio.codecName?.uppercased() ?? "?") \(layout) "
                        + "\(audio.sampleRate ?? "?") Hz"
                )
            }
            if let size = output.size, let sourceSize = source.size, sourceSize > 0 {
                let change = (1 - Double(size) / Double(sourceSize)) * 100
                lines.append(
                    "Size: \(MediaDisplay.bytes(sourceSize)) → \(MediaDisplay.bytes(size)) "
                        + String(format: "(%+.0f%%)", -change)
                )
            }
        }

        if let copiedStreamIdentical {
            lines.append(
                copiedStreamIdentical
                    ? "✓ Copied audio stream is identical (SHA-256)."
                    : "✗ Copied audio stream changed (SHA-256)."
            )
        }
        return lines.joined(separator: "\n")
    }

    /// SHA-256 of one stream, compressed, so a copy can be proven untouched.
    static func streamHash(_ ffmpeg: String, _ url: URL, selector: String) -> String? {
        let text = FFmpeg.run(ffmpeg, [
            "-hide_banner", "-loglevel", "error",
            "-i", url.path,
            "-map", "0:\(selector)",
            "-c", "copy",
            "-f", "streamhash", "-hash", "sha256", "-",
        ])
        return text?
            .split(separator: "\n")
            .first { $0.contains("SHA256=") }?
            .split(separator: "=")
            .last
            .map(String.init)
    }
}

/// Measures EBU R128 loudness with FFmpeg's loudnorm filter.
enum Loudness {
    nonisolated static func measure(ffmpeg: String, url: URL) -> LoudnessReading? {
        let text = FFmpeg.run(ffmpeg, [
            "-hide_banner", "-nostats",
            "-i", url.path,
            "-af", "loudnorm=print_format=json",
            "-f", "null", "-",
        ])
        return text.flatMap(LoudnessParser.parse)
    }
}
