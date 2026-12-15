# Fangbuch — Setup

App #13: Angler-Fangbuch + Vereins-Fangliste (Fang in 30 Sekunden erfassen →
Statistik → Jahres-Fangmeldung als PDF für den Gewässerwart).
Nutzt `StudioKit`. **Kein Widget, keine App Group, kein Server, kein Konto.**
Einzige Permission: Kamera — und nur, wenn der Nutzer sie als Foto-Quelle wählt.

> **Ohne eigenen Mac?** → Bau läuft über **Codemagic** (Cloud). Anleitung: `docs/CODEMAGIC.md`.
> Es gibt genau **einen Nutzer-Schritt** — im Apple-Portal:

## 1. App-Eintrag in App Store Connect

1. App Store Connect → neue App „Fangbuch", Bundle-ID `de.appsjedewoche.fangbuch`.
2. Abo-Gruppe „Fangbuch Pro" + zwei Produkte anlegen — **Produkt-IDs exakt** (stehen so in
   `FangbuchConfig.swift` unter `subscriptionProductIDs`):
   - `de.appsjedewoche.fangbuch.pro.monthly` (1 Monat, **3,99 €**, 7-Tage-Gratis-Trial)
   - `de.appsjedewoche.fangbuch.pro.yearly` (1 Jahr, **24,99 €**, 7-Tage-Gratis-Trial)

Das war's — keine App Group nötig (kein Widget), kein Server, kein Account.

---

## Lokaler Mac-Weg (optional)

```bash
brew install xcodegen librsvg    # einmalig
cd Apps/Fangbuch
./generate.sh                    # rendert Icon + erzeugt Fangbuch.xcodeproj
open Fangbuch.xcodeproj
```

- **Lokal testen ohne echtes Abo:** Schema „Fangbuch" → Edit Scheme → Run →
  Options → StoreKit Configuration → `Fangbuch.storekit`.
- **DE + EN je einmal prüfen:** Scheme → Run → Options → App Language → Deutsch / English.
- **PDF-Check:** 1 Gewässer + ein paar Fänge anlegen → Toolbar „Fangliste" (Pro via
  StoreKit-Config) → Jahr wählen → Vorschau + „Als PDF exportieren".
