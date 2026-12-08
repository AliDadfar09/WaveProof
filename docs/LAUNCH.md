# Launch copy

Drafts for the first public posts. Edit them in your own voice before posting.

## Show HN

**Title** (65 characters):

```text
Show HN: WaveProof – a macOS converter that verifies every output
```

**Body:**

```text
Hi HN - I built WaveProof, a native macOS media converter around FFmpeg.

What bugged me about every converter I used: it tells you nothing about
what it did to your audio. A file goes in, a file comes out, and you find
out later that the surround track was downmixed to stereo or the Atmos
metadata was silently stripped.

WaveProof inverts that. Before converting it shows the plan: every
required transform (downmix, resample, Atmos loss), the channels it will
keep, and the estimated size. A downmix or an Atmos loss needs an explicit
confirmation. After converting it re-probes the output and compares it
with the source, and when it copies an audio stream untouched it proves
the copy with a SHA-256 stream hash. The QC report stays with the job.

It does MP4/MKV/WebM/MOV/GIF, M4A/MP3/FLAC/WAV/Opus/ALAC,
AC-3/E-AC-3/TrueHD, remux, EBU R128 loudness measurement and
normalization, a persistent queue, presets, a CLI, an MCP server and a
waveproof:// URL scheme.

SwiftUI + SwiftData, MIT, macOS 26+, Apple silicon. It is not notarized
yet, so first launch is right-click > Open.

I would especially like feedback from people who convert concert
recordings, movie rips, or anything with a surround mix: what would you
want it to prove?

https://github.com/AliDadfar09/WaveProof
```

Post on a weekday morning, US time, and answer every comment quickly.

## Reddit - r/macapps

**Title:** WaveProof - a native Mac converter that shows you what it will change, then proves the result

```text
I got tired of converters silently downmixing surround audio, so I built
WaveProof for macOS (SwiftUI, MIT, free).

Before a conversion it lists the plan - downmix, resample, Atmos loss - and
asks before anything destructive. After, it re-probes the output and compares
it with the source; copied audio streams get a SHA-256 proof. The QC report is
kept in the Queue.

It handles video and audio, AC-3/E-AC-3/TrueHD targets, loudness
normalization, presets, a CLI and an MCP server. macOS 26+, Apple silicon.
Not notarized yet, so right-click > Open the first time.

GIF and download: https://github.com/AliDadfar09/WaveProof
```

Also worth posting to r/ffmpeg, r/SwiftUI, r/audioengineering and r/VideoEditing, each tailored.

## X / Bluesky

```text
Most converters quietly downmix, resample and strip.

WaveProof shows you every change before it runs, and proves the output after:
re-probed, compared to the source, copied streams hashed with SHA-256.

Native macOS, built on FFmpeg. Free and MIT.

https://github.com/AliDadfar09/WaveProof
```

Attach the demo GIF.

## Product Hunt

**Tagline:** Honest media conversion for macOS.

**Description:**

```text
WaveProof is a native macOS media converter built on FFmpeg that discloses
every transformation and verifies every output. See the plan (downmix,
resample, Atmos loss) before converting, confirm anything destructive, then
check the QC report: the output is re-probed and compared with its source,
and copied audio streams are proven identical with a SHA-256 hash.

Dolby AC-3, E-AC-3 and experimental TrueHD targets, EBU R128 loudness
normalization, a persistent queue, presets, a CLI and an MCP server.
```
