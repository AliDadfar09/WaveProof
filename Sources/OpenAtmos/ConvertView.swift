import OpenAtmosKit
import SwiftUI
import UniformTypeIdentifiers

/// The Convert page: media added here is analyzed with FFprobe and listed
/// with what the file really contains.
struct ConvertList: View {
    @Environment(AppModel.self) private var model
    @State private var importing = false

    var body: some View {
        @Bindable var model = model
        List(model.sources, selection: $model.selectedSource) { source in
            SourceRow(source: source)
                .tag(source.id)
        }
        .overlay {
            if model.sources.isEmpty {
                ContentUnavailableView {
                    Label("No Media Yet", systemImage: "film.stack")
                } description: {
                    Text("Drop files or a folder here, or press ⌘O.")
                } actions: {
                    Button("Add Files…") { importing = true }
                }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.addSources(urls)
            return true
        }
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                model.addSources(urls)
            }
        }
        .navigationTitle("Convert")
        .toolbar {
            ToolbarItem {
                Button("Add Files…", systemImage: "plus") { importing = true }
                    .help("Add media files or a folder (⌘O)")
            }
        }
        .alert(
            "Some Files Could Not Be Read",
            isPresented: Binding(
                get: { !model.probeFailures.isEmpty },
                set: { if !$0 { model.probeFailures = [] } }
            )
        ) {
            Button("OK") { model.probeFailures = [] }
        } message: {
            Text(model.probeFailures.joined(separator: "\n"))
        }
    }
}

/// One media row: the file name, its technical summary, and HDR badges.
struct SourceRow: View {
    let source: MediaSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Space.xs) {
                Text(source.url.lastPathComponent)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if source.isHDR {
                    Badge("HDR")
                } else if source.isTenBit {
                    Badge("10-bit")
                }
            }
            Text(summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .monospacedDigit()
        }
        .padding(.vertical, 2)
    }

    private var summary: String {
        var parts: [String] = []
        if let video = source.video {
            if let width = video.width, let height = video.height {
                parts.append("\(width)×\(height)")
            }
            if let codec = video.codecName { parts.append(codec.uppercased()) }
        }
        if let audio = source.audio {
            if let layout = audio.channelLayout {
                parts.append(layout)
            } else if let channels = audio.channels {
                parts.append("\(channels) ch")
            }
            if let codec = audio.codecName { parts.append(codec.uppercased()) }
        }
        parts.append(MediaDisplay.duration(source.duration))
        parts.append(MediaDisplay.bytes(source.size))
        return parts.joined(separator: " · ")
    }
}

/// Small capsule for "HDR" and "10-bit".
struct Badge: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, Space.xs)
            .padding(.vertical, 2)
            .background(.quaternary, in: Capsule())
    }
}

/// The selected source's streams, as FFprobe reported them.
struct SourceDetail: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let source = model.sources.first(where: { $0.id == model.selectedSource }) {
            Form {
                Section("Source") {
                    LabeledContent("File", value: source.url.lastPathComponent)
                    LabeledContent("Duration", value: MediaDisplay.duration(source.duration))
                    LabeledContent("Size", value: MediaDisplay.bytes(source.size))
                }
                if let video = source.video {
                    Section("Video") {
                        LabeledContent("Codec", value: (video.codecName ?? "unknown").uppercased())
                        if let width = video.width, let height = video.height {
                            LabeledContent("Resolution", value: "\(width)×\(height)")
                        }
                        if let rate = video.avgFrameRate {
                            LabeledContent("Frame Rate", value: rate)
                        }
                        if let fmt = video.pixFmt {
                            LabeledContent("Pixel Format", value: fmt)
                        }
                    }
                }
                if let audio = source.audio {
                    Section("Audio") {
                        LabeledContent("Codec", value: (audio.codecName ?? "unknown").uppercased())
                        if let layout = audio.channelLayout {
                            LabeledContent("Layout", value: layout)
                        } else if let channels = audio.channels {
                            LabeledContent("Channels", value: "\(channels)")
                        }
                        if let rate = audio.sampleRate {
                            LabeledContent("Sample Rate", value: "\(rate) Hz")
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
