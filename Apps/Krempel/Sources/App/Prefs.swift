import SwiftUI
import UIKit
import AVFoundation

/// Einstellungen der Person (UserDefaults, nur App-eigene Werte).
@MainActor
final class KrempelPrefs: ObservableObject {
    enum TextSize: String, CaseIterable, Identifiable {
        case system, large, huge
        var id: String { rawValue }

        /// Untergrenze der Dynamic-Type-Stufe; nach oben bis XXXL (Spec: „bis XXL“ mindestens).
        var range: ClosedRange<DynamicTypeSize> {
            switch self {
            case .system: return .large ... .xxxLarge
            case .large: return .xLarge ... .xxxLarge
            case .huge: return .xxLarge ... .xxxLarge
            }
        }

        var titleKey: LocalizedStringKey {
            switch self {
            case .system: return "backroom.text.system"
            case .large: return "backroom.text.large"
            case .huge: return "backroom.text.huge"
            }
        }
    }

    private let store: UserDefaults

    @Published var textSize: TextSize { didSet { store.set(textSize.rawValue, forKey: "krempel.textSize") } }
    @Published var haptics: Bool { didSet { store.set(haptics, forKey: "krempel.haptics") } }
    @Published var sound: Bool { didSet { store.set(sound, forKey: "krempel.sound") } }

    init(store: UserDefaults) {
        self.store = store
        textSize = TextSize(rawValue: store.string(forKey: "krempel.textSize") ?? "") ?? .system
        haptics = store.object(forKey: "krempel.haptics") as? Bool ?? true
        sound = store.object(forKey: "krempel.sound") as? Bool ?? true
    }
}

/// Haptik und Töne. Töne sind optional (Resources/Sounds/*.caf|m4a); fehlt eine Datei, bleibt es still.
@MainActor
final class Feedback {
    enum Sound: String, CaseIterable {
        case crackle, register, coins, murmur, stamp
    }

    private let prefs: KrempelPrefs
    private var players: [Sound: AVAudioPlayer] = [:]
    private let silent: Bool

    init(prefs: KrempelPrefs, silent: Bool) {
        self.prefs = prefs
        self.silent = silent
    }

    func play(_ sound: Sound) {
        guard prefs.sound, !silent else { return }
        if let player = players[sound] {
            player.currentTime = 0
            player.play()
            return
        }
        // Knistern liefert die Ton-Datei „paper“ (Resources/Sounds); beide Namen werden probiert.
        let names = sound == .crackle ? ["crackle", "paper"] : [sound.rawValue]
        let url = names.lazy.compactMap { name in
            Bundle.main.url(forResource: name, withExtension: "caf")
                ?? Bundle.main.url(forResource: name, withExtension: "m4a")
        }.first
        guard let url, let player = try? AVAudioPlayer(contentsOf: url) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        player.volume = sound == .murmur ? 0.35 : 0.8
        player.prepareToPlay()
        players[sound] = player
        player.play()
    }

    func tap() {
        guard prefs.haptics else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func tear() {
        guard prefs.haptics else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func success() {
        guard prefs.haptics else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func warning() {
        guard prefs.haptics else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
