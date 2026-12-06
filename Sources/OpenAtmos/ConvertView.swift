import AppKit
import OpenAtmosKit
import SwiftUI
import UniformTypeIdentifiers

/// The Convert page: media added here is analyzed with FFprobe and listed
/// with what the file really contains.
struct ConvertList: View {
    @Environment(AppModel.self) private var model
    @State private var importing = false
    @State private var dragActive = false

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
        .overlay(alignment: .bottom) {
            if dragActive {
                Label("Drop to add media", systemImage: "plus.circle.fill")
                    .padding(.horizontal, Space.md)
                    .padding(.vertical, Space.sm)
                    .background(.regularMaterial, in: Capsule())
                    .padding(Space.md)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.addSources(urls)
            return true
        } isTargeted: { targeted in
            dragActive = targeted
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
        .onChange(of: model.wantsAddMedia) { _, wants in
            if wants {
                importing = true
                model.wantsAddMedia = false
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

/// The selected source's streams, as FFprobe reported them, plus the output
/// format and the conversion controls.
struct SourceDetail: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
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
                OutputSection(model: model, source: source)
            }
            .formStyle(.grouped)
            .alert(
                "Conversion Failed",
                isPresented: Binding(
                    get: { model.conversionError != nil },
                    set: { if !$0 { model.conversionError = nil } }
                )
            ) {
                Button("OK") { model.conversionError = nil }
            } message: {
                Text(model.conversionError ?? "")
            }
        } else {
            ContentUnavailableView("No Selection", systemImage: "sidebar.right")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// The format picker and the Convert button for the selected source.
struct OutputSection: View {
    @Bindable var model: AppModel
    let source: MediaSummary
    @State private var choosingFolder = false
    @State private var savingPreset = false
    @State private var presetName = ""
    @State private var confirmingDownmix = false

    var body: some View {
        Section("Output") {
            LabeledContent("Save to") {
                HStack(spacing: Space.sm) {
                    Text(model.outputDirectory?.path ?? "Next to each source file")
                        .foregroundStyle(model.outputDirectory == nil ? .secondary : .primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Button("Choose…") { choosingFolder = true }
                    if model.outputDirectory != nil {
                        Button("Reset") { model.outputDirectory = nil }
                    }
                }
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

            Toggle("Keep folder structure", isOn: $model.mirrorFolders)
                .toggleStyle(.checkbox)
                .disabled(model.outputDirectory == nil)
                .help("Mirror each source's folder under the destination")

            Picker("Format", selection: $model.selectedProfileID) {
                ForEach(MediaCategory.allCases, id: \.self) { category in
                    let items = model.availableProfiles.filter { $0.category == category }
                    if !items.isEmpty {
                        Section(category.rawValue) {
                            ForEach(items) { profile in
                                Text("\(profile.label) — \(profile.subtitle)")
                                    .tag(profile.id)
                            }
                        }
                    }
                }
            }

            if let profile = model.selectedProfile {
                if profile.usesQuality {
                    LabeledContent("Quality") {
                        HStack(spacing: Space.sm) {
                            Slider(
                                value: Binding(
                                    get: { Double(model.settings.quality) },
                                    set: { model.settings.quality = Int($0) }
                                ),
                                in: 0...100
                            )
                            Text("CRF \(Transcode.crf(quality: model.settings.quality))")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 56, alignment: .trailing)
                        }
                    }
                }

                if profile.audioCodec != nil && !profile.isRemux {
                    Picker("Channels", selection: $model.settings.channels) {
                        ForEach(ChannelTarget.allCases) { target in
                            Text(target.title).tag(target)
                        }
                    }
                }

                if let plan {
                    ForEach(plan.requiredTransforms, id: \.self) { line in
                        Label(line, systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(plan.warnings, id: \.self) { line in
                        Label(line, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                if let problem = compatibilityProblem {
                    Label(problem, systemImage: "xmark.octagon")
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Text(profile.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Picker("If a file exists", selection: $model.existingPolicy) {
                ForEach(ExistingPolicy.allCases) { policy in
                    Text(policy.title).tag(policy)
                }
            }

            HStack(spacing: Space.sm) {
                Button(convertTitle) {
                    if plan?.needsDownmixConfirmation == true {
                        confirmingDownmix = true
                    } else {
                        model.convert()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    model.isConverting || model.selectedProfile == nil
                        || model.sources.isEmpty || compatibilityProblem != nil
                )
                .confirmationDialog(
                    "Downmix to \(plan?.channels ?? 0) channels?",
                    isPresented: $confirmingDownmix
                ) {
                    Button("Downmix and Convert") { model.convert(confirmDownmix: true) }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text(
                        "The source has \(source.audio?.channels ?? 0) channels. "
                            + "The chosen format keeps \(plan?.channels ?? 0)."
                    )
                }
                if model.isConverting {
                    Button("Cancel") { model.cancelConversion() }
                }
            }

            if model.isConverting || !model.conversionStatus.isEmpty {
                ProgressView(value: model.conversionProgress)
                Text(model.conversionStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Button("Save as Preset…") {
                presetName = ""
                savingPreset = true
            }
            .disabled(model.selectedProfile == nil)
            .alert("Save Preset", isPresented: $savingPreset) {
                TextField("Name", text: $presetName)
                Button("Save") { model.savePreset(named: presetName) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("An existing preset with the same name is replaced.")
            }

            if let lastOutput = model.lastOutput {
                Button("Show Output in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([lastOutput])
                }
            }
        }
    }

    private var convertTitle: String {
        let count = model.sources.count
        return count > 1 ? "Convert \(count) Files" : "Convert"
    }

    /// What the selected file really contains, for the plan.
    private var facts: SourceFacts {
        SourceFacts(
            hasVideo: source.video != nil,
            hasAudio: source.audio != nil,
            hasSubtitles: source.streams.contains { $0.codecType == "subtitle" },
            audioChannels: source.audio?.channels,
            audioSampleRate: source.audioSampleRate,
            hasAtmos: source.hasAtmos
        )
    }

    /// The disclosed changes and warnings for the current format.
    private var plan: TranscodePlan? {
        guard let profile = model.selectedProfile else { return nil }
        return Transcode.plan(profile: profile, settings: model.settings, facts: facts)
    }

    /// Why this source cannot feed the chosen format, if it cannot.
    private var compatibilityProblem: String? {
        guard let profile = model.selectedProfile else { return nil }
        if profile.isVideo && source.video == nil {
            return "This source has no video stream. Choose an audio format."
        }
        if profile.audioCodec != nil && source.audio == nil {
            return "This source has no audio stream to convert."
        }
        return nil
    }
}
