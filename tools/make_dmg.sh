#!/bin/zsh
# Builds a distributable DMG from the installed app.
#   ./tools/make_dmg.sh
# Writes dist/WaveProof.dmg containing the app and an Applications link.
set -euo pipefail
here=${0:A:h}
repo=${here:h}
app="$HOME/Applications/WaveProof.app"
[[ -d "$app" ]] || { echo "Build the app first: ./build.sh"; exit 1; }

out="$repo/dist/WaveProof.dmg"
mkdir -p "$repo/dist"
rm -f "$out"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp -R "$app" "$work/"
ln -s /Applications "$work/Applications"

diskutil image create from \
  --format UDZO \
  --volumeName "WaveProof" \
  "$work" "$out" >/dev/null

echo "created $out"
