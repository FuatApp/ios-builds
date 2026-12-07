#!/usr/bin/env bash
# Erzeugt Krempel.xcodeproj aus project.yml. Voraussetzung: `brew install xcodegen librsvg imagemagick`.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "XcodeGen fehlt. Installieren mit: brew install xcodegen"
  exit 1
fi

# App-Icon aus Branding/AppIcon.svg rendern (idempotent); ohne Renderer abbrechen.
if ! ../../tools/generate-icon.sh .; then
  echo "App-Icon konnte nicht erzeugt werden. SVG-Renderer installieren: brew install librsvg imagemagick"
  exit 1
fi

# Release-Stand: Werbe-SDK verlinken. Testläufe ohne SDK: KREMPEL_LEVELPLAY=false ./generate.sh
export KREMPEL_LEVELPLAY="${KREMPEL_LEVELPLAY:-true}"
xcodegen generate
echo "Krempel.xcodeproj erzeugt. Öffnen mit: open Krempel.xcodeproj"
