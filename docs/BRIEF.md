# WaveProof

A native Mac media converter for people who care about their audio: batch-convert video and audio with FFmpeg, including Dolby Digital, Dolby Digital Plus and TrueHD targets, and keep an honest record of every job.

## Replaces

The Python WaveProof Studio (PySide6) and command-line ffmpeg one-liners for everyday conversions.

## Main jobs

1. Drop media (files or folders) and convert a batch to a chosen output format.
2. Convert audio to Dolby formats (AC-3, E-AC-3, TrueHD) with downmix and resample disclosed, never silent.
3. Follow progress in a persistent queue, retry failed jobs, convert again.
4. Save and apply presets for repeated jobs.

## Data

- MediaSource: path, container, duration, size, streams (video/audio/subtitle), HDR and 10-bit flags, Atmos flag.
- ConversionJob: source, output, profile, settings, state, progress, error, started and finished times, duration.
- Preset: name, profile, settings, description.
- AppSettings: FFmpeg and FFprobe paths, output directory, accent color, keep-awake while converting.

## Shape

One window with a sidebar: Convert, Queue, Presets, Settings. macOS 26 or later. Local data in SwiftData. Works offline. No accounts. *(decided by the agent)*

## System hooks

- Menu bar commands and keyboard shortcuts (⌘O add media, ⌘1-4 pages, ⌘, Settings).
- A notification when a batch finishes while the app is in the background.
- Later: Shortcuts, a URL scheme, and a CLI through `agent-cli`.

## Reference

None. Own look: Studio Graphite.

## Look

Own parts, Studio Graphite: near-black surfaces, hairline borders, one amber VU-meter signal color for work in progress, tabular numbers for time and size, native Liquid Glass where it helps. *(decided by the agent, from the existing app's design pass)*

## Design plan

- Archetype: sidebar window (NavigationSplitView) plus the Settings window.
- Information architecture: Convert, Queue, Presets in the sidebar; Settings tabs General and Appearance. Two levels at most.
- Command map: ⌘O Add Media, ⌘N New Job, ⌘1–⌘4 pages, ⌘, Settings, ⌘Q Quit, Help > Show Log and Reveal Log in Finder.
- Empty states: each page shows one line and its first action ("Add Files…", "No conversions yet").
- Feeling: precise and quick, like a studio instrument. Motion is short fades, never bounce. Amber marks work in progress, green done, red failed, always with an icon or a word.

## Not in version one

- Dolby Media Encoder and Dolby Encoding Engine automation (licensed, external, not automatable on this Mac). Show manual guidance instead.
- Watch folders.
- Preset import and export.
- Hardware encoder comparison UI.
- Windows build.

Done when this brief fits on one page and every section is filled.
