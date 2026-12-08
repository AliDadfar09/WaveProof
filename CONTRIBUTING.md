# Contributing to OpenAtmos

Thanks for wanting to help. Here's how to make a change that can be merged quickly.

## Before you start

- **Small fix or typo?** Open a pull request directly.
- **Anything bigger** (a feature, a behavior change, a refactor): open an issue first, so we agree on the approach before you write code. It saves you from rebuilding something I'd decline.
- **Questions and ideas?** Use [Discussions](https://github.com/AliDadfar09/OpenAtmos/discussions) instead of an issue.
- New here? Issues labeled `good first issue` are sized for a first pull request.

## Build and test

Requires macOS 26 or later and Xcode 27 or later.

```zsh
git clone https://github.com/AliDadfar09/OpenAtmos.git
cd OpenAtmos
./build.sh                       # builds and installs to ~/Applications
swift test --scratch-path ~/Library/Developer/OpenAtmos/test-build
```

- Logic belongs in `Sources/OpenAtmosKit/` with unit tests in `Tests/OpenAtmosKitTests/`.
- After a UI change, take snapshots (`tools/snap.sh`) and check both light and dark.
- Spacing must stay on the 4 pt grid: `tools/grid-lint.sh` must print PASS.
- Run the app's own checks before a bigger change: `tools/selftest.sh` (exit 0 when every check passes).

## CI checks

Every push and pull request runs the `macOS build` workflow: a release build and the unit tests. The CodeQL workflow scans Swift for security issues. A pull request is ready when both are green.

## Style

- Read `CLAUDE.md`: it holds the conventions (tokens, native controls, one story per change).
- Colors, radii, and durations come from tokens in `UI/Theme.swift` and `UI/Grid.swift`; never hard-code them in a view.
- Spacing uses `Space` on a 4 pt grid.
- Use Apple's controls and system styles. Liquid Glass belongs to floating controls only.
- Match the surrounding code. Keep one change per pull request.
- Commit messages say what the user can now do, not what files changed.

## Pull requests

1. Fork, then branch from `main`.
2. Fill in the pull request template - especially how you tested.
3. Keep CI green. A maintainer will review, and either merge it or explain what to change.

## Triage

Issues are read and answered within a day when possible, and always within a week. Bug reports get a label and either a fix, a `help wanted` tag, or an explanation of why it will not change.

By contributing you agree that your work is published under the project's [MIT license](LICENSE).
