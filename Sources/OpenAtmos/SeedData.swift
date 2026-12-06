import Foundation
import SwiftData

/// Sample data for snapshots: APP_SEED=1 with APP_STORE in /tmp fills an empty
/// store with realistic jobs (short and long titles).
/// Replace these with your app's own types. Seed only what a person can
/// create in the app, or the snapshots show features no one can use.
@MainActor
enum SeedData {
    static func insertIfRequested(into model: AppModel) {
        guard ProcessInfo.processInfo.environment["APP_SEED"] == "1" else { return }
        guard Store.isOverridden else {
            print("APP_SEED ignored: APP_STORE must be a file in /tmp")
            return
        }
        let context = model.container.mainContext
        guard ((try? context.fetchCount(FetchDescriptor<Job>())) ?? 0) == 0 else { return }
        let samples = [
            "Inception (2010) 1080p.mkv",
            "Podcast episode 12.wav",
            "Concert footage from the summer festival, long take",
            "Interview with the director.m4a",
            "Field recording 03.flac",
            "Archive transfer: 1994 family tape.mp4",
            "Sound design stems",
            "Quarterly all-hands recording.mov",
        ]
        for (index, title) in samples.enumerated() {
            let job = Job(title: title)
            job.createdAt = Date.now.addingTimeInterval(Double(-index) * 3_600)
            context.insert(job)
        }
        try? context.save()
    }
}
