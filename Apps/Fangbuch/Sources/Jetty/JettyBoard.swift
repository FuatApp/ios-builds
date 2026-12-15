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
        case .question:
            consentPrompt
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

    /// Kompakte Leiste statt Pop-up: sitzt genau dort, wo später das Banner erscheint.
    private var consentPrompt: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.xs) {
            Label("jetty.ask.title", systemImage: "fish")
                .font(.studioCaption.weight(.semibold))
                .foregroundStyle(config.accent)
            Text("jetty.ask.body")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: StudioSpacing.sm) {
                Button("jetty.ask.yes") { Task { await desk.answer(.personal) } }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("jetty.ask.yes")
                Button("jetty.ask.no") { Task { await desk.answer(.neutral) } }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("jetty.ask.no")
            }
            .font(.footnote)
            .controlSize(.small)
        }
        .padding(.horizontal, StudioSpacing.md)
        .padding(.vertical, StudioSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }
}

/// Startet den Werbe-Ablauf nach der eigenen Kaufprüfung und folgt danach jedem Pro-Wechsel.
struct JettyBoardActivation: ViewModifier {
    @Environment(JettyBoardKeeper.self) private var desk
    @Environment(SubscriptionManager.self) private var subs

    func body(content: Content) -> some View {
        content
            .task {
                let owned = await CatchLogPurchaseCheck.holdsPro(
                    productIDs: AppConfig.fangbuch.subscriptionProductIDs)
                await desk.purchasesVerified(isPro: owned || subs.isPro)
            }
            .onChange(of: subs.isPro) { _, nowPro in
                Task { await desk.proStatusChanged(nowPro) }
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
