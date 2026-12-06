import Foundation
import SwiftData
import OpenAtmosKit

@Model
final class Job {
    var title: String
    var notes: String = ""
    var createdAt: Date = Date.now
    /// A stable id for links, sync, and the agent CLI.
    var uuid: UUID = UUID()

    // Conversion record. Stored as plain values for lightweight migration.
    var stateRaw: String = JobState.queued.rawValue
    var progress: Double = 0
    var outputPath: String?
    var durationSeconds: Double?
    /// The TargetProfile id, for example "mp4-h264".
    var codec: String?
    var errorMessage: String?

    var state: JobState {
        get { JobState(rawValue: stateRaw) ?? .queued }
        set { stateRaw = newValue.rawValue }
    }

    init(title: String) {
        self.title = title
    }
}

/// The sidebar pages. Snapshot mode walks through every case.
enum SidebarPage: String, CaseIterable, Identifiable {
    case convert, queue, presets

    var id: String { rawValue }

    var title: String {
        switch self {
        case .convert: "Convert"
        case .queue: "Queue"
        case .presets: "Presets"
        }
    }

    var symbol: String {
        switch self {
        case .convert: "arrow.triangle.2.circlepath"
        case .queue: "list.bullet.rectangle"
        case .presets: "square.stack.3d.up"
        }
    }
}

/// App-wide state that menus, toolbars, and views share.
@Observable
final class AppModel {
    let container: ModelContainer
    var sidebar: SidebarPage? = .convert
    var selection: PersistentIdentifier?
    /// Media added on the Convert page, analyzed but not converted yet.
    var sources: [MediaSummary] = []
    var selectedSource: MediaSummary.ID?
    /// Files that could not be read, shown once in an alert.
    var probeFailures: [String] = []

    /// Formats this FFmpeg build can produce (all of them when it is missing,
    /// so the list still explains the app).
    let availableProfiles: [TargetProfile] = {
        let encoders = EncoderCatalog.available()
        return encoders.isEmpty ? Profiles.all : Profiles.available(encoders: encoders)
    }()
    var selectedProfileID: String = "mp4-h264"
    var settings = TranscodeSettings()
    /// Where outputs go. nil means next to each source. Survives relaunch.
    var outputDirectory: URL? {
        didSet {
            UserDefaults.standard.set(outputDirectory?.path, forKey: "output.directory")
        }
    }
    var isConverting = false
    var conversionProgress = 0.0
    var conversionStatus = ""
    var conversionError: String?
    /// The running conversion, so the self-test can wait for it.
    var conversionTask: Task<Void, Never>?

    private var process: TranscodeProcess?
    private var conversionStartedAt: Date?
    private var lastOutTime: Double?
    private var lastSpeed: Double?

    var selectedProfile: TargetProfile? {
        Profiles.byID(selectedProfileID)
    }
    /// Settings reopens on the last tab. Test and snapshot runs leave it alone.
    var settingsTab: SettingsTab = SettingsTab(rawValue: UserDefaults.standard.string(forKey: "settings.tab") ?? "") ?? .general {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(settingsTab.rawValue, forKey: "settings.tab") } }
    }

    init(container: ModelContainer) {
        self.container = container
        if let path = UserDefaults.standard.string(forKey: "output.directory") {
            outputDirectory = URL(fileURLWithPath: path)
        }
    }

    /// Expands a drop into media files, probes each one, and appends the
    /// readable ones. Duplicates are skipped. Probing runs off the main actor.
    func addSources(_ urls: [URL]) {
        let existing = Set(sources.map(\.id))
        let candidates = MediaFiles.expand(urls).filter { !existing.contains($0.path) }
        guard !candidates.isEmpty else { return }

        Task {
            var added: [MediaSummary] = []
            var failures: [String] = []
            for url in candidates {
                do {
                    let summary = try await Task.detached { try MediaProbe.analyze(url) }.value
                    added.append(summary)
                } catch {
                    failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
                }
            }
            sources.append(contentsOf: added)
            if selectedSource == nil { selectedSource = added.first?.id }
            if !failures.isEmpty { probeFailures = failures }
        }
    }

    // MARK: - Converting

    /// Converts one source to the chosen format, streaming real progress.
    func convert(_ source: MediaSummary) {
        guard !isConverting, let profile = selectedProfile else { return }
        guard let ffmpeg = FFmpeg.ffmpegPath else {
            conversionError = "FFmpeg was not found. Install it with Homebrew, or set its path in Settings."
            return
        }

        let output = Transcode.outputURL(
            source: source.url, profile: profile, directory: outputDirectory
        )
        let command: [String]
        do {
            command = try Transcode.buildCommand(
                ffmpeg: ffmpeg,
                source: source.url,
                output: output,
                profile: profile,
                settings: settings,
                facts: SourceFacts(
                    hasVideo: source.video != nil,
                    hasAudio: source.audio != nil,
                    hasSubtitles: source.streams.contains { $0.codecType == "subtitle" },
                    audioChannels: source.audio?.channels
                )
            )
        } catch {
            conversionError = error.localizedDescription
            return
        }

        isConverting = true
        conversionProgress = 0
        conversionStatus = "Converting \(source.url.lastPathComponent)…"
        lastOutTime = nil
        lastSpeed = nil
        let process = TranscodeProcess()
        self.process = process
        let duration = source.duration
        conversionStartedAt = Date.now

        // Record the job before FFmpeg starts, so the Queue shows it running.
        let job = Job(title: source.url.lastPathComponent)
        job.codec = profile.id
        job.outputPath = output.path
        job.state = .running
        container.mainContext.insert(job)
        try? container.mainContext.save()

        conversionTask = Task {
            let (lines, continuation) = AsyncStream<String>.makeStream()
            let runner = Task.detached {
                defer { continuation.finish() }
                return try process.run(command) { line in
                    continuation.yield(line)
                }
            }

            for await line in lines {
                if let update = ProgressLines.parse(line) {
                    apply(update, duration: duration, job: job)
                }
            }

            let result: TranscodeResult?
            do {
                result = try await runner.value
            } catch {
                result = nil
            }
            await finishConversion(result, output: output, job: job, profile: profile, sourceDuration: duration)
        }
    }

    func cancelConversion() {
        process?.cancel()
        conversionStatus = "Cancelling…"
    }

    private func apply(_ update: ProgressUpdate, duration: Double?, job: Job) {
        if let time = update.outTimeSeconds { lastOutTime = time }
        if let speed = update.speed { lastSpeed = speed }
        if let duration, duration > 0, let time = lastOutTime {
            conversionProgress = max(0, min(1, time / duration))
        }
        job.progress = conversionProgress
        var parts = ["\(Int(conversionProgress * 100))%"]
        if let speed = lastSpeed, speed > 0 { parts.append(String(format: "%.2f×", speed)) }
        conversionStatus = "Converting… " + parts.joined(separator: " · ")
    }

    private func finishConversion(
        _ result: TranscodeResult?, output: URL, job: Job,
        profile: TargetProfile, sourceDuration: Double?
    ) async {
        isConverting = false
        process = nil
        conversionTask = nil
        if let started = conversionStartedAt {
            job.durationSeconds = Date.now.timeIntervalSince(started)
        }
        conversionStartedAt = nil

        if let result, !result.cancelled, result.exitCode == 0 {
            // FFmpeg can exit 0 after writing a truncated or unreadable file:
            // read it back before calling it done.
            let facts = await outputFacts(output)
            let problems = OutputCheck.problems(
                profile: profile, output: facts, sourceDuration: sourceDuration
            )
            if problems.isEmpty {
                conversionProgress = 1
                job.progress = 1
                job.state = .completed
                conversionStatus = "Done: \(output.lastPathComponent)"
                try? container.mainContext.save()
                return
            }
            try? FileManager.default.removeItem(at: output)
            job.state = .failed
            job.errorMessage = problems.joined(separator: " ")
            conversionStatus = "Failed."
            conversionError = job.errorMessage
            try? container.mainContext.save()
            return
        }

        // Never leave a partial file that looks finished.
        try? FileManager.default.removeItem(at: output)

        if result?.cancelled == true {
            job.state = .cancelled
            conversionStatus = "Cancelled."
        } else {
            let reason = result?.stderrTail ?? ""
            job.state = .failed
            job.errorMessage = reason.isEmpty ? "FFmpeg could not convert this file." : reason
            conversionStatus = "Failed."
            conversionError = job.errorMessage
        }
        try? container.mainContext.save()
    }

    /// Reads a finished output back, off the main actor.
    private func outputFacts(_ output: URL) async -> OutputFacts {
        let path = output.path
        let exists = FileManager.default.fileExists(atPath: path)
        let size = ((try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int) ?? 0
        var summary: MediaSummary?
        if exists, size > 0 {
            summary = try? await Task.detached { try MediaProbe.analyze(output) }.value
        }
        return OutputFacts(
            exists: exists,
            size: size,
            hasVideo: summary?.video != nil,
            hasAudio: summary?.audio != nil,
            duration: summary?.duration
        )
    }
}
