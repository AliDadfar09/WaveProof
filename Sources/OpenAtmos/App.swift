import AppKit
import Security
import SwiftData
import SwiftUI

// OpenAtmos
//   OpenAtmos                      the app
//   APP_STORE=<file> OpenAtmos     use another database (tests, experiments)
//   APP_SNAPSHOT=<dir> OpenAtmos   save a PNG of every sidebar page and Settings tab in light and dark mode, then quit
//   APP_SEED=1 OpenAtmos           fill an empty /tmp store with sample jobs (tools/snap.sh)
//   OpenAtmos --selftest           run the self-test on a /tmp store and quit with 0 or 1 (tools/selftest.sh)
//   APP_ACCENT=<id> OpenAtmos      run with another accent from Theme.all (UI/Theme.swift)
//   APP_GRID=1 OpenAtmos           draw the 8 pt grid and the layout probes over the window

@main
struct OpenAtmosApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel

    init() {
        // The binary is also a CLI and an MCP server: answer before any
        // window or database connection is created.
        if CLI.wantsToRun {
            CLI.run()
            exit(0)
        }
        BridgeServer.install()
        _model = State(initialValue: AppModel(container: Store.makeContainer()))
    }

    var body: some Scene {
        Window("OpenAtmos", id: "main") {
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
                    let folder = URL.applicationSupportDirectory.appending(path: "OpenAtmos")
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

/// Where the data lives: ~/Library/Application Support/OpenAtmos/OpenAtmos.store
enum Store {
    /// True when APP_STORE points somewhere else (tests, snapshots, seed data).
    static var isOverridden: Bool {
        !(ProcessInfo.processInfo.environment["APP_STORE"] ?? "").isEmpty
    }

    static var url: URL {
        if let path = ProcessInfo.processInfo.environment["APP_STORE"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        let dir = URL.applicationSupportDirectory.appending(path: "OpenAtmos", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "OpenAtmos.store")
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
