import SwiftUI
import StudioKit

/// Werbeplatz der Gratisversion: unten in der Fangliste und in der Statistik, nie in Sheets
/// (Paywall, Kauf, Erfassen, Export) und nie im Onboarding. In der Vollversion: nichts.
struct JettyBoard: View {
    @Environment(JettyBoardKeeper.self) private var desk
    @Environment(\.appConfig) private var config

    var body: some View {
        switch desk.slot {
        case .none:
            EmptyView()
        case .notice:
            noticeStrip
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("jetty.strip")
        case .pending:
            Color.clear
                .frame(height: 50)
                .accessibilityIdentifier("jetty.strip")
        case .live(let unitID):
            banner(unitID: unitID)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .accessibilityIdentifier("jetty.strip")
        case .dummy:
            HStack(spacing: StudioSpacing.xs) {
                Image(systemName: "megaphone")
                Text("jetty.dummy")
            }
            .font(.studioCaption)
            .foregroundStyle(.secondary)
            .frame(width: 320, height: 50)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: StudioRadius.sm))
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("jetty.banner")
        }
    }

    @ViewBuilder
    private func banner(unitID: String) -> some View {
        #if canImport(IronSource)
        JettyBannerCanvas(unitID: unitID)
        #else
        Color.clear
        #endif
    }

    /// Reiner Hinweis in einer Zeile über der Tab-Leiste, keine Wahl: Nach „Weiter“ entscheidet
    /// ausschließlich der iOS-Dialog über die Werbe-ID.
    private var noticeStrip: some View {
        HStack(alignment: .center, spacing: StudioSpacing.sm) {
            Image(systemName: "fish")
                .foregroundStyle(config.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("jetty.notice.title")
                    .font(.studioCaption.weight(.semibold))
                Text("jetty.notice.body")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: StudioSpacing.xs)
            Button("jetty.notice.next") { Task { await desk.continueFromNotice() } }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .font(.footnote)
                .accessibilityIdentifier("jetty.notice.next")
        }
        .padding(.horizontal, StudioSpacing.md)
        .padding(.vertical, StudioSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }
}

/// Startet den Werbe-Ablauf nach der eigenen Kaufprüfung, folgt jedem Pro-Wechsel und liest die
/// iOS-Tracking-Entscheidung neu, wenn die App wieder nach vorne kommt.
struct JettyBoardActivation: ViewModifier {
    @Environment(JettyBoardKeeper.self) private var desk
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .task {
                // Kaufstatus kommt lokal aus StoreKit (Transaction.currentEntitlements); Produktpreise
                // laden parallel in StudioRoot und halten weder Werbeplatz noch iOS-Dialog auf.
                let owned = await CatchLogPurchaseCheck.holdsPro(
                    productIDs: AppConfig.fangbuch.subscriptionProductIDs)
                await desk.purchasesVerified(isPro: owned || subs.isPro)
                // Ab 1.3: iOS fragt gleich hier, direkt nach dem Onboarding (RootTabView erscheint erst dann).
                await desk.promptAtLaunch(sceneActive: phase == .active)
            }
            .onChange(of: subs.isPro) { _, nowPro in
                Task { await desk.proStatusChanged(nowPro) }
            }
            .onChange(of: phase) { _, now in
                guard now == .active else { return }
                desk.appBecameActive()
                // Lief der Start-Task, bevor die App aktiv war, oder hat iOS still nicht gefragt:
                // jetzt erneut. Ohne offene Frage passiert nichts.
                Task { await desk.promptAtLaunch(sceneActive: true) }
            }
    }
}

extension View {
    /// Werbeplatz unten anheften — außer während `covered` (ein Sheet ist offen).
    func jettyBoard(suppressedWhile covered: Bool) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if !covered { JettyBoard() }
        }
    }
}
