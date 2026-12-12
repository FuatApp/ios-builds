import SwiftUI
import LotCore

@main
struct TiefwortApp: App {
    @StateObject private var logbook: Logbook
    @StateObject private var kasse: Kasse
    @StateObject private var inserat: Inserat
    @StateObject private var helm = Helm()

    init() {
        let book = Logbook(shelf: WordShelf(), inMemory: LotSwitches.uiTest)
        if LotSwitches.showcase { Showcase.prepare(book) }
        _logbook = StateObject(wrappedValue: book)
        _kasse = StateObject(wrappedValue: Kasse(pinnedPro: LotSwitches.forcePro, sample: LotSwitches.uiTest))
        _inserat = StateObject(wrappedValue: Inserat(muted: LotSwitches.uiTest))
    }

    var body: some Scene {
        WindowGroup {
            HarborView()
                .environmentObject(logbook)
                .environmentObject(kasse)
                .environmentObject(inserat)
                .environmentObject(helm)
                .onOpenURL { helm.follow($0) }
        }
    }
}

/// Wohin die App gerade zeigt: Reiter, Lotung, Paywall, Wortkarte aus dem Widget, Duell-Code aus einem Link.
@MainActor
final class Helm: ObservableObject {
    enum Berth: Hashable {
        case today
        case chart
        case duel
        case more
    }

    @Published var tab: Berth = .today
    @Published var sounding: SoundingLaunch?
    @Published var proDoor: ProDoor?
    @Published var wordLink: WordLink?
    @Published var incomingDuel: String?
    @Published var challengeRequested = false

    func startSounding(_ world: WordWorld, precise: Bool = false) {
        sounding = SoundingLaunch(world: world, precise: precise)
    }

    /// tiefwort://w/<id> (Widget) und tiefwort://d/<Code> (Duell-Link).
    func follow(_ url: URL) {
        guard url.scheme?.lowercased() == "tiefwort" else { return }
        let rest = url.path.split(separator: "/").map(String.init)
        switch url.host?.lowercased() {
        case "w":
            if let id = rest.first?.removingPercentEncoding {
                tab = .today
                if proDoor == nil {
                    wordLink = WordLink(id: id)
                } else {
                    // Erst die Pro-Seite ganz schließen, sonst verschluckt iOS die Wortkarte.
                    proDoor = nil
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 700_000_000)
                        self.wordLink = WordLink(id: id)
                    }
                }
            }
        case "d":
            if let code = rest.first {
                sounding = nil
                proDoor = nil
                wordLink = nil
                tab = .duel
                incomingDuel = code
            }
        default:
            break
        }
    }
}

struct SoundingLaunch: Identifiable, Equatable {
    let id = UUID()
    let world: WordWorld
    let precise: Bool
}

struct WordLink: Identifiable, Equatable {
    let id: String
}

/// Anlass für die Pro-Seite.
enum ProDoor: String, Identifiable {
    case plan
    case feature

    var id: String { rawValue }
}
