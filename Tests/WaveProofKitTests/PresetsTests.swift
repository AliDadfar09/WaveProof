import Foundation
import Testing
@testable import WaveProofKit

@Test func everyBuiltinPresetNamesARealProfile() {
    for preset in BuiltinPresets.all {
        #expect(Profiles.byID(preset.profileID) != nil, "\(preset.name) points at \(preset.profileID)")
    }
}

@Test func presetSettingsSurviveJSON() throws {
    let settings = TranscodeSettings(quality: 42, audioBitrate: 448_000, channels: .surround, speed: .fast)
    let data = try JSONEncoder().encode(settings)
    let decoded = try JSONDecoder().decode(TranscodeSettings.self, from: data)
    #expect(decoded == settings)
}

@Test func describesAFormatWithItsSettings() throws {
    let profile = try #require(Profiles.byID("mp4-h264"))
    let text = Transcode.describe(profile, TranscodeSettings(quality: 60))
    #expect(text.contains("MP4 · H.264"))
    #expect(text.contains("CRF 22"))
    #expect(text.contains("192 kbps"))  // the profile's default audio bitrate
}
