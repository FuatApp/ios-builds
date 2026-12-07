#!/usr/bin/env bash
# Rendert das App-Icon-SVG in ALLE iPhone-Icon-Größen + schreibt Contents.json.
# Apple-Upload-Validierung verlangt echte Größen (Fehler 90022) — Single-Size reicht nicht.
# Aufruf: tools/generate-icon.sh <app-verzeichnis>     Beispiel: tools/generate-icon.sh Apps/Shelf
set -euo pipefail

APP_DIR="${1:?Bitte App-Verzeichnis angeben, z.B. Apps/Shelf}"
SVG="$APP_DIR/Branding/AppIcon.svg"
OUT_DIR="$APP_DIR/Resources/Assets.xcassets/AppIcon.appiconset"
# Hintergrundfarbe fürs Alpha-Entfernen: pro App in Branding/icon-bg.txt (Hex), sonst Weiß.
BG=$(cat "$APP_DIR/Branding/icon-bg.txt" 2>/dev/null || echo "#FFFFFF")

[ -f "$SVG" ] || { echo "❌ SVG nicht gefunden: $SVG"; exit 1; }
mkdir -p "$OUT_DIR"

render() { # $1=Pixelgröße $2=Ausgabedatei
  local px="$1" out="$2"
  if command -v rsvg-convert >/dev/null 2>&1; then
    rsvg-convert -w "$px" -h "$px" "$SVG" -o "$out"
  elif command -v cairosvg >/dev/null 2>&1; then
    cairosvg "$SVG" -W "$px" -H "$px" -o "$out"
  elif command -v magick >/dev/null 2>&1; then
    magick -background none -density 384 "$SVG" -resize "${px}x${px}" "$out"
  elif command -v convert >/dev/null 2>&1; then
    convert -background none -density 384 "$SVG" -resize "${px}x${px}" "$out"
  else
    echo "❌ Kein SVG-Renderer gefunden (brew install librsvg imagemagick)"; exit 1
  fi
}

# App-Store-Icons dürfen KEINEN Alpha-Kanal haben (ITMS-90717).
strip_alpha() { # $1=Datei
  if command -v magick >/dev/null 2>&1; then
    magick "$1" -background "$BG" -alpha remove -alpha off "$1"
  elif command -v convert >/dev/null 2>&1; then
    convert "$1" -background "$BG" -alpha remove -alpha off "$1"
  else
    echo "⚠️  ImageMagick fehlt — Alpha-Kanal nicht entfernt (Upload-Risiko)."; return 1
  fi
}

# Punkte@Skalierung → Pixel (iPhone-only, TARGETED_DEVICE_FAMILY=1)
SLOTS="20:2:40 20:3:60 29:2:58 29:3:87 40:2:80 40:3:120 60:2:120 60:3:180"
for slot in $SLOTS; do
  pts="${slot%%:*}"; rest="${slot#*:}"; scale="${rest%%:*}"; px="${rest#*:}"
  f="$OUT_DIR/icon-${pts}@${scale}x.png"
  render "$px" "$f"; strip_alpha "$f" || true
done
render 1024 "$OUT_DIR/icon-1024.png"; strip_alpha "$OUT_DIR/icon-1024.png" || true

# iPad-Apps (TARGETED_DEVICE_FAMILY "1,2"): Datei Branding/ipad als Schalter -> iPad-Groessen zusaetzlich
# (sonst lehnt der Upload die App ab: 152x152 und 167x167 fehlen, Fehler 90022/90023).
IPAD=0
[ -f "$APP_DIR/Branding/ipad" ] && IPAD=1
if [ "$IPAD" = 1 ]; then
  for slot in 20:1:20 20:2:40 29:1:29 29:2:58 40:1:40 40:2:80 76:1:76 76:2:152 83.5:2:167; do
    pts="${slot%%:*}"; rest="${slot#*:}"; scale="${rest%%:*}"; px="${rest#*:}"
    f="$OUT_DIR/ipad-${pts}@${scale}x.png"
    render "$px" "$f"; strip_alpha "$f" || true
  done
fi

cat > "$OUT_DIR/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "icon-20@2x.png",  "idiom" : "iphone", "scale" : "2x", "size" : "20x20" },
    { "filename" : "icon-20@3x.png",  "idiom" : "iphone", "scale" : "3x", "size" : "20x20" },
    { "filename" : "icon-29@2x.png",  "idiom" : "iphone", "scale" : "2x", "size" : "29x29" },
    { "filename" : "icon-29@3x.png",  "idiom" : "iphone", "scale" : "3x", "size" : "29x29" },
    { "filename" : "icon-40@2x.png",  "idiom" : "iphone", "scale" : "2x", "size" : "40x40" },
    { "filename" : "icon-40@3x.png",  "idiom" : "iphone", "scale" : "3x", "size" : "40x40" },
    { "filename" : "icon-60@2x.png",  "idiom" : "iphone", "scale" : "2x", "size" : "60x60" },
    { "filename" : "icon-60@3x.png",  "idiom" : "iphone", "scale" : "3x", "size" : "60x60" },
    { "filename" : "icon-1024.png",   "idiom" : "ios-marketing", "scale" : "1x", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON

if [ "$IPAD" = 1 ]; then
  python3 - "$OUT_DIR/Contents.json" <<'PY' || { echo "iPad-Eintraege konnten nicht geschrieben werden"; exit 1; }
import json, sys
p = sys.argv[1]
d = json.load(open(p))
for pts, sc in [("20", 1), ("20", 2), ("29", 1), ("29", 2), ("40", 1), ("40", 2), ("76", 1), ("76", 2), ("83.5", 2)]:
    d["images"].append({"filename": f"ipad-{pts}@{sc}x.png", "idiom": "ipad", "scale": f"{sc}x", "size": f"{pts}x{pts}"})
json.dump(d, open(p, "w"), indent=1)
PY
fi

echo "✅ Icon-Satz erzeugt in: $OUT_DIR (BG: $BG)"
