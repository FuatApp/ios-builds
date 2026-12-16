# Nebenkosten-Check — Setup & „Push"

App #21: Nebenkostenabrechnung verstehen, prüfen, Fristen wahren — für **Mieter**
(deutsches Mietrecht). Kern: BetrKV-Erklär-Katalog, Formal-Check (§ 556 BGB),
Betriebskostenspiegel-Ampel, §35a-Steuerauszug, Fristen-Countdown, Prüfprotokoll-PDF.
Nutzt `StudioKit`. **Kein Widget, keine App Group, kein HealthKit** — bewusst
minimale Review-Fläche im MVP. **DE ist der Zielmarkt**, EN vollständig (ehrlich
als Tool für deutsches Mietrecht, für Expats in Deutschland).

> **Ohne eigenen Mac?** → Bau läuft über **Codemagic** (Cloud). Anleitung: `docs/CODEMAGIC.md`.
> Die folgenden Schritte beschreiben den **lokalen Mac-Weg**; die App-Store-Connect-Schritte
> gelten für beide Wege.

> ⚠️ **Fachlicher Status:** Der komplette Prüf-/Erklär-Content (BetrKV-Katalog,
> Ampel-Schwellen, §35a-Zuordnung, Fristen-Formulierungen) basiert auf
> `docs/NEBENKOSTEN-CHECK-CONTENT.md` — **Status ENTWURF, wartet auf den Review
> durch Yusuf Fuat Sarac (Steuerberater)**. Alle austauschbaren Stellen sind im
> Code mit `REVIEW-PENDING` markiert (zentral: `Sources/Models/BetrKVKatalog.swift`,
> `Sources/Features/AmpelCheck.swift`, `Sources/Features/Para35aExtraktor.swift`
> + die `katalog.*`-Strings in `Resources/*/Localizable.strings`).
> **VOR der Submission: Review abschließen und Texte/Zahlen ggf. tauschen.**

## Die manuellen Nutzer-Schritte

1. **App-Eintrag in App Store Connect:** neue App „Nebenkosten-Check",
   Bundle-ID `de.appsjedewoche.nebenkostencheck`, Sprachen **DE (primär) + EN**.
   Name-Kandidaten (409-Probe bei Anlage, ≤30): „Nebenkosten-Check für Mieter",
   „NK-Check: Nebenkosten prüfen", „Mietcheck: Nebenkosten".
   App-Privacy-Label: bis 1.1 **„Data Not Collected"**; **ab 1.2 (Werbung in der Gratisversion)**
   Geräte-ID (Tracking) + Produktinteraktion, Werbedaten, Leistungsdaten (Drittanbieter-Werbung,
   nicht verknüpft) — deckt sich mit `PrivacyInfo.xcprivacy`, siehe docs/nebenkostencheck/AENDERUNGEN.md.
   Kategorie: **Finance** (oder Utilities).
2. **Abo-Produkte anlegen:** Abo-Gruppe „Nebenkosten-Check Pro" mit exakt diesen
   Produkt-IDs (stehen so in `NebenkostenCheckConfig.swift`):
   - `de.appsjedewoche.nebenkostencheck.pro.monthly` — 1 Monat, **4,99 €** (kein Trial)
   - `de.appsjedewoche.nebenkostencheck.pro.yearly` — 1 Jahr, **29,99 €**, **7-Tage-Gratis-Trial**

   Anzeige-Namen/Beschreibungen (ASC-Limits: Name ≤ 30, Beschreibung ≤ 55 Zeichen —
   exakt wie in `NebenkostenCheck.storekit`):
   - EN: „Nebenkosten-Check Pro (Month)" / „Nebenkosten-Check Pro (Year)"
   - DE: „Nebenkosten-Check Pro (Monat)" / „Nebenkosten-Check Pro (Jahr)"

   (Preisniveau wie die Finanz-Apps des Portfolios — SideLedger/Absetzbar;
   Jahresabo passt zum Jahres-Anlass der Abrechnung.)
3. **Nach dem ASC-Eintrag:** `appStoreID` in `NebenkostenCheckConfig.swift`
   nachtragen (Rate-Deeplink) — vor dem finalen Build.
4. **Altersfreigabe-Fragebogen:** alle Punkte **Nein** (kein Gesundheits-/
   Glücksspiel-/UGC-Bezug). Die App ist ein Sach-Tool.

## 0. Einmalige Tools (Mac)
```bash
brew install xcodegen          # erzeugt das .xcodeproj aus project.yml
brew install librsvg           # rendert Branding/AppIcon.svg → Icon-Satz
```

## 1. Xcode-Projekt erzeugen
```bash
cd Apps/NebenkostenCheck
./generate.sh                  # rendert Icon + xcodegen generate
open NebenkostenCheck.xcodeproj
```
> Abo-Logik läuft über Apples StoreKit 2. Einziges externes Paket ab 1.2: Unity LevelPlay 9.5.0
> (levelplay.yml), nur verlinkt bei `NEBENKOSTENCHECK_LEVELPLAY=true` (Release, `generate.sh`-Standard).

## 2. Signing
- Target „NebenkostenCheck" → Signing & Capabilities → **dein Team** wählen
  („Automatically manage signing").
- In `project.yml` optional `DEVELOPMENT_TEAM` setzen, dann erneut `xcodegen generate`.

## 3. Lokal testen (ohne echtes Abo)
- Schema „NebenkostenCheck" → Edit Scheme → Run → **Options → StoreKit Configuration →
  `NebenkostenCheck.storekit`**.
- Starten und durchklicken:
  - Onboarding (4 Seiten, inkl. Privacy- und RDG-Hinweis-Seite) → Tab „Prüfen".
  - Abrechnung anlegen (Default-Zeitraum = Vorjahr, Zugang = heute, Wohnfläche
    eingeben) → Detail → Positionen manuell erfassen (Katalog-Picker zeigt
    Erklärung + Umlage-Badge direkt im Editor).
  - **Scan/PDF** (nur echtes iPhone — der Scanner fehlt im Simulator; dort nur
    PDF-Import): Abrechnung scannen → erkannte Zeilen an-/abhaken → übernehmen →
    jede Zeile im Editor korrigierbar.
  - **Prüfbericht**: Formal-Check gratis sichtbar; Ampel/Umlage/§35a/PDF → Paywall;
    nach StoreKit-Testkauf → Ampel je Position, §35a-Summen, PDF (A4, Ampel-Tabelle,
    RDG-Disclaimer auf jeder Seite) → Share-Sheet.
  - **Fristen**: Countdown (Einwendungsfrist), Erinnerungs-Toggle (T−90/−30/−7,
    diskreter Text), Vermieter-Frist-Ampel.
  - **Wissen**: 30 Kategorien durchblättern + Suche.
  - Einstellungen: Quellen-Hinweis (Referenzjahr 2024!), Alle Daten löschen.
  - 2\. Abrechnung anlegen → **Paywall** (Free-Limit).
- **DE + EN je einmal:** Scheme → Run → Options → App Language → Deutsch / English.

## 4. Review-Checkliste (vor Abgabe)
- [ ] **Steuerberater-Review des Contents abgeschlossen** (REVIEW-PENDING-Marker
      abgearbeitet: Ampel-Schwellen 125 %/200 %, Bagatell 0,05, Heizungs-Fallback
      1,65/2,18, DMB-Werte, §35a-Zuordnung, Fristen-Formulierungen)
- [ ] Kostenloser Kern-Mehrwert vor Paywall (1 Abrechnung + Formal-Check +
      Fristen-Wecker + kompletter Katalog) — 3.1.1
- [ ] Paywall zeigt Preis/Dauer exakt, Auto-Renew-Hinweis, Restore, Terms/Privacy —
      3.1.2 (Style: Free-vs-Pro-Vergleichstabelle; Gratis-Zeilen sind WAHR)
- [ ] Kein Zwangs-Account, kein Netzwerk-Call außer StoreKit — 5.1.1/5.1.2
- [ ] **RDG-Leitplanken**: alle Ergebnisse neutral („fällt auf — klären"), nie
      „unzulässig/Anspruch"; Disclaimer an drei Stellen (Onboarding S. 4,
      Einstellungen-Fußzeile, PDF-Fußzeile jede Seite); Ampel-Pflichthinweis
      (BGH VIII ZR 340/10) unter jedem Ampel-Ergebnis
- [ ] §35a: KEINE Pauschal-Lohnquoten — nur ausgewiesene Beträge (BMF Rz. 40);
      Beispielrechnung stets als solche gekennzeichnet
- [ ] `NSCameraUsageDescription` gesetzt (project.yml EN + InfoPlist.strings DE/EN)
- [ ] Referenzjahr (2024) der DMB-Werte sichtbar (Einstellungen + Ampel-Fußnote + PDF)
- [ ] 1024er App-Icon vorhanden (generate.sh)
- [ ] DE + EN geprüft (Localizable.strings schlüsselgleich; Key-Diff leer)
- [ ] Keine Fremdmarken (Mineko, Techem, Ista o. Ä. nur generisch/nicht in Metadaten) — 4.3
- [ ] Legal-Seiten unter `fuatapp.github.io/appsjedewoche-legal/nebenkostencheck/`
      (terms.html + privacy.html) angelegt — Impressum: Yusuf Fuat Sarac, info@saracai.de

## 5. Abgeben
- Archive (Any iOS Device) → Distribute App → App Store Connect → Upload → zur Review.
- `docs/APPLE-COMPLIANCE.md` VOR der Einreichung komplett durchgehen (4.3-Spam-Risiko,
  Paywall-/EULA-/IAP-Pflichten).

## Wartung (jährlich!)
- **Dezember:** neue DMB-Betriebskostenspiegel-Ausgabe → Referenzwerte in
  `BetrKVKatalog.swift` + `katalog.quelle.dmb`-String aktualisieren
  (Referenzjahr-Felder!). Grundsteuer-Gelb-Deckelung entfernen, sobald Werte
  fürs Abrechnungsjahr 2025 vorliegen.
- **Heizspiegel** (co2online, September): Vier-Stufen-Bänder je Energieträger
  nachtragen, sobald die fehlenden Spannen (Erdgas/Pellets) erhoben sind —
  dann Energieträger-Feld + Heizspiegel-Ampel nachrüsten (bewusst offen gelassen).
