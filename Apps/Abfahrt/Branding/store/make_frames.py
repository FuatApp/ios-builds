#!/usr/bin/env python3
"""Dashlight-Store-Bilder, lokal per Pillow. Eigene Gestaltung, nicht tools/store_frames.py.

    python Apps/Abfahrt/Branding/store/make_frames.py <ordner_mit_ci_shots> <ausgabe>

Liest de_NN_name_*.png / en_NN_name_*.png, schreibt <locale>_NN_name.png in 1284x2778.
Alle App-Inhalte sind echte CI-Screenshots; nur der Fotohintergrund von Bild 1 ist generiert
und als Modellansicht gekennzeichnet.
"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 1284, 2778
BG = (21, 23, 27)  # Grund der App, aus dem Screenshot gemessen
INK = (240, 238, 232)
AMBER = (244, 164, 58)
DIM = (150, 152, 158)
FONT = r"C:\Windows\Fonts\bahnschrift.ttf"
HERE = os.path.dirname(os.path.abspath(__file__))

# Szene: (Quelle, Zeile weiß, Zeile bernstein)
TEXT = {
    "de": {
        "cockpit": ("Dein Auto-Display.", "Dein Design."),
        "studio": ("Sieben Zifferblätter.", "Deine Farbe, dein Foto."),
        "widgets": ("Fotos, Uhr, Countdown.", "Alles an einem Ort."),
        "parking": ("Wo steht das Auto?", "Und wie lange noch?"),
        "trips": ("Deine Fahrten.", "Ganz ohne GPS."),
        "setup": ("Klappt etwas nicht?", "Der Check zeigt, woran es liegt."),
    },
    "en": {
        "cockpit": ("Your car display.", "Your design."),
        "studio": ("Seven clock faces.", "Your color, your photo."),
        "widgets": ("Photos, clock, countdown.", "All in one place."),
        "parking": ("Where's the car?", "And how long is left?"),
        "trips": ("Your drives.", "No GPS needed."),
        "setup": ("Something not working?", "The check shows you why."),
    },
}
NOTE = {
    "de": ("Modellansicht. Das echte Layout legt iOS je Auto fest.", "Echte Zifferblätter aus der App"),
    "en": ("Model view. iOS sets the actual layout for each car.", "Real faces from the app"),
}
ORDER = [("studio", "09_studio"), ("widgets", "02_widgets"), ("parking", "04_parking"),
         ("trips", "03_trips"), ("setup", "05_setup")]
LOCALES = {"de": ["de-DE"], "en": ["en-US", "en-GB", "es-MX"]}


def font(size, weight=b"Bold"):
    f = ImageFont.truetype(FONT, size)
    f.set_variation_by_name(weight)
    return f


def shot(folder, lang, name):
    return Image.open(glob.glob(os.path.join(folder, f"{lang}_{name}_*.png"))[0]).convert("RGB")


def fit(draw, text, max_w, start, weight=b"Bold"):
    size = start
    while draw.textlength(text, font=font(size, weight)) > max_w:
        size -= 2
    return font(size, weight)


def ticks(draw, y):
    """Skalenstrich der App als durchgehendes Signet."""
    for i, x in enumerate(range(70, W - 69, 19)):
        major = i % 10 == 0
        draw.rectangle([x, y, x + (4 if major else 2), y + (26 if major else 13)],
                       fill=AMBER if major else (92, 94, 100))


def header(img, l1, l2, y=170):
    d = ImageDraw.Draw(img)
    ticks(d, y - 62)
    f1 = fit(d, l1, W - 140, 104)
    f2 = fit(d, l2, W - 140, min(f1.size, 104))
    d.text((70, y), l1, font=f1, fill=INK)
    d.text((70, y + f1.size + 18), l2, font=f2, fill=AMBER)
    return y + f1.size + f2.size + 18


def rounded(im, r):
    mask = Image.new("L", (im.width * 2, im.height * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, mask.width - 1, mask.height - 1], r * 2, fill=255)
    im = im.convert("RGBA")
    im.putalpha(mask.resize(im.size, Image.LANCZOS))
    return im


def phone(img, screen, top, width=1000):
    """Echter Screenshot im schlanken Rahmen; läuft unten aus dem Bild."""
    x = (W - width) // 2
    h = int(screen.height * width / screen.width)
    s = rounded(screen.resize((width, h), Image.LANCZOS), 64)
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([x - 16, top - 6, x + width + 16, top + h + 60], 84, fill=(0, 0, 0, 170))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(28)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([x - 14, top - 14, x + width + 14, top + h + 14], 78, fill=(9, 10, 12), outline=(74, 76, 82), width=3)
    img.alpha_composite(s, (x, top))


def fade(img_arr, top, bottom):
    """Blendet den Fotostreifen oben und unten in den Grund über."""
    h = img_arr.shape[0]
    a = np.ones(h)
    a[:top] = np.linspace(0, 1, top) ** 1.4
    a[h - bottom:] = np.linspace(1, 0, bottom) ** 1.4
    a = a[:, None, None]
    return (img_arr * a + np.array(BG) * (1 - a)).astype(np.uint8)


def cockpit(lang, folder):
    img = Image.new("RGBA", (W, H), BG + (255,))

    # Fotostreifen: Nacht, Armaturenbrett. Die generierte Anzeige im Foto wird ganz verdeckt.
    src = Image.open(os.path.join(HERE, "cockpit_night.png")).convert("RGB")
    k = W / 642
    band_h = 1240
    band = src.crop((229, 150, 871, 150 + int(band_h / k))).resize((W, band_h), Image.BICUBIC)

    # Echte Anzeige aus dem Cockpit-Screenshot.
    display = shot(folder, lang, "08_cockpit").crop((83, 472, 1201, 985))
    dw = 1040
    dh = int(display.height * dw / display.width)
    dx, dy = (W - dw) // 2, 352
    display = rounded(display.resize((dw, dh), Image.LANCZOS), 26)

    lit = Image.new("RGB", band.size, (0, 0, 0))
    lit.paste(display, (dx, dy), display)
    arr = np.array(band, dtype=np.float32)
    arr = np.clip(arr + np.array(lit.filter(ImageFilter.GaussianBlur(60)), dtype=np.float32) * 0.5, 0, 255)
    # Feines Korn verdeckt die Weichheit der Vergrößerung.
    arr = np.clip(arr + np.random.default_rng(7).normal(0, 2.4, arr.shape[:2])[..., None], 0, 255)
    band = Image.fromarray(fade(arr, 170, 210)).convert("RGBA")
    d = ImageDraw.Draw(band)
    d.rounded_rectangle([dx - 16, dy - 16, dx + dw + 16, dy + dh + 16], 38, fill=(4, 4, 5), outline=(70, 66, 60), width=3)
    band.alpha_composite(display, (dx, dy))
    img.alpha_composite(band, (0, 400))
    header(img, *TEXT[lang]["cockpit"])

    d = ImageDraw.Draw(img)
    note, faces_label = NOTE[lang]
    y = 1640
    d.text((70, y), note, font=fit(d, note, W - 140, 36, b"Regular"), fill=DIM)

    # Echte Zifferblätter aus dem Widget-Studio.
    y += 80
    ticks(d, y)
    d.text((70, y + 48), faces_label, font=font(50, b"SemiBold"), fill=INK)
    grid = shot(folder, lang, "09_studio").crop((0, 1390, 1284, 2118))
    img.paste(grid, (45, y + 118))
    return img.convert("RGB")


def scene(lang, folder, key, src):
    img = Image.new("RGBA", (W, H), BG + (255,))
    end = header(img, *TEXT[lang][key])
    phone(img, shot(folder, lang, src), end + 62)
    return img.convert("RGB")


def main(folder, out):
    os.makedirs(out, exist_ok=True)
    for lang, locales in LOCALES.items():
        frames = [("01_cockpit", cockpit(lang, folder))]
        for i, (key, src) in enumerate(ORDER, 2):
            frames.append((f"{i:02d}_{key}", scene(lang, folder, key, src)))
        for name, im in frames:
            assert im.size == (W, H)
            for loc in locales:
                im.save(os.path.join(out, f"{loc}_{name}.png"), optimize=True)
    print(len(os.listdir(out)), "Bilder in", out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
