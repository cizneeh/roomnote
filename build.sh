#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
configuration=${1:-release}
swift build -c "$configuration"
bin=$(swift build -c "$configuration" --show-bin-path)
icons=".build/Roomnote.iconset"
app=Roomnote.app
mkdir -p "$icons" "$app/Contents/MacOS" "$app/Contents/Resources"
swift Tools/Icon.swift "$icons"
iconutil -c icns "$icons" -o "$app/Contents/Resources/Roomnote.icns"
install -m 644 Tools/Info.plist "$app/Contents/Info.plist"
install -m 755 "$bin/RoomnoteDesktop" "$app/Contents/MacOS/RoomnoteDesktop"
install -m 755 "$bin/roomnote" ./roomnote
codesign --force --sign - "$app"
codesign --verify --strict "$app"
