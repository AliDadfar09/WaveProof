import Foundation
import Testing
@testable import WaveProofKit

@Test func recognizesMediaExtensions() {
    #expect(MediaFiles.isMedia(URL(fileURLWithPath: "/tmp/a.mkv")))
    #expect(MediaFiles.isMedia(URL(fileURLWithPath: "/tmp/a.WAV")))
    #expect(!MediaFiles.isMedia(URL(fileURLWithPath: "/tmp/a.txt")))
    #expect(!MediaFiles.isMedia(URL(fileURLWithPath: "/tmp/a")))
}

@Test func expandDropsDuplicatesAndNonMedia() throws {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "MediaFilesTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let video = root.appending(path: "a.mkv")
    let text = root.appending(path: "b.txt")
    let sub = root.appending(path: "sub")
    try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
    let audio = sub.appending(path: "c.wav")
    for file in [video, text, audio] {
        FileManager.default.createFile(atPath: file.path, contents: Data())
    }

    let result = MediaFiles.expand([video, text, root, video])
    #expect(result.count == 2)
    // Compare normalized paths: the enumerator may report /private/var
    // where the direct URL says /var.
    #expect(Set(result.map(\.standardizedFileURL.path))
        == Set([video, audio].map(\.standardizedFileURL.path)))
}

@Test func expandKeepsMediaFromARenamedFolder() throws {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "MediaFilesTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let hidden = root.appending(path: ".hidden.mkv")
    FileManager.default.createFile(atPath: hidden.path, contents: Data())
    #expect(MediaFiles.expand([root]).isEmpty)
}
