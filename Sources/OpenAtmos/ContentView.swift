import AppKit
import OpenAtmosKit
import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        NavigationSplitView {
            sidebar
        } content: {
            Group {
                switch model.sidebar ?? .convert {
                case .convert: ConvertList()
                case .queue: JobList(page: .queue)
                case .presets: PresetList()
                }
            }
            .navigationSplitViewColumnWidth(min: 260, ideal: 320)
        } detail: {
            switch model.sidebar ?? .convert {
            case .convert: SourceDetail()
            case .queue: JobDetail()
            case .presets: PresetDetail()
            }
        }
        .task {
            BridgeServer.model = model
            SeedData.insertIfRequested(into: model)
            SelfTest.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
        .sheet(
            isPresented: Binding(
                get: { model.logText != nil },
                set: { if !$0 { model.logText = nil } }
            )
        ) {
            LogSheet(text: model.logText ?? "")
        }
        .onOpenURL { url in
            model.handle(url)
        }
    }

    private var sidebar: some View {
        @Bindable var model = model
        return VStack(spacing: 0) {
            brandHeader
            List(SidebarPage.allCases, selection: $model.sidebar) { page in
                Label(page.title, systemImage: page.symbol)
                    .tag(page)
            }
        }
        .navigationSplitViewColumnWidth(min: 180, ideal: 212)
    }

    /// The app mark at the top of the sidebar, so the column says whose it is.
    private var brandHeader: some View {
        HStack(spacing: Space.sm) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text("OpenAtmos")
                    .font(.headline)
                Text("STUDIO")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .tracking(1.4)
            }
            Spacer()
        }
        .padding(.horizontal, Space.md)
        .padding(.top, Space.sm)
        .padding(.bottom, Space.xs)
    }
}

/// The Queue: every conversion this app has run, newest first.
struct JobList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query(sort: \Job.createdAt, order: .reverse) private var jobs: [Job]
    let page: SidebarPage

    var body: some View {
        @Bindable var model = model
        List(jobs, selection: $model.selection) { job in
            JobRow(job: job)
                .tag(job.id)
                .contextMenu {
                    if job.state == .failed {
                        Button("Retry Failed") { model.retry(job) }
                    }
                    Button("Convert Again") { model.convertAgain(job) }
                    Button("Show in Finder") { reveal(job) }
                        .disabled(job.outputPath == nil)
                    Divider()
                    Button("Delete", role: .destructive) { context.delete(job) }
                }
        }
        .overlay {
            if jobs.isEmpty {
                ContentUnavailableView {
                    Label("No Conversions Yet", systemImage: page.symbol)
                } description: {
                    Text("Jobs you convert appear here.")
                } actions: {
                    Button("Open Convert") { model.goTo(.convert) }
                }
            }
        }
        .navigationTitle(page.title)
        .toolbar {
            ToolbarItemGroup {
                Button("Retry Failed", systemImage: "arrow.clockwise") {
                    if let job = selectedJob { model.retry(job) }
                }
                .disabled(selectedJob?.state != .failed)
                .help("Run the selected failed job again")

                Button("Convert Again", systemImage: "arrow.uturn.backward") {
                    if let job = selectedJob { model.convertAgain(job) }
                }
                .disabled(selectedJob == nil)
                .help("Send the selected job's source back to Convert")

                Button("Show in Finder", systemImage: "folder") {
                    if let job = selectedJob { reveal(job) }
                }
                .disabled(selectedJob?.outputPath == nil)
                .help("Show the output file in Finder")
            }
        }
    }

    private var selectedJob: Job? {
        jobs.first { $0.id == model.selection }
    }

    private func reveal(_ job: Job) {
        guard let output = job.outputPath else { return }
        let url = URL(fileURLWithPath: output)
        if FileManager.default.fileExists(atPath: output) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else if FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path) {
            NSWorkspace.shared.open(url.deletingLastPathComponent())
        }
    }
}

/// One job in the list: what it was, where it went, how far along, how long.
struct JobRow: View {
    let job: Job

    var body: some View {
        HStack(spacing: Space.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(job.title)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: Space.sm)
            if job.state == .running || job.state == .queued {
                ProgressView(value: job.progress)
                    .frame(width: 60)
                Text("\(Int(job.progress * 100))%")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .frame(width: 32, alignment: .trailing)
            }
            Text(job.state.title)
                .font(.caption.weight(.medium))
                .foregroundStyle(stateColor)
                .padding(.horizontal, Space.sm)
                .padding(.vertical, 2)
                .background(stateColor.opacity(0.14), in: Capsule())
                .frame(width: 84, alignment: .trailing)
                .help(job.errorMessage ?? job.state.title)
            Text(MediaDisplay.duration(job.durationSeconds))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 48, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }

    private var detail: String {
        var parts: [String] = []
        if let codec = job.codec, let profile = Profiles.byID(codec) {
            parts.append(profile.label)
        }
        if let output = job.outputPath {
            parts.append(URL(fileURLWithPath: output).lastPathComponent)
        }
        return parts.joined(separator: " · ")
    }

    private var stateColor: Color {
        switch job.state {
        case .completed: .green
        case .failed: .red
        case .running: .accentColor
        case .queued, .cancelled: .secondary
        }
    }
}

/// Everything recorded about one job.
struct JobDetail: View {
    @Environment(AppModel.self) private var model
    @Query private var jobs: [Job]

    var body: some View {
        if let job = jobs.first(where: { $0.id == model.selection }) {
            Form {
                Section("Job") {
                    LabeledContent("Source", value: job.title)
                    if let codec = job.codec, let profile = Profiles.byID(codec) {
                        LabeledContent("Format", value: profile.label)
                    }
                    LabeledContent("Status", value: job.state.title)
                    if !job.state.isFinished {
                        LabeledContent("Progress") {
                            ProgressView(value: job.progress)
                        }
                    }
                    LabeledContent("Time", value: MediaDisplay.duration(job.durationSeconds))
                    LabeledContent(
                        "Started",
                        value: job.createdAt.formatted(date: .abbreviated, time: .shortened)
                    )
                }
                if let output = job.outputPath {
                    Section("Output") {
                        LabeledContent("File", value: URL(fileURLWithPath: output).lastPathComponent)
                        LabeledContent("Folder", value: URL(fileURLWithPath: output).deletingLastPathComponent().path)
                    }
                }
                if let error = job.errorMessage {
                    Section("Error") {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                if let qc = job.qcReport {
                    Section("QC") {
                        Text(qc)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
            .formStyle(.grouped)
        } else {
            ContentUnavailableView("No Selection", systemImage: "sidebar.right")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// One row on the Presets page: a built-in recipe or a saved preset.
struct PresetEntry: Identifiable {
    let name: String
    let profileID: String
    let summary: String
    let settings: TranscodeSettings
    let isBuiltin: Bool
    let stored: Preset?

    var id: String { name }
}

/// Combines the built-in recipes with the saved ones, built-ins first.
@MainActor
private func presetEntries(_ stored: [Preset]) -> [PresetEntry] {
    BuiltinPresets.all.map {
        PresetEntry(name: $0.name, profileID: $0.profileID, summary: $0.summary,
                    settings: $0.settings, isBuiltin: true, stored: nil)
    } + stored.map {
        PresetEntry(name: $0.name, profileID: $0.profileID, summary: $0.summary,
                    settings: $0.settings, isBuiltin: false, stored: $0)
    }
}

struct PresetList: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Preset.createdAt) private var presets: [Preset]

    var body: some View {
        @Bindable var model = model
        List(presetEntries(presets), selection: $model.selectedPreset) { entry in
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Space.sm) {
                    Text(entry.name)
                        .lineLimit(1)
                    Spacer(minLength: Space.xs)
                    Text(entry.isBuiltin ? "Built-in" : "Saved")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(entry.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.vertical, 2)
            .tag(entry.id)
        }
        .navigationTitle("Presets")
    }
}

struct PresetDetail: View {
    @Environment(AppModel.self) private var model
    @Query private var presets: [Preset]
    @State private var confirmingDelete = false

    private var entry: PresetEntry? {
        presetEntries(presets).first { $0.name == model.selectedPreset }
    }

    var body: some View {
        if let entry {
            Form {
                Section("Preset") {
                    LabeledContent("Name", value: entry.name)
                    LabeledContent("Kind", value: entry.isBuiltin ? "Built-in" : "Saved")
                    LabeledContent(
                        "Format",
                        value: Profiles.byID(entry.profileID)?.label ?? entry.profileID
                    )
                    Text(entry.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Button("Use This Preset") {
                        model.applyPreset(
                            name: entry.name,
                            profileID: entry.profileID,
                            settings: entry.settings
                        )
                    }
                    .buttonStyle(.borderedProminent)

                    if let stored = entry.stored {
                        Button("Delete", role: .destructive) {
                            confirmingDelete = true
                        }
                        .confirmationDialog(
                            "Delete “\(entry.name)”?",
                            isPresented: $confirmingDelete
                        ) {
                            Button("Delete", role: .destructive) {
                                model.deletePreset(stored)
                            }
                        } message: {
                            Text("The preset is removed. Converted files are not touched.")
                        }
                    }
                }
            }
            .formStyle(.grouped)
        } else {
            ContentUnavailableView("No Selection", systemImage: "sidebar.right")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// The log, read-only, from Help > Show Log.
struct LogSheet: View {
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Text("Log")
                .font(.headline)
            ScrollView {
                Text(text)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Space.xl)
        .frame(width: 640, height: 420)
    }
}
