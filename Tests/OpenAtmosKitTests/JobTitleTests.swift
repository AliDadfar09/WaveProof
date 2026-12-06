import Testing
@testable import OpenAtmosKit

@Test("Clean titles", arguments: [
    ("Buy milk", "Buy milk"),
    ("  Buy   milk \n", "Buy milk"),
    ("", "New Job"),
    ("   ", "New Job"),
])
func cleans(_ input: String, expected: String) {
    #expect(JobTitle.clean(input) == expected)
}
