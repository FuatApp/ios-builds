# Belegtresor / Warranty Vault — Setup & „Push"

App #3 (Roadmap v3): Kaufbelege + Garantiefristen mit Erinnerungen (30 + 7 Tage vorher),
Reklamations-PDF (Pro) und **Home-Screen-Widget**. Nutzt `StudioKit`.

> **Ohne eigenen Mac?** → Bau läuft über **Codemagic** (Cloud). Anleitung: `docs/CODEMAGIC.md`.
> Die folgenden Schritte beschreiben den **lokalen Mac-Weg**; die Apple-Portal-/App-Store-Connect-Schritte
> (App-IDs, App Group, Abo) gelten für beide Wege.

## Wichtig: App Group (für das Widget)
App + Widget teilen Daten über die App Group `group.de.appsjedewoche.belegtresor`. Im Apple
Developer Portal einmal anlegen und den App-IDs `de.appsjedewoche.belegtresor` **und**
`….belegtresor.widget` zuweisen (siehe `docs/CODEMAGIC.md` Schritt 4).

## 0. Einmalige Tools (Mac)
```bash
brew install xcodegen          # erzeugt das .xcodeproj aus project.yml
```

## 1. Xcode-Projekt erzeugen
```bash
cd Apps/Belegtresor
./generate.sh
open Belegtresor.xcodeproj
```
> Abo-Logik läuft über Apples StoreKit 2 — keine externen Swift-Packages nötig.

## 2. Signing
- Target „Belegtresor" → Signing & Capabilities → **dein Team** wählen („Automatically manage signing").
- In `project.yml` optional `DEVELOPMENT_TEAM` setzen, dann erneut `xcodegen generate`.

## 3. App-Icon (aus Code)
- Das Icon ist als SVG definiert: `Branding/AppIcon.svg`.
- `./generate.sh` rendert es automatisch zu `Resources/.../AppIcon.appiconset/icon-1024.png`
  (braucht einen SVG-Renderer: `brew install librsvg`). Codemagic macht das in CI selbst.
- Anpassen = SVG editieren und neu generieren.

## 4. Lokal testen (ohne echtes Abo)
- Schema „Belegtresor" → Edit Scheme → Run → **Options → StoreKit Configuration → `Belegtresor.storekit`**.
- Starten (iPhone-Simulator). Durchklicken:
  - Onboarding (3 Seiten) → Tresor leer → Eintrag anlegen (Kamera nur auf echtem Gerät;
    Fotos-Picker funktioniert überall) → Notification-Berechtigung erscheint nach dem 1. Eintrag.
  - Ablaufend-Tab → Gesamtwert-Karte + „Teilen" testen.
  - PDF-Button im Detail → **Paywall** erscheint → Kauf mit StoreKit-Test → Pro aktiv → PDF rendert.
  - Widget hinzufügen (systemSmall) → zeigt nächsten Ablauf.
- **DE + EN je einmal:** Scheme → Run → Options → App Language → Deutsch / English.

## 5. App Store Connect (für echtes Abo — kein RevenueCat nötig)
1. App Store Connect → neue App „Belegtresor", Bundle-ID `de.appsjedewoche.belegtresor`.
2. Abo-Gruppe „Belegtresor Pro" + zwei Produkte anlegen — **Produkt-IDs exakt** (stehen so in
   `BelegtresorConfig.swift` unter `subscriptionProductIDs`):
   - `de.appsjedewoche.belegtresor.pro.monthly` (1 Monat, 3,99 €, 7-Tage-Gratis-Trial)
   - `de.appsjedewoche.belegtresor.pro.yearly` (1 Jahr, 24,99 €, 7-Tage-Gratis-Trial)
3. Terms- & Privacy-URL in `BelegtresorConfig.swift` auf echte Seiten zeigen lassen (Pflicht 3.1.2).

## 6. Review-Checkliste (vor Abgabe)
- [ ] Kostenloser Kern-Mehrwert vor Paywall sichtbar (10 Einträge, Erinnerungen, 1 Foto, Widget) — 3.1.1
- [ ] Paywall zeigt Preis/Dauer exakt, Auto-Renew-Hinweis, Restore, Terms/Privacy — 3.1.2
- [ ] Kein Zwangs-Account — 5.1.1
- [ ] `NSCameraUsageDescription` gesetzt (project.yml + InfoPlist.strings DE/EN) — Privacy
- [ ] Notification-Berechtigung erst nach dem 1. gespeicherten Eintrag; Denied-Banner mit Settings-Link
- [ ] Gewährleistungs-Hinweis im Add-Flow sichtbar; nirgendwo Rechtsberatungs-Formulierungen
- [ ] 1024er App-Icon vorhanden
- [ ] DE + EN geprüft (inkl. Widget + PDF)

## 7. Abgeben
- Archive (Any iOS Device) → Distribute App → App Store Connect → Upload → zur Review.
