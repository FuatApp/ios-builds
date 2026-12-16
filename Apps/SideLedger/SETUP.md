# SideLedger — Setup

App #2: Steuerrücklagen-Rechner für Selbstständige (Einnahmen erfassen → Rücklage sehen →
Report teilen) + **Home-Screen-Widget**. Nutzt `StudioKit`.

> **Ohne eigenen Mac?** → Bau läuft über **Codemagic** (Cloud). Anleitung: `docs/CODEMAGIC.md`.
> Es gibt genau **zwei Nutzer-Schritte** — beide im Apple-Portal:

## 1. App-Eintrag in App Store Connect
1. App Store Connect → neue App „SideLedger", Bundle-ID `de.appsjedewoche.sideledger`.
2. Abo-Gruppe „SideLedger Pro" + zwei Produkte anlegen — **Produkt-IDs exakt** (stehen so in
   `SideLedgerConfig.swift` unter `subscriptionProductIDs`):
   - `de.appsjedewoche.sideledger.pro.monthly` (1 Monat, **4,99 €**, 7-Tage-Gratis-Trial)
   - `de.appsjedewoche.sideledger.pro.yearly` (1 Jahr, **29,99 €**, 7-Tage-Gratis-Trial)

## 2. App Group (für das Widget)
App + Widget teilen Daten über die App Group `group.de.appsjedewoche.sideledger`.
Im Apple Developer Portal einmal anlegen und den App-IDs `de.appsjedewoche.sideledger`
**und** `de.appsjedewoche.sideledger.widget` zuweisen (siehe `docs/CODEMAGIC.md`).

---

## Lokaler Mac-Weg (optional)

```bash
brew install xcodegen librsvg    # einmalig
cd Apps/SideLedger
./generate.sh                    # rendert Icon + erzeugt SideLedger.xcodeproj
open SideLedger.xcodeproj
```

- **Lokal testen ohne echtes Abo:** Schema „SideLedger" → Edit Scheme → Run →
  Options → StoreKit Configuration → `SideLedger.storekit`.
- **DE + EN je einmal prüfen:** Scheme → Run → Options → App Language → Deutsch / English.
- Keine Permissions, kein Server, kein Account — es gibt nichts weiter einzurichten.
