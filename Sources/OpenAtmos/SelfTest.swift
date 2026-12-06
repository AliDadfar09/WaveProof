import AppKit
import SwiftData
import OpenAtmosKit

/// Self-test for agents: runs the app's real functions on a test store,
/// prints PASS or FAIL per check, and quits with exit code 0 or 1.
///   APP_STORE=/tmp/OpenAtmos-self.store ~/Applications/OpenAtmos.app/Contents/MacOS/OpenAtmos --selftest
/// (tools/selftest.sh does this.) Add a check for every story with logic.
@MainActor
enum SelfTest {
    static var requested: Bool { CommandLine.arguments.contains("--selftest") }
    /// Read by AppDelegate.applicationWillTerminate.
    static var exitCode: Int32 = 0
    private static var failures = 0
    private static var count = 0

    static func runIfRequested(model: AppModel) {
        guard requested else { return }
        // Print each line at once, so a crash keeps the lines before it.
        setvbuf(stdout, nil, _IOLBF, 0)
        guard Store.isOverridden else {
            print("SELFTEST refused: set APP_STORE to a file in /tmp")
            finish(code: 1)
            return
        }
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            let context = model.container.mainContext
            func jobs() -> [Job] { (try? context.fetch(FetchDescriptor<Job>())) ?? [] }

            let job = Job(title: "Selftest job")
            job.state = .running
            context.insert(job)
            try? context.save()
            check("a job records its state", jobs().first { $0.id == job.id }?.state == .running)
            context.delete(job)
            try? context.save()
            check("deleting the job removes it", !jobs().contains { $0.id == job.id })
            check(
                "media extensions are recognized",
                MediaFiles.isMedia(URL(fileURLWithPath: "/tmp/a.mkv"))
                    && !MediaFiles.isMedia(URL(fileURLWithPath: "/tmp/a.txt"))
            )
            check("durations are formatted", MediaDisplay.duration(75) == "1:15")

            // The URL scheme routes to Convert.
            model.sidebar = .queue
            model.handle(URL(string: "openatmos://convert")!)
            check("an openatmos URL opens Convert", model.sidebar == .convert)

            // Convert Again refuses a source that no longer exists.
            let ghost = Job(title: "ghost.wav")
            ghost.sourcePath = "/tmp/OpenAtmos-missing-\(UUID().uuidString).wav"
            context.insert(ghost)
            model.convertAgain(ghost)
            check("a missing source is reported, not reopened", model.conversionError != nil)
            model.conversionError = nil
            context.delete(ghost)

            checkOutputFolderPersistence(model)

            // The log appends lines and reads back the tail.
            let logFile = FileManager.default.temporaryDirectory
                .appending(path: "selftest-\(UUID().uuidString).log")
            Log.write("first line", to: logFile)
            Log.write("second line", to: logFile)
            check("the log records lines", Log.tail(10, at: logFile).contains("second line"))

            // Presets: saving twice replaces, applying loads, deleting removes.
            model.selectedProfileID = "mp3"
            model.savePreset(named: "Selftest preset")
            model.settings.quality = 20
            model.savePreset(named: "Selftest preset")
            let savedPresets = (try? context.fetch(FetchDescriptor<Preset>())) ?? []
            check(
                "saving a preset twice keeps one",
                savedPresets.filter { $0.name == "Selftest preset" }.count == 1,
                savedPresets.map(\.name).joined(separator: ", ")
            )
            model.applyPreset(name: "Selftest preset", profileID: "flac", settings: TranscodeSettings())
            check("applying a preset sets the Convert page", model.selectedProfileID == "flac")
            if let preset = savedPresets.first(where: { $0.name == "Selftest preset" }) {
                model.deletePreset(preset)
                let remaining = (try? context.fetch(FetchDescriptor<Preset>())) ?? []
                check(
                    "deleting a preset removes it",
                    !remaining.contains { $0.name == "Selftest preset" }
                )
            }

            await checkRealConversion(model: model)
            await checkDolbyConversion(model: model)

            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    /// The chosen Output folder is remembered across relaunch.
    private static func checkOutputFolderPersistence(_ model: AppModel) {
        let key = "output.directory"
        let original = UserDefaults.standard.string(forKey: key)
        model.outputDirectory = URL(fileURLWithPath: "/tmp/OpenAtmos-selftest-out")
        let reloaded = AppModel(container: model.container)
        check(
            "the output folder survives relaunch",
            reloaded.outputDirectory?.path == "/tmp/OpenAtmos-selftest-out"
        )
        if let original {
            model.outputDirectory = URL(fileURLWithPath: original)
        } else {
            model.outputDirectory = nil
        }
    }

    /// End to end: FFmpeg makes a one-second tone, our command builder and
    /// process runner convert it to FLAC, and the app records the Job.
    private static func checkRealConversion(model: AppModel) async {
        guard let ffmpeg = FFmpeg.ffmpegPath, let profile = Profiles.byID("flac") else {
            print("SKIP real conversion (no FFmpeg)")
            return
        }
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "OpenAtmos-selftest-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let wav = dir.appending(path: "tone.wav")

        let make = Process()
        make.executableURL = URL(fileURLWithPath: ffmpeg)
        make.arguments = [
            "-hide_banner", "-loglevel", "error", "-y",
            "-f", "lavfi", "-i", "sine=frequency=440:duration=1",
            "-ac", "2", wav.path,
        ]
        make.standardOutput = FileHandle.nullDevice
        make.standardError = FileHandle.nullDevice
        guard (try? make.run()) != nil else {
            check("FFmpeg can create a test tone", false)
            return
        }
        make.waitUntilExit()
        check("FFmpeg can create a test tone", make.terminationStatus == 0)

        // Direct runner: the command builder writes a real file.
        guard let output = Transcode.outputURL(source: wav, profile: profile) else {
            check("a real WAV converts to FLAC", false, "no free output name")
            return
        }
        do {
            let command = try Transcode.buildCommand(
                ffmpeg: ffmpeg, source: wav, output: output, profile: profile,
                settings: TranscodeSettings(),
                facts: SourceFacts(hasVideo: false, hasAudio: true, audioChannels: 2)
            )
            let result = try TranscodeProcess().run(command) { _ in }
            check(
                "a real WAV converts to FLAC",
                result.exitCode == 0 && FileManager.default.fileExists(atPath: output.path),
                result.stderrTail
            )
        } catch {
            check("a real WAV converts to FLAC", false, "\(error)")
        }

        // Through the app: a batch with a broken source first and a good one
        // after it. The failure must not stop the batch, and both get a Job.
        guard let summary = try? MediaProbe.analyze(wav) else {
            check("the conversion is recorded in the Queue", false, "could not probe the tone")
            return
        }
        let broken = MediaSummary(
            url: dir.appending(path: "missing.wav"),
            duration: nil, size: nil, streams: []
        )
        model.selectedProfileID = "flac"
        model.convert([broken, summary])
        await model.conversionTask?.value
        check(
            "one failed source does not stop the batch",
            model.batchFailed == 1 && model.batchDone == 1,
            "failed \(model.batchFailed), done \(model.batchDone)"
        )
        let recorded = (try? model.container.mainContext.fetch(FetchDescriptor<Job>())) ?? []
        check("jobs remember their source", recorded.contains { $0.sourcePath != nil })
        check(
            "the conversion is recorded in the Queue",
            recorded.contains { $0.state == .completed && $0.outputPath != nil }
                && recorded.contains { $0.state == .failed && $0.errorMessage != nil }
        )
        check("the output has a QC report", recorded.contains { $0.qcReport != nil })
        check("loudness can be measured", Loudness.measure(ffmpeg: ffmpeg, url: wav) != nil)

        // Reopen the store from disk: history must survive a relaunch.
        if let fresh = try? ModelContainer(
            for: Job.self, Preset.self, configurations: ModelConfiguration(url: Store.url)
        ) {
            let persisted = (try? fresh.mainContext.fetch(FetchDescriptor<Job>())) ?? []
            check("history survives a fresh container", persisted.contains { $0.state == .completed })
        } else {
            check("history survives a fresh container", false, "could not reopen the store")
        }
    }

    /// A 96 kHz source converted to AC-3: the plan discloses the resample and
    /// the output really is 48 kHz AC-3. Also proves a 7.1 downmix is refused
    /// until it is confirmed.
    private static func checkDolbyConversion(model: AppModel) async {
        guard let ffmpeg = FFmpeg.ffmpegPath, let profile = Profiles.byID("ac3-51") else {
            print("SKIP Dolby conversion (no FFmpeg)")
            return
        }
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "OpenAtmos-selftest-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let wav = dir.appending(path: "tone96.wav")

        let make = Process()
        make.executableURL = URL(fileURLWithPath: ffmpeg)
        make.arguments = [
            "-hide_banner", "-loglevel", "error", "-y",
            "-f", "lavfi", "-i", "sine=frequency=440:duration=1:sample_rate=96000",
            "-ac", "6", wav.path,
        ]
        make.standardOutput = FileHandle.nullDevice
        make.standardError = FileHandle.nullDevice
        guard (try? make.run()) != nil else {
            check("FFmpeg can create a 96 kHz tone", false)
            return
        }
        make.waitUntilExit()
        check("FFmpeg can create a 96 kHz tone", make.terminationStatus == 0)

        guard let summary = try? MediaProbe.analyze(wav) else {
            check("the AC-3 plan discloses the resample", false, "could not probe the tone")
            return
        }
        let facts = SourceFacts(
            hasVideo: false,
            hasAudio: true,
            audioChannels: summary.audio?.channels,
            audioSampleRate: summary.audioSampleRate,
            hasAtmos: summary.hasAtmos
        )
        let plan = Transcode.plan(profile: profile, settings: TranscodeSettings(), facts: facts)
        check(
            "the AC-3 plan discloses the resample to 48 kHz",
            plan.sampleRate == 48_000 && plan.requiredTransforms.contains { $0.contains("48 kHz") }
        )

        guard let output = Transcode.outputURL(source: wav, profile: profile) else { return }
        do {
            let command = try Transcode.buildCommand(
                ffmpeg: ffmpeg, source: wav, output: output, profile: profile,
                settings: TranscodeSettings(), facts: facts
            )
            let result = try TranscodeProcess().run(command) { _ in }
            let produced = try? MediaProbe.analyze(output)
            check(
                "the output is 48 kHz AC-3",
                result.exitCode == 0
                    && produced?.audio?.codecName == "ac3"
                    && produced?.audioSampleRate == 48_000,
                produced?.audio?.codecName ?? result.stderrTail
            )
        } catch {
            check("the output is 48 kHz AC-3", false, "\(error)")
        }

        // A 7.1 source must never be downmixed without a confirmation.
        let wide = dir.appending(path: "tone8.wav")
        let makeWide = Process()
        makeWide.executableURL = URL(fileURLWithPath: ffmpeg)
        makeWide.arguments = [
            "-hide_banner", "-loglevel", "error", "-y",
            "-f", "lavfi", "-i", "sine=frequency=440:duration=1:sample_rate=48000",
            "-ac", "8", wide.path,
        ]
        makeWide.standardOutput = FileHandle.nullDevice
        makeWide.standardError = FileHandle.nullDevice
        guard (try? makeWide.run()) != nil else { return }
        makeWide.waitUntilExit()

        guard let wideSummary = try? MediaProbe.analyze(wide) else { return }
        model.convert([wideSummary], profile: profile)
        await model.conversionTask?.value
        check(
            "an unconfirmed downmix is refused",
            model.batchFailed == 1 && model.batchDone == 0,
            "failed \(model.batchFailed), done \(model.batchDone)"
        )

        model.convert([wideSummary], profile: profile, confirmDownmix: true)
        await model.conversionTask?.value
        check("a confirmed downmix converts", model.batchDone == 1)
    }

    private static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        count += 1
        if !ok { failures += 1 }
        print(ok ? "PASS \(name)" : "FAIL \(name)\(detail.isEmpty ? "" : ": \(detail)")")
    }

    /// Quits through NSApp.terminate, never exit(), and closes sheets first:
    /// an open sheet refuses terminate, and the run would wait forever.
    static func finish(code: Int32) {
        exitCode = code
        for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
        NSApp.terminate(nil)
    }
}
