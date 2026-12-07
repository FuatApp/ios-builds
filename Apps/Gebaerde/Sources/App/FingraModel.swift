import SwiftUI
import GebaerdeCore

/// App-weiter Zustand: Vorlagen, Referenzposen, Einstellungen. Alles lokal (UserDefaults).
@MainActor
final class FingraModel: ObservableObject {
    private enum Key {
        static let alphabet = "fingra.alphabet"
        static let onboarded = "fingra.onboarded"
        static let mirror = "fingra.mirrorReference"
        static let calibration = "fingra.calibration"
        static let paywallShown = "fingra.paywallAfterSuccessShown"
    }

    let launch: LaunchOptions
    let library: TemplateLibrary?
    let poses: PoseBook
    let course: Course?
    private let defaults = UserDefaults.standard

    @Published var alphabet: Alphabet {
        didSet { defaults.set(alphabet.rawValue, forKey: Key.alphabet) }
    }
    @Published var onboarded: Bool {
        didSet { defaults.set(onboarded, forKey: Key.onboarded) }
    }
    /// Referenzhand gespiegelt zeigen (Linkshänder). Die Erkennung selbst ist spiegelunabhängig.
    @Published var mirrorReference: Bool {
        didSet { defaults.set(mirrorReference, forKey: Key.mirror) }
    }
    @Published var calibration: Calibration? {
        didSet {
            if let c = calibration {
                defaults.set(Finger.allCases.map { c.rStraight[$0] ?? 0 }, forKey: Key.calibration)
            } else {
                defaults.removeObject(forKey: Key.calibration)
            }
        }
    }
    /// Die Paywall erscheint genau einmal von selbst: nach dem dritten bestätigten Buchstaben.
    @Published var paywallAfterSuccessShown: Bool {
        didSet { defaults.set(paywallAfterSuccessShown, forKey: Key.paywallShown) }
    }

    init(launch: LaunchOptions) {
        self.launch = launch
        let lib = try? TemplateLibrary.bundled()
        library = lib
        poses = PoseBook.bundled()
        course = lib.map { Course(library: $0) }

        let stored = defaults.string(forKey: Key.alphabet).flatMap(Alphabet.init(rawValue:))
        alphabet = stored ?? (Lang.isGerman ? .dgs : .asl)
        onboarded = defaults.bool(forKey: Key.onboarded)
        mirrorReference = defaults.bool(forKey: Key.mirror)
        paywallAfterSuccessShown = defaults.bool(forKey: Key.paywallShown)
        if let values = defaults.array(forKey: Key.calibration) as? [Double],
           values.count == Finger.allCases.count, values.allSatisfy({ $0 > 0 }) {
            calibration = Calibration(rStraight: Dictionary(uniqueKeysWithValues: zip(Finger.allCases, values)))
        } else {
            calibration = nil
        }
    }

    func coach() -> Coach? {
        guard let library else { return nil }
        return Coach(library: library, alphabet: alphabet, calibration: calibration)
    }

    func makeFeed() -> HandFeed {
        if launch.syntheticHands {
            return SyntheticHandFeed(book: poses)
        }
        return CameraHandFeed()
    }
}

/// Sprache der Oberfläche (für Texte aus dem Kern-Paket, die DE und EN mitbringen).
enum Lang {
    static var isGerman: Bool {
        Bundle.main.preferredLocalizations.first?.hasPrefix("de") == true
    }

    static func pick(de: String, en: String) -> String { isGerman ? de : en }
}

enum FingraLinks {
    static let privacy = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/fingra/privacy.html")!
    /// Apples Standard-EULA (3.1.2: Nutzungsbedingungen-Link vor dem Kauf).
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let mailbox = URL(string: "mailto:info@saracai.de")!
    static let manageSubscriptions = URL(string: "https://apps.apple.com/account/subscriptions")!
}
