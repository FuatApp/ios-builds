#!/usr/bin/env bash
# Baut Lumenspur.xcodeproj aus project.yml. Braucht: brew install xcodegen librsvg imagemagick
set -euo pipefail
cd "$(dirname "$0")"

command -v xcodegen >/dev/null 2>&1 || { echo "XcodeGen fehlt (brew install xcodegen)"; exit 1; }
../../tools/generate-icon.sh . || { echo "Icon-Rendering fehlgeschlagen (brew install librsvg imagemagick)"; exit 1; }

# Standard: Release-Stand mit Werbe-SDK. Tests ohne SDK: LUMENSPUR_LEVELPLAY=false ./generate.sh
export LUMENSPUR_LEVELPLAY="${LUMENSPUR_LEVELPLAY:-true}"
xcodegen generate
echo "Lumenspur.xcodeproj ist fertig."
