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

            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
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
