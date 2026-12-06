import Foundation
import Testing
@testable import OpenAtmosKit

@Test func disclosesAResampleForDolbyFormats() throws {
    let ac3 = try #require(Profiles.byID("ac3-51"))
    let facts = SourceFacts(hasVideo: false, hasAudio: true, audioChannels: 6, audioSampleRate: 96_000)
    let plan = Transcode.plan(profile: ac3, settings: TranscodeSettings(), facts: facts)
    #expect(plan.sampleRate == 48_000)
    #expect(plan.requiredTransforms == ["Resample 96 kHz → 48 kHz"])
}

@Test func keepsTheSourceRateWhenTheCodecTakesIt() throws {
    let ac3 = try #require(Profiles.byID("ac3-51"))
    let facts = SourceFacts(hasVideo: false, hasAudio: true, audioChannels: 2, audioSampleRate: 44_100)
    let plan = Transcode.plan(profile: ac3, settings: TranscodeSettings(), facts: facts)
    #expect(plan.sampleRate == 44_100)
    #expect(plan.requiredTransforms.isEmpty)
}

@Test func requiresConfirmationBeforeADownmix() throws {
    let ac3 = try #require(Profiles.byID("ac3-51"))
    let facts = SourceFacts(hasVideo: false, hasAudio: true, audioChannels: 8, audioSampleRate: 48_000)
    let plan = Transcode.plan(profile: ac3, settings: TranscodeSettings(), facts: facts)
    #expect(plan.needsDownmixConfirmation)
    #expect(plan.channels == 6)
    #expect(plan.requiredTransforms == ["Downmix 8 → 6 channels"])
}

@Test func warnsWhenAtmosWouldBeLost() throws {
    let ac3 = try #require(Profiles.byID("ac3-51"))
    let facts = SourceFacts(hasVideo: false, hasAudio: true, audioChannels: 6, hasAtmos: true)
    #expect(Transcode.plan(profile: ac3, settings: TranscodeSettings(), facts: facts)
        .warnings.contains { $0.contains("Atmos will be lost") })

    let remux = try #require(Profiles.byID("remux-mkv"))
    #expect(Transcode.plan(profile: remux, settings: TranscodeSettings(), facts: facts)
        .warnings.isEmpty)
}

@Test func warnsTrueHDIsExperimental() throws {
    let truehd = try #require(Profiles.byID("truehd-51"))
    let facts = SourceFacts(hasVideo: false, hasAudio: true, audioChannels: 6)
    #expect(Transcode.plan(profile: truehd, settings: TranscodeSettings(), facts: facts)
        .warnings.contains { $0.contains("experimental") })
}

@Test func theCommandCarriesTheResampleAndChannelCap() throws {
    let ac3 = try #require(Profiles.byID("ac3-51"))
    let facts = SourceFacts(hasVideo: false, hasAudio: true, audioChannels: 8, audioSampleRate: 96_000)
    let command = try Transcode.buildCommand(
        ffmpeg: "/usr/bin/ffmpeg",
        source: URL(fileURLWithPath: "/tmp/a.wav"),
        output: URL(fileURLWithPath: "/tmp/a.ac3"),
        profile: ac3, settings: TranscodeSettings(), facts: facts
    )
    #expect(command.contains("-ar") && command.contains("48000"))
    #expect(command.contains("-ac") && command.contains("6"))
}
