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

            let before = jobs().count
            model.addJob()
            check("New Job adds one job", jobs().count == before + 1)
            check("the new job is selected", model.selection != nil)

            if let job = jobs().first(where: { $0.id == model.selection }) {
                context.delete(job)
                try? context.save()
                check("deleting the job removes it", jobs().count == before)
            }
            check("titles are cleaned", JobTitle.clean("  Buy   milk ") == "Buy milk")
            check(
                "media extensions are recognized",
                MediaFiles.isMedia(URL(fileURLWithPath: "/tmp/a.mkv"))
                    && !MediaFiles.isMedia(URL(fileURLWithPath: "/tmp/a.txt"))
            )
            check("durations are formatted", MediaDisplay.duration(75) == "1:15")
            checkRealConversion()

            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    /// End to end: FFmpeg makes a one-second tone, our command builder and
    /// process runner convert it to FLAC, and the output must exist.
    private static func checkRealConversion() {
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

        let output = Transcode.outputURL(source: wav, profile: profile)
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
