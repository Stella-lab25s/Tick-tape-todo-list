#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="../Tick Tape.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$res"
swiftc -O -module-cache-path /tmp/tickModules *.swift -o "$app/Contents/MacOS/TickTape"
cp Paper.png "$res/"
cp Fonts/* "$res/"
if [ ! -e "$res/Tick.icns" ] || [ ../output/imagegen/TickTape-icon.png -nt "$res/Tick.icns" ]; then
dir=$(mktemp -d)/Tick.iconset
mkdir "$dir"
for i in 16 32 128 256 512; do
for n in 1 2; do
suffix=""
if [ "$n" = 2 ]; then suffix="@2x"; fi
sips -z $((i*n)) $((i*n)) ../output/imagegen/TickTape-icon.png --out "$dir/icon_${i}x${i}$suffix.png" >/dev/null
done
done
perl icon.pl "$dir" > "$res/Tick.icns"
fi
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>studio.ticktape.mac</string>
<key>CFBundleExecutable</key><string>TickTape</string>
<key>CFBundleName</key><string>Tick Tape</string>
<key>CFBundleIconFile</key><string>Tick</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.9.0</string>
<key>CFBundleVersion</key><string>900</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
