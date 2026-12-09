# WaveProof

![WaveProof demo: the Convert, Queue and Presets pages](docs/images/demo.gif)

A native macOS media converter built on FFmpeg that discloses every transformation and verifies every output.

[![macOS build](https://github.com/AliDadfar09/WaveProof/actions/workflows/macos-build.yml/badge.svg)](https://github.com/AliDadfar09/WaveProof/actions/workflows/macos-build.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Latest release](https://img.shields.io/github/v/release/AliDadfar09/WaveProof)](https://github.com/AliDadfar09/WaveProof/releases)

[Download for macOS](https://github.com/AliDadfar09/WaveProof/releases/latest) · [Website](https://alidadfar09.github.io/WaveProof/) · [Changelog](CHANGELOG.md) · [Discussions](https://github.com/AliDadfar09/WaveProof/discussions) · [Contributing](CONTRIBUTING.md)

There is no live web demo: WaveProof is a native Mac app. The GIF above and the screenshots below are the demo, and the latest DMG is the live build.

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

## How it compares

HandBrake is an excellent general transcoder, and a well-written `ffmpeg` script is hard to beat. WaveProof is deliberately narrower: it is for when you care what happens to the audio and want evidence of the result.

| | WaveProof | HandBrake | An ffmpeg script |
| --- | --- | --- | --- |
| The exact plan before converting (downmix, resample, Atmos loss) | Yes | Preset summary | No |
| Re-probes the output and compares it with the source | Yes | No | No |
| SHA-256 proof for copied audio streams | Yes | No | No |
| Dolby targets | AC-3, E-AC-3, TrueHD | AC-3/E-AC-3 passthrough | Whatever you write |
| Queue, presets, CLI, MCP | All four | Queue | None |
| Price and license | Free, MIT | Free, GPL | Free |

## Install

One command, from source:

```zsh
brew install ffmpeg && git clone https://github.com/AliDadfar09/WaveProof.git && cd WaveProof && ./build.sh --open
```

It builds, signs, installs to `~/Applications`, and opens the app. Or with Homebrew:

```zsh
brew trust AliDadfar09/waveproof && brew install --cask waveproof
```

Or download `WaveProof.dmg` from the [latest release](https://github.com/AliDadfar09/WaveProof/releases/latest), open it, and drag WaveProof to Applications.

## Requirements

- macOS 26 or later
- Apple silicon or Intel (the release DMG is universal)
- FFmpeg and FFprobe (`brew install ffmpeg`), auto-detected or set in Settings
- Xcode 27 or later to build

To write a distributable disk image: `tools/make_dmg.sh` (output in `dist/WaveProof.dmg`).

## Tests and checks

```zsh
swift test --scratch-path ~/Library/Developer/WaveProof/test-build
tools/selftest.sh         # the app's real functions, including real conversions
tools/snap.sh             # light and dark snapshots of every page
tools/grid-lint.sh        # spacing must stay on the 4 pt grid
```

## Command line

The app binary is also a CLI. Commands are carried to the running app, so one process owns the database.

```zsh
WaveProof list
WaveProof presets
WaveProof convert Movie.mkv --format flac
WaveProof mcp             # an MCP server on stdio
```

## URL scheme and Shortcuts

```text
waveproof://convert?path=/Users/me/Movie.mkv
```

Shortcuts can call it with the "Open URLs" action; several `path` values are allowed in one URL.

## Project layout

```text
Sources/WaveProof/       the app (SwiftUI, SwiftData)
Sources/WaveProofKit/    rules and data logic, unit tested
Tests/WaveProofKitTests/ unit tests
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

## Troubleshooting

- **"FFmpeg was not found"** - install it with `brew install ffmpeg`, then set the path in Settings > General if it is still not picked up.
- **"WaveProof is damaged" on first launch** - the build is unsigned, so Gatekeeper blocks it. Right-click the app > Open once, or run `xattr -d com.apple.quarantine ~/Applications/WaveProof.app`.
- **Where is my data?** - the database and log live in `~/Library/Application Support/WaveProof/` (Help > Show Data Folder opens it).

## License

[MIT](LICENSE) - use it, change it, ship it, keep the copyright notice.
