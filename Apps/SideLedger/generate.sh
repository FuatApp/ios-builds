#!/usr/bin/env bash
# Erzeugt SideLedger.xcodeproj aus project.yml. Voraussetzung: `brew install xcodegen`.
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

# Werbe-SDK (levelplay.yml) standardmaessig verlinken wie im Release.
# Fuer Test- und Screenshot-Laeufe ohne Werbe-Code: SIDELEDGER_LEVELPLAY=false ./generate.sh
export SIDELEDGER_LEVELPLAY="${SIDELEDGER_LEVELPLAY:-true}"
xcodegen generate
echo "✅ SideLedger.xcodeproj erzeugt. Öffnen mit: open SideLedger.xcodeproj"
