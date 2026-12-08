import AppKit
import OpenAtmosKit
import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirming = false

    var body: some View {
        VStack(spacing: 0) {
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Room for the floating dock, so the last row never hides under it.
                .padding(.bottom, Space.section * 3)
        }
        .navigationTitle(current.title)
        .navigationSubtitle(subtitle(for: current))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if current == .convert {
                    Button {
                        model.wantsAddMedia = true
                    } label: {
                        Label("Add Media", systemImage: "plus")
                    }
                    .help("Add media files or a folder (⌘O)")
                }
            }
        }
        .overlay(alignment: .bottom) {
            dock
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
        .confirmationDialog(prompt.title, isPresented: $confirming) {
            Button("Convert Anyway") {
                model.convert(confirmDownmix: true, confirmAudioLoss: true)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(prompt.message)
        }
    }

    // MARK: - Shell

    /// The page the dock is showing.
    private var current: SidebarPage { model.sidebar ?? .convert }

    private func subtitle(for page: SidebarPage) -> String {
        switch page {
        case .convert: "Add media, pick a format, convert."
        case .queue: "Every conversion, newest first."
        case .presets: "Formats and settings you reuse."
        }
    }

    @ViewBuilder
    private var page: some View {
        switch current {
        case .convert:
            HStack(spacing: 0) {
                ConvertList()
                    .frame(minWidth: 260, idealWidth: 300, maxWidth: 340)
                    .floatingPanel([.top, .bottom, .leading])
                ConvertStage()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                SourceDetail()
                    .frame(minWidth: 340, idealWidth: 380, maxWidth: 420)
                    .floatingPanel([.top, .bottom, .trailing])
            }
        case .queue:
            HStack(spacing: 0) {
                JobList(page: .queue)
                Divider()
                JobDetail()
                    .frame(width: 420)
            }
        case .presets:
            HStack(spacing: 0) {
                PresetList()
                Divider()
                PresetDetail()
                    .frame(width: 460)
            }
        }
    }

    // MARK: - Dock

    /// The transport deck: one floating Liquid Glass bar holding the pages,
    /// the Convert action, and the app's utilities.
    private var dock: some View {
        HStack(spacing: Space.xs) {
            GlassTabBar(
                selection: Binding(
                    get: { model.sidebar ?? .convert },
                    set: { model.sidebar = $0 }
                ),
                minimized: DockScroll.shared.minimized
            )
            .frame(maxWidth: 340)
            Rectangle()
                .fill(Color(nsColor: .separatorColor))
                .frame(width: 1, height: 28)
            convertButton
            DockIconButton(symbol: "gearshape", help: "Settings (⌘,)") { openSettings() }
            DockIconButton(symbol: "doc.text.magnifyingglass", help: "Show Log") { model.showLog() }
        }
        .padding(Space.xs)
        .glassEffect(.regular, in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 24, y: 10)
        .padding(.bottom, Space.lg)
    }

    /// The amber transport button: convert, or stop while converting.
    private var convertButton: some View {
        Button {
            if model.isConverting {
                model.cancelConversion()
            } else if prompt.needsConfirmation {
                confirming = true
            } else {
                model.convert()
            }
        } label: {
            Image(systemName: model.isConverting ? "stop.fill" : "play.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Palette.onSignal)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .symbolEffect(.bounce, value: reduceMotion ? false : model.isConverting)
                .frame(width: 44, height: 44)
                .background(Palette.signal, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(
            !model.isConverting && (model.sources.isEmpty || model.selectedProfile == nil)
        )
        .help(model.isConverting ? "Cancel the conversion" : "Convert the media in the list")
        .accessibilityLabel(model.isConverting ? "Stop conversion" : "Convert media")
        .sensoryFeedback(.impact(weight: .medium), trigger: model.isConverting)
        .sensoryFeedback(.success, trigger: model.lastOutput)
        .sensoryFeedback(.error, trigger: model.conversionError) { _, new in new != nil }
    }

    /// What the transport button will warn about before converting.
    private var prompt: ConvertPrompt {
        let source = model.selectedSourceSummary
        let profile = model.selectedProfile
        let plan = source.flatMap { source in
            profile.map { profile in
                Transcode.plan(profile: profile, settings: model.settings, facts: source.sourceFacts)
            }
        }
        return ConvertPrompt(plan: plan, profile: profile, source: source)
    }
}

/// The Queue: every conversion this app has run, newest first.
struct JobList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query(sort: \Job.createdAt, order: .reverse) private var jobs: [Job]
    let page: SidebarPage
    @AppStorage("confirmDelete") private var confirmDelete = true
    @State private var pendingDelete: Job?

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
                    Button("Show in Finder") { revealInFinder(job) }
                        .disabled(job.outputPath == nil)
                    Divider()
                    Button("Delete", role: .destructive) { requestDelete(job) }
                }
        }
        .dockScrollTracking()
        .onDeleteCommand {
            if let job = selectedJob { requestDelete(job) }
        }
        .confirmationDialog(
            "Delete “\(pendingDelete?.title ?? "")”?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            )
        ) {
            Button("Delete", role: .destructive) {
                if let job = pendingDelete { delete(job) }
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("The job is removed from the Queue. Converted files are not touched.")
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
    }

    private var selectedJob: Job? {
        jobs.first { $0.id == model.selection }
    }

    private func requestDelete(_ job: Job) {
        if confirmDelete { pendingDelete = job } else { delete(job) }
    }

    private func delete(_ job: Job) {
        if model.selection == job.id { model.selection = nil }
        context.delete(job)
        pendingDelete = nil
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
                Section("Actions") {
                    Button("Retry Failed") { model.retry(job) }
                        .disabled(job.state != .failed)
                    Button("Convert Again") { model.convertAgain(job) }
                    Button("Show in Finder") { revealInFinder(job) }
                        .disabled(job.outputPath == nil)
                }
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
    @State private var pendingDelete: Preset?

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
            .contextMenu {
                Button("Use This Preset") {
                    model.applyPreset(
                        name: entry.name,
                        profileID: entry.profileID,
                        settings: entry.settings
                    )
                }
                if let stored = entry.stored {
                    Divider()
                    Button("Delete", role: .destructive) { pendingDelete = stored }
                }
            }
        }
        .dockScrollTracking()
        .onDeleteCommand {
            if let stored = presetEntries(presets)
                .first(where: { $0.name == model.selectedPreset })?.stored {
                pendingDelete = stored
            }
        }
        .confirmationDialog(
            "Delete “\(pendingDelete?.name ?? "")”?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            )
        ) {
            Button("Delete", role: .destructive) {
                if let preset = pendingDelete { model.deletePreset(preset) }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("The preset is removed. Converted files are not touched.")
        }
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
                    .help("Apply this preset's format and settings to the Convert page")

                    if let stored = entry.stored {
                        Button("Delete", role: .destructive) {
                            confirmingDelete = true
                        }
                        .help("Delete this saved preset")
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

/// Selects the job's output in Finder, or opens its folder when it is gone.
func revealInFinder(_ job: Job) {
    guard let output = job.outputPath else { return }
    let url = URL(fileURLWithPath: output)
    if FileManager.default.fileExists(atPath: output) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    } else if FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path) {
        NSWorkspace.shared.open(url.deletingLastPathComponent())
    }
}
