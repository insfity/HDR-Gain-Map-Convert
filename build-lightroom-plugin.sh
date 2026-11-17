#!/bin/bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: bash build-lightroom-plugin.sh OUTPUT_DIRECTORY" >&2
    exit 2
fi

project_dir="$(cd "$(dirname "$0")" && pwd)"
source_dir="$project_dir/LightroomPlugin"
plugin_name="HDR Gain Map HEIC.lrplugin"
mkdir -p "$1"
output_dir="$(cd "$1" && pwd)"
destination="$output_dir/$plugin_name"
if [[ -e "$destination" || -L "$destination" ]]; then
    echo "A plug-in already exists at $destination. Choose another output directory." >&2
    exit 1
fi

build_dir="$(mktemp -d "$output_dir/.lightroom-plugin.XXXXXXXX")"
trap 'rm -rf "$build_dir"' EXIT
plugin="$build_dir/$plugin_name"
helper="$plugin/hdr-gain-map-export"
mkdir "$plugin"

xcrun swiftc -O \
    -target arm64-apple-macosx15.5 \
    -module-cache-path "$build_dir/ModuleCache" \
    "$project_dir/HDR Gain Map Convert/Library/Converter.swift" \
    "$source_dir/ExportCommand.swift" \
    -o "$helper"
codesign --force --sign - "$helper"
codesign --verify --strict "$helper"
cp "$source_dir/Info.lua" "$source_dir/ExportServiceProvider.lua" "$plugin/"
mv "$plugin" "$destination"
printf '%s\n' "$destination"
