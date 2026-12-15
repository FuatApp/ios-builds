#!/usr/bin/env bash
# Erzeugt Fangbuch.xcodeproj aus project.yml. Voraussetzung: `brew install xcodegen`.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "❌ XcodeGen fehlt. Installieren mit: brew install xcodegen"
  exit 1
fi

# App-Icon aus SVG rendern (idempotent). Hart abbrechen, wenn der Renderer fehlt — sonst
# referenziert der Asset-Katalog ein nicht existierendes icon-1024.png und der Build scheitert
# erst später mit einer unklaren Meldung.
if ! ../../tools/generate-icon.sh .; then
  echo "❌ App-Icon konnte nicht erzeugt werden. SVG-Renderer installieren: brew install librsvg imagemagick"
  exit 1
fi

# Werbe-SDK wie im Release einbinden. Testlaeufe ohne SDK: FANGBUCH_ADS_SDK=false ./generate.sh
export FANGBUCH_ADS_SDK="${FANGBUCH_ADS_SDK:-true}"
xcodegen generate
echo "✅ Fangbuch.xcodeproj erzeugt. Öffnen mit: open Fangbuch.xcodeproj"
