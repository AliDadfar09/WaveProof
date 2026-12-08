# Convert TrueHD Atmos to E-AC-3 on macOS (and check you got what you asked for)

TrueHD sounds great and plays almost nowhere. If your movie rip is going to a
TV, a soundbar, an Apple TV over ARC, or a phone, the lossless TrueHD track
with Atmos metadata is often the first thing to be ignored or dropped. E-AC-3
(Dolby Digital Plus) is the pragmatic compatibility track.

This is a short guide to doing that conversion on a Mac - and to verifying it
instead of hoping.

## First, the honest part

- **TrueHD is lossless. E-AC-3 is lossy.** You are trading bits for
  compatibility. That is fine for playback, but do not throw the original away.
- **Atmos will not survive this conversion.** E-AC-3 *can* carry Atmos in the
  right configuration, but the 5.1 E-AC-3 target here does not keep it. If you
  keep the TrueHD original, you keep the Atmos mix.
- **A 7.1 source becomes 5.1.** That is a downmix, and it is destructive. Only
  do it if the target device cannot use the extra channels.

## Before you start

1. Install FFmpeg: `brew install ffmpeg`.
2. Install WaveProof: download the DMG from
   [the latest release](https://github.com/AliDadfar09/WaveProof/releases/latest)
   and drag it to Applications. The build is not notarized yet, so the first
   launch is right-click > Open.
3. Keep a copy of the original file somewhere. Converters should never be the
   only copy.

## In the app

1. **Add the file.** Drop the MKV or MP4 on the Convert page, or press `⌘O`.
   The row shows what the file really contains - resolution, channel layout,
   duration - because it was read with FFprobe, not guessed from the extension.
2. **Pick the format.** Choose **Dolby Digital Plus · E-AC-3** (5.1 surround,
   640 kbps) in the Format list.
3. **Read the plan before you convert.** The inspector lists what will change:
   a resample to 48 kHz if needed, a downmix if the source has more than six
   channels, and the Atmos loss. It also estimates the output size.
4. **Convert.** Because this conversion loses Atmos and probably downmixes,
   WaveProof asks for confirmation first. Read it, then confirm.
5. **Check the Queue.** The finished job keeps a QC report: the output was
   re-read and compared with the source, and if any audio stream was copied
   untouched it is proven identical with a SHA-256 stream hash.

The point is step 5. A converter that says "done" has told you nothing. You
want to know that the output exists, has the streams you asked for, and is not
truncated.

## From the CLI

With WaveProof running, the same job from a terminal:

```zsh
WaveProof convert "Movie.mkv" --format eac3-51
```

`WaveProof presets` lists the format IDs, `WaveProof list` shows the jobs.
The CLI hands the work to the running app, so one process owns the database.

## If you just want FFmpeg

You can do the same thing by hand:

```zsh
ffmpeg -i Movie.mkv -map 0:v -map 0:a:0 -c:v copy \
  -c:a eac3 -b:a 640k -ac 6 -ar 48000 Movie-eac3.mkv
```

Then verify it yourself - check the streams and duration of the output against
the source with `ffprobe`. This is exactly the manual work WaveProof does for
you, and it is why a plain script is easy to get subtly wrong: one wrong `-map`
and you shipped a stereo file with a nice filename.

## When not to convert

- Your player passes TrueHD through (a receiver over eARC, for example).
- You only watch on the Mac, where the app and QuickTime handle the original.
- You need the Atmos objects. Keep the TrueHD track and remux it into a
  compatible container instead.

Convert for compatibility, verify every time, and keep the original.
