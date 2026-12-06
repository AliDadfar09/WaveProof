import Foundation
import Testing
@testable import OpenAtmosKit

@Test func readsOnePathFromAURL() throws {
    let url = try #require(URL(string: "openatmos://convert?path=/tmp/Movie.mkv"))
    #expect(OpenAtmosURL.mediaPaths(in: url).map(\.path) == ["/tmp/Movie.mkv"])
}

@Test func readsSeveralPathsAndDecodesSpaces() throws {
    let url = try #require(
        URL(string: "openatmos://convert?path=/tmp/My%20Movie.mkv&path=/tmp/Song.wav")
    )
    #expect(OpenAtmosURL.mediaPaths(in: url).map(\.path) == ["/tmp/My Movie.mkv", "/tmp/Song.wav"])
}

@Test func ignoresOtherSchemesAndEmptyPaths() throws {
    let other = try #require(URL(string: "https://example.com/?path=/tmp/a.mkv"))
    #expect(OpenAtmosURL.mediaPaths(in: other).isEmpty)

    let empty = try #require(URL(string: "openatmos://convert?path="))
    #expect(OpenAtmosURL.mediaPaths(in: empty).isEmpty)

    let bare = try #require(URL(string: "openatmos://convert"))
    #expect(OpenAtmosURL.mediaPaths(in: bare).isEmpty)
}
