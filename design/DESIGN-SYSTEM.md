# Design system

The app keeps Apple's look. These tokens cover only what the system does not. Use tokens, never raw values in views.

## Accent: `UI/Theme.swift`

- `ThemeStore.defaultID` is `"system"`: the accent follows the Mac's accent color.
- There is no brand override. The amber from the brief is a status color, not the accent.
- Views read the accent through `.tint`, `Palette.accent` (fills), `Palette.accentText` (accent-colored text), and `Palette.onAccent` (text on an accent fill). Never hard-code an accent hex.
- People change the accent in Settings > Appearance (`UI/AppearanceSettings.swift`).

## Spacing: `UI/Grid.swift`

- `Space`: xs 4, sm 8, md 12, lg 16, xl 20, xxl 24, section 32, margin 20.
- Every padding, spacing, and size sits on the 4 pt grid. `tools/grid-lint.sh` and `tools/check-layout.swift` check it.
- Mark custom pages and cards with `.gridArea` and `.gridProbe`.

## Status colors

Reserved for state, always paired with an icon or a word, never color alone:

| State | Color | Word or symbol |
| --- | --- | --- |
| In progress | Amber, the VU-meter signal | ▶ and a percentage |
| Done | Green | ✓ |
| Failed | Red | ✗ and the reason |
| Skipped or cancelled | Secondary gray | – |

Add them to `UI/Surfaces.swift` the first time a view needs them, with light, dark, and Increase Contrast values.

## Motion

Add `UI/Motion.swift` when the first animation ships. Durations: hover 120 ms, quick 160 ms, ui 220 ms, appear 260 ms, all with ease-out. Every animation goes through these tokens and stops under Reduce Motion.

## Controls

- Apple's controls and system styles. Custom styling only with `ButtonStyle` or `ToggleStyle`, never rebuilt from shapes.
- One primary button per page or card.
- `Label` for icon and text pairs, SF Symbols for every icon.
- Liquid Glass belongs to floating controls only, never to content.

## Type

- macOS text styles only: Body 13 pt, nothing under 10 pt. Headline is bold 13 pt.
- Numbers that change (time, size, percent) use `.monospacedDigit()` or tabular figures so rows do not jitter.
