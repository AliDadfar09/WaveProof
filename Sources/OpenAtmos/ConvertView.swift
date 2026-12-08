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
        VStack(spacing: Space.sm) {
            DropZoneCard(isTargeted: dragActive) { importing = true }
                .padding(.horizontal, Space.md)
                .padding(.top, Space.sm)
                .dropDestination(for: URL.self) { urls, _ in
                    model.addSources(urls)
                    return true
                } isTargeted: { targeted in
                    dragActive = targeted
                }

            if !model.sources.isEmpty {
                HStack {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Spacer()
                }
                .padding(.horizontal, Space.md)
            }

            List(model.sources, selection: $model.selectedSource) { source in
                SourceRow(source: source)
                    .tag(source.id)
                    .contextMenu {
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([source.url])
                        }
                        Divider()
                        Button("Remove", role: .destructive) {
                            model.removeSources([source.id])
                        }
                        .disabled(model.isConverting)
                    }
            }
            .scrollContentBackground(.hidden)
            .dockScrollTracking()
            .onDeleteCommand {
                if let id = model.selectedSource, !model.isConverting {
                    model.removeSources([id])
                }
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
        .onChange(of: model.wantsAddMedia) { _, wants in
            if wants {
                importing = true
                model.wantsAddMedia = false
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

    /// "3 files · 2:36:45 · 12.5 GB" for the list's caption.
    private var subtitle: String {
        let count = model.sources.count
        let duration = model.sources.compactMap(\.duration).reduce(0, +)
        let size = model.sources.compactMap(\.size).reduce(0, +)
        var parts = ["\(count) file\(count == 1 ? "" : "s")"]
        if duration > 0 { parts.append(MediaDisplay.duration(duration)) }
        if size > 0 { parts.append(MediaDisplay.bytes(size)) }
        return parts.joined(separator: " · ")
    }
}

/// The centre stage of the Convert page: the selected media at a glance,
/// and a drop target for more.
struct ConvertStage: View {
    @Environment(AppModel.self) private var model

    private var source: MediaSummary? { model.selectedSourceSummary ?? model.sources.first }

    var body: some View {
        Group {
            if let source {
                VStack(spacing: Space.xxl) {
                    Spacer()
                    Image(systemName: source.video != nil ? "film" : "waveform")
                        .font(.system(size: 64, weight: .ultraLight))
                        .foregroundStyle(.secondary)
                    VStack(spacing: Space.xs) {
                        Text(source.url.lastPathComponent)
                            .font(.title2.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .truncationMode(.middle)
                        Text(source.url.deletingLastPathComponent().path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    HStack(spacing: Space.sm) {
                        if source.isHDR {
                            Badge("HDR")
                        } else if source.isTenBit {
                            Badge("10-bit")
                        }
                        if source.hasAtmos { Badge("Atmos") }
                        if let video = source.video, let w = video.width, let h = video.height {
                            chip("\(w)×\(h)")
                        }
                        if let codec = source.video?.codecName {
                            chip(codec.uppercased())
                        }
                        if let audio = source.audio {
                            if let layout = audio.channelLayout {
                                chip(layout)
                            } else if let channels = audio.channels {
                                chip("\(channels) ch")
                            }
                            if let codec = audio.codecName { chip(codec.uppercased()) }
                        }
                        chip(MediaDisplay.duration(source.duration))
                        chip(MediaDisplay.bytes(source.size))
                    }
                    Spacer()
                    Text("Drop media here to add it")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .padding(Space.section)
            } else {
                ContentUnavailableView {
                    Label("No Media", systemImage: "film.stack")
                } description: {
                    Text("Drop files or folders here, or press ⌘O.")
                } actions: {
                    Button("Add Files…") { model.wantsAddMedia = true }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dropDestination(for: URL.self) { urls, _ in
            model.addSources(urls)
            return true
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .monospacedDigit()
            .padding(.horizontal, Space.sm)
            .padding(.vertical, Space.xs)
            .background(.quaternary.opacity(0.5), in: Capsule())
    }
}

/// The always-visible drop target at the top of the Convert page.
struct DropZoneCard: View {
    let isTargeted: Bool
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var highlighted: Bool { isTargeted || hovered }
    private let shape = RoundedRectangle(cornerRadius: 8)

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.md) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(highlighted ? Palette.accentText : Color.secondary)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Drop media here")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("Files or folders · MKV · MP4 · WAV · FLAC · AC-3")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: Space.sm)
                Text("⌘O")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(highlighted ? 0.4 : 0.25), in: shape)
            .overlay(
                shape.strokeBorder(
                    isTargeted ? Color.accentColor
                        : highlighted ? Palette.accent.opacity(0.7) : Color.secondary.opacity(0.35),
                    style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: [6, 4])
                )
            )
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .pointerStyle(.link)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hovered)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isTargeted)
        .help("Add media files or a folder (⌘O)")
    }
}

/// One media row: the file name, its technical summary, and HDR badges.
struct SourceRow: View {
    let source: MediaSummary

    var body: some View {
        HStack(spacing: Space.sm) {
            Image(systemName: source.video != nil ? "film" : "waveform")
                .foregroundStyle(.secondary)
                .frame(width: 16)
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
                    if source.hasAtmos {
                        Badge("Atmos")
                    }
                }
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .monospacedDigit()
            }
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

    /// The selected source, or the first one when nothing is selected (a
    /// fresh launch, or a selection that went away with its file).
    private var source: MediaSummary? {
        model.selectedSourceSummary ?? model.sources.first
    }

    var body: some View {
        @Bindable var model = model
        if let source {
            VStack(spacing: 0) {
                header(for: source)
                Form {
                    OutputSection(model: model, source: source)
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
                .scrollContentBackground(.hidden)
            }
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
            ContentUnavailableView {
                Label("No Media Yet", systemImage: "film.stack")
            } description: {
                Text("Add a file and its streams, plan, and output settings appear here.")
            } actions: {
                Button("Add Files…") { model.wantsAddMedia = true }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The file's identity at the top of the inspector.
    private func header(for source: MediaSummary) -> some View {
        HStack(spacing: Space.md) {
            Image(systemName: source.video != nil ? "film" : "waveform")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Palette.accentText)
                .frame(width: 40, height: 40)
                .background(
                    Palette.accent.opacity(0.14),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Space.xs) {
                    Text(source.url.lastPathComponent)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if source.isHDR {
                        Badge("HDR")
                    } else if source.isTenBit {
                        Badge("10-bit")
                    }
                    if source.hasAtmos {
                        Badge("Atmos")
                    }
                }
                Text(source.url.deletingLastPathComponent().path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.lg)
        .padding(.vertical, Space.md)
        .overlay(alignment: .bottom) { Divider() }
    }
}

/// The format picker and the Convert button for the selected source.
struct OutputSection: View {
    @Bindable var model: AppModel
    let source: MediaSummary
    @State private var choosingFolder = false
    @State private var savingPreset = false
    @State private var presetName = ""

    var body: some View {
        Section("Output") {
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

                    Picker("Loudness", selection: $model.settings.loudness) {
                        Text("Off").tag("off")
                        Text("−14 LUFS · streaming").tag("-14")
                        Text("−16 LUFS · podcast").tag("-16")
                        Text("−18 LUFS").tag("-18")
                        Text("−23 LUFS · broadcast").tag("-23")
                    }

                    HStack(spacing: Space.sm) {
                        if let reading = model.loudnessReadings[source.id] {
                            Text(String(
                                format: "Source: %.1f LUFS · TP %.1f dB",
                                reading.integrated, reading.truePeak
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        } else if model.measuringLoudness.contains(source.id) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Measuring…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Button("Measure Source Loudness") {
                                model.measureLoudness(of: source)
                            }
                            .controlSize(.small)
                            .help("Measure this source's loudness without converting it")
                        }
                    }
                }

                if let plan, !plan.requiredTransforms.isEmpty || !plan.warnings.isEmpty || estimate != nil {
                    VStack(alignment: .leading, spacing: Space.xs) {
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
                        if let estimate {
                            Label("About \(MediaDisplay.bytes(estimate))", systemImage: "scalemass")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(Space.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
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

            LabeledContent("Save to") {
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

            Picker("If a file exists", selection: $model.existingPolicy) {
                ForEach(ExistingPolicy.allCases) { policy in
                    Text(policy.title).tag(policy)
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
            .controlSize(.small)
            .disabled(model.selectedProfile == nil)
            .help(model.selectedProfile == nil
                  ? "Pick a format first"
                  : "Save the current format and settings as a preset")
            .alert("Save Preset", isPresented: $savingPreset) {
                TextField("Name", text: $presetName)
                Button("Save") { model.savePreset(named: presetName) }
                    .disabled(presetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("An existing preset with the same name is replaced.")
            }

            if let lastOutput = model.lastOutput {
                Button("Show Output in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([lastOutput])
                }
                .controlSize(.small)
                .help("Reveal the last converted file in Finder")
            }
        }
    }

    /// What the selected file really contains, for the plan.
    private var facts: SourceFacts {
        source.sourceFacts
    }

    /// The disclosed changes and warnings for the current format.
    private var plan: TranscodePlan? {
        guard let profile = model.selectedProfile else { return nil }
        return Transcode.plan(profile: profile, settings: model.settings, facts: facts)
    }

    /// The output size, when it can be known before encoding.
    private var estimate: Int? {
        guard let profile = model.selectedProfile else { return nil }
        return Transcode.estimatedSize(
            profile: profile, settings: model.settings, facts: facts,
            duration: source.duration, sourceSize: source.size
        )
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

/// The warning the transport button shows before it converts: a downmix or
/// an Atmos loss always needs an explicit yes.
struct ConvertPrompt {
    var needsConfirmation = false
    var title = ""
    var message = ""

    init(plan: TranscodePlan?, profile: TargetProfile?, source: MediaSummary?) {
        guard let source else { return }
        let downmix = plan?.needsDownmixConfirmation ?? false
        let atmos = profile.map { profile in
            source.hasAtmos && profile.audioCodec != nil && profile.audioCodec != "copy"
        } ?? false
        needsConfirmation = downmix || atmos

        var parts: [String] = []
        if downmix {
            let channels = plan?.channels ?? 0
            title = atmos ? "Downmix and lose Atmos?" : "Downmix to \(channels) channels?"
            parts.append(
                "The source has \(source.audio?.channels ?? 0) channels; the chosen format keeps \(channels)."
            )
        }
        if atmos {
            if !downmix { title = "Atmos will be lost. Convert anyway?" }
            parts.append(
                "The source carries Atmos, which \(profile?.label ?? "this format") cannot keep."
            )
        }
        message = parts.joined(separator: " ")
    }
}
