import Foundation

/// What FFmpeg's loudnorm filter measured about a file (EBU R128).
public struct LoudnessReading: Hashable, Sendable {
    /// Integrated loudness, LUFS.
    public var integrated: Double
    /// True peak, dBTP.
    public var truePeak: Double
    /// Loudness range, LU.
    public var range: Double
}

public enum LoudnessParser {
    /// Pulls the loudnorm JSON summary out of FFmpeg's stderr.
    ///
    ///     {
    ///         "input_i" : "-23.05",
    ///         "input_tp" : "-2.31",
    ///         "input_lra" : "7.42",
    ///         ...
    ///     }
    public static func parse(_ text: String) -> LoudnessReading? {
        guard let range = text.range(
            of: "\\{[^{}]*\"input_i\"[^{}]*\\}", options: .regularExpression
        ), let data = String(text[range]).data(using: .utf8) else {
            return nil
        }

        struct Payload: Decodable {
            let input_i: String
            let input_tp: String
            let input_lra: String
        }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              let integrated = Double(payload.input_i),
              let truePeak = Double(payload.input_tp),
              let loudnessRange = Double(payload.input_lra) else {
            return nil
        }
        return LoudnessReading(
            integrated: integrated, truePeak: truePeak, range: loudnessRange
        )
    }
}
