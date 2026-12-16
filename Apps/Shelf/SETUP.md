# Shelf — Setup & „Push"

App #1: Lese-Tracker mit teilbarer „Year in Books"-Karte + **Home-Screen-Widget**. Nutzt `StudioKit`.

> **Ohne eigenen Mac?** → Bau läuft über **Codemagic** (Cloud). Anleitung: `docs/CODEMAGIC.md`.
> Die folgenden Schritte beschreiben den **lokalen Mac-Weg**; die Apple-Portal-/App-Store-Connect-Schritte
> (App-IDs, App Group, Abo) gelten für beide Wege.

## Wichtig: App Group (für das Widget)
App + Widget teilen Daten über die App Group `group.de.appsjedewoche.shelf`. Im Apple Developer Portal
einmal anlegen und den App-IDs `de.appsjedewoche.shelf` **und** `…​.shelf.widget` zuweisen
(siehe `docs/CODEMAGIC.md` Schritt 4).

## 0. Einmalige Tools (Mac)
```bash
brew install xcodegen          # erzeugt das .xcodeproj aus project.yml
```

## 1. Xcode-Projekt erzeugen
```bash
cd Apps/Shelf
xcodegen generate
open Shelf.xcodeproj
```
> Abo-Logik läuft über Apples StoreKit 2 — keine externen Swift-Packages nötig.

## 2. Signing
- Target „Shelf" → Signing & Capabilities → **dein Team** wählen („Automatically manage signing").
- In `project.yml` optional `DEVELOPMENT_TEAM` setzen, dann erneut `xcodegen generate`.

## 3. App-Icon (aus Code)
- Das Icon ist als SVG definiert: `Branding/AppIcon.svg`.
- `./generate.sh` rendert es automatisch zu `Resources/.../AppIcon.appiconset/icon-1024.png`
  (braucht einen SVG-Renderer: `brew install librsvg`). Codemagic macht das in CI selbst.
- Anpassen = SVG editieren und neu generieren.

## 4. Lokal testen (ohne echtes Abo)
- Schema „Shelf" → Edit Scheme → Run → **Options → StoreKit Configuration → `Shelf.storekit`**.
- Starten (iPhone-Simulator). Durchklicken:
  - Onboarding (3 Seiten) → Bibliothek leer → Buch hinzufügen (Barcode-Scan nur auf echtem Gerät; sonst manuell).
  - Statistik-Tab → teilbare Karte rendert → „Teilen" testen.
  - Pro-Theme antippen → **Paywall** erscheint → Kauf mit StoreKit-Test → Pro aktiv → Themes frei.
- **DE + EN je einmal:** Scheme → Run → Options → App Language → Deutsch / English.

## 5. App Store Connect (für echtes Abo — kein RevenueCat mehr nötig)
1. App Store Connect → neue App „Shelf", Bundle-ID `de.appsjedewoche.shelf`.
2. Abo-Gruppe „Shelf Pro" + zwei Produkte anlegen — **Produkt-IDs exakt** (stehen so in
   `ShelfConfig.swift` unter `subscriptionProductIDs`; können per ASC-API angelegt werden):
   - `de.appsjedewoche.shelf.pro.monthly` (1 Monat, 7-Tage-Gratis-Trial)
   - `de.appsjedewoche.shelf.pro.yearly` (1 Jahr, 7-Tage-Gratis-Trial)
3. Terms- & Privacy-URL in `ShelfConfig.swift` auf echte Seiten zeigen lassen (Pflicht für Review 3.1.2).

## 6. Review-Checkliste (vor Abgabe)
- [ ] Kostenloser Kern-Mehrwert vor Paywall sichtbar (Tracking + 1 Karten-Stil) — 3.1.1
- [ ] Paywall zeigt Preis/Dauer exakt, Auto-Renew-Hinweis, Restore, Terms/Privacy — 3.1.2
- [ ] Kein Zwangs-Account — 5.1.1
- [ ] `NSCameraUsageDescription` gesetzt (ist in project.yml) — Privacy
- [ ] 1024er App-Icon vorhanden
- [ ] DE + EN geprüft

## 7. Abgeben
- Archive (Any iOS Device) → Distribute App → App Store Connect → Upload → zur Review.
