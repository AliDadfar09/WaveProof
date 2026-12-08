import Foundation
import SwiftData
import WaveProofKit

@Model
final class Job {
    var title: String = ""
    var notes: String = ""
    var createdAt: Date = Date.now
    /// A stable id for links, sync, and the agent CLI.
    var uuid: UUID = UUID()

    // Conversion record. Stored as plain values for lightweight migration.
    var stateRaw: String = JobState.queued.rawValue
    var progress: Double = 0
    var sourcePath: String?
    var outputPath: String?
    var durationSeconds: Double?
    /// The TargetProfile id, for example "mp4-h264".
    var codec: String?
    var errorMessage: String?
    /// What the output verification compared, shown in the Queue detail.
    var qcReport: String?

    var state: JobState {
        get { JobState(rawValue: stateRaw) ?? .queued }
        set { stateRaw = newValue.rawValue }
    }

    init(title: String) {
        self.title = title
    }
}

/// A saved format plus settings, shown on the Presets page.
@Model
final class Preset {
    var name: String = ""
    var profileID: String = ""
    var summary: String = ""
    /// TranscodeSettings as JSON, so the model stays a flat row.
    var settingsData: Data = Data()
    var createdAt: Date = Date.now

    var settings: TranscodeSettings {
        (try? JSONDecoder().decode(TranscodeSettings.self, from: settingsData)) ?? TranscodeSettings()
    }

    init(name: String, profileID: String, summary: String, settings: TranscodeSettings) {
        self.name = name
        self.profileID = profileID
        self.summary = summary
        self.settingsData = (try? JSONEncoder().encode(settings)) ?? Data()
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
    /// The source currently shown in the inspector.
    var selectedSourceSummary: MediaSummary? {
        sources.first { $0.id == selectedSource }
    }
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
    /// The preset selected on the Presets page, by name.
    var selectedPreset: String?
    /// Where outputs go. nil means next to each source. Survives relaunch.
    var outputDirectory: URL? {
        didSet {
            UserDefaults.standard.set(outputDirectory?.path, forKey: "output.directory")
        }
    }
    /// The last file written, for "Show Output in Finder".
    var lastOutput: URL?
    /// Set by the Add Media menu command; the Convert page opens its picker.
    var wantsAddMedia = false
    /// Non-nil while the log sheet is up.
    var logText: String?
    /// What to do when the output file already exists.
    var existingPolicy: ExistingPolicy = .rename
    /// Keep each source's folder structure under the Output folder.
    var mirrorFolders: Bool = true
    var isConverting = false
    var conversionProgress = 0.0
    var conversionStatus = ""
    var conversionError: String?
    /// The running conversion, so the self-test can wait for it.
    var conversionTask: Task<Void, Never>?
    var batchDone = 0
    var batchFailed = 0
    var batchSkipped = 0
    var batchTotal = 0

    private var process: TranscodeProcess?
    private var currentJob: Job?
    private var cancelRequested = false
    private var keepAwake: NSObjectProtocol?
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

    /// Removes media from the Convert list. The files on disk are untouched.
    func removeSources(_ ids: Set<MediaSummary.ID>) {
        guard !ids.isEmpty else { return }
        sources.removeAll { ids.contains($0.id) }
        if let selected = selectedSource, ids.contains(selected) {
            selectedSource = sources.first?.id
        }
    }

    // MARK: - Loudness

    /// Measured loudness per source id.
    var loudnessReadings: [String: LoudnessReading] = [:]
    var measuringLoudness: Set<String> = []

    /// Measures a source's loudness in the background (it reads the whole file).
    func measureLoudness(of source: MediaSummary) {
        guard !measuringLoudness.contains(source.id), let ffmpeg = FFmpeg.ffmpegPath else { return }
        measuringLoudness.insert(source.id)
        Task {
            let reading = await Task.detached {
                Loudness.measure(ffmpeg: ffmpeg, url: source.url)
            }.value
            measuringLoudness.remove(source.id)
            if let reading {
                loudnessReadings[source.id] = reading
            }
        }
    }

    // MARK: - Converting

    /// Converts every source in the list (or just `list`), one at a time.
    /// Each item gets its own Job; one failure does not stop the batch.
    func convert(
        _ list: [MediaSummary]? = nil,
        profile chosenProfile: TargetProfile? = nil,
        confirmDownmix: Bool = false,
        confirmAudioLoss: Bool = false
    ) {
        guard !isConverting, let profile = chosenProfile ?? selectedProfile else { return }
        let batch = list ?? sources
        guard !batch.isEmpty else { return }
        guard let ffmpeg = FFmpeg.ffmpegPath else {
            conversionError = "FFmpeg was not found. Install it with Homebrew, or set its path in Settings."
            return
        }

        isConverting = true
        cancelRequested = false
        batchDone = 0
        batchFailed = 0
        batchSkipped = 0
        batchTotal = batch.count
        conversionProgress = 0
        conversionError = nil
        conversionStatus = "Converting 1 of \(batch.count)…"
        Notifier.requestPermissionIfNeeded()
        beginKeepAwake()
        Log.write("Converting \(batch.count) file(s) to \(profile.label)")

        // With mirroring on, the batch's common folder is the root kept
        // under the destination.
        let mirrorRoot: URL? = {
            guard mirrorFolders, outputDirectory != nil else { return nil }
            return Transcode.commonAncestor(of: batch.map(\.url))
        }()

        conversionTask = Task {
            for (index, source) in batch.enumerated() {
                if cancelRequested { break }
                conversionStatus = "Converting \(index + 1) of \(batch.count)…"

                guard let output = Transcode.outputURL(
                    source: source.url, profile: profile,
                    directory: outputDirectory, root: mirrorRoot, policy: existingPolicy
                ) else {
                    batchSkipped += 1
                    continue
                }
                // FFmpeg does not create folders; mirrored paths need them.
                try? FileManager.default.createDirectory(
                    at: output.deletingLastPathComponent(), withIntermediateDirectories: true
                )

                let facts = SourceFacts(
                    hasVideo: source.video != nil,
                    hasAudio: source.audio != nil,
                    hasSubtitles: source.streams.contains { $0.codecType == "subtitle" },
                    audioChannels: source.audio?.channels,
                    audioSampleRate: source.audioSampleRate,
                    hasAtmos: source.hasAtmos
                )
                // Never downmix without an explicit confirmation.
                let plan = Transcode.plan(profile: profile, settings: settings, facts: facts)
                if plan.needsDownmixConfirmation && !confirmDownmix {
                    batchFailed += 1
                    recordFailure(
                        source,
                        message: "Downmix \(facts.audioChannels ?? 0) → \(plan.channels ?? 0) channels was not confirmed.",
                        profile: profile
                    )
                    continue
                }
                // Never lose Atmos without an explicit confirmation.
                if facts.hasAtmos, profile.audioCodec != nil, profile.audioCodec != "copy",
                   !confirmAudioLoss {
                    batchFailed += 1
                    recordFailure(
                        source,
                        message: "Atmos would be lost: confirm before converting.",
                        profile: profile
                    )
                    continue
                }

                let command: [String]
                do {
                    command = try Transcode.buildCommand(
                        ffmpeg: ffmpeg, source: source.url, output: output, profile: profile,
                        settings: settings, facts: facts
                    )
                } catch {
                    batchFailed += 1
                    recordFailure(source, message: error.localizedDescription, profile: profile)
                    continue
                }

                if await run(source: source, profile: profile, command: command, output: output) {
                    batchDone += 1
                } else if !cancelRequested {
                    batchFailed += 1
                }
            }

            isConverting = false
            conversionTask = nil
            endKeepAwake()
            Notifier.convertFinished(done: batchDone, failed: batchFailed)
            Log.write("Batch finished: \(batchDone) converted, \(batchFailed) failed, \(batchSkipped) skipped")
            var parts = ["\(batchDone) of \(batchTotal) converted"]
            if batchFailed > 0 { parts.append("\(batchFailed) failed") }
            if batchSkipped > 0 { parts.append("\(batchSkipped) skipped") }
            conversionStatus = (cancelRequested ? "Cancelled — " : "Done — ")
                + parts.joined(separator: ", ") + "."
        }
    }

    func cancelConversion() {
        cancelRequested = true
        process?.cancel()
        conversionStatus = "Cancelling…"
    }

    /// Runs one item and records it as a Job. Returns true when it succeeded.
    private func run(
        source: MediaSummary, profile: TargetProfile,
        command: [String], output: URL
    ) async -> Bool {
        lastOutTime = nil
        lastSpeed = nil
        conversionProgress = Double(batchDone) / Double(max(batchTotal, 1))
        conversionStartedAt = Date.now
        let process = TranscodeProcess()
        self.process = process

        // Record the job before FFmpeg starts, so the Queue shows it running.
        let job = Job(title: source.url.lastPathComponent)
        job.codec = profile.id
        job.sourcePath = source.url.path
        job.outputPath = output.path
        job.state = .running
        currentJob = job
        container.mainContext.insert(job)
        try? container.mainContext.save()

        let (lines, continuation) = AsyncStream<String>.makeStream()
        let runner = Task.detached {
            defer { continuation.finish() }
            return try process.run(command) { continuation.yield($0) }
        }
        for await line in lines {
            if let update = ProgressLines.parse(line) {
                apply(update, duration: source.duration)
            }
        }
        let result: TranscodeResult?
        do {
            result = try await runner.value
        } catch {
            result = nil
        }
        return await finish(
            result, output: output, job: job,
            profile: profile, source: source
        )
    }

    private func apply(_ update: ProgressUpdate, duration: Double?) {
        if let time = update.outTimeSeconds { lastOutTime = time }
        if let speed = update.speed { lastSpeed = speed }
        var itemRatio = 0.0
        if let duration, duration > 0, let time = lastOutTime {
            itemRatio = max(0, min(1, time / duration))
        }
        conversionProgress = (Double(batchDone) + itemRatio) / Double(max(batchTotal, 1))
        currentJob?.progress = itemRatio

        var parts = ["\(Int(itemRatio * 100))%"]
        if let speed = lastSpeed, speed > 0 { parts.append(String(format: "%.2f×", speed)) }
        let index = min(batchDone + 1, batchTotal)
        conversionStatus = "Converting \(index) of \(batchTotal) · "
            + parts.joined(separator: " · ")
    }

    private func finish(
        _ result: TranscodeResult?, output: URL, job: Job,
        profile: TargetProfile, source: MediaSummary
    ) async -> Bool {
        currentJob = nil
        process = nil
        if let started = conversionStartedAt {
            job.durationSeconds = Date.now.timeIntervalSince(started)
        }
        conversionStartedAt = nil

        if let result, !result.cancelled, result.exitCode == 0 {
            // FFmpeg can exit 0 after writing a truncated or unreadable file:
            // read it back before calling it done.
            let (facts, summary) = await probeOutput(output)
            let problems = OutputCheck.problems(
                profile: profile, output: facts, sourceDuration: source.duration
            )
            if problems.isEmpty {
                // A copied stream can be proven untouched with its hash.
                var copiedStreamIdentical: Bool?
                if profile.audioCodec == "copy", let ffmpeg = FFmpeg.ffmpegPath {
                    let sourceHash = QC.streamHash(ffmpeg, source.url, selector: "a:0")
                    let outputHash = QC.streamHash(ffmpeg, output, selector: "a:0")
                    if let sourceHash, let outputHash {
                        copiedStreamIdentical = sourceHash == outputHash
                    }
                }
                job.qcReport = QC.report(
                    source: source, output: summary,
                    problems: [], copiedStreamIdentical: copiedStreamIdentical
                )
                job.progress = 1
                job.state = .completed
                lastOutput = output
                try? container.mainContext.save()
                return true
            }
            try? FileManager.default.removeItem(at: output)
            job.qcReport = QC.report(
                source: source, output: summary,
                problems: problems, copiedStreamIdentical: nil
            )
            job.state = .failed
            job.errorMessage = problems.joined(separator: " ")
            conversionError = job.errorMessage
            try? container.mainContext.save()
            return false
        }

        // Never leave a partial file that looks finished.
        try? FileManager.default.removeItem(at: output)

        if result?.cancelled == true {
            job.state = .cancelled
        } else {
            let reason = result?.stderrTail ?? ""
            job.state = .failed
            job.errorMessage = reason.isEmpty ? "FFmpeg could not convert this file." : reason
            conversionError = job.errorMessage
            Log.write("Failed \(job.title): \(job.errorMessage ?? "")")
        }
        try? container.mainContext.save()
        return false
    }

    // MARK: - System

    /// Shown from Help > Show Log.
    func showLog() {
        logText = Log.tail()
    }

    /// Holds a power assertion so a long batch is not interrupted by sleep.
    private func beginKeepAwake() {
        guard keepAwake == nil else { return }
        keepAwake = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled],
            reason: "Converting media"
        )
    }

    private func endKeepAwake() {
        if let keepAwake {
            ProcessInfo.processInfo.endActivity(keepAwake)
            self.keepAwake = nil
        }
    }

    /// Records a source that could not even be planned (incompatible format).
    private func recordFailure(_ source: MediaSummary, message: String, profile: TargetProfile) {
        let job = Job(title: source.url.lastPathComponent)
        job.codec = profile.id
        job.sourcePath = source.url.path
        job.state = .failed
        job.errorMessage = message
        container.mainContext.insert(job)
        try? container.mainContext.save()
    }

    // MARK: - Presets

    /// Saves the current format and settings under a name. An existing preset
    /// with the same name is replaced, never duplicated.
    func savePreset(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let profile = selectedProfile else { return }
        let context = container.mainContext
        let summary = Transcode.describe(profile, settings)
        let existing = (try? context.fetch(FetchDescriptor<Preset>()))?.first { $0.name == trimmed }
        if let preset = existing {
            preset.profileID = profile.id
            preset.summary = summary
            preset.settingsData = (try? JSONEncoder().encode(settings)) ?? preset.settingsData
        } else {
            context.insert(
                Preset(name: trimmed, profileID: profile.id, summary: summary, settings: settings)
            )
        }
        try? context.save()
        selectedPreset = trimmed
    }

    /// Loads a preset into the Convert page and shows it.
    func applyPreset(name: String, profileID: String, settings presetSettings: TranscodeSettings) {
        selectedProfileID = profileID
        settings = presetSettings
        selectedPreset = name
        sidebar = .convert
    }

    func deletePreset(_ preset: Preset) {
        container.mainContext.delete(preset)
        try? container.mainContext.save()
        if selectedPreset == preset.name { selectedPreset = nil }
    }

    // MARK: - CLI

    /// The text answer for a CLI or MCP command.
    func cliText(for command: CLICommand) -> String {
        switch command {
        case .list:
            let jobs = (try? container.mainContext.fetch(FetchDescriptor<Job>())) ?? []
            guard !jobs.isEmpty else { return "No conversions yet." }
            return jobs.map { job in
                let time = job.durationSeconds.map { String(format: "%.1fs", $0) } ?? "-"
                return "\(job.state.title)  \(job.title)  \(job.codec ?? "-")  \(time)"
            }.joined(separator: "\n")
        case .presets:
            let saved = (try? container.mainContext.fetch(FetchDescriptor<Preset>())) ?? []
            return (BuiltinPresets.all.map { "\($0.name) (built-in)" }
                + saved.map { "\($0.name) (saved)" })
                .joined(separator: "\n")
        case .convert(let paths, let format):
            let sources = paths.compactMap { try? MediaProbe.analyze($0) }
            guard !sources.isEmpty else { return "Could not read any of those files." }
            guard let profile = format.flatMap(Profiles.byID) ?? selectedProfile else {
                return "No format is available."
            }
            sidebar = .convert
            convert(sources, profile: profile)
            return "Converting \(sources.count) file(s) to \(profile.label)."
        case .mcp, .help:
            return CLIArguments.usage
        }
    }

    // MARK: - Queue actions

    /// Switches the sidebar to a page (menu commands).
    func goTo(_ page: SidebarPage) {
        sidebar = page
    }

    /// Handles an waveproof:// URL: shows Convert and adds the media it names.
    func handle(_ url: URL) {
        guard url.scheme?.lowercased() == WaveProofURL.scheme else { return }
        sidebar = .convert
        let paths = WaveProofURL.mediaPaths(in: url)
        if !paths.isEmpty {
            addSources(paths)
        }
    }

    /// Runs a failed Job again with the same format.
    func retry(_ job: Job) {
        guard !isConverting else { return }
        guard let path = job.sourcePath, FileManager.default.fileExists(atPath: path),
              let profile = job.codec.flatMap(Profiles.byID) else {
            conversionError = "The source file for this job is gone."
            return
        }
        let url = URL(fileURLWithPath: path)
        Task {
            guard let summary = try? await (Task.detached { try MediaProbe.analyze(url) }).value else {
                conversionError = "Could not read \(url.lastPathComponent)."
                return
            }
            convert([summary], profile: profile)
        }
    }

    /// Sends a Job's source back to the Convert page with its format.
    func convertAgain(_ job: Job) {
        guard let path = job.sourcePath else { return }
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else {
            conversionError = "The source file for this job is gone."
            return
        }
        if let codec = job.codec { selectedProfileID = codec }
        sidebar = .convert
        if let existing = sources.first(where: { $0.url.path == path }) {
            selectedSource = existing.id
            return
        }
        Task {
            guard let summary = try? await (Task.detached { try MediaProbe.analyze(url) }).value else {
                conversionError = "Could not read \(url.lastPathComponent)."
                return
            }
            if !sources.contains(where: { $0.id == summary.id }) {
                sources.append(summary)
            }
            selectedSource = summary.id
        }
    }

    /// Reads a finished output back, off the main actor. Returns both the
    /// check facts and the full summary, so the QC report needs no second probe.
    private func probeOutput(_ output: URL) async -> (facts: OutputFacts, summary: MediaSummary?) {
        let path = output.path
        let exists = FileManager.default.fileExists(atPath: path)
        let size = ((try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int) ?? 0
        var summary: MediaSummary?
        if exists, size > 0 {
            summary = try? await Task.detached { try MediaProbe.analyze(output) }.value
        }
        let facts = OutputFacts(
            exists: exists,
            size: size,
            hasVideo: summary?.video != nil,
            hasAudio: summary?.audio != nil,
            duration: summary?.duration
        )
        return (facts, summary)
    }
}
