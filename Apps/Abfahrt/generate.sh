#!/usr/bin/env bash
# Erzeugt Abfahrt.xcodeproj aus project.yml. Voraussetzung: `brew install xcodegen librsvg imagemagick`.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "XcodeGen fehlt. Installieren mit: brew install xcodegen"
  exit 1
fi

# App-Icon aus Branding/AppIcon.svg rendern (idempotent). Hart abbrechen, wenn der Renderer fehlt.
if ! ../../tools/generate-icon.sh .; then
  echo "App-Icon konnte nicht erzeugt werden. SVG-Renderer installieren: brew install librsvg imagemagick"
  exit 1
fi

# Start.io SDK (Reserve-Anbieter) in fester Version + Pruefsumme nach Vendor/ holen. Scheitert das,
# wird ohne Start.io gebaut (LevelPlay kommt per SPM; StartioProvider ist per canImport geschuetzt).
if bash ../../tools/fetch-startio.sh .; then
  export ABFAHRT_STARTIO=true
else
  echo "Start.io SDK nicht geladen/geprueft - Build ohne Start.io."
  export ABFAHRT_STARTIO=false
fi

xcodegen generate
echo "Abfahrt.xcodeproj erzeugt. Oeffnen mit: open Abfahrt.xcodeproj"
