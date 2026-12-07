#!/usr/bin/env python3
"""Validiert alle .strings-Dateien im Repo (Format: "key" = "wert";).

Fängt genau die Fehlerklasse, die CI-Build 6a50239d gekillt hat: ein unescaptes
ASCII-Anführungszeichen im Wert beendet den String vorzeitig → Xcode-Fehler
"Couldn't parse property list". Aufruf: python tools/validate_strings.py
Exit-Code 0 = alles valide.
"""
import glob
import sys

BACKSLASH = chr(92)
QUOTE = chr(34)


def parse(path: str) -> bool:
    text = open(path, encoding="utf-8-sig").read()
    i, n, line = 0, len(text), 1
    ok = True

    def err(msg: str) -> bool:
        print(f"FEHLER {path}:{line}: {msg}")
        return False

    def readstr(j: int) -> int:
        nonlocal line
        j += 1
        while j < n:
            ch = text[j]
            if ch == BACKSLASH:
                j += 2
                continue
            if ch == QUOTE:
                return j + 1
            if ch == "\n":
                line += 1
            j += 1
        return -1

    while i < n:
        c = text[i]
        if c == "\n":
            line += 1
            i += 1
            continue
        if c in " \t\r":
            i += 1
            continue
        if text.startswith("/*", i):
            j = text.find("*/", i)
            if j < 0:
                return err("Kommentar nicht geschlossen")
            line += text.count("\n", i, j)
            i = j + 2
            continue
        if text.startswith("//", i):
            j = text.find("\n", i)
            i = n if j < 0 else j
            continue
        if c != QUOTE:
            return err(f"erwartet Anfuehrungszeichen, fand {c!r}")
        i = readstr(i)
        if i < 0:
            return err("Key-String nicht geschlossen")
        while i < n and text[i] in " \t":
            i += 1
        if i >= n or text[i] != "=":
            return err("erwartet =")
        i += 1
        while i < n and text[i] in " \t":
            i += 1
        if i >= n or text[i] != QUOTE:
            return err("erwartet Wert-String")
        i = readstr(i)
        if i < 0:
            return err("Wert-String nicht geschlossen")
        while i < n and text[i] in " \t":
            i += 1
        if i >= n or text[i] != ";":
            return err("erwartet Semikolon")
        i += 1
    return ok


def main() -> int:
    files = sorted(
        glob.glob("Apps/*/Resources/**/*.strings", recursive=True)
        + glob.glob("Apps/*/Widget/**/*.strings", recursive=True)
    )
    ok = True
    for f in files:
        if not parse(f):
            ok = False
    print(f"{len(files)} Dateien geprueft:", "ALLE VALIDE" if ok else "FEHLER GEFUNDEN")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
