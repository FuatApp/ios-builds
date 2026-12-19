# Doughy — Setup

App #23: Sauerteig-Starter als Tamagotchi — Glas mit Gesicht, ehrlich abgeleitet vom
echten Fütterungszustand. Fütterungs-Erinnerungen, Backjournal, Bäcker-Prozent-Rechner,
**Home-Screen-Widget**. Nutzt `StudioKit`. Kein Server, kein Konto.
Permissions: Kamera (nur wenn der Nutzer sie als Foto-Quelle fürs Brot wählt) +
Foto-Sichern (nur „Bild sichern" im Share-Sheet) + lokale Mitteilungen.

> **Ohne eigenen Mac?** → Bau läuft über **Codemagic** (Cloud). Anleitung: `docs/CODEMAGIC.md`.

## Wichtig: App Group (für das Widget) — VOR dem ersten Release-Build!
App + Widget teilen Daten über die App Group `group.de.appsjedewoche.doughy`. Im Apple
Developer Portal anlegen und **beiden** App-IDs zuweisen (`tools/portal_appgroups.py`
macht das per API — vor dem ersten Release-Build ausführen, sonst scheitert das Signing):
- `de.appsjedewoche.doughy`
- `de.appsjedewoche.doughy.widget`

## 1. App-Eintrag in App Store Connect

1. App Store Connect → neue App „Doughy", Bundle-ID `de.appsjedewoche.doughy`.
2. Abo-Gruppe „Doughy Pro" + zwei Produkte anlegen — **Produkt-IDs exakt** (stehen so in
   `DoughyConfig.swift` unter `subscriptionProductIDs`):
   - `de.appsjedewoche.doughy.pro.monthly` (1 Monat, **3,99 €**, 7-Tage-Gratis-Trial)
   - `de.appsjedewoche.doughy.pro.yearly` (1 Jahr, **24,99 €**, 7-Tage-Gratis-Trial)
3. Nach dem Anlegen: `appStoreID` in `DoughyConfig.swift` nachtragen (Rate-Deeplink).

## Lokaler Mac-Weg (optional)

```bash
brew install xcodegen librsvg    # einmalig
cd Apps/Doughy
./generate.sh                    # rendert Icon + erzeugt Doughy.xcodeproj
open Doughy.xcodeproj
```

- **Lokal testen ohne echtes Abo:** Schema „Doughy" → Edit Scheme → Run →
  Options → StoreKit Configuration → `Doughy.storekit`.
- **DE + EN je einmal prüfen:** Scheme → Run → Options → App Language → Deutsch / English.
- **Charakter-Check:** Starter anlegen → füttern (Glas isst, Füllstand steigt) →
  Kühlschrank-Toggle (Nachtmütze) → Widget hinzufügen (small + medium).
- **Free-Limits:** 2. Starter und 11. Brot öffnen die Paywall; Füttern/Erinnerung
  bleiben für den 1. Starter immer frei (3.1.1).
