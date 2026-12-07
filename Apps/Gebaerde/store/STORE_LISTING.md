# Fingra (Ordner Gebaerde) — App Store Listing (de-DE, en-US)

Fertige Texte zum Einfügen in App Store Connect. Längenlimits prüfen mit
`python -X utf8 tools/store_listing.py Gebaerde`. Stand 05.12.2026, noch NICHT angelegt, nichts eingereicht.

Grundlage: `docs/gebaerde/SPEC.md` (Abschnitte 1, 3, 6, 8), Messdaten `docs/aso/Gebaerde.json`,
Pläne `docs/aso/Gebaerde-de.md` / `Gebaerde-us.md` (`tools/aso_research.py plan Gebaerde`, 05.12.2026).

Keyword-Logik: Name und Untertitel werden von Apple mitindexiert, darum steht in den Feldern kein Wort
daraus. DE gemessen: gebärden (66,5), asl (40,3), gehörlos (Rel 1). Dazu Relevanz-Wörter ohne Volumen
(alphabet, buchstabieren, handalphabet, abc …). „deutsche“ nach Apple-Vorschlag „deutsche gebärdensprache
lernen“. US gemessen: deaf (29,0); Rest Relevanz (abc, letters, practice, camera, spell, trainer …).
Nicht verwenden: Übersetzer / translator / interpreter, Fremdmarken (Lingvano, Ziggy, Hand Talk …).

Preismodell (SPEC Abschnitt 3): Monat 9,99, Jahr 49,99 (7 Tage gratis, nur Jahr), Lifetime 129,99.
Kein Wochenabo. Gratis dauerhaft: Coach für A bis I in beiden Alphabeten, Kalibrierung, Lese-Training Stufe 1.
Werbung (Stand 07.12.2026, Fuat-Regel): Gratisversion mit EINEM LevelPlay-Banner unten auf der Startseite, nie in
Übungen/Kamera/Kauf; Pro werbefrei. Info-Karte mit einem Knopf „Weiter“ → System-ATT; personalisiert nur bei ATT-Erlaubnis. Nirgends „keine Werbung“
ohne Pro-Bezug schreiben (submission_audit Werbe-Aussagen-Check).

Release-Gate (nicht im Store-Text): Erst nach Phase A (Fachprüfung durch gehörlose Lehrkräfte) darf der
Text „von … geprüft“ o. ä. stehen. Bis dahin steht dort nichts dergleichen. DGS-Zeichen mit Sicherheit
`niedrig` (F, T, SCH, Ä, Ö, Ü) bleiben in der App verborgen, solange sie nicht bestätigt sind; die
Beschreibung nennt deshalb 24 DGS-Buchstaben (Stand 05.12.2026); erst nach bestätigter Fachprüfung auf
„A bis Z, Ä, Ö, Ü, SCH“ erweitern.

---

## Deutsch (de-DE)

**App-Name** (≤30): `Fingra: Gebärdensprache lernen`

**Untertitel** (≤30): `Fingeralphabet DGS mit Kamera`

**Keywords** (≤100, kommagetrennt):
`gebärden,asl,gehörlos,alphabet,buchstabieren,handalphabet,üben,abc,finger,hand,training,deutsche`

**Werbetext** (≤170):
`Hand vor die Kamera, Buchstabe formen, einen konkreten Hinweis bekommen. DGS und ASL, ohne Konto. A bis I bleiben dauerhaft gratis.`

**Beschreibung**:
```
Fingra sieht deine Hand und sagt dir, was am Buchstaben noch nicht stimmt.

Du hältst die Hand vor die Frontkamera und formst einen Buchstaben des Fingeralphabets. Ein Ring um deine Hand füllt sich, je näher du an der richtigen Form bist. Dazu zeigt die App immer genau einen Hinweis, zum Beispiel „Zeigefinger stärker beugen“ oder „Daumenspitze an die Zeigefingerspitze legen“. Passt deine Hand eher zu einem anderen Buchstaben, steht auch das da. Erst wenn die Form eine knappe Sekunde lang stimmt, zählt der Buchstabe.

ZWEI FINGERALPHABETE
• Deutsches Fingeralphabet (DGS): 24 Buchstaben; F, T, Ä, Ö, Ü und SCH folgen nach fachlicher Prüfung durch gehörlose Lehrkräfte
• Amerikanisches Fingeralphabet (ASL): A bis Z
• Die Voreinstellung folgt deiner Sprache, umschalten geht jederzeit
• Rechts- und Linkshand funktionieren ohne Umstellen

WIE DU DAMIT ÜBST
• Kamera-Coach: Rückmeldung zur eigenen Handform, live auf dem iPhone
• Referenzhand: jeder Buchstabe als 3D-Hand aus drei Blickwinkeln, auf Wunsch gespiegelt
• Einmessen: Du zeigst die flache Hand, Fingra lernt deine Fingerlängen
• Buchstabieren: Wörter und dein eigener Name, Buchstabe für Buchstabe
• Lesen: Die Referenzhand buchstabiert ein Wort, du tippst, was du gesehen hast, mit steigendem Tempo
• Fortschritt: Sicherheit je Buchstabe, Wiederholung nach Lernkurve, gezieltes Üben verwechselter Paare wie M und N

GEBAUT FÜR ALLE
• Alles läuft ohne Ton: Rückmeldung als Ring, Text und Vibration
• Der Ring zeigt Treffer nicht nur über Farbe, sondern auch über Form und Wort
• Dynamische Schrift, VoiceOver-Beschreibung für jede Referenzhand, reduzierte Bewegung wird beachtet

WAS FINGRA NICHT IST
• Kein Sprachkurs: Es gibt das Fingeralphabet, keine Satzgebärden und keine Wortgebärden. Einen Kurs bei gehörlosen Lehrkräften ersetzt die App nicht
• Eine Kamera liefert ein flaches Bild. Verdeckte Daumen (etwa bei A, S, T, N, M, E) und Finger, die direkt auf die Kamera zeigen, sind schwerer zu unterscheiden
• Du brauchst Licht und die ganze Hand im Bild; sieht die App zu wenig, bewertet sie nicht, sondern bittet um bessere Sicht
• Die Handformen sind nach öffentlich dokumentierten Beschreibungen umgesetzt. Regionale Varianten sind nicht abgebildet

DEINE PRIVATSPHÄRE
• Das Kamerabild wird nur auf dem Gerät ausgewertet. Es wird nichts gespeichert und nichts gesendet
• Kein Konto. Die Gratisversion zeigt auf der Startseite ein kleines Werbebanner, nie während einer Übung; personalisiert nur mit deiner Zustimmung
• Nur dein Lernfortschritt liegt lokal auf dem iPhone

KOSTENLOS UND FINGRA PRO
Dauerhaft gratis, ohne Zeitlimit: Kamera-Coach für die Buchstaben A bis I in beiden Alphabeten, Einmessen und Lese-Training Stufe 1.
Fingra Pro schaltet alle Buchstaben im Coach, das Buchstabier-Training, das komplette Lese-Training und die Fortschrittsauswertung frei und ist werbefrei.
• Monatlich 9,99 € – jederzeit kündbar
• Jährlich 49,99 € – die ersten 7 Tage gratis, danach verlängert sich das Abo automatisch
• Einmalig 129,99 € – einmal zahlen, behalten
Kein Wochenabo. Preise in anderen Ländern können abweichen. Abos verlängern sich automatisch, wenn du nicht mindestens 24 Stunden vor Ende der Laufzeit in den Apple-ID-Einstellungen kündigst. Verwalten und kündigen: Einstellungen > Apple-ID > Abonnements. Käufe lassen sich in der App wiederherstellen.

Voraussetzung: iPhone mit Frontkamera.

Nutzungsbedingungen (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Datenschutz: https://fuatapp.github.io/appsjedewoche-legal/fingra/privacy.html
```

**Neuheiten** (v1.0):
```
Die erste Version von Fingra:
• Kamera-Coach mit einem konkreten Hinweis zur Zeit
• Deutsches (DGS) und amerikanisches (ASL) Fingeralphabet
• Referenzhand, Einmessen, Buchstabier- und Lese-Training
• Komplett auf dem Gerät, ohne Konto
```

---

## English (en-US)

**App Name** (≤30): `Fingra: Learn Sign Language`

**Subtitle** (≤30): `ASL Alphabet & Fingerspelling`

**Keywords** (≤100, comma-separated):
`deaf,abc,letters,practice,camera,hand,spell,trainer,coach,finger,hands,feedback,drill,dgs,tutor`

**Promotional Text** (≤170):
`Hold a hand up to the camera, form a letter, get one concrete correction. ASL and German sign alphabet, no account. Letters A to I stay free for good.`

**Description**:
```
Fingra watches your hand and tells you what is still off about the letter.

Hold your hand up to the front camera and form a letter of the manual alphabet. A ring around your hand fills as you get closer to the right shape. The app always shows exactly one tip, such as "Bend your index finger more" or "Touch your thumb tip to your index fingertip". If your hand looks more like a different letter, it says so. A letter only counts once the shape has been right for just under a second.

TWO MANUAL ALPHABETS
• American Sign Language (ASL): A to Z
• German Sign Language (DGS): 24 letters; F, T, Ä, Ö, Ü and SCH follow after review by Deaf teachers
• The default follows your language, and you can switch at any time
• Right and left hands both work with no setting to change

HOW YOU PRACTICE
• Camera coach: feedback on your own hand shape, live on your iPhone
• Reference hand: every letter as a 3D hand from three angles, mirrored if you like
• Calibration: show a flat hand once and Fingra learns your finger lengths
• Spelling: words and your own name, letter by letter
• Reading: the reference hand spells a word at rising speed and you type what you saw
• Progress: confidence per letter, spaced repetition, and targeted practice for pairs that get mixed up, like M and N

BUILT FOR EVERYONE
• Works fully without sound: feedback comes as a ring, text and haptics
• The ring never relies on color alone, it also uses shape and words
• Dynamic Type, a VoiceOver description for every reference hand, and Reduce Motion is respected

WHAT FINGRA IS NOT
• Not a language course: it covers the manual alphabet, with no sentences and no vocabulary signs. It does not replace lessons with Deaf teachers
• A camera gives a flat image. Hidden thumbs (as in A, S, T, N, M, E) and fingers pointing straight at the camera are harder to tell apart
• You need light and your whole hand in view; if the app sees too little, it holds back and asks for a better view
• Hand shapes follow publicly documented descriptions. Regional variants are not covered

YOUR PRIVACY
• The camera image is processed on your device only. Nothing is stored and nothing is sent
• No account. The free version shows one small ad banner on the home screen, never during practice; ads are personalized only with your consent
• Only your learning progress is kept, locally on your iPhone

FREE AND FINGRA PRO
Free for good, no time limit: the camera coach for letters A to I in both alphabets, calibration and reading practice level 1.
Fingra Pro unlocks every letter in the coach, spelling practice, all reading practice and the progress review, with no ads.
• Monthly – cancel any time
• Yearly – first 7 days free, then it renews automatically
• One-time purchase – pay once, keep it
Prices are shown in the App Store and in the app in your local currency.
No weekly plan. Subscriptions renew automatically unless cancelled at least 24 hours before the period ends in your Apple Account settings. Manage or cancel: Settings > Apple Account > Subscriptions. Purchases can be restored in the app.

Requires an iPhone with a front camera.

Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://fuatapp.github.io/appsjedewoche-legal/fingra/privacy.html
```

**What's New** (v1.0):
```
The first version of Fingra:
• Camera coach with one concrete tip at a time
• American (ASL) and German (DGS) manual alphabet
• Reference hand, calibration, spelling and reading practice
• Fully on your device, no account
```

## App-Review-Notiz (Notes for App Review, EN — in ASC unter „App Review Information → Notes")

```
Fingra is a manual-alphabet trainer for American Sign Language (ASL) and German Sign Language (DGS). The front camera shows the user's hand; Apple Vision hand-pose detection runs on the device and the app gives one concrete correction tip per letter (e.g. "bend your index finger more"), plus 3D reference hands, spelling and reading practice. It teaches the manual alphabet only, is not a translator and is not a medical device. No account or login is needed.

How to test: tap "Next" twice, pick an alphabet, tap the first letter (A) and hold your hand in front of the front camera. Letters A to I are free in both alphabets; tapping a locked letter (K and later) opens the paywall.

Camera: frames and detected hand points are processed on the device only and are never stored or sent, also not to the ad provider.

Ads (free version only): one Unity LevelPlay banner (ironSource Ads) at the bottom of the home screen (learning path). Never in camera practice, spelling, reading, calibration, onboarding, the paywall or a purchase. Where to find it: on the home screen (learning path), scroll to the very bottom; the banner spot sits there. Flow: before the ad SDK starts, that spot shows a purely informational card ("Ads in the free version") with a single "Continue" button and no choice. "Continue" always triggers the system App Tracking Transparency prompt directly; there is no custom pre-prompt. Ads are personalised only if ATT is authorized, otherwise non-personalised. Settings > Ads shows the actual ATT status; if tracking was declined, it links to the iOS Settings page of Fingra instead of offering an in-app switch. Fingra Pro (any subscription or the Lifetime unlock) removes the banner and the ad SDK never starts.

Purchases (3.1.2): Fingra Pro monthly (9.99 EUR) and yearly (49.99 EUR, 7-day free trial), both auto-renewable, plus Fingra Lifetime, a non-consumable one-time unlock (129.99 EUR). The paywall shows title, length, price, auto-renewal disclosure, Restore Purchases, and working links to the Terms of Use (Apple standard EULA) and the Privacy Policy. This build submits both subscriptions and the Lifetime purchase together with the binary, each with an App Review screenshot (2.1(b)).
```
