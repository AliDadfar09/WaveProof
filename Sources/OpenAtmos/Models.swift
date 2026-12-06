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
    var outputDirectory: URL?
    var isConverting = false
    var conversionProgress = 0.0
    var conversionStatus = ""
    var conversionError: String?

    private var process: TranscodeProcess?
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
    }

    func addJob(title: String = "") {
        let job = Job(title: JobTitle.clean(title))
        container.mainContext.insert(job)
        selection = job.id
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

        Task {
            let (lines, continuation) = AsyncStream<String>.makeStream()
            let runner = Task.detached {
                defer { continuation.finish() }
                return try process.run(command) { line in
                    continuation.yield(line)
                }
            }

            for await line in lines {
                if let update = ProgressLines.parse(line) {
                    apply(update, duration: duration)
                }
            }

            let result: TranscodeResult?
            do {
                result = try await runner.value
            } catch {
                result = nil
            }
            finishConversion(result, output: output)
        }
    }

    func cancelConversion() {
        process?.cancel()
        conversionStatus = "Cancelling…"
    }

    private func apply(_ update: ProgressUpdate, duration: Double?) {
        if let time = update.outTimeSeconds { lastOutTime = time }
        if let speed = update.speed { lastSpeed = speed }
        if let duration, duration > 0, let time = lastOutTime {
            conversionProgress = max(0, min(1, time / duration))
        }
        var parts = ["\(Int(conversionProgress * 100))%"]
        if let speed = lastSpeed, speed > 0 { parts.append(String(format: "%.2f×", speed)) }
        conversionStatus = "Converting… " + parts.joined(separator: " · ")
    }

    private func finishConversion(_ result: TranscodeResult?, output: URL) {
        isConverting = false
        process = nil

        if let result, !result.cancelled, result.exitCode == 0,
           FileManager.default.fileExists(atPath: output.path) {
            conversionProgress = 1
            conversionStatus = "Done: \(output.lastPathComponent)"
            return
        }

        // Never leave a partial file that looks finished.
        try? FileManager.default.removeItem(at: output)

        if result?.cancelled == true {
            conversionStatus = "Cancelled."
        } else {
            let reason = result?.stderrTail ?? ""
            conversionStatus = "Failed."
            conversionError = reason.isEmpty
                ? "FFmpeg could not convert this file."
                : reason
        }
    }
}
