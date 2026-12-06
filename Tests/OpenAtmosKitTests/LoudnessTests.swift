import Foundation
import Testing
@testable import OpenAtmosKit

@Test func parsesTheLoudnormSummary() {
    let stderr = """
    [Parsed_loudnorm_0 @ 0x7f8] 
    {
    \t"input_i" : "-23.05",
    \t"input_tp" : "-2.31",
    \t"input_lra" : "7.42",
    \t"input_thresh" : "-33.24",
    \t"output_i" : "-23.02"
    }
    """
    let reading = LoudnessParser.parse(stderr)
    #expect(reading?.integrated == -23.05)
    #expect(reading?.truePeak == -2.31)
    #expect(reading?.range == 7.42)
}

@Test func ignoresTextWithoutASummary() {
    #expect(LoudnessParser.parse("ffmpeg version 9.1") == nil)
    #expect(LoudnessParser.parse("") == nil)
}

@Test func addsLoudnormWhenAsked() throws {
    let profile = try #require(Profiles.byID("flac"))
    let command = try Transcode.buildCommand(
        ffmpeg: "/usr/bin/ffmpeg",
        source: URL(fileURLWithPath: "/tmp/a.wav"),
        output: URL(fileURLWithPath: "/tmp/a.flac"),
        profile: profile,
        settings: TranscodeSettings(loudness: "-23"),
        facts: SourceFacts(hasVideo: false, hasAudio: true, audioChannels: 2)
    )
    #expect(command.contains("-af"))
    #expect(command.contains { $0.hasPrefix("loudnorm=I=-23") })
}

@Test func noLoudnormForACopy() throws {
    let profile = try #require(Profiles.byID("remux-mkv"))
    let command = try Transcode.buildCommand(
        ffmpeg: "/usr/bin/ffmpeg",
        source: URL(fileURLWithPath: "/tmp/a.mkv"),
        output: URL(fileURLWithPath: "/tmp/b.mkv"),
        profile: profile,
        settings: TranscodeSettings(loudness: "-23"),
        facts: SourceFacts(hasVideo: true, hasAudio: true)
    )
    #expect(!command.contains("-af"))
}

@Test func oldPresetsStillDecode() throws {
    // A preset saved before loudness existed.
    let json = #"{"quality": 40, "channels": "stereo"}"#
    let data = try #require(json.data(using: .utf8))
    let settings = try JSONDecoder().decode(TranscodeSettings.self, from: data)
    #expect(settings.quality == 40)
    #expect(settings.channels == .stereo)
    #expect(settings.loudness == "off")
}

@Test func estimatesTheSizeOfAnAudioConversion() throws {
    let ac3 = try #require(Profiles.byID("ac3-51"))
    let size = Transcode.estimatedSize(
        profile: ac3, settings: TranscodeSettings(),
        facts: SourceFacts(hasVideo: false, hasAudio: true),
        duration: 60, sourceSize: nil
    )
    #expect(size == Int(448_000.0 / 8 * 60))
}

@Test func hasNoHonestSizeEstimateForQualityVideo() throws {
    let mp4 = try #require(Profiles.byID("mp4-h264"))
    let size = Transcode.estimatedSize(
        profile: mp4, settings: TranscodeSettings(),
        facts: SourceFacts(hasVideo: true, hasAudio: true),
        duration: 60, sourceSize: 1_000
    )
    #expect(size == nil)
}
