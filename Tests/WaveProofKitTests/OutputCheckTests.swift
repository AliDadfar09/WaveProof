import Foundation
import Testing
@testable import WaveProofKit

private func facts(
    exists: Bool = true, size: Int = 1_000, hasVideo: Bool = true,
    hasAudio: Bool = true, duration: Double? = 60
) -> OutputFacts {
    OutputFacts(exists: exists, size: size, hasVideo: hasVideo, hasAudio: hasAudio, duration: duration)
}

@Test func acceptsAGoodOutput() throws {
    let profile = try #require(Profiles.byID("mp4-h264"))
    #expect(OutputCheck.problems(profile: profile, output: facts(), sourceDuration: 60).isEmpty)
}

@Test func rejectsAMissingOrEmptyOutput() throws {
    let profile = try #require(Profiles.byID("flac"))
    #expect(OutputCheck.problems(profile: profile, output: facts(exists: false), sourceDuration: nil)
        == ["The output was not written."])
    #expect(OutputCheck.problems(profile: profile, output: facts(size: 0), sourceDuration: nil)
        == ["The output is empty."])
}

@Test func rejectsAnOutputWithoutTheExpectedStreams() throws {
    let video = try #require(Profiles.byID("mp4-h264"))
    #expect(OutputCheck.problems(profile: video, output: facts(hasVideo: false), sourceDuration: nil)
        == ["The output has no video stream."])

    let audio = try #require(Profiles.byID("ac3-51"))
    #expect(OutputCheck.problems(profile: audio, output: facts(hasAudio: false), sourceDuration: nil)
        == ["The output has no audio stream."])
}

@Test func rejectsATruncatedOutput() throws {
    let profile = try #require(Profiles.byID("flac"))
    let problems = OutputCheck.problems(profile: profile, output: facts(duration: 30), sourceDuration: 60)
    #expect(problems.count == 1)
    #expect(problems.first?.contains("truncated") == true)
}

@Test func toleratesAShortDifference() throws {
    let profile = try #require(Profiles.byID("flac"))
    // 2 s shorter than a minute is within the 10% tolerance.
    #expect(OutputCheck.problems(profile: profile, output: facts(duration: 58), sourceDuration: 60).isEmpty)
}
