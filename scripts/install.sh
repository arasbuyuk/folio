#!/bin/zsh
# Builds Folio and puts it in your Applications folder. Run it again after a
# change to update the installed app:
#
#     ./scripts/install.sh

set -e
cd "$(dirname "$0")/.."

if pgrep -x Folio > /dev/null; then
    echo "Folio is open. Quit it first (Cmd+Q), then run this again."
    exit 1
fi

echo "Building Folio…"
xcodebuild -project Folio.xcodeproj -scheme Folio -configuration Release \
    -derivedDataPath build -quiet build

# Copy next to the old version first, so a failed copy leaves that one working.
app=/Applications/Folio.app
ditto build/Build/Products/Release/Folio.app "$app.new"
rm -rf "$app"
mv "$app.new" "$app"
echo "Installed $app"
open "$app"
