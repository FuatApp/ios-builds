import AppIntents

// App Intents für die Kurzbefehle-Automationen „CarPlay verbunden/getrennt".
// Laufen ohne die App zu öffnen (openAppWhenRun = false, Standard).
// - LiveActivityIntent: erlaubt den Start einer Live Activity aus dem Hintergrund
//   (Apple-Doku: „the system launches your app process without opening the app,
//   performs the intent, and starts the Live Activity").
// - AudioPlaybackIntent: kündigt dem System an, dass der Intent Ton abspielt, damit es
//   nichts dazwischenschiebt. perform() wartet das Ende des Klangs ab.
// Doppelte/verspätete Aufrufe: Regeln in TripLog (Shared) + TripActions.

struct StartDriveIntent: AppIntent, LiveActivityIntent, AudioPlaybackIntent {
    static var title: LocalizedStringResource = "intent.start.title"
    static var description = IntentDescription("intent.start.description")

    @MainActor
    func perform() async throws -> some IntentResult {
        await TripActions.beginTrip(source: .shortcut)
        return .result()
    }
}

struct EndDriveIntent: AppIntent, LiveActivityIntent, AudioPlaybackIntent {
    static var title: LocalizedStringResource = "intent.end.title"
    static var description = IntentDescription("intent.end.description")

    @MainActor
    func perform() async throws -> some IntentResult {
        await TripActions.endTrip(source: .shortcut)
        return .result()
    }
}

struct SaveParkingIntent: AppIntent {
    static var title: LocalizedStringResource = "intent.park.title"
    static var description = IntentDescription("intent.park.description")

    @MainActor
    func perform() async throws -> some IntentResult {
        await TripActions.saveParking()
        return .result()
    }
}

/// Erscheinen ohne Einrichtung in Kurzbefehle/Spotlight/Siri. Phrasen-Übersetzung:
/// Resources/*.lproj/AppShortcuts.strings (jede Phrase enthält den App-Namen).
struct DashlightShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartDriveIntent(),
            phrases: [
                "Start a drive with \(.applicationName)",
                "\(.applicationName) drive begins",
            ],
            shortTitle: "shortcut.start.short",
            systemImageName: "car.fill")
        AppShortcut(
            intent: EndDriveIntent(),
            phrases: [
                "End the drive with \(.applicationName)",
                "\(.applicationName) drive ends",
            ],
            shortTitle: "shortcut.end.short",
            systemImageName: "flag.checkered")
        AppShortcut(
            intent: SaveParkingIntent(),
            phrases: [
                "Save my parking spot with \(.applicationName)",
                "\(.applicationName) save parking",
            ],
            shortTitle: "shortcut.park.short",
            systemImageName: "parkingsign")
    }
}
