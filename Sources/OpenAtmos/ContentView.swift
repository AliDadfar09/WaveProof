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

struct JobList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query(sort: \Job.createdAt, order: .reverse) private var jobs: [Job]
    let page: SidebarPage

    var body: some View {
        @Bindable var model = model
        List(jobs, selection: $model.selection) { job in
            Label(job.title, systemImage: "film")
                .tag(job.id)
                .contextMenu {
                    Button("Delete", role: .destructive) { context.delete(job) }
                }
        }
        .overlay {
            if jobs.isEmpty {
                ContentUnavailableView(
                    "No Jobs",
                    systemImage: page.symbol,
                    description: Text("Press Command-N to add one.")
                )
            }
        }
        .navigationTitle(page.title)
        .toolbar {
            ToolbarItem {
                Button("New Job", systemImage: "plus") { model.addJob() }
                    .help("Add a job (Command-N)")
            }
        }
    }
}

struct JobDetail: View {
    @Environment(AppModel.self) private var model
    @Query private var jobs: [Job]

    var body: some View {
        if let job = jobs.first(where: { $0.id == model.selection }) {
            @Bindable var job = job
            Form {
                TextField("Title", text: $job.title)
                TextField("Notes", text: $job.notes, axis: .vertical)
                    .lineLimit(4...)
            }
            .formStyle(.grouped)
        } else {
            ContentUnavailableView("No Selection", systemImage: "sidebar.right")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
