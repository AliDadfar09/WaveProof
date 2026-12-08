# Publishing WaveProof

Everything between the current private repo and a public, open-source
release people can install and contribute to. Items marked **[done]** are
already in the repo; the rest are to do before switching it public.

## 1. What is already in place [done]

- Source, unit tests (54), the app self-test (24 checks), snapshot and
  grid-lint tooling, and `build.sh` / `tools/make_dmg.sh`.
- MIT `LICENSE`, with the copyright held by Ali Dadfar.
- `README.md` with features, requirements, build and test commands, CLI,
  URL scheme, and screenshots.
- `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`.
- `CHANGELOG.md` in Keep a Changelog format.
- Issue forms (bug, feature) and a pull request template.
- A macOS CI workflow that builds and runs the unit tests on every push
  and pull request.
- A private GitHub repo with Discussions enabled and a `v1.0.0` release
  with `WaveProof.dmg` attached.

## 2. Before flipping the repo to public

### Privacy scrub

- [ ] Rewrite the commit author email. Every commit so far is authored
      `aliahmad1308@Hotmail.com`, which becomes public with the repo. Use
      GitHub's noreply address `141346902+AliDadfar09@users.noreply.github.com`:
      ```zsh
      brew install git-filter-repo
      git filter-repo --email-callback \
        'return email.replace(b"aliahmad1308@Hotmail.com", b"141346902+AliDadfar09@users.noreply.github.com")'
      git remote add origin https://github.com/AliDadfar09/WaveProof.git
      git push --force origin main
      ```
      Set it for the future too:
      ```zsh
      git config user.email "141346902+AliDadfar09@users.noreply.github.com"
      ```
      Force-pushing a private repo is safe; do this *before* making it public.
- [ ] Scan the history for secrets and personal paths:
      ```zsh
      git log -p | grep -iE "api[_-]?key|secret|token|password" | head
      git grep -n "/Users/alidadfar" $(git rev-list --all) | head
      ```
      The store path and settings live outside source, but check anyway.
- [ ] Check the screenshots and README for personal file names.

### Name and legal

- [ ] Check the name. `waveproof` is already used by an unrelated climate
      project (waveproof.org) and may exist on package registries. Decide
      whether to keep `WaveProof`, add a qualifier (`WaveProof Studio`), or
      rename before people find it.
- [ ] Keep `LICENSE` as MIT unless you want copyleft. If you change it,
      do it before the first public commit; relicensing later needs every
      contributor's agreement.
- [ ] FFmpeg is a runtime dependency the app calls, not code it bundles,
      so MIT is fine. Document that users install it (`brew install ffmpeg`).
      If FFmpeg binaries are ever bundled in the DMG, LGPL/GPL compliance
      (license text, source offer) becomes your job.

### Distribution

- [ ] Refresh `docs/images/*.png`: they predate the Transport Deck.
- [ ] Decide on signing. The app is ad-hoc signed today, so Gatekeeper
      blocks it on other Macs. Either:
      - join the Apple Developer Program (99 USD/year), sign with a
        Developer ID certificate, and notarize the DMG (`xcrun notarytool
        submit`), or
      - ship unsigned and tell people to right-click > Open once, or run
        `xattr -d com.apple.quarantine /Applications/WaveProof.app`.
- [ ] Build a universal binary (`arm64` + `x86_64`) or state that it is
      Apple-silicon only.
- [ ] Update the README requirements: it says Xcode 26; the project is
      built with Xcode 27.2 today.

## 3. GitHub repository settings

- [ ] Description: "A native macOS media converter built on FFmpeg, with
      disclosed transformations and verified outputs."
- [ ] Topics: `macos`, `swift`, `swiftui`, `ffmpeg`, `audio`, `video`,
      `converter`, `dolby`, `mcp`.
- [ ] A social preview image (the app icon on a neutral background).
- [ ] Make `main` protected: require the CI check, require a pull request,
      no force pushes.
- [ ] Enable private vulnerability reporting (Settings > Code security).
- [ ] Enable Dependabot alerts and a CodeQL workflow for Swift.
- [ ] Add labels (`bug`, `enhancement`, `good first issue`, `help wanted`,
      `documentation`) and three milestones (1.1, 1.2, later).
- [ ] Pin the important issues and create a few `good first issue` entries.
- [ ] Add the repo link to the README badges:
      `![CI](https://github.com/AliDadfar09/WaveProof/actions/workflows/macos-build.yml/badge.svg)`,
      plus license and latest-release badges.

## 4. Docs worth adding

- [ ] `ROADMAP.md`: what 1.x will and will not do.
- [ ] `docs/ARCHITECTURE.md`: the layers (AppModel, Transcode, Queue,
      CLI/Bridge, SwiftUI views) and where to add a format.
- [ ] `docs/CLI.md` and `docs/MCP.md` for the agent surface.
- [ ] `docs/ADRs/` for decisions that are hard to reverse (SwiftData,
      app-owned queue, FFmpeg as a process).
- [ ] `AGENTS.md` (rename or keep `CLAUDE.md`) so AI contributors follow
      the same rules as human ones.
- [ ] A short "Troubleshooting" README section: FFmpeg not found, the app
      is damaged warning, where the database lives.

## 5. Versioning

Use **Semantic Versioning** `MAJOR.MINOR.PATCH`:

- `PATCH` (1.0.1): fixes, no new features.
- `MINOR` (1.1.0): new features, backward compatible.
- `MAJOR` (2.0.0): breaking changes to the CLI, URL scheme, MCP tools, or
  the on-disk database.
- Pre-releases: `1.1.0-beta.1`.

Single sources of truth:

- `Info.plist.in` -> `CFBundleShortVersionString` (the marketing version)
  and `CFBundleVersion` (the build, currently a timestamp).
- `CHANGELOG.md`: the human-readable record.
- Git tag `vX.Y.Z` on the release commit.

Release procedure:

```zsh
# 1. Land everything on main and let CI pass.
git switch main && git pull

# 2. Move the Unreleased changelog entries under the new version.
#    ## [Unreleased]  ->  ## [1.0.1] - 2026-12-08

# 3. Bump the version.
#    Info.plist.in: CFBundleShortVersionString -> 1.0.1
git commit -am "Release 1.0.1"

# 4. Tag the release commit and push it.
git tag -a v1.0.1 -m "WaveProof 1.0.1"
git push origin main v1.0.1

# 5. Build the DMG from the tagged commit.
./build.sh && tools/make_dmg.sh

# 6. Create the GitHub release with notes from the changelog.
gh release create v1.0.1 dist/WaveProof.dmg \
  --title "WaveProof 1.0.1" \
  --notes "$(awk '/## \[1.0.1\]/{f=1;next} f&&/## \[/{exit} f' CHANGELOG.md)"
```

Keep the `v1.0.0` tag on the remote in sync with the local repo
(`git fetch --tags`); local tags are currently missing.

## 6. Community and maintenance

- [ ] `CONTRIBUTING.md`: mention the CI checks, the code style (tokens,
      4 pt grid, tests for logic), and that UI changes need snapshots.
- [ ] A `GOVERNANCE.md` or a "Maintainers" section if others will join.
- [ ] Triage cadence: answer issues within a week, label, close stale ones.
- [ ] Announcement post: what it is, a screenshot, the honest-audio angle,
      install instructions.
- [ ] Optional distribution: a Homebrew cask
      (`brew install --cask waveproof`), and Sparkle for auto-updates.

## 7. Suggested order

1. Privacy scrub and history rewrite (private, before anything else).
2. Name check, screenshots, README refresh.
3. Signing decision (it changes the install instructions).
4. Repo settings, protection, security features.
5. Versioning dry run: cut 1.0.1 with the new procedure.
6. Flip the repo to public.
7. Announce, pin a roadmap issue, triage the first reports.
