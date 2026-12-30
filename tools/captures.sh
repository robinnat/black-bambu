#!/bin/bash
# Exports the screens as PNG files at 2x. Example data only. The language of the Mac does not change.
# Usage: tools/captures.sh [folder, build/captures by default] [language: en, fr, de, es, it, pt-BR, ja, zh-Hans or ko] [a single screen]
#        tools/captures.sh --readme               # the screens of the README, in docs/screenshots
#        tools/captures.sh --printers [folder]    # the 16 models without a background, all at the same scale
# The names of the screens are in Captures/DemoStates.swift and Captures/main.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
screens=()
if [ "${1:-}" = "--readme" ]; then
    folder=docs/screenshots; language=en; region=en_US
    screens=(add filament filament-h2c-rack filament-h2d filament-missing history idle my-spools pause preparing print summary-history)
elif [ "${1:-}" = "--printers" ]; then
    folder="${2:-build/captures/printers}"; language=en; region=en_US; screens=(printers)
else
    folder="${1:-build/captures}"; language="${2:-en}"
    if [ -n "${3:-}" ]; then screens=("$3"); fi
    # The dates, the numbers and the currency of the country.
    case "$language" in
        en) region=en_US ;; pt-BR) region=pt_BR ;; ja) region=ja_JP ;; zh-Hans) region=zh_CN ;; ko) region=ko_KR ;; *) region="${language}_$(echo "$language" | tr a-z A-Z)" ;;
    esac
fi
mkdir -p "$folder"
xcodebuild -project BlackBambu.xcodeproj -scheme BlackBambuCaptures -configuration Debug -derivedDataPath build/dd build -quiet
export_screens() { build/dd/Build/Products/Debug/BlackBambuCaptures.app/Contents/MacOS/BlackBambuCaptures "$folder" "$@" -AppleLanguages "(\"$language\")" -AppleLocale "$region"; }
if [ ${#screens[@]} -eq 0 ]; then export_screens; else for screen in "${screens[@]}"; do export_screens "$screen"; done; fi
# The summary in the README is the one of December, with the prints of the history.
if [ "${1:-}" = "--readme" ]; then mv "$folder/summary-history.png" "$folder/summary.png"; fi
