# Changelog

All notable changes to WaveProof are recorded here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and
versions follow [Semantic Versioning](https://semver.org).

## [2.0.2] - 2026-12-09

### Changed

- The release DMG is a universal binary (arm64 + x86_64), so Intel Macs can
  run it too. `./build.sh --universal` builds it.

## [2.0.1] - 2026-12-09

### Changed

- The app icon is the taller seven-bar waveform.

### Added

- A landing page in `docs/index.html`, launch copy in `docs/LAUNCH.md`, and a
  TrueHD-to-E-AC-3 guide in `docs/articles/`.

## [2.0.0] - 2026-12-09

### Changed

- The app, package, CLI, and URL scheme are renamed from OpenAtmos to
  WaveProof, to stay clear of the Dolby Atmos trademark and existing
  OpenAtmos projects. The bundle ID is now `com.waveproof.app`, the CLI is
  `WaveProof`, and the URL scheme is `waveproof://`. Existing data and
  preferences are moved from their OpenAtmos locations on first launch.
- The dock's selection lens now fits the icon and label, and the minimized
  dock is icon-only.

## [1.1.0] - 2026-12-08

### Added

- The window toolbar carries the page title, its one-line purpose, and Add
  Media, so the content starts right below it.
- Right-click menus and the Delete key work on the media, Queue, and Preset
  lists, and deleting a job honors the "Ask before deleting jobs" setting.
- Accent swatches have a keyboard focus ring and a full 24 pt target.
- Hover states on the drop card, the inspector actions, and the Settings and
  Preset buttons, with help text on each.
- A demo GIF, refreshed screenshots, a 1200x630 social preview, and a
  Troubleshooting section in the README.

### Changed

- The sidebar is replaced by the Transport Deck: a floating Liquid Glass
  dock for Convert, Queue, and Presets, with the primary Convert action in
  the dock.
- The page title and purpose moved from a custom header row into the real
  window toolbar.
- The Convert inspector shows the selected file's identity, puts the output
  format and plan first, and keeps the source's stream details below it.
- The dock and drop card respect Reduce Motion, and icon-only controls read
  correctly to VoiceOver.
- Empty Convert panes all offer the same Add Files action.
- The contributing guide now covers the CI checks, style, snapshots, and
  triage. The publishing checklist in `docs/PUBLISHING.md` covers
  distribution, GitHub settings, and the release procedure.

## [1.0.0] - 2026-12-07

First release.

### Added

- Batch conversion of video and audio: MP4 (H.264/HEVC), MKV (HEVC), WebM (VP9),
  MOV (ProRes), GIF, M4A, MP3, FLAC, WAV, Opus, ALAC.
- Dolby audio targets: AC-3, E-AC-3, and experimental TrueHD, with every downmix,
  resample, and Atmos loss disclosed before converting. Downmixes and Atmos loss
  require an explicit confirmation.
- MP4 and MKV remux that keeps every stream.
- Verified outputs: every result is read back with FFprobe and compared with its source,
  and copied audio streams are proven identical with a SHA-256 stream hash. The QC report
  is kept with the job.
- EBU R128 loudness measurement and normalization (-14 / -16 / -18 / -23 LUFS).
- A persistent Queue with progress, cancel, retry, convert-again, and QC details.
- Presets (built in and your own), folder mirroring, and Keep Both / Replace / Skip policies.
- A CLI, an MCP server, and an `waveproof://` URL scheme for agents and scripts.
