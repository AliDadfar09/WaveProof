# iCloud sync

The Queue and Presets sync between Macs through CloudKit, but only in a build
signed with an iCloud entitlement. The local build on this Mac is ad hoc
signed, so sync is off there.

## How the code decides

`Store.makeContainer()` in `Sources/OpenAtmos/App.swift` checks the running
process for the `com.apple.developer.icloud-services` entitlement:

- **Entitled** (a signed release build): it opens the store with
  `ModelConfiguration(url:cloudKitDatabase: .automatic)`, so SwiftData syncs
  through the app's CloudKit container.
- **Not entitled** (this Mac, or any ad hoc build): it opens the local store
  exactly as before.

If the entitlement is present but CloudKit cannot start (signed out, no
network, wrong container), the error is written to the log and the app falls
back to the local store instead of crashing.

The models are written to suit CloudKit: every stored property has a default,
there are no unique constraints, and there are no required relationships.

## What a signed build needs

1. An Apple Developer account with a team.
2. An iCloud container, for example `iCloud.com.openatmos.studio`, created
   in Certificates, Identifiers & Profiles, with CloudKit enabled.
3. A `com.openatmos.studio.entitlements` file:
   ```xml
   <key>com.apple.developer.icloud-container-identifiers</key>
   <array><string>iCloud.com.openatmos.studio</string></array>
   <key>com.apple.developer.icloud-services</key>
   <array><string>CloudKit</string></array>
   <key>com.apple.developer.ubiquity-kvstore-identifier</key>
   <string>$(TeamIdentifierPrefix)$(CFBundleIdentifier)</string>
   ```
4. Signing in `build.sh` with that entitlements file and a Development (or
   Distribution) identity:
   ```
   codesign --force --sign "Apple Development: …" --entitlements com.openatmos.studio.entitlements "$app"
   ```
5. Running the app while signed into the same iCloud account on each Mac.

With those in place no code changes are needed: the entitlement makes
`cloudKitEntitled` true and sync turns on.

## What cannot be verified here

This Mac has no iCloud-capable signing identity, so the CloudKit path was
never exercised. It compiles and falls back safely; treat the first signed
run as the real test.
