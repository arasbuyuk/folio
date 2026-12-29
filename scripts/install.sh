#!/bin/zsh
# Builds Folio and puts it in your Applications folder. Run it again after a
# change to update the installed app:
#
#     ./scripts/install.sh
#
# If Folio is open, it shows an Update button instead of being replaced.

set -e
cd "$(dirname "$0")/.."

# macOS search skips folders ending in ".noindex", so only the installed app
# shows up there.
echo "Building Folio…"
xcodebuild -project Folio.xcodeproj -scheme Folio -configuration Release \
    -derivedDataPath build.noindex -quiet build

app=/Applications/Folio.app
# `Updater.swift` looks here.
waiting="$HOME/Library/Application Support/Folio/Update.noindex/Folio.app"
if pgrep -x Folio > /dev/null; then target=$waiting; else target=$app; fi

# Copy next to the target first, so that a half-finished copy is never used.
mkdir -p "$(dirname "$target")"
rm -rf "$target.new"
ditto build.noindex/Build/Products/Release/Folio.app "$target.new"
codesign --verify "$target.new"
rm -rf "$target"
mv "$target.new" "$target"

if [[ $target == $waiting ]]; then
    echo "Folio is open. Click Update in its toolbar, or quit it, to switch to the new version."
else
    # An update that was still waiting is older than this one.
    rm -rf "$waiting"
    echo "Installed $app"
    # Only when a person runs this in a terminal.
    if [[ -t 1 ]]; then open "$app"; fi
fi
