# Changelog

All notable changes to OpenAtmos are recorded here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and
versions follow [Semantic Versioning](https://semver.org).

## [Unreleased]

### Changed

- The sidebar is replaced by the Transport Deck: a floating Liquid Glass
  dock for Convert, Queue, and Presets, with the primary Convert action in
  the dock.
- Each page has its own header with a title and a one-line purpose, and the
  duplicate custom top bar is gone.
- The Convert inspector shows the selected file's identity, puts the output
  format and plan first, and keeps the source's stream details below it.
- New screenshots, README badges, and the publishing checklist in
  `docs/PUBLISHING.md`.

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
- A CLI, an MCP server, and an `openatmos://` URL scheme for agents and scripts.
