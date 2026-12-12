import SwiftUI
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

/// Ein Werbe-Anbieter hinter Tiefwort. Einzige Umsetzung: InseratLevelPlay (nur mit SDK im Release-Build).
@MainActor
protocol InseratEngine: AnyObject {
    func ignite(appKey: String, tailored: Bool, ready: @escaping @MainActor (Bool) -> Void)
    func strip(unit: String) -> AnyView
}

/// Werbung der Gratisversion: nur ein Banner auf „Heute“ und der Wortkarte.
/// Reihenfolge: eigener Hinweis mit einem Knopf → System-Dialog (ATT) → erst dann startet das SDK. Pro: nie.
@MainActor
final class Inserat: ObservableObject {
    struct Wiring: Equatable {
        let mode: String
        let appKey: String
        let stripUnit: String

        static func fromBundle(_ bundle: Bundle = .main) -> Wiring {
            func value(_ key: String) -> String {
                (bundle.object(forInfoDictionaryKey: key) as? String ?? "").trimmingCharacters(in: .whitespaces)
            }
            return Wiring(mode: value("TiefwortAds").lowercased(), appKey: value("TiefwortAdsKey"), stripUnit: value("TiefwortAdsBanner"))
        }

        var complete: Bool { mode == "levelplay" && !appKey.isEmpty && !stripUnit.isEmpty }
    }

    @Published private(set) var running = false
    @Published var noticeShown = false

    private let wiring: Wiring
    private let motor: InseratEngine?
    private var igniting = false

    /// `muted` = UI-Test: das SDK wird gar nicht erst erzeugt.
    convenience init(muted: Bool) {
        self.init(wiring: .fromBundle(), engine: muted ? nil : Inserat.bundledEngine())
    }

    init(wiring: Wiring, engine: InseratEngine?) {
        self.wiring = wiring
        motor = engine
    }

    static func bundledEngine() -> InseratEngine? {
        #if canImport(IronSource)
        return InseratLevelPlay()
        #else
        return nil
        #endif
    }

    /// Wird Werbung überhaupt geschaltet (Schlüssel da, SDK im Build)?
    var available: Bool { motor != nil && wiring.complete }

    /// Aufruf beim Öffnen eines Screens mit Banner. Solange der Kaufstatus nicht geprüft ist (`settled`), passiert nichts.
    func arrive(isPro: Bool, settled: Bool, noticeSeen: Bool) {
        guard available, settled, !isPro, !running, !igniting else { return }
        if noticeSeen {
            ignite(tailored: trackingAllowed)
        } else {
            noticeShown = true
        }
    }

    /// Knopf im Hinweis: System-Dialog, danach Start des SDK.
    func acceptNotice(isPro: Bool) async {
        noticeShown = false
        guard available, !isPro else { return }
        var tailored = false
        #if canImport(AppTrackingTransparency)
        if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
            tailored = await ATTrackingManager.requestTrackingAuthorization() == .authorized
        } else {
            tailored = trackingAllowed
        }
        #endif
        ignite(tailored: tailored)
    }

    private var trackingAllowed: Bool {
        #if canImport(AppTrackingTransparency)
        return ATTrackingManager.trackingAuthorizationStatus == ATTrackingManager.AuthorizationStatus.authorized
        #else
        return false
        #endif
    }

    private func ignite(tailored: Bool) {
        guard let motor, !igniting, !running else { return }
        igniting = true
        motor.ignite(appKey: wiring.appKey, tailored: tailored) { [weak self] worked in
            self?.igniting = false
            self?.running = worked
        }
    }

    /// Banner-Fläche, nur wenn das SDK läuft und der Nutzer nicht Pro ist.
    func stripView(isPro: Bool) -> AnyView? {
        guard running, !isPro, let motor else { return nil }
        return motor.strip(unit: wiring.stripUnit)
    }
}

/// Banner unten auf „Heute“ und der Wortkarte. Sonst nirgends.
struct InseratBanner: View {
    @EnvironmentObject private var inserat: Inserat
    @EnvironmentObject private var kasse: Kasse

    var body: some View {
        if let strip = inserat.stripView(isPro: kasse.isPro) {
            strip
                .frame(width: 320, height: 50)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(ChartHue.water)
                .overlay(alignment: .top) { Hairline() }
                .accessibilityIdentifier("inserat.strip")
        }
    }
}

/// Hinweis vor dem System-Dialog: ein Satz, ein Knopf.
struct InseratNotice: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var inserat: Inserat
    @EnvironmentObject private var kasse: Kasse

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            LegendCaption(text: Lingo.t("inserat.notice.caption"))
            Text(Lingo.t("inserat.notice.title"))
                .font(Letter.display(28))
                .foregroundStyle(ChartHue.ink)
            Text(Lingo.t("inserat.notice.body"))
                .font(Letter.serif(17))
                .foregroundStyle(ChartHue.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                logbook.noteAdNoticeSeen()
                Task { await inserat.acceptNotice(isPro: kasse.isPro) }
            } label: {
                Text(Lingo.t("inserat.notice.go"))
                    .font(Letter.serifStrong(18))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(ChartHue.deep)
                    .foregroundStyle(ChartHue.water)
            }
            .accessibilityIdentifier("inserat.notice.go")
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ChartHue.water)
        .interactiveDismissDisabled()
    }
}
