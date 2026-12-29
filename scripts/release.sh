#!/bin/zsh
# Makes a version of Folio for other people.
#
#     ./scripts/release.sh 1.1 "What is new"             only makes the files
#     ./scripts/release.sh 1.1 "What is new" --publish   also puts them online
#
# People download Folio.dmg. Copies that are installed already read release.json
# and download Folio.zip by themselves.

set -e
cd "$(dirname "$0")/.."
version=$1 notes=$2
[[ $version =~ '^[0-9]+(\.[0-9]+)+$' && -n $notes ]] || { echo 'Usage: ./scripts/release.sh 1.1 "What is new" [--publish]'; exit 1 }

project=Folio.xcodeproj/project.pbxproj
repository=$(sed -n 's/.*static let repository = "\(.*\)"/\1/p' Folio/OnlineUpdates.swift)
if [[ $3 == --publish ]]; then
    [[ -n $repository ]] || { echo "Fill in the repository in OnlineUpdates.swift first."; exit 1 }
    grep -q 'static let publicKey = ".' Folio/OnlineUpdates.swift || { echo "Fill in the public key in OnlineUpdates.swift first."; exit 1 }
    [[ -z $(git status --porcelain) ]] || { echo "Commit your changes first."; exit 1 }
fi

echo "Testing…"
xcodebuild -project Folio.xcodeproj -scheme Folio -derivedDataPath build.noindex -quiet test

echo "Building Folio $version…"
xcodebuild -project Folio.xcodeproj -scheme Folio -configuration Release -derivedDataPath build.noindex \
    -quiet MARKETING_VERSION=$version ONLY_ACTIVE_ARCH=NO clean build
app=build.noindex/Build/Products/Release/Folio.app
codesign --verify --strict $app
minimum=$(plutil -extract LSMinimumSystemVersion raw $app/Contents/Info.plist)

out=build.noindex/Folio-$version
rm -rf $out
mkdir -p $out
ditto -c -k --keepParent $app $out/Folio.zip

# The disk image shows Folio, the Applications folder and the first steps.
hdiutil create -quiet -volname Folio -size 40m -fs HFS+ $out/draft.dmg
disk=$(mktemp -d)
hdiutil attach -quiet -nobrowse -mountpoint $disk $out/draft.dmg
trap 'hdiutil detach -quiet -force $disk 2>/dev/null || true' EXIT
ditto $app $disk/Folio.app
ln -s /Applications $disk/Applications
swift scripts/disk-image.swift $disk
hdiutil detach -quiet $disk
hdiutil convert -quiet $out/draft.dmg -format UDZO -o $out/Folio.dmg
rm $out/draft.dmg
swift scripts/sign.swift release $out/Folio.zip $version $minimum "$FOLIO_KEY" > $out/release.json
echo "Made $out"

if [[ $3 == --publish ]]; then
    # Copies built here later must count as this version or newer.
    sed -i '' "s/MARKETING_VERSION = .*;/MARKETING_VERSION = $version;/" $project
    git diff --quiet || git commit -qam "Release $version"
    git tag v$version
    git push -q origin HEAD v$version
    gh release create v$version --repo $repository --verify-tag --title "Folio $version" --notes "$notes" \
        $out/Folio.dmg $out/Folio.zip $out/release.json
    echo "Published Folio $version"
fi
