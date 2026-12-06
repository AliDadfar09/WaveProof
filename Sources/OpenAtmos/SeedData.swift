import Foundation
import OpenAtmosKit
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

        struct Sample {
            let title: String
            let state: JobState
            let progress: Double
            let duration: Double?
            let codec: String
            let error: String?
        }
        let samples: [Sample] = [
            .init(title: "Inception (2010) 1080p.mkv", state: .completed,
                  progress: 1, duration: 754, codec: "mp4-h264", error: nil),
            .init(title: "Podcast episode 12.wav", state: .running,
                  progress: 0.45, duration: nil, codec: "m4a-aac", error: nil),
            .init(title: "Interview with the director.m4a", state: .completed,
                  progress: 1, duration: 23, codec: "mp3", error: nil),
            .init(title: "Archive transfer: 1994 family tape.mp4", state: .failed,
                  progress: 0.3, duration: 41, codec: "mkv-hevc",
                  error: "Invalid data found when processing input"),
            .init(title: "Field recording 03.flac", state: .queued,
                  progress: 0, duration: nil, codec: "ac3-51", error: nil),
            .init(title: "Sound design stems", state: .cancelled,
                  progress: 0.1, duration: 8, codec: "wav", error: nil),
        ]
        for (index, sample) in samples.enumerated() {
            let job = Job(title: sample.title)
            job.state = sample.state
            job.progress = sample.progress
            job.durationSeconds = sample.duration
            job.codec = sample.codec
            job.errorMessage = sample.error
            if let profile = Profiles.byID(sample.codec) {
                let stem = URL(fileURLWithPath: sample.title).deletingPathExtension().lastPathComponent
                job.sourcePath = "/Users/Shared/\(sample.title)"
                job.outputPath = "/Users/Shared/\(stem).\(profile.fileExtension)"
            }
            job.createdAt = Date.now.addingTimeInterval(Double(-index) * 3_600)
            context.insert(job)
        }
        try? context.save()

        // Sample presets, the same ones a person could save from Convert.
        if ((try? context.fetchCount(FetchDescriptor<Preset>())) ?? 0) == 0 {
            let saved: [(String, String, TranscodeSettings)] = [
                ("Podcast · MP3 320", "mp3", TranscodeSettings(channels: .stereo)),
                ("Surround master · AC-3", "ac3-51",
                 TranscodeSettings(audioBitrate: 640_000, channels: .surround)),
            ]
            for (name, profileID, settings) in saved {
                let summary = Profiles.byID(profileID).map { Transcode.describe($0, settings) } ?? ""
                context.insert(
                    Preset(name: name, profileID: profileID, summary: summary, settings: settings)
                )
            }
            try? context.save()
        }

        // Sample Sources so the Convert page shows real rows. Every one is
        // something a person can add themselves.
        if model.sources.isEmpty {
            model.sources = [
                MediaSummary(
                    url: URL(fileURLWithPath: "/Users/Shared/Inception (2010) 1080p.mkv"),
                    duration: 8880,
                    size: 12_400_000_000,
                    streams: [
                        MediaStream(codecType: "video", codecName: "h264", channels: nil,
                                    channelLayout: nil, width: 1920, height: 1080,
                                    pixFmt: "yuv420p", colorTransfer: "bt709",
                                    sampleRate: nil, avgFrameRate: "24000/1001"),
                        MediaStream(codecType: "audio", codecName: "ac3", channels: 6,
                                    channelLayout: "5.1(side)", width: nil, height: nil,
                                    pixFmt: nil, colorTransfer: nil,
                                    sampleRate: "48000", avgFrameRate: nil),
                    ]
                ),
                MediaSummary(
                    url: URL(fileURLWithPath: "/Users/Shared/Interview with the director.m4a"),
                    duration: 1832,
                    size: 42_000_000,
                    streams: [
                        MediaStream(codecType: "audio", codecName: "aac", channels: 2,
                                    channelLayout: "stereo", width: nil, height: nil,
                                    pixFmt: nil, colorTransfer: nil,
                                    sampleRate: "44100", avgFrameRate: nil),
                    ]
                ),
                MediaSummary(
                    url: URL(fileURLWithPath: "/Users/Shared/Field recording 03.flac"),
                    duration: 611,
                    size: 88_000_000,
                    streams: [
                        MediaStream(codecType: "audio", codecName: "flac", channels: 8,
                                    channelLayout: "7.1", width: nil, height: nil,
                                    pixFmt: nil, colorTransfer: nil,
                                    sampleRate: "96000", avgFrameRate: nil),
                    ]
                ),
            ]
            model.selectedSource = model.sources.first?.id
        }
    }
}
