import Testing
@testable import WaveProofKit

@Test func namesEveryJobState() {
    #expect(JobState.queued.title == "Queued")
    #expect(JobState.running.title == "Running")
    #expect(JobState.completed.title == "Completed")
    #expect(JobState.failed.title == "Failed")
    #expect(JobState.cancelled.title == "Cancelled")
}

@Test func onlyTerminalStatesAreFinished() {
    #expect(!JobState.queued.isFinished)
    #expect(!JobState.running.isFinished)
    #expect(JobState.completed.isFinished)
    #expect(JobState.failed.isFinished)
    #expect(JobState.cancelled.isFinished)
}
