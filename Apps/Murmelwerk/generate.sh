#!/usr/bin/env bash
# Baut Murmelwerk.xcodeproj aus project.yml (Mac: brew install xcodegen librsvg imagemagick).
set -euo pipefail
cd "$(dirname "$0")"
command -v xcodegen >/dev/null 2>&1 || { echo "xcodegen fehlt (brew install xcodegen)"; exit 1; }
../../tools/generate-icon.sh . || { echo "Icon nicht gerendert (brew install librsvg imagemagick)"; exit 1; }
# Standard = Release mit Werbe-SDK; für Testläufe: MURMELWERK_LEVELPLAY=false ./generate.sh
export MURMELWERK_LEVELPLAY="${MURMELWERK_LEVELPLAY:-true}"
xcodegen generate
echo "Murmelwerk.xcodeproj bereit."
