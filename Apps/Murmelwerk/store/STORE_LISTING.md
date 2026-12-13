# Murmelwerk — App Store Listing (de-DE, en-US)

Fertige Texte zum Einfügen in App Store Connect. Längenlimits prüfen mit
`python -X utf8 tools/store_listing.py Murmelwerk`. Stand 13.12.2026: Version 1.0 ist live, dieser Text ist der Entwurf für 1.1 (nicht in App Store Connect eingetragen).

Grundlage: `docs/murmelwerk/SPEC.md` (Monetarisierung, ASO), Messdaten `docs/aso/Murmelwerk.{hints,supply}.json`,
Pläne `docs/aso/Murmelwerk-de.md` / `-us.md`. Name/Untertitel/Keywords stammen aus der gemessenen ASO-Planung der SPEC
(Gate bestanden: DE „murmelbahn“ Chance 0,90, US „chain reaction“ 0,57 / „gravity puzzle“ 0,96).

Preismodell: Gratis (Welt 1 + Freies Bauen mit 4 Teilen, Banner/Interstitial/Rewarded) + EIN Einmalkauf
„Murmelwerk Pro“ 5,99 € (Non-Consumable, `de.appsjedewoche.murmelwerk.pro`). Kein Abo, kein Kauf von Zufallsinhalten.
Werbe-Aussagen-Gate (submission_audit): „werbefrei / ohne Werbung“ steht nur im Satz mit Murmelwerk Pro.
Kategorie: Spiele > Puzzle (GAMES_PUZZLE). Keine Marke im Listing (kein Spielzeug-/Baukasten-Name).

Release-Gate (nicht im Store-Text): Der Text beschreibt den Soll-Umfang der SPEC (3 Welten à 20 Level, 8 Teile,
Freies Bauen, Video-Export). Vor Einreichung gegen den gebauten Stand abgleichen, nichts behaupten, was nicht im Build ist.

---

## Deutsch (de-DE)

**App-Name** (≤30): `Murmelwerk: Murmelbahn bauen`

**Untertitel** (≤30): `Kugelbahn-Physik-Knobelspiel`

**Keywords** (≤100, kommagetrennt):
`puzzle,murmel,logik,denkspiele,offline,kettenreaktion,maschine,erfinder,knobeln,rätsel,kugel,spiel`

**Werbetext** (≤170):
`Baue die Bahn, lass die Murmeln rollen und hör zu: Jede Glocke spielt ihren Ton, eine gelöste Bahn spielt eine Melodie. Ohne Konto, ohne Internet.`

**Beschreibung**:
```
Murmeln rollen lassen, Rampen setzen, Glocken treffen: Murmelwerk ist ein Knobelspiel, in dem du Bahnen baust und am Ende eine Melodie hörst.

Jedes Level hat feste Teile, ein Ziel und einen kleinen Vorrat an Bauteilen. Du setzt sie, drehst sie in kleinen Schritten und startest die Murmeln. Rollen alle in die richtige Schale, hast du den ersten Stern. Triffst du zusätzlich alle Glocken, gibt es den zweiten. Der dritte gehört denen, die mit wenigen Teilen auskommen.

SO SPIELT SICH DAS
• Bauen: Teile ziehen, einrasten lassen, drehen. Ungültige Plätze werden rot, eine gestrichelte Vorschau zeigt den Anfang der Flugbahn
• Los: Die Murmeln rollen, jede Glocke und jedes Klangbrett spielt seinen Ton
• Melodie-Level: Die Töne müssen in der richtigen Reihenfolge erklingen, bekannte Volkslieder inklusive
• Neu bauen: Dein Aufbau bleibt stehen, nur die Murmeln starten von vorn
• Hinweis, wenn du feststeckst

ACHT BAUTEILE
Rampe, Bogen, Trichter, Wippe, Trampolin, Weiche, Förderband und Klangbrett. Jedes Teil verhält sich anders, und die Rätsel verlangen, sie zu kombinieren.

FREIES BAUEN
Kein Ziel, unbegrenzt viele Teile: Baue deine eigene Maschine, hör ihr zu und heb sie im Bahnregal auf.

BAHNEN VERSCHICKEN
Schick deine Bahn als Link. Die ganze Bahn steckt im Link: kein Konto, nichts wird hochgeladen. Wer ihn öffnet, hört genau deine Bahn, kann sie in Murmelwerk umbauen und zurückschicken. Dazu gibt es eine Karte mit Brett, Noten und QR-Code. Abspielen geht immer gratis; zum Weiterbauen mit Klangbrett, Wippe, Weiche oder Förderband ist Murmelwerk Pro nötig.

KLAR UND RUHIG
• Eigens gezeichnete Teile aus Holz, Messing und Glas
• Alle Klänge entstehen im Gerät, nichts davon ist eine Aufnahme
• Läuft ohne Konto und ohne Internet, dein Fortschritt bleibt auf deinem Gerät
• iPhone und iPad, auch für Linkshänder eingerichtet

GRATIS UND MURMELWERK PRO
Gratis spielst du die erste Welt mit 20 Leveln und baust frei mit vier Teilen. Das Spiel ist dann mit Werbung: ein Banner auf Start und Levelauswahl, gelegentlich ein Video nach einem gelösten Level, und freiwillig ein Video für einen Hinweis. Personalisiert wird Werbung nur mit deiner Zustimmung.
Murmelwerk Pro schaltet alle drei Welten, alle Teile im Freien Bauen und den Video-Export frei und ist werbefrei.
• Einmalkauf (Preis siehe App Store) – einmal zahlen, behalten. Kein Abo
Käufe lassen sich in der App wiederherstellen.

Nutzungsbedingungen (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Datenschutz: https://fuatapp.github.io/appsjedewoche-legal/murmelwerk/privacy.html
```

**Neuheiten** (v1.1):
```
Neu: Verschick deine Murmelbahnen.
• Im Freien Bauen auf Teilen tippen und den Link verschicken. Wer ihn öffnet, hört genau deine Bahn, kann sie weiterbauen und zurückschicken.
• Der Link spielt die Bahn auch im Browser, ganz ohne App.
• Dazu eine Karte als Bild: dein Brett, die gespielten Noten und ein QR-Code, der zur Bahn führt.
• Geschickte Bahnen lassen sich immer gratis abspielen. Braucht das Weiterbauen Murmelwerk Pro, steht das vorher da.
• Ohne Konto, und nichts wird hochgeladen: Im Link stehen nur die Bauteile, sonst nichts.

Neu: das Bahnregal. Heb bis zu 30 Bahnen auf. Beim Weiterbauen an einer anderen Bahn kommt deine jetzige von selbst ins Regal.

Außerdem: Lässt sich der Preis von Murmelwerk Pro gerade nicht laden, kannst du ihn jetzt neu laden.
```

---

## English (en-US)

**App Name** (≤30): `Murmelwerk: Marble Run Puzzle`

**Subtitle** (≤30): `Chain reaction machine builder`

**Keywords** (≤100, comma-separated):
`gravity,contraption,game,cozy,physics,maze,invention,offline,brain,sandbox,building,logic,ball,music`

**Promotional Text** (≤170):
`Build the track, let the marbles roll and listen: every bell plays its note, and a solved track plays a melody. No account, no internet needed.`

**Description**:
```
Let marbles roll, place ramps, hit the bells: Murmelwerk is a puzzle game where you build tracks and end up hearing a melody.

Every level has fixed parts, a goal and a small supply of pieces. You place them, turn them in small steps and release the marbles. If all of them land in the right cup, you earn the first star. Hit every bell as well for the second. The third belongs to those who manage with few pieces.

HOW IT PLAYS
• Build: drag parts, let them snap, rotate. Invalid spots turn red, a dashed preview shows the start of the path
• Go: the marbles roll, every bell and every chime plank plays its note
• Melody levels: the notes must sound in the right order, well-known folk tunes included
• Rebuild: your setup stays in place, only the marbles start over
• A hint when you are stuck

EIGHT PARTS
Ramp, curve, funnel, seesaw, trampoline, switch, conveyor and chime plank. Every part behaves differently, and the puzzles ask you to combine them.

FREE BUILDING
No goal and no supply limit: build your own machine, listen to it and keep it on your shelf.

SEND YOUR RUNS
Send your marble run as a link. The whole run is inside the link: no account, nothing is uploaded. Whoever opens it hears exactly your run, can change it in Murmelwerk and send it back. There is also a card with the board, the notes and a QR code. Playing is always free; building on a run with chime plank, seesaw, switch or conveyor needs Murmelwerk Pro.

CALM AND CLEAR
• Specially drawn parts in wood, brass and glass
• Every sound is made on the device, none of it is a recording
• Works without an account and without internet, your progress stays on your device
• iPhone and iPad, with a left-handed layout

FREE AND MURMELWERK PRO
For free you play the first world with 20 levels and build freely with four parts. The free version shows ads: a banner on the start screen and level select, an occasional video after a solved level, and an optional video for a hint. Ads are personalized only with your consent.
Murmelwerk Pro unlocks all three worlds, every part in free building and the video export, and has no ads.
• One-time purchase (local price shown in the App Store) – pay once, keep it. No subscription
Purchases can be restored in the app.

Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://fuatapp.github.io/appsjedewoche-legal/murmelwerk/privacy.html
```

**What's New** (v1.1):
```
New: send your marble runs.
• In Free Building, tap Share and send the link. Whoever opens it hears exactly your run, can build on it and send it back.
• The link also plays the run in the browser, without the app.
• Plus a card as a picture: your board, the notes it played and a QR code that leads to the run.
• Runs you receive are always free to play. If building on one needs Murmelwerk Pro, you are told first.
• No account, and nothing is uploaded: the link holds only the parts, nothing else.

New: the shelf. Keep up to 30 runs. When you start building on another run, your current one moves to the shelf by itself.

Also: if the price of Murmelwerk Pro cannot be loaded, you can now reload it.
```

## App-Review-Notiz (Notes for App Review, EN — in ASC unter „App Review Information → Notes")

```
Murmelwerk is an original single-player physics puzzle game: place parts (ramps, curves, funnels, seesaws, trampolines, switches, conveyors, chime planks) so that marbles reach the target cups and hit bells that play notes. It is not a casino or gambling game: there is no real-money play, no random rewards and no loot boxes. The only in-app purchase is a non-consumable unlock; nothing random is ever sold for real money. No account or login is needed; progress is stored on the device.

NEW IN 1.1, sending marble runs. How to test on one device:
1. Open this link in Safari: https://fuatapp.github.io/appsjedewoche-legal/murmelwerk/b.html#33j882ni4xch5aabmuwfrm4b6aa68fzi (a static page that plays the run) and tap "Open in Murmelwerk and build on it". You can also type murmelwerk://bahn/33j882ni4xch5aabmuwfrm4b6aa68fzi into Safari.
2. The app shows "A marble run for you" and plays it. Tap "Build on it": the six parts are now in Free Building and can be moved.
3. Tap the share icon at the top right: "Send link" and "Share card as picture" open the iOS share sheet. The bookshelf icon next to it opens the shelf.
4. A run with a Pro part (conveyor): murmelwerk://bahn/32j5qdyh5es7e875. The free version plays it, says that building on it with every part needs Murmelwerk Pro, and offers "Build on it without these parts".
The link contains only type, grid position, rotation and note of the parts. Users cannot enter any text, name or picture, nothing is uploaded, there is no account, no feed and no contact between users; the sender picks the recipient in the iOS share sheet. Every link is checked on the device (version, checksum, value ranges, placement rules); a damaged link shows an explanation.

How to test the game: tap Continue (on a fresh install it opens level 1; all levels are under Worlds), drag a part from the supply onto the board, tap Go, and watch the marbles; the result screen shows the stars. World 1 (20 levels) is free. After level 20 the map of world 2 appears with a locked world card and the button "See Murmelwerk Pro", which opens the paywall; with Murmelwerk Pro all worlds, all parts in free building and video export are available. The paywall is also reachable any time via Settings > Murmelwerk Pro.

Ads (free version only, Unity LevelPlay / ironSource Ads): a banner on the start screen and level select only (removed while a received run is on screen); one interstitial only on the result screen, at most after every third solved level and at least 3 minutes after the previous one, never at app start and never while the marbles are rolling; an optional rewarded video ("hint", at most once per level visit). Before the ad SDK starts, the banner slot shows a short neutral notice with a single "Continue" button (no own yes/no question); after it, iOS shows the App Tracking Transparency prompt (whenever tracking permission has not been decided yet, e.g. on a fresh install). Ads are personalised only if ATT is authorized, otherwise non-personalised. Settings > Ads shows the current ATT status and points to iOS Settings > Privacy & Security > Tracking. Murmelwerk Pro removes all ads and the ad SDK never starts. NSAllowsArbitraryLoads is set only because the ad SDK (Unity LevelPlay) loads some ad content over HTTP, as required by its integration guide; Murmelwerk itself makes no network requests.

Purchase (3.1.1/3.1.2): Murmelwerk Pro, 5.99 EUR, a non-consumable one-time unlock (no subscription): all three worlds, every part in free building, video export, and no ads. The paywall shows the localized price, the wording "one-time purchase", Restore Purchases, and working links to the Terms of Use (Apple standard EULA) and the Privacy Policy. The purchase is unchanged in this update.
```

## Store-Bilder für 1.1

Sieben Motive je Sprache und Gerät (Workflow murmelwerk-screenshots): 01 Bahn im Lauf, 02 Bauen, 03 Welten, 04 Sterne, 05 Freies Bauen,
**06 Verschicken (neu)**, **07 Geschickte Bahn (neu)**. Das bisherige Bild 06 (Bezahlseite mit Preis) entfällt, weil Preise in
Store-Bildern nichts zu suchen haben (2.3.7). Reihenfolge-Vorschlag: 01, 06, 07, 02, 04, 05, 03.

## Belege für „Neu in dieser Version“

| Aussage | Code |
|---|---|
| Link verschicken, Empfänger hört genau diese Bahn | `Bahnpost.adresse`, `Vorspiel.swift`, `BahnpostTests.testEmpfaengerHoertDieselbeBahn` |
| weiterbauen, zurückschicken | `Hallendienst.zurWiese`, `RauchTests.testBahnPerLinkWeiterbauenUndZurueckschicken` |
| Browser spielt ohne App | `web/public/murmelwerk/b.html`, `tools/murmelwerk_bahnpost.py` |
| Karte mit Brett, Noten, QR-Code | `Grusskarte.swift`, `BahnpostTests.testKarteTraegtLesbarenCode` |
| gratis abspielbar, Pro vorher genannt | `Bahnvorspiel.proTeile`, `RauchTests.testBahnMitProTeilGratisAbspielen` |
| nur Bauteile im Link | `Bahnbrief.swift` |
| Regal bis 30, jetzige Bahn von selbst ins Regal | `Werkbuch.regalplaetze`, `Werkbuch.weiterbauen` |
| Preis neu laden | `Kassenblatt.swift` (`kasse.neuladen`) |
