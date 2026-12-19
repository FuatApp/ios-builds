# Dashlight (Arbeitsname Abfahrt) — App Store Listing (de-DE, en-US)

Fertige Texte zum Einfügen in App Store Connect. Längenlimits geprüft mit
`python tools/store_listing.py Abfahrt` (Name ≤30, Untertitel ≤30, Keywords ≤100,
Werbetext ≤170, Beschreibung ≤4000). Zusatzsprachen (en-GB, es-MX) stehen in `INTL_LISTINGS.json`.

Grundlage: gemessene Begriffe in `docs/aso/CarWidgets.json` (Messung 14.10.2026) und
`docs/ASO-PLAYBOOK.md`. Primärbegriff im Namen: „Car Widgets" / „Auto-Widgets" (US: carplay widgets 89,
car dashboard 70.5 mit nur 393 Bewertungen im Top-10-Median; DE: carplay widgets 87, auto widgets,
Top-10-Median 77 Bewertungen = schlagbar). Untertitel trägt Parken + Wetter (where did i park 72,
Top-10-Median 79; parkplatz finden 80). Keyword-Feld: nur Einzelwörter, kein Wort aus Name/Untertitel.

Sprachregel: **„CarPlay" ist Apple-Marke** (Konto ist verwarnt, 5.2.5): NICHT in Name, Untertitel,
Keywords. Nur beschreibend im Beschreibungstext („funktioniert mit CarPlay", „wenn CarPlay verbunden
wird"). Keine Fremdmarken sonst. Preismodell (Stand 07.11.): Monat 5,99 €, Jahr 34,99 €, Lifetime 39,99 €, KEIN Wochenabo, KEINE Testphase; Free zeigt Werbung (LevelPlay, Reserve Start.io), Pro ist werbefrei. Daher keine „kein Tracking/keine Werbung/Einmalkauf-only"-Aussagen für die Gratis-Version.

Feature-Stand (nur, was iOS 26 kann und die App liefert — nichts erfunden): Widgets (systemSmall,
CarPlay-tauglich, plus Home-/Sperrbildschirm) · Uhr+Datum 12/24 h · Parkplatz (wo, seit wann) · Foto
(1 Bild gratis, bis 12 rotierend Pro) · Fahrten heute (Pro) · Wetter jetzt (Pro, Apple Weather) ·
Countdown (Pro) · Einrichtungs-Check · Kurzbefehle-Aktionen „Fahrt beginnt"/„Fahrt endet" ·
Begrüßungs-/Ankunftston aus iPhone (eigene synthetisierte Klänge; gratis 1 Set, Pro alle) · Live
Activity (Pro) · Wochen-Diagramm (Pro) · Parkplatz auf Karte mit Route · kein Konto/eigener Server (Free: Werbung mit Einwilligung).
NICHT versprechen: CarPlay-Hintergrundbild, Systemstartton des Autos, Fernstart/Verriegeln,
Widgets in größeren Größen auf CarPlay, Garantie, dass ein Widget im Auto liegt (iOS meldet das Apps nicht).

---

## Deutsch (de-DE)

**App-Name** (≤30): `Dashlight Auto Dashboard`

**Untertitel** (≤30): `Wo habe ich geparkt? Widgets`

**Keywords** (≤100, kommagetrennt):
`car,parkplatz,finden,motor,sound,wetter,uhr,fotos,countdown,sperrbildschirm,standort,merken,fahrzeug`

**Werbetext** (≤170):
`Uhr, Parkplatz, Wetter, Foto und Countdown auf dem Display deines Autos. Erst prüfen, ob es in deinem Auto läuft – gratis. Pro ohne Werbung: Monat, Jahr oder einmalig.`

**Beschreibung**:
```
Das Display in deinem Auto, so eingerichtet, wie du es willst.

Erst prüfen, dann bezahlen: Der Einrichtungs-Check führt dich Schritt für Schritt durch alles, was Widgets im Auto brauchen, und sagt offen, was iOS erkennen lässt und was nicht – bevor du für irgendetwas zahlst.

Und vorweg, ehrlich: Apple erlaubt Apps manches und anderes nicht. Dashlight ändert nicht das CarPlay-Hintergrundbild, ersetzt nicht den Startton deines Autos und kann es weder starten noch abschließen. Was die App verspricht, funktioniert.

Dashlight zeigt Uhr, Parkplatz, Wetter, ein Foto oder einen Countdown als Widget auf dem Display deines Autos (funktioniert mit CarPlay ab iOS 26) – und auf Home- und Sperrbildschirm deines iPhones.

EINRICHTUNGS-CHECK (gratis)
• Prüft deine iOS-Version und führt dich durch das Hinzufügen der Widgets in CarPlay (Einstellungen > Allgemein > CarPlay > dein Auto > Anpassen)
• Zeigt, wann iOS ein Widget zuletzt angefordert hat
• Erklärt die zwei Kurzbefehle-Automationen für „Wenn CarPlay verbunden / getrennt wird"

WIDGETS
• Uhr und Datum, 12 oder 24 Stunden – gratis
• Parkplatz: wo und seit wann du geparkt hast – gratis
• Foto: ein eigenes Bild – gratis; bis zu 12 im Wechsel – Pro
• Fahrten heute: Fahrzeit und Anzahl der Fahrten – Pro
• Wetter jetzt an deinem Standort (Apple Wetter) – Pro
• Countdown zu einem Datum, etwa Urlaub oder Hauptuntersuchung – Pro
Jedes Widget zeigt eine Sache, groß und kontrastreich.

WIDGET-STUDIO
• Sieben Zifferblätter: Rundinstrument, Mono, Klappziffern, Nixie-Röhre, LCD-Segmente, Fallblatt, großes Foto. Rundinstrument und Mono sind gratis, der Rest mit Pro
• Deine Akzentfarbe und dein eigenes Foto als Hintergrund (Pro)
• Cockpit-Vorschau: deine Widgets nebeneinander auf einer Modell-Anzeige, bevor du ins Auto steigst

FAHRT-KURZBEFEHLE
• Zwei Aktionen für die Kurzbefehle-App: „Fahrt beginnt" und „Fahrt endet"
• „Fahrt endet" sichert deinen Parkplatz. Gibt iOS den Standort im Hintergrund nicht frei, steht im Widget „Tippen, um Parkplatz zu sichern"
• Optional Begrüßungs- und Ankunftston, extra für die App erzeugt. Sie spielen vom iPhone, nicht über das Startsystem des Autos
• Pro: Live Activity mit Fahrzeit, Wetter und Countdown, die iOS im CarPlay-Dashboard anzeigt

RÜCKBLICK UND KARTE
• Diagramm deiner Fahrten der letzten 7 Tage (Pro)
• Dein geparktes Auto auf der Karte, mit Route zurück

DEINE DATEN
• Kein Konto, kein eigener Server. Fahrten, Parkplatz und Fotos bleiben auf deinem iPhone
• Fahrten werden aus den Bewegungsdaten des iPhones gezählt, nicht durch eine GPS-Aufzeichnung. Dein Standort bleibt auf dem iPhone – bis auf das Wetter: Dafür geht eine auf etwa 1 km gerundete Position an Apple Wetter

PREIS
Gratis (mit Werbung): Einrichtungs-Check, Uhr-, Parkplatz- und Ein-Foto-Widget, Fahrt-Kurzbefehle mit einem Ton. Die kostenlose Version zeigt Banner und gelegentlich Vollbild-Werbung eines Werbepartners (Unity LevelPlay); personalisiert nur mit deiner Einwilligung und, wo iOS es verlangt, deiner Tracking-Erlaubnis. Widerruf jederzeit in den Werbe-Einstellungen.
Dashlight Pro: werbefrei, alle Widgets, Foto-Rotation, Live Activity, alle Töne, Wochen-Rückblick.
• Monatlich 5,99 € – jederzeit kündbar
• Jährlich 34,99 € – jederzeit kündbar
• Einmalig 39,99 € – einmal zahlen, behalten
Kein Wochenabo. Preise in anderen Ländern können abweichen. Abos verlängern sich automatisch, wenn du nicht mindestens 24 Stunden vor Ende der Laufzeit in den Apple-ID-Einstellungen kündigst.

Voraussetzung: iOS 26. Wie die Widgets im Auto aussehen, hängt von deinem Auto und der CarPlay-Version ab. Wetterdaten von Apple Wetter: https://weatherkit.apple.com/legal-attribution.html

Nutzungsbedingungen (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Neuheiten** (v1.1):
```
Neu in 1.1:
• Klarere Werbe-Frage: Die Gratis-Version fragt beim ersten Start einmal über iOS, ob Tracking erlaubt ist. Ohne Erlaubnis bleibt die Werbung nicht personalisiert.
• Schnellerer Start: Ob Pro aktiv ist, prüft Dashlight direkt auf dem iPhone; die Preise laden nebenher.
• Kleinere Verbesserungen und Fehlerbehebungen.
```

**Neuheiten (v1.0, alt):**
```
Das erste Dashlight:
• Widgets für Uhr, Parkplatz, Foto, Fahrten, Wetter und Countdown
• Einrichtungs-Check für CarPlay-Widgets
• Kurzbefehle „Fahrt beginnt" und „Fahrt endet" mit Live Activity und Tönen
• Wochen-Diagramm und Parkplatz auf der Karte
```

---

## English (en-US)

**App Name** (≤30): `Dashlight Car Dashboard`

**Subtitle** (≤30): `Where did I park? Widgets`

**Keywords** (≤100, comma-separated):
`parked,parking,spot,weather,engine,sounds,finder,locator,trip,drive,log,clock,photos,lockscreen`

**Promotional Text** (≤170):
`Clock, parking spot, weather, photos and countdowns for your car's display. Check first whether it works in your car – free. Pro is ad-free: monthly, yearly or one-time.`

**Description**:
```
Your car's display, set up the way you like it.

Check first, pay later: the setup check walks you through everything widgets need in your car and says plainly what iOS lets an app detect and what it doesn't – before you pay for anything.

And honest up front: Apple lets apps do some things and not others. Dashlight does not change the CarPlay wallpaper, does not replace your car's startup sound and cannot start or lock your car. What the app promises, it does.

Dashlight puts a clock, your parking spot, the weather, a photo or a countdown on your car's display as a widget (works with CarPlay on iOS 26 or later) – and on your iPhone Home Screen and Lock Screen.

SETUP CHECK (free)
• Checks your iOS version and walks you through adding widgets to CarPlay (Settings > General > CarPlay > your car > Customize)
• Shows when iOS last requested a widget
• Explains the two Shortcuts automations for "When CarPlay connects / disconnects"

WIDGETS
• Clock and date, 12 or 24 hour – free
• Parking: where and since when you parked – free
• Photo: one picture of your own – free; up to 12 in rotation – Pro
• Trips today: drive time and number of drives – Pro
• Weather now at your location (Apple Weather) – Pro
• Countdown to a date, such as a holiday or your next car inspection – Pro
Every widget shows one thing, large and high-contrast.

WIDGET STUDIO
• Seven clock faces: gauge, mono, flip digits, Nixie tube, LCD segments, split-flap, large photo. Gauge and mono are free, the rest come with Pro
• Your accent color and your own photo as a background (Pro)
• Cockpit preview: see your widgets side by side on a model display before you get in the car

TRIP SHORTCUTS
• Two actions for the Shortcuts app: "Trip begins" and "Trip ends"
• "Trip ends" saves your parking spot. If iOS doesn't share the location in the background, the widget says "Tap to save parking spot"
• Optional greeting and arrival sounds, made just for this app. They play from your iPhone, not through your car's startup system
• Pro: a Live Activity with drive time, weather and countdown, which iOS shows on the CarPlay dashboard

REVIEW AND MAP
• A chart of your drives for the last 7 days (Pro)
• Your parked car on a map, with a route back to it

YOUR DATA
• No account, no server of our own. Trips, parking spot and photos stay on your iPhone
• Trips are counted from your iPhone's motion data, not by recording a GPS track. Your location stays on your iPhone – except for the weather: a position rounded to about 1 km goes to Apple Weather

PRICE
Free (with ads): setup check, clock, parking and one-photo widgets, trip shortcuts with one sound. The free version shows banners and occasional full-screen ads from an ad partner (Unity LevelPlay); personalised only with your consent and, where iOS requires it, your tracking permission. Withdraw any time in the ad settings.
Dashlight Pro: ad-free, all widgets, photo rotation, Live Activity, all sounds, weekly review.
• Monthly 5.99 EUR (local price in the App Store) – cancel any time
• Yearly 34.99 EUR – cancel any time
• One-time 39.99 EUR – pay once, keep it
No weekly plan. Subscriptions renew automatically unless cancelled at least 24 hours before the period ends in your Apple ID settings.

Requires iOS 26. How the widgets look in your car depends on your car and its CarPlay version. Weather data by Apple Weather: https://weatherkit.apple.com/legal-attribution.html

Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**What's New** (v1.1):
```
New in 1.1:
• Clearer ad question: on first launch the free version asks once, through iOS, whether tracking is allowed. Without permission, ads stay non-personalized.
• Faster start: Dashlight checks your Pro status right on the iPhone, prices load in the background.
• Smaller improvements and fixes.
```

**What's New (v1.0, old):**
```
The first Dashlight:
• Widgets for clock, parking spot, photo, trips, weather and countdown
• Setup check for CarPlay widgets
• "Trip begins" and "Trip ends" shortcuts with Live Activity and sounds
• Weekly chart and parking spot on the map
```

---

## Neuheiten Zusatz-Locales (v1.1; en-GB = Text aus en-US, es-MX unten)

```
Novedades en 1.1:
• Pregunta de anuncios más clara: al iniciar por primera vez, la versión gratuita pregunta una sola vez, a través de iOS, si permites el rastreo. Sin permiso, los anuncios no se personalizan.
• Inicio más rápido: Dashlight comprueba el estado Pro directamente en el iPhone y los precios cargan en segundo plano.
• Pequeñas mejoras y correcciones.
```

---

## App-Review-Notiz (Notes for App Review, EN — in ASC unter „App Review Information → Notes")

```
Dashlight (internal name Abfahrt) shows widgets on the iPhone Home Screen and Lock Screen and, on iOS 26, on the CarPlay widget screen. It uses no CarPlay entitlement and no CarPlay app template: CarPlay only displays the standard systemSmall widgets that the user adds under Settings > General > CarPlay > (vehicle) > Customize. The app does not change the CarPlay wallpaper or the car's startup sound and does not control the vehicle; the listing says so explicitly. No account or login is needed.

Core of the app:
- Six WidgetKit widgets: clock/date, parking spot, photo (user-picked photos, stored downsized in the App Group), trips today, weather now, countdown.
- Widget Studio and a cockpit preview that show the widgets inside the app.
- Two App Intents for the Shortcuts app ("Trip begins" / "Trip ends"). The user can attach them to the Shortcuts automation "When CarPlay connects / disconnects". They start/stop a Live Activity and save the parking spot.
- Setup check that guides the user through adding the widgets. iOS does not tell apps whether a widget is on the CarPlay screen; the check says so instead of claiming it.

How to review:
- With a car: widgets on CarPlay need iOS 26 and a CarPlay vehicle. Add them under Settings > General > CarPlay > (vehicle) > Customize.
- Without a car: the main screen shows the cockpit preview. "Setup" opens the guided check, "Widgets" the widget list. Add the widgets from the iPhone Home Screen widget gallery, and run "Trip begins" / "Trip ends" from the Shortcuts app or with the drive button on the main screen.

In-app purchases (sandbox path): tap "Pro" on the main screen to open the paywall, choose a plan and buy with a sandbox Apple Account. Auto-renewing subscriptions "Dashlight Pro" monthly (5.99 EUR) and yearly (34.99 EUR), plus the non-consumable "Dashlight Pro" lifetime (39.99 EUR); no trial, no weekly plan. The paywall shows prices and renewal terms, offers Restore Purchases and links to the Terms of Use and Privacy Policy. Everything marked free works without a purchase.

Ads and tracking (updated in 1.1): the free tier uses the Unity LevelPlay ad SDK 9.5.0; this build contains no other ad SDK. On the first launch of the free version, the App Tracking Transparency prompt appears by itself about one second after the main screen is shown; nothing has to be tapped first. The ad SDK starts only after the prompt has been answered. If the prompt could not be shown, the SDK does not start and the prompt appears again the next time the app comes to the foreground. If tracking is allowed and the device is in the EEA, UK or Switzerland (or the region is unknown), an in-app consent dialog with equal "Yes" and "No" buttons follows before any ad loads. If tracking is not allowed, ads are non-personalized and no further dialog appears. Personalized ads can be turned off under Settings > Ad settings. Pro users never see the prompt, never start the SDK and see no ads. If the prompt does not appear on a test device, "Allow Apps to Request to Track" may be off under iOS Settings > Privacy & Security > Tracking, or the device already answered for this app (delete and reinstall to see it again). Banners appear only in the Drives list; full-screen ads appear only after the user saves a parking spot or ends a drive, at most once per 3 minutes, never over setup or the paywall. A new app may receive few or no ads from the network, so a screen without an ad is not a bug.

Permissions (each requested in context, with purpose strings): Location When In Use (save parking spot, weather; WeatherKit receives coordinates rounded to about 1 km), Motion & Fitness (count drives from automotive motion activity, no GPS track), Photos (only the pictures the user picks for the photo widget). Apple Weather attribution is shown in the app and widget. No own server, no analytics SDK. The privacy label declares the ad SDK data.

Contact: info@saracai.de
```
