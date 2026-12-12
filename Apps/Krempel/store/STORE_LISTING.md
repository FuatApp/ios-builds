# Krempel — App Store Listing (de-DE, en-US)

Fertige Texte zum Einfügen in App Store Connect. Längenlimits prüfen mit
`python -X utf8 tools/store_listing.py Krempel`. Stand 07.12.2026, nichts eingereicht.

Grundlage: `docs/krempel/SPEC.md` (Monetarisierung, ASO), Messdaten `docs/aso/HypeQuotaRogue*.json`.
Name/Untertitel/Keywords stammen aus der gemessenen ASO-Planung der SPEC (Gate bestanden), Keywords von Hand bereinigt:
„ads/werbung/premium/haggle(DE)" raus.

Preismodell: Gratis (Akt 1, Banner/Interstitial/Rewarded) + EIN Einmalkauf „Krempel Pro" 6,99 € (Non-Consumable,
`de.appsjedewoche.krempel.pro`). Kein Abo. Kein IAP für Zufallsinhalte, Kisten nur für Spielgeld, Quoten offen.
Werbe-Aussagen-Gate (submission_audit): „werbefrei / ohne Werbung" steht nur im Satz mit Krempel Pro.

Release-Gate (nicht im Store-Text): Der Text beschreibt den Soll-Umfang der SPEC (3 Akte, Endlos, Tageslauf, 3 Händler).
Vor Einreichung gegen den gebauten Stand abgleichen, nichts behaupten, was nicht im Build ist.

---

## Deutsch (de-DE)

**App-Name** (≤30): `Krempel: Trödelmarkt-Händler`

**Untertitel** (≤30): `Roguelike: feilschen & handeln`

**Keywords** (≤100, kommagetrennt):
`laden,simulator,antiquitäten,pfandhaus,shop,handel,spiel,flohmarkt,trödel,offline,strategie,sammeln`

**Werbetext** (≤170):
`Kisten kaufen, auspacken, Stand legen, feilschen. Die Quoten stehen offen da, der Fortschritt zählt immer, und ein neuer Lauf startet sofort.`

**Beschreibung**:
```
Kisten kaufen, auspacken, den Stand legen, feilschen: Krempel ist ein Roguelite für den Trödelmarkt.

Eine Saison hat drei Akte zu je vier Markttagen. Am Ende jedes Akts wird die Standmiete fällig. Schaffst du sie nicht, endet der Lauf. Dann geht es sofort von vorn los, mit allem, was du gefunden hast.

EIN MARKTTAG
• Einkauf: Drei Kisten-Angebote, dazu eine Versteigerung. Jede Kiste zeigt ihre Quoten offen an, zum Beispiel Porzellan 40 %, Vinyl 30 %, Werkzeug 30 %
• Auspacken: Das Zeitungspapier reißt auf, jedes Stück hat Wert, Zustand und Tags
• Stand legen: Ein Raster mit Nachbarschafts-Boni. Drei Platten in einer Reihe zählen doppelt, Kitsch neben Kunst kostet Wert. Der Wert jedes Felds steht live da
• Markt: Kundschaft mit Wunsch und Budget. Du siehst die Zahlenkette beim Verkauf und feilschst um den Preis. Die Absprung-Wahrscheinlichkeit steht in Prozent da
• Abend: Beim Trödler nebenan kaufst du Kuriositäten mit eigenen Regeln

WAS HÄNGEN BLEIBT
• Dein Sammelbuch füllt sich mit jedem gefundenen Stück, auch wenn ein Lauf scheitert
• Schaltest du Kisten, Standausbauten und Händler frei, startest du jedes Mal anders
• Tageslauf: Alle spielen dieselbe Saison, du vergleichst mit deinen eigenen Ergebnissen
• Endlosmodus mit steigender Miete und zehn Schwierigkeitsstufen

FAIR GEBAUT
• Kein Glücksspiel, kein Geld im Spiel: Kisten gibt es nur für Spielgeld, nie für echtes
• Offene Quoten statt verdecktem Zufall
• Große, gut lesbare Schrift mit Dynamic Type
• Läuft ohne Konto und ohne Internet. Dein Lauf wird nach jedem Schritt gesichert
• iPhone und iPad, auch mit Apple Pencil

GRATIS UND KREMPEL PRO
Gratis spielst du Akt 1 so oft du willst, mit einem Händler. Das Spiel ist dann mit Werbung: ein Banner auf Start und Sammelbuch, selten ein Video nach einem Lauf, und freiwillig ein Video für eine neue Kistenauswahl. Personalisiert wird Werbung nur mit deiner Zustimmung.
Krempel Pro schaltet alle drei Akte, den Endlosmodus, den Tageslauf sowie alle Händler, Kisten und Kuriositäten frei und ist werbefrei.
• Einmalig 6,99 € – einmal zahlen, behalten. Kein Abo
Preise in anderen Ländern können abweichen. Käufe lassen sich in der App wiederherstellen.

Nutzungsbedingungen (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Datenschutz: https://fuatapp.github.io/appsjedewoche-legal/krempel/privacy.html
```

**Neuheiten** (v1.0):
```
Die erste Version von Krempel:
• Drei Akte, Endlosmodus und Tageslauf
• Offene Quoten, Feilschen, Nachbarschafts-Boni
• Sammelbuch, das immer weiterzählt
• Auf Deutsch und Englisch, ohne Konto
```

---

## English (en-US)

**App Name** (≤30): `Krempel: Roguelike Shopkeeper`

**Subtitle** (≤30): `Flea market thrift store game`

**Keywords** (≤100, comma-separated):
`yard,sale,pawn,shop,haggle,merchant,strategy,collector,antique,simulator,trading,bargain,offline`

**Promotional Text** (≤170):
`Buy crates, unpack them, lay out your stall, haggle. The odds are shown, progress always counts, and a new run starts instantly.`

**Description**:
```
Buy crates, unpack them, lay out your stall, haggle: Krempel is a roguelite set at a flea market.

A season has three acts of four market days each. At the end of every act your stall rent is due. Miss it and the run ends. Then you start again at once, keeping everything you found.

ONE MARKET DAY
• Buying: three crate offers plus one auction. Every crate shows its odds openly, for example porcelain 40%, vinyl 30%, tools 30%
• Unpacking: the newspaper tears open and every piece has a value, a condition and tags
• Stall: a grid with neighbor bonuses. Three records in a row count double, kitsch next to art costs value. The value of every slot is shown live
• Market: customers with a wish and a budget. You watch the number chain as you sell and haggle over the price. The chance that a customer walks away is shown as a percentage
• Evening: buy curios from the dealer next door, each with its own rule

WHAT STAYS
• Your collection book fills with every piece you find, even when a run fails
• Unlock crates, stall upgrades and merchants and every run plays differently
• Daily run: everyone plays the same season, and you compare against your own results
• Endless mode with rising rent and ten difficulty levels

BUILT FAIR
• No gambling and no real money in play: crates cost play money only, never real money
• Open odds instead of hidden randomness
• Large, readable type with Dynamic Type
• Works without an account and without internet. Your run is saved after every step
• iPhone and iPad, also works with Apple Pencil

FREE AND KREMPEL PRO
For free you play act 1 as often as you like, with one merchant. The free version shows ads: a banner on the start screen and the collection book, an occasional video after a run, and an optional video for a fresh crate selection. Ads are personalized only with your consent.
Krempel Pro unlocks all three acts, endless mode, the daily run and every merchant, crate and curio, and has no ads.
• One-time 6.99 USD (local price in the App Store) – pay once, keep it. No subscription
Prices in other countries may differ. Purchases can be restored in the app.

Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://fuatapp.github.io/appsjedewoche-legal/krempel/privacy.html
```

**What's New** (v1.0):
```
The first version of Krempel:
• Three acts, endless mode and daily run
• Open odds, haggling, neighbor bonuses
• A collection book that always keeps counting
• In German and English, no account needed
```

## App-Review-Notiz (Notes for App Review, EN — in ASC unter „App Review Information → Notes")

```
Krempel is an original single-player roguelite about running a flea-market stall: buy crates (shown with their open category odds), unpack them, arrange items on a 3x4 stall grid with neighbor bonuses, sell to customers with haggling, pay the stall rent at the end of each act. It is not a casino or gambling game: there is no real-money play, no slot machines, scratch cards or card packs, and crates cost in-game coins only. The only in-app purchase is a non-consumable unlock; nothing random is ever sold for real money. No account or login is needed; game state is stored on the device.

How to test: tap New Run, pick the merchant, buy a crate, unpack, place items on the stall, start the market and sell. Act 1 (four market days) is free. When act 1 ends, the run-result screen shows an unlock card ("Act 2 is waiting") with the button "See Krempel Pro", which opens the paywall; with Krempel Pro the same run continues into act 2. The paywall is also reachable any time via "See Krempel Pro" on the start screen and via Settings > Krempel Pro.

Ads (free version only, Unity LevelPlay / ironSource Ads): a banner on the start screen and the collection book only; one interstitial only on the run-result screen, at most every second run and at least 3 minutes after the previous one, never during a market day or at app start; an optional rewarded video ("refill crates", once per market day). Before the ad SDK starts, the banner slot shows a short neutral notice with a single "Continue" button (no own yes/no question); after it, the App Tracking Transparency prompt always appears (unless "Allow Apps to Request to Track" is turned off in iOS Settings > Privacy & Security > Tracking on the review device; then iOS itself suppresses the prompt and Krempel shows non-personalised ads). Ads are personalised only if ATT is authorized, otherwise non-personalised. Settings > Ads shows the current ATT status and points to iOS Settings > Privacy & Security > Tracking to change it. Krempel Pro removes all ads and the ad SDK never starts. NSAllowsArbitraryLoads is set only because the ad SDK (Unity LevelPlay) loads some ad content over HTTP, as required by its integration guide; Krempel itself makes no network requests.

Purchase (3.1.1/3.1.2): Krempel Pro, 6.99 EUR, a non-consumable one-time unlock (no subscription): all three acts, endless mode, daily run, all merchants, crates and curios, and no ads. The paywall shows the localized price, the wording "one-time purchase", Restore Purchases, and working links to the Terms of Use (Apple standard EULA) and the Privacy Policy. The purchase is submitted together with the binary, with an App Review screenshot (2.1(b)).
```
