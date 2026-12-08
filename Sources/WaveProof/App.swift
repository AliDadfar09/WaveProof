import AppKit
import Security
import SwiftData
import SwiftUI

// WaveProof
//   WaveProof                      the app
//   APP_STORE=<file> WaveProof     use another database (tests, experiments)
//   APP_SNAPSHOT=<dir> WaveProof   save a PNG of every sidebar page and Settings tab in light and dark mode, then quit
//   APP_SEED=1 WaveProof           fill an empty /tmp store with sample jobs (tools/snap.sh)
//   WaveProof --selftest           run the self-test on a /tmp store and quit with 0 or 1 (tools/selftest.sh)
//   APP_ACCENT=<id> WaveProof      run with another accent from Theme.all (UI/Theme.swift)
//   APP_GRID=1 WaveProof           draw the 8 pt grid and the layout probes over the window

@main
struct WaveProofApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel

    init() {
        // The binary is also a CLI and an MCP server: answer before any
        // window or database connection is created.
        if CLI.wantsToRun {
            CLI.run()
            exit(0)
        }
        Store.migrateDefaultsIfNeeded()
        BridgeServer.install()
        _model = State(initialValue: AppModel(container: Store.makeContainer()))
    }

    var body: some Scene {
        Window("WaveProof", id: "main") {
            ContentView()
                .environment(model)
                .themed()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
                .frame(minWidth: 760, minHeight: 480)
        }
        .modelContainer(model.container)
        .defaultSize(width: 1100, height: 720)
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
            ToolbarCommands()
            CommandGroup(replacing: .newItem) {
                Button("Add Media…") { model.wantsAddMedia = true }
                    .keyboardShortcut("o")
                Button("Convert") { model.convert() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(model.sources.isEmpty)
            }
            CommandGroup(after: .sidebar) {
                Divider()
                Button("Convert") { model.goTo(.convert) }
                    .keyboardShortcut("1")
                Button("Queue") { model.goTo(.queue) }
                    .keyboardShortcut("2")
                Button("Presets") { model.goTo(.presets) }
                    .keyboardShortcut("3")
            }
            CommandGroup(replacing: .help) {
                Button("Show Log") { model.showLog() }
                Button("Show Data Folder") {
                    let folder = URL.applicationSupportDirectory.appending(path: "WaveProof")
                    NSWorkspace.shared.open(folder)
                }
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .themed()
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Started from a terminal, the process is not a foreground app yet.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// The self-test's result becomes the exit code, after a normal quit.
    func applicationWillTerminate(_ notification: Notification) {
        if SelfTest.requested { exit(SelfTest.exitCode) }
    }
}

/// Where the data lives: ~/Library/Application Support/WaveProof/WaveProof.store
enum Store {
    /// True when APP_STORE points somewhere else (tests, snapshots, seed data).
    static var isOverridden: Bool {
        !(ProcessInfo.processInfo.environment["APP_STORE"] ?? "").isEmpty
    }

    static var url: URL {
        if let path = ProcessInfo.processInfo.environment["APP_STORE"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        let dir = URL.applicationSupportDirectory.appending(path: "WaveProof", directoryHint: .isDirectory)
        migrateFromOpenAtmosIfNeeded(to: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "WaveProof.store")
    }

    /// Copies the pre-rename preferences over once, so the accent, output
    /// folder, and FFmpeg paths survive the rename too.
    static func migrateDefaultsIfNeeded() {
        let keys = ["appearance.accent", "output.directory", "settings.tab",
                    "confirmDelete", "ffmpeg.path", "ffprobe.path"]
        guard let old = UserDefaults(suiteName: "com.openatmos.studio"),
              keys.contains(where: { old.object(forKey: $0) != nil }) else { return }
        for key in keys where UserDefaults.standard.object(forKey: key) == nil {
            if let value = old.object(forKey: key) { UserDefaults.standard.set(value, forKey: key) }
        }
    }

    /// Moves the pre-rename OpenAtmos folder, store, and log over once, so
    /// the Queue and Presets survive the rename.
    private static func migrateFromOpenAtmosIfNeeded(to dir: URL) {
        let fm = FileManager.default
        let old = URL.applicationSupportDirectory.appending(path: "OpenAtmos", directoryHint: .isDirectory)
        guard !fm.fileExists(atPath: dir.path), fm.fileExists(atPath: old.path) else { return }
        try? fm.moveItem(at: old, to: dir)
        for suffix in ["", "-shm", "-wal"] {
            let from = dir.appending(path: "OpenAtmos.store\(suffix)")
            let to = dir.appending(path: "WaveProof.store\(suffix)")
            if fm.fileExists(atPath: from.path) { try? fm.moveItem(at: from, to: to) }
        }
        let oldLog = dir.appending(path: "OpenAtmos.log")
        if fm.fileExists(atPath: oldLog.path) {
            try? fm.moveItem(at: oldLog, to: dir.appending(path: "WaveProof.log"))
        }
    }

    /// True when this build is signed with a CloudKit iCloud entitlement.
    /// Ad hoc builds are not, so sync stays off and the app is local-only.
    static var cloudKitEntitled: Bool {
        guard let task = SecTaskCreateFromSelf(nil),
              let services = SecTaskCopyValueForEntitlement(
                  task, "com.apple.developer.icloud-services" as CFString, nil
              ) as? [String] else {
            return false
        }
        return services.contains("CloudKit")
    }

    static func makeContainer() -> ModelContainer {
        // With the entitlement, SwiftData syncs through CloudKit. Without it
        // (or offline, or signed out) the local store is used instead.
        if cloudKitEntitled {
            do {
                return try ModelContainer(
                    for: Job.self, Preset.self,
                    configurations: ModelConfiguration(url: url, cloudKitDatabase: .automatic)
                )
            } catch {
                Log.write("iCloud sync unavailable: \(error.localizedDescription)")
            }
        }
        do {
            return try ModelContainer(
                for: Job.self, Preset.self,
                configurations: ModelConfiguration(url: url)
            )
        } catch {
            fatalError("Could not open the database at \(url.path): \(error)")
        }
    }
}
