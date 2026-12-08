import Foundation
import Testing
@testable import WaveProofKit

@Test func readsOnePathFromAURL() throws {
    let url = try #require(URL(string: "waveproof://convert?path=/tmp/Movie.mkv"))
    #expect(WaveProofURL.mediaPaths(in: url).map(\.path) == ["/tmp/Movie.mkv"])
}

@Test func readsSeveralPathsAndDecodesSpaces() throws {
    let url = try #require(
        URL(string: "waveproof://convert?path=/tmp/My%20Movie.mkv&path=/tmp/Song.wav")
    )
    #expect(WaveProofURL.mediaPaths(in: url).map(\.path) == ["/tmp/My Movie.mkv", "/tmp/Song.wav"])
}

@Test func ignoresOtherSchemesAndEmptyPaths() throws {
    let other = try #require(URL(string: "https://example.com/?path=/tmp/a.mkv"))
    #expect(WaveProofURL.mediaPaths(in: other).isEmpty)

    let empty = try #require(URL(string: "waveproof://convert?path="))
    #expect(WaveProofURL.mediaPaths(in: empty).isEmpty)

    let bare = try #require(URL(string: "waveproof://convert"))
    #expect(WaveProofURL.mediaPaths(in: bare).isEmpty)
}
