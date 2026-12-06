import Foundation
import Testing
@testable import OpenAtmosKit

@Test func parsesSimpleCommands() {
    #expect(CLIArguments.parse(["list"]) == .list)
    #expect(CLIArguments.parse(["presets"]) == .presets)
    #expect(CLIArguments.parse(["mcp"]) == .mcp)
    #expect(CLIArguments.parse(["help"]) == .help)
}

@Test func parsesConvertWithPathsAndFormat() {
    let command = CLIArguments.parse(["convert", "/tmp/a.mkv", "/tmp/b.wav", "--format", "mp3"])
    #expect(command == .convert(
        paths: [URL(fileURLWithPath: "/tmp/a.mkv"), URL(fileURLWithPath: "/tmp/b.wav")],
        format: "mp3"
    ))
}

@Test func convertWithoutArgumentsShowsHelp() {
    #expect(CLIArguments.parse(["convert"]) == .help)
}

@Test func ignoresAFinderLaunch() {
    // What macOS passes when the app is opened normally.
    #expect(CLIArguments.parse(["-psn_0_12345"]) == nil)
    #expect(CLIArguments.parse(["-NSDocumentRevisionsDebugMode", "YES"]) == nil)
    #expect(CLIArguments.parse([]) == nil)
}

@Test func commandsSurviveTheBridgeEncoding() throws {
    let command = CLICommand.convert(paths: [URL(fileURLWithPath: "/tmp/a.mkv")], format: "flac")
    let data = try JSONEncoder().encode(command)
    #expect(try JSONDecoder().decode(CLICommand.self, from: data) == command)
}
