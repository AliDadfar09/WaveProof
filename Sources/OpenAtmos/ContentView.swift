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
                case .queue, .presets: JobList(page: model.sidebar ?? .queue)
                }
            }
            .navigationSplitViewColumnWidth(min: 260, ideal: 320)
        } detail: {
            switch model.sidebar ?? .convert {
            case .convert: SourceDetail()
            case .queue, .presets: JobDetail()
            }
        }
        .task {
            SeedData.insertIfRequested(into: model)
            SelfTest.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }

    private var sidebar: some View {
        @Bindable var model = model
        return List(SidebarPage.allCases, selection: $model.sidebar) { page in
            Label(page.title, systemImage: page.symbol)
                .tag(page)
        }
        .navigationSplitViewColumnWidth(min: 180, ideal: 212)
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
                    Button("Delete", role: .destructive) { context.delete(job) }
                }
        }
        .overlay {
            if jobs.isEmpty {
                ContentUnavailableView(
                    "No Conversions Yet",
                    systemImage: page.symbol,
                    description: Text("Jobs you convert appear here.")
                )
            }
        }
        .navigationTitle(page.title)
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
            }
            Text(job.state.title)
                .font(.caption)
                .foregroundStyle(stateColor)
                .frame(width: 64, alignment: .trailing)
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
            }
            .formStyle(.grouped)
        } else {
            ContentUnavailableView("No Selection", systemImage: "sidebar.right")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
