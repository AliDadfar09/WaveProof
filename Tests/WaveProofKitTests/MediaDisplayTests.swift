import Testing
@testable import WaveProofKit

@Test("Formats durations", arguments: [
    (nil, "—"),
    (0.0, "—"),
    (75.0, "1:15"),
    (3725.0, "1:02:05"),
])
func formatsDurations(_ seconds: Double?, expected: String) {
    #expect(MediaDisplay.duration(seconds) == expected)
}

@Test func formatsBytes() {
    #expect(MediaDisplay.bytes(nil) == "—")
    #expect(MediaDisplay.bytes(999) == "999 B")
    #expect(MediaDisplay.bytes(1536) == "1.5 KB")
    #expect(MediaDisplay.bytes(12_400_000_000) == "11.5 GB")
}
