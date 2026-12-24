#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v jazzy >/dev/null 2>&1; then
    echo "Install Jazzy and make sure it is on PATH." >&2
    exit 1
fi

# Use iOS declarations even when the host Mac can build both platforms.
build_dir="$PWD/.build/jazzy"
arch="$(uname -m)"
xcodebuild build -quiet -scheme Wave -configuration Debug \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$build_dir" \
    ARCHS="$arch" ONLY_ACTIVE_ARCH=YES

# SourceKit can parse the macOS side of conditional declarations when building
# on a Mac. Give Jazzy the actual public symbols from the iOS module.
scratch="$(mktemp -d "$build_dir/reference.XXXXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
mkdir "$scratch/symbols"
xcrun swift-symbolgraph-extract -module-name Wave -minimum-access-level public \
    -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
    -target "$arch-apple-ios13.0-simulator" \
    -I "$build_dir/Build/Products/Debug-iphonesimulator" \
    -output-dir "$scratch/symbols"

args=(
    --module Wave
    --author "Janum Trivedi"
    --author_url https://github.com/jtrivedi
    --title Wave
    --sdk iphonesimulator
    --swift-build-tool symbolgraph
    --symbolgraph-directory "$scratch/symbols"
    --output "$scratch/site"
    --theme fullwidth
    --readme README.md
)
if [[ -f Sources/Wave/Documentation.docc/Documentation.md ]]; then
    args+=(--documentation "Sources/Wave/Documentation.docc/*.md")
fi
jazzy "${args[@]}"

# Publish only the web reference. Jazzy also generates a duplicate Dash bundle
# and a report with machine-local paths, neither of which belongs in the site.
mkdir -p docs/Assets
cp -R "$scratch/site"/{*.html,Classes,Enums,Extensions,Protocols,css,img,js,badge.svg,search.json} docs/
cp Assets/Logo.png Assets/Retargeting.gif docs/Assets
if [[ -f Assets/jazzy.css ]]; then
    cp Assets/jazzy.css docs/css/jazzy.css
fi

if [[ -t 1 && -f docs/index.html ]]; then
    open docs/index.html
fi
