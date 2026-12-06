import Foundation
import Testing
@testable import OpenAtmosKit

private let source = URL(fileURLWithPath: "/tmp/Inception.mkv")
private let output = URL(fileURLWithPath: "/tmp/Inception.mp4")

private func command(
    _ profileID: String,
    settings: TranscodeSettings = TranscodeSettings(),
    facts: SourceFacts = SourceFacts(hasVideo: true, hasAudio: true, audioChannels: 6)
) throws -> [String] {
    let profile = try #require(Profiles.byID(profileID))
    return try Transcode.buildCommand(
        ffmpeg: "/usr/bin/ffmpeg", source: source, output: output,
        profile: profile, settings: settings, facts: facts
    )
}

@Test func parsesEncoderNames() {
    let output = """
     Encoders:
     V..... = Video
     ------
     V....D libx264              H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10 (codec h264)
     A....D aac                  AAC (Advanced Audio Coding)
     A....D libmp3lame           libmp3lame MP3 (MPEG audio layer 3) (codec mp3)
    """
    let names = EncoderList.parse(output)
    #expect(names == ["libx264", "aac", "libmp3lame"])
}

@Test func filtersProfilesByAvailableEncoders() {
    let available = Profiles.available(encoders: ["libx264", "aac"])
    let ids = Set(available.map(\.id))
    #expect(ids.contains("mp4-h264"))
    #expect(ids.contains("remux-mp4"))   // needs no encoder
    #expect(!ids.contains("mp4-hevc"))   // needs libx265
    #expect(!ids.contains("mp3"))        // needs libmp3lame
}

@Test func mapsQualityToCRF() {
    #expect(Transcode.crf(quality: 0) == 34)
    #expect(Transcode.crf(quality: 100) == 14)
    #expect(Transcode.crf(quality: 60) == 22)
    #expect(Transcode.crf(quality: 150) == 14)  // clamped
}

@Test func buildsVideoCommand() throws {
    let cmd = try command("mp4-h264")
    #expect(cmd.first == "/usr/bin/ffmpeg")
    #expect(cmd.contains("-i"))
    #expect(cmd.suffix(1) == [output.path])
    #expect(cmd.contains("-map") && cmd.contains("0:v:0"))
    #expect(cmd.contains("libx264"))
    #expect(cmd.contains("aac"))
    #expect(cmd.contains("+faststart"))
    #expect(cmd.contains("-progress") && cmd.contains("pipe:1"))
    // The output is the only non-option argument at the end.
    #expect(cmd[cmd.count - 2] == "-nostats")
}

@Test func audioOnlyCommandDropsVideo() throws {
    let cmd = try command("flac", facts: SourceFacts(hasVideo: true, hasAudio: true))
    #expect(cmd.contains("-vn"))
    #expect(cmd.contains("-sn"))
    #expect(cmd.contains("flac"))
    #expect(!cmd.contains("libx264"))
}

@Test func remuxCopiesStreams() throws {
    let cmd = try command("remux-mkv")
    #expect(cmd.contains("-c:v") && cmd.contains("copy"))
    #expect(cmd.contains("-c:a") && cmd.contains("copy"))
    // Quality settings do not apply to a remux.
    #expect(!cmd.contains("-crf"))
}

@Test func capsChannelsAtTheProfileMaximum() {
    let ac3 = Profiles.byID("ac3-51")!
    let channels = Transcode.targetChannels(
        profile: ac3, settings: TranscodeSettings(),
        sourceChannels: 8
    )
    #expect(channels == 6)
}

@Test func prefersTheSourceChannelCount() {
    let flac = Profiles.byID("flac")!
    let channels = Transcode.targetChannels(
        profile: flac, settings: TranscodeSettings(),
        sourceChannels: 2
    )
    #expect(channels == 2)
}

@Test func blocksAFormatTheSourceCannotFeed() {
    #expect(throws: TranscodeError.noAudioStream("Inception.mkv")) {
        try command("mp3", facts: SourceFacts(hasVideo: true, hasAudio: false))
    }
    #expect(throws: TranscodeError.noVideoStream("Inception.mkv")) {
        try command("mp4-h264", facts: SourceFacts(hasVideo: false, hasAudio: true))
    }
}

@Test func namesTheOutputNextToTheSource() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "Out-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let media = dir.appending(path: "clip.mkv")
    FileManager.default.createFile(atPath: media.path, contents: Data())
    let profile = Profiles.byID("mp4-h264")!

    let first = try #require(Transcode.outputURL(source: media, profile: profile))
    #expect(first.lastPathComponent == "clip.mp4")

    FileManager.default.createFile(atPath: first.path, contents: Data())
    let second = try #require(Transcode.outputURL(source: media, profile: profile))
    #expect(second.lastPathComponent == "clip (1).mp4")
}

@Test func findsTheCommonFolder() {
    let a = URL(fileURLWithPath: "/tmp/root/A/x.mkv")
    let b = URL(fileURLWithPath: "/tmp/root/B/y.mkv")
    #expect(Transcode.commonAncestor(of: [a, b])?.path == "/tmp/root")
    #expect(Transcode.commonAncestor(of: [a])?.path == "/tmp/root/A")
}

@Test func mirrorsTheFolderUnderTheDestination() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "Out-\(UUID().uuidString)")
    let root = dir.appending(path: "root")
    let destination = dir.appending(path: "Out")
    let source = root.appending(path: "A/clip.mkv")
    try FileManager.default.createDirectory(
        at: source.deletingLastPathComponent(), withIntermediateDirectories: true
    )
    FileManager.default.createFile(atPath: source.path, contents: Data())
    defer { try? FileManager.default.removeItem(at: dir) }

    let profile = try #require(Profiles.byID("mp4-h264"))
    let mirrored = try #require(Transcode.outputURL(
        source: source, profile: profile, directory: destination, root: root
    ))
    #expect(mirrored.pathComponents.suffix(2) == ["A", "clip.mp4"])

    let flat = try #require(Transcode.outputURL(
        source: source, profile: profile, directory: destination
    ))
    #expect(flat.lastPathComponent == "clip.mp4")
    #expect(flat.deletingLastPathComponent().standardizedFileURL.path
        == destination.standardizedFileURL.path)
}

@Test func honoursTheExistingFilePolicy() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "Out-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let media = dir.appending(path: "clip.mkv")
    FileManager.default.createFile(atPath: media.path, contents: Data())
    let profile = Profiles.byID("mp4-h264")!
    let existing = dir.appending(path: "clip.mp4")
    FileManager.default.createFile(atPath: existing.path, contents: Data())

    #expect(Transcode.outputURL(source: media, profile: profile, policy: .skip) == nil)
    #expect(Transcode.outputURL(source: media, profile: profile, policy: .replace)?.lastPathComponent
        == "clip.mp4")
    #expect(Transcode.outputURL(source: media, profile: profile, policy: .rename)?.lastPathComponent
        == "clip (1).mp4")
}

@Test func neverWritesOverTheSource() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "Out-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let media = dir.appending(path: "clip.wav")
    FileManager.default.createFile(atPath: media.path, contents: Data())
    let wav = Profiles.byID("wav")!

    let output = try #require(Transcode.outputURL(source: media, profile: wav))
    #expect(output.lastPathComponent == "clip (converted).wav")
}
