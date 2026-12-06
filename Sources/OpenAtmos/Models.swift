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
}
