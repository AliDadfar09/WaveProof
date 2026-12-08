import SwiftUI

/// The Settings window (Command-Comma). One tab per topic, at most about
/// six. Each tab is a grouped Form that sizes to its content, so the
/// window grows to fit and shows no scroll bar it does not need.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.settingsTab) {
            ForEach(SettingsTab.allCases) { tab in
                page(tab)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
        .noInitialFocus()
    }

    @ViewBuilder
    private func page(_ tab: SettingsTab) -> some View {
        Form {
            switch tab {
            case .general: GeneralSettings()
            case .appearance: AppearanceSettings()
            }
        }
        .formStyle(.grouped)
        .fitsContent()
        .frame(width: 520)
    }
}

/// The Settings tabs. Snapshot mode walks through every case.
enum SettingsTab: String, CaseIterable, Identifiable {
    case general, appearance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintpalette"
        }
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage("confirmDelete") private var confirmDelete = true
    @AppStorage("ffmpeg.path") private var ffmpegPath = ""
    @AppStorage("ffprobe.path") private var ffprobePath = ""
    @State private var status = ""
    @State private var choosingFolder = false

    var body: some View {
        @Bindable var model = model
        Section("FFmpeg") {
            LabeledContent("FFmpeg") {
                TextField("Auto-detected", text: $ffmpegPath)
                    .frame(width: 260)
            }
            LabeledContent("FFprobe") {
                TextField("Auto-detected", text: $ffprobePath)
                    .frame(width: 260)
            }
            HStack {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Check Again") { check() }
                    .controlSize(.small)
                    .help("Look for FFmpeg and FFprobe again")
            }
        }
        Section("Destination") {
            LabeledContent("Output folder") {
                HStack(spacing: Space.sm) {
                    Text(model.outputDirectory?.path ?? "Next to each source file")
                        .foregroundStyle(model.outputDirectory == nil ? .secondary : .primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Button("Choose…") { choosingFolder = true }
                        .controlSize(.small)
                        .help("Choose where converted files are saved")
                    if model.outputDirectory != nil {
                        Button("Reset") { model.outputDirectory = nil }
                            .controlSize(.small)
                            .help("Save next to each source file")
                    }
                }
            }
        }
        Section("Jobs") {
            Toggle("Ask before deleting jobs", isOn: $confirmDelete)
        }
        Section("iCloud") {
            LabeledContent("Sync", value: Store.cloudKitEntitled ? "On" : "Off")
            if !Store.cloudKitEntitled {
                Text("iCloud sync needs a signed build with a CloudKit container. See docs/ICLOUD_SYNC.md.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        Section("About") {
            LabeledContent("Version", value: version)
            Text(
                "Dolby, Dolby Digital, Dolby Digital Plus, Dolby TrueHD and Dolby Atmos "
                    + "are trademarks of Dolby Laboratories. This app does not bundle or "
                    + "bypass Dolby encoders. TrueHD encoding via FFmpeg is experimental "
                    + "and not Dolby-certified."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .fileImporter(
            isPresented: $choosingFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                model.outputDirectory = url
            }
        }
        .onAppear { check() }
    }

    private func check() {
        let path = ffmpegPath.isEmpty ? (FFmpeg.ffmpegPath ?? "") : ffmpegPath
        status = path.isEmpty ? "✗ FFmpeg was not found" : FFmpeg.summary(at: path)
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
}
