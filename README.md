# OpenAtmos

A native macOS media converter built on FFmpeg, for people who care about their audio: every transformation is disclosed, every output is verified, and nothing is silently downmixed, resampled, or stripped.

[![macOS build](https://github.com/AliDadfar09/OpenAtmos/actions/workflows/macos-build.yml/badge.svg)](https://github.com/AliDadfar09/OpenAtmos/actions/workflows/macos-build.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Latest release](https://img.shields.io/github/v/release/AliDadfar09/OpenAtmos)](https://github.com/AliDadfar09/OpenAtmos/releases)

![The Convert page](docs/images/convert-light.png)

## What it does

- **Batch conversion** of video and audio: MP4 (H.264/HEVC), MKV (HEVC), WebM (VP9), MOV (ProRes), GIF, M4A, MP3, FLAC, WAV, Opus, ALAC.
- **Dolby audio targets**: AC-3, E-AC-3, and (experimental) TrueHD. A downmix or resample is shown in the plan *before* converting, and a downmix or an Atmos loss needs an explicit confirmation.
- **Remux** between MP4 and MKV, keeping video, subtitles, chapters, and metadata.
- **Verified outputs**: every result is read back with FFprobe and compared with its source; copied audio streams are proven identical with a SHA-256 stream hash. The QC report is kept with the job.
- **Loudness**: EBU R128 measurement of a source, and normalization to -14 / -16 / -18 / -23 LUFS when encoding.
- **Queue** with progress, cancel, retry, convert-again, and QC details, surviving restarts.
- **Presets** (built in and your own), folder mirroring, and Keep Both / Replace / Skip policies.
- **Agent-ready**: a CLI, an MCP server, and a URL scheme, so scripts and AI agents can drive the app.

![The Queue](docs/images/queue-light.png)

## Requirements

- macOS 26 or later
- FFmpeg and FFprobe (`brew install ffmpeg`), auto-detected or set in Settings
- Xcode 26 or later to build

## Build and run

```zsh
./build.sh --open          # build, sign, install to ~/Applications, open
tools/make_dmg.sh         # write dist/OpenAtmos.dmg
```

## Tests and checks

```zsh
swift test --scratch-path ~/Library/Developer/OpenAtmos/test-build
tools/selftest.sh         # the app's real functions, including real conversions
tools/snap.sh             # light and dark snapshots of every page
tools/grid-lint.sh        # spacing must stay on the 4 pt grid
```

## Command line

The app binary is also a CLI. Commands are carried to the running app, so one process owns the database.

```zsh
OpenAtmos list
OpenAtmos presets
OpenAtmos convert Movie.mkv --format flac
OpenAtmos mcp             # an MCP server on stdio
```

## URL scheme and Shortcuts

```text
openatmos://convert?path=/Users/me/Movie.mkv
```

Shortcuts can call it with the "Open URLs" action; several `path` values are allowed in one URL.

## Project layout

```text
Sources/OpenAtmos/       the app (SwiftUI, SwiftData)
Sources/OpenAtmosKit/    rules and data logic, unit tested
Tests/OpenAtmosKitTests/ unit tests
docs/                    brief, stories, iCloud setup
design/DESIGN-SYSTEM.md  tokens and design rules
tools/                   snapshots, self-test, grid checks, DMG
```

## Docs

- `docs/BRIEF.md` - what the app is for
- `docs/STORIES.md` - the backlog and its status
- `docs/ICLOUD_SYNC.md` - what a signed build needs for sync
- `design/DESIGN-SYSTEM.md` - the token rules
- `CLAUDE.md` - conventions for agents working in this repo

## License

[MIT](LICENSE) - use it, change it, ship it, keep the copyright notice.
