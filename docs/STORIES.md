# Stories

The backlog for WaveProof, from `docs/BRIEF.md`. One action per story. Every acceptance line starts with how it is checked: `[snap]` snapshot, `[unit]` unit test, `[self]` self-test, `[manual]` a person must try it.

Screens reference snapshot pages: `convert`, `queue`, `presets`, `settings-general`, `settings-appearance`.

## M1 Core loop

The one thing the app is for: drop a file, pick a format, convert it, and find the result in the Queue after a restart.

### S-001 Add media
As the user, I add media with the picker or by dropping files, and each Source appears in the list.
Screens: convert
Acceptance:
- [snap] Each Source row shows its name, resolution, audio layout, and duration.
- [unit] Adding the same file twice keeps one row.
- [unit] A dropped folder expands to the media files inside it.
- [manual] A file with spaces, accents, or CJK characters in its name converts.
UX:
- Flow: Drop files, Add Files… (⌘O), or Add Folder… -> rows appear -> Convert is enabled
- Surface: sidebar page `convert` (a place people come back to)
- States: empty "No media yet" with an "Add Files…" button; unreadable file warns once and is skipped
- Words: "Add Files…", "Add Folder…", "Remove", "Clear", tooltip "Add media files (⌘O)"
- Access: the drop zone also opens the picker on Return; each row reads as "name, duration, size"
Status: done

### S-002 Read media with FFprobe
As the user, I trust the row because it describes the real streams, not the extension.
Screens: convert
Acceptance:
- [unit] A WAV renamed to .mp4 is listed as WAV audio, because the codec comes from FFprobe.
- [unit] A corrupt file is skipped with a warning, not added.
- [snap] An HDR Source shows an "HDR" badge and a 10-bit Source shows "10-bit".
Status: done

### S-003 Choose an output format
As the user, I pick a Format from a grouped list, and only formats this FFmpeg build can produce are offered.
Screens: convert
Acceptance:
- [snap] The list groups Video, Audio, and Dolby, with a subtitle and extension per Format.
- [unit] A Format whose encoder is missing is not offered.
- [self] Changing Format updates the quality label and the hint line.
Status: done

### S-004 Set where Outputs go
As the user, I choose an Output folder, or leave it empty to save next to each Source.
Screens: convert
Acceptance:
- [snap] With no folder chosen, the footer says "Next to each source file".
- [self] A chosen folder is still set after relaunch.
- [unit] A Source and its Output in the same folder never overwrite the Source.
Status: done

### S-005 Convert one file
As the user, I press Convert and watch real progress for the file.
Screens: convert
Acceptance:
- [snap] The row shows ▶ with percent and speed while converting.
- [self] When the row shows ✓, the Output exists and has the chosen streams.
- [unit] The FFmpeg command is an argument array, so paths with spaces survive.
- [manual] Cancel stops within two seconds and leaves no partial file.
Status: done

### S-006 See the Job in the Queue
As the user, I open Queue and see the Job with its Format, state, progress, Output name, and time.
Screens: queue
Acceptance:
- [snap] A running Job shows a progress bar; a finished Job shows "Completed" in green.
- [self] The Job is written when the conversion starts and updated when it ends.
- [self] A failed Job shows the last lines of the FFmpeg error as a tooltip.
Status: done

### S-007 Check the Output before saying Done
As the user, a conversion is only marked done when the Output really is a playable file.
Screens: convert, queue
Acceptance:
- [unit] An Output with no audio stream for an audio Format is marked failed, not done.
- [unit] An Output shorter than the Source by more than 10% is marked truncated.
- [self] A failed Output is deleted, never left next to the Source.
Status: done

### S-008 Keep history after restart
As the user, I quit and relaunch and my Queue is still there.
Screens: queue
Acceptance:
- [self] After relaunch the Queue lists earlier Jobs with the same states.
- [unit] The database lives in Application Support, never in the project folder.
Status: done

## M2 Organize

Batch work, presets, and Queue actions.

### S-009 Convert a batch
As the user, I convert every Source in the list in one run.
Screens: convert, queue
Acceptance:
- [snap] The status line says "Converting 3 of 8" and the bar tracks the batch.
- [self] Each Source gets its own Job in the Queue.
- [unit] One failed Source does not stop the rest.
Status: done

### S-010 Handle existing Outputs
As the user, I choose what happens when the Output already exists: Keep Both, Replace, or Skip.
Screens: convert
Acceptance:
- [unit] Keep Both writes "name (1).ext"; Replace overwrites; Skip leaves the file alone.
- [snap] Skipped rows show "exists, skipped".
Status: done

### S-011 Retry failed Jobs
As the user, I select a failed Job in the Queue and press Retry Failed.
Screens: queue
Acceptance:
- [unit] A failed Job returns to queued and runs again with the same Format.
- [self] Missing Sources are reported instead of retried.
Status: done

### S-012 Convert Again
As the user, I send a finished Job back to the Convert page with its Source and Format.
Screens: queue, convert
Acceptance:
- [self] The Convert page shows the Source and the same Format selected.
- [unit] A missing Source shows "Source missing" and nothing is added.
Status: done

### S-013 Save a Preset
As the user, I save the current Format and settings under a name.
Screens: convert, presets
Acceptance:
- [self] The Preset appears on the Presets page right away.
- [unit] Saving with an existing name replaces that Preset.
Status: done

### S-014 Apply a Preset
As the user, I pick a Preset and the Convert page is set up with it.
Screens: presets, convert
Acceptance:
- [snap] The Presets page shows built-in Presets with a "Built-in" badge and mine with "Saved".
- [self] Applying a Preset selects its Format and settings on the Convert page.
Status: done

### S-015 Delete a Preset
As the user, I delete one of my Presets after a confirmation.
Screens: presets
Acceptance:
- [unit] Delete asks first and only removes my Presets, never built-ins.
- [self] The list updates and the Convert page no longer offers it.
Status: done

### S-016 Mirror folder structure
As the user, I keep the relative folders of a batch under the Output folder.
Screens: convert
Acceptance:
- [unit] `A/x.mkv` and `B/y.mkv` land in `Out/A/` and `Out/B/`.
- [unit] With mirroring off, both files land directly in `Out/`.
Status: done

## M3 Dolby

The audio formats the app is named for. Every transformation is disclosed.

### S-017 Convert to AC-3
As the user, I convert a Source to AC-3 and I am told what changed.
Screens: convert
Acceptance:
- [unit] A 96 kHz Source is converted at 48 kHz and the plan says "resample 96k → 48k".
- [unit] A 7.1 Source is blocked until I confirm the downmix to 5.1.
- [self] The Output is 5.1 AC-3 at the chosen bitrate.
Status: done

### S-018 Convert to E-AC-3
As the user, I convert to Dolby Digital Plus at a bitrate the encoder accepts.
Screens: convert
Acceptance:
- [unit] The bitrate list is capped at the Format maximum.
- [self] The Output is E-AC-3 with the same channel layout as the plan.
Status: done

### S-019 Convert to TrueHD
As the user, I can try TrueHD and I am told it is experimental.
Screens: convert
Acceptance:
- [snap] The Format subtitle says "5.1 lossless · experimental" and the plan warns it is not Dolby-certified.
- [unit] The command includes `-strict experimental`.
Status: done

### S-020 Confirm before downmix
As the user, I see a confirmation before any downmix.
Screens: convert
Acceptance:
- [snap] The dialog names the Source channels, the target layout, and the Format.
- [unit] Cancel leaves the batch untouched.
Status: done

### S-021 Preserve Atmos
As the user, an Atmos Source is copied, never re-encoded, and the Queue says so.
Screens: convert, queue
Acceptance:
- [unit] An E-AC-3 JOC Source is stream-copied and its stream hash matches.
- [unit] Re-encoding an Atmos stream shows "Atmos will be lost" in the plan.
Status: done

## M4 Speed

Keyboard, drag and drop, menus.

### S-022 Keyboard shortcuts
As the user, I reach every page and the main actions from the keyboard.
Screens: convert, queue, presets, settings-general
Acceptance:
- [manual] ⌘1–⌘3 switch pages, ⌘O adds media, ⌘, opens Settings, ⌘Return starts a conversion.
Status: done

### S-023 Drag from Finder
As the user, I drag files from Finder onto the Convert page.
Screens: convert
Acceptance:
- [snap] The drop zone highlights while a drag is over it.
- [self] Dropped files are added the same way as the picker.
Status: done

### S-024 Menu commands
As the user, I find every action in the menu bar.
Screens: convert
Acceptance:
- [manual] File has Add Media…, Convert, and Quit; Help has Show Log and Reveal Log in Finder.
Status: done

### S-025 Reveal Output
As the user, I open the Output folder from the Queue or the Convert page.
Screens: queue, convert
Acceptance:
- [self] "Show in Finder" selects the Output; "Open Output Folder" opens its folder.
Status: done

## M5 System

macOS integrations.

### S-026 Finish notification
As the user, I get a notification when a batch finishes while the app is in the background.
Screens: queue
Acceptance:
- [manual] With the app in the background, a notification says "3 converted" or "2 converted, 1 failed".
Status: done

### S-027 Keep the Mac awake
As the user, a long batch does not stop because the Mac slept.
Screens: convert
Acceptance:
- [manual] The display may sleep but the conversion continues.
Status: done

### S-028 Show the log
As the user, I read the app log from the Help menu.
Screens: settings-general
Acceptance:
- [snap] Show Log shows the last 200 lines with the path.
Status: done

### S-029 Settings: paths
As the user, I set the FFmpeg and FFprobe paths and the default Output folder.
Screens: settings-general
Acceptance:
- [snap] The FFmpeg card shows the version and encoder count, or the error.
- [self] Saved paths are used after relaunch.
Status: done

## M6 Polish

### S-030 Empty states
As the user, an empty list tells me what it is for and what to do first.
Screens: convert, queue, presets
Acceptance:
- [snap] Each empty page shows one line and one button.
Status: done

### S-031 Incompatible Source
As the user, a Source that cannot feed the chosen Format says why, next to the row.
Screens: convert
Acceptance:
- [manual] A video Source with an audio-only Format shows the reason under Output and Convert is disabled.
Status: done

### S-032 App icon
As the user, I see a real icon in the Dock and in Finder.
Screens: settings-general
Acceptance:
- [manual] The icon shows in the Dock, in Finder, and in About.
Status: done

### S-033 Appearance
As the user, I pick the accent color in Settings, and it applies everywhere.
Screens: settings-appearance
Acceptance:
- [snap] Each accent is shown on the Settings page itself.
- [self] The choice survives relaunch.
Status: done

### S-034 About
As the user, I see the version and the Dolby trademark notice.
Screens: settings-general
Acceptance:
- [snap] About shows the version, FFmpeg credit, and the trademark line.
Status: done

## Dropped

- Watch folders. Needs a long-running daemon and a stability policy; later.
- Dolby Media Encoder and Dolby Encoding Engine automation. Licensed, external, and not automatable on this Mac.
- Preset import and export. Local presets are enough for version one.
- Windows build. The template targets macOS only.
- Hardware encoder comparison UI. Benchmarking is a separate tool.

## Later

- iCloud sync of the Queue between Macs.
- Shortcuts actions and a URL scheme.
- A CLI and MCP server through `agent-cli`.
