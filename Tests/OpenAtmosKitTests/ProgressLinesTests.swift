import Testing
@testable import OpenAtmosKit

@Test func parsesProgressTime() {
    let update = ProgressLines.parse("out_time_us=1250000")
    #expect(update?.outTimeSeconds == 1.25)
}

@Test func parsesSpeed() {
    #expect(ProgressLines.parse("speed=2.5x")?.speed == 2.5)
    #expect(ProgressLines.parse("speed=N/A") == nil)
}

@Test func parsesTheEndMarker() {
    #expect(ProgressLines.parse("progress=end")?.isEnd == true)
    #expect(ProgressLines.parse("progress=continue")?.isEnd == false)
}

@Test func ignoresNonProgressLines() {
    #expect(ProgressLines.parse("frame=42") == nil)
    #expect(ProgressLines.parse("just a log line") == nil)
    #expect(ProgressLines.parse("") == nil)
}
