#!/bin/bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: bash build-local.sh OUTPUT_DIRECTORY" >&2
    exit 2
fi

project_dir="$(cd "$(dirname "$0")" && pwd)"
app_name="HDR Gain Map Convert"
source_dir="$project_dir/$app_name"
minimum_macos=15.5
build_dir="$(mktemp -d "${TMPDIR:-/tmp}/hdr-gain-map.XXXXXXXX")"
trap 'rm -rf "$build_dir"' EXIT

app="$build_dir/$app_name.app"
contents="$app/Contents"
resources="$contents/Resources"
iconset="$build_dir/AppIcon.iconset"
mkdir -p "$contents/MacOS" "$resources" "$iconset"

# The monochrome gain-map kernel is compiled by Core Image at runtime.
xcrun swiftc -O \
    -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
    -target "$(uname -m)-apple-macosx$minimum_macos" \
    -module-cache-path "$build_dir/ModuleCache" \
    "$source_dir/HDR_Gain_Map_ConvertApp.swift" \
    "$source_dir/ContentView.swift" \
    "$source_dir/Library/Converter.swift" \
    -o "$contents/MacOS/$app_name"

cp -R "$source_dir/"*.lproj "$resources/"
icons="$source_dir/Assets.xcassets/AppIcon.appiconset"
for size in 16 32 128 256 512; do
    cp "$icons/icon-$size.png" "$iconset/icon_${size}x${size}.png"
    cp "$icons/icon-$((size * 2)).png" "$iconset/icon_${size}x${size}@2x.png"
done
iconutil -c icns "$iconset" -o "$resources/AppIcon.icns"

cat > "$contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleExecutable</key><string>$app_name</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>org.vincenttsang.HDR-Gain-Map-Convert</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>$app_name</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>2.6.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.photography</string>
    <key>LSMinimumSystemVersion</key><string>$minimum_macos</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
EOF

plutil -lint "$contents/Info.plist"
codesign --force --sign - \
    --entitlements "$source_dir/HDR_Gain_Map_Convert.entitlements" "$app"
codesign --verify --strict "$app"

mkdir -p "$1"
output_dir="$(cd "$1" && pwd)"
destination="$output_dir/$app_name.app"
if [[ -e "$destination" || -L "$destination" ]]; then
    echo "An app already exists at $destination. Choose another output directory." >&2
    exit 1
fi
mv "$app" "$destination"
printf '%s\n' "$destination"
