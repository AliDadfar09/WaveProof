import Foundation

/// The lifecycle of one conversion, as stored with each Job.
public enum JobState: String, CaseIterable, Sendable {
    case queued, running, completed, failed, cancelled

    public var title: String {
        switch self {
        case .queued: "Queued"
        case .running: "Running"
        case .completed: "Completed"
        case .failed: "Failed"
        case .cancelled: "Cancelled"
        }
    }

    /// True once nothing more will happen to the job.
    public var isFinished: Bool {
        self == .completed || self == .failed || self == .cancelled
    }
}
