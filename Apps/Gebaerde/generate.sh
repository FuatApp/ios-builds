#!/usr/bin/env bash
# Erzeugt Fingra.xcodeproj aus project.yml. Voraussetzung: `brew install xcodegen librsvg imagemagick`.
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

# Release-Stand: Werbe-SDK verlinken. Testläufe ohne SDK: FINGRA_LEVELPLAY=false ./generate.sh
export FINGRA_LEVELPLAY="${FINGRA_LEVELPLAY:-true}"
xcodegen generate
echo "Fingra.xcodeproj erzeugt. Öffnen mit: open Fingra.xcodeproj"
