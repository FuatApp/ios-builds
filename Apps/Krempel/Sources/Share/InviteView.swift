import SwiftUI
import KrempelCore

/// Einladung aus einem Herausforderungs-Link: wer, wie viel, welcher Markt. Annehmen startet genau diesen Markt;
/// braucht er Pro, führt die Einladung selbst zu Krempel Pro und bleibt danach offen.
struct InviteView: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var prefs: KrempelPrefs
    @EnvironmentObject private var shop: ProShop
    @Environment(Crier.self) private var crier
    @State private var showTicket = false

    var body: some View {
        if let link = session.invitation {
            let playable = ChallengeRules.playable(link, pro: shop.proInHand, catalog: session.catalog)
            let merchant = session.merchantDef(link.merchant)
            let merchantName = merchant?.name(session.lang) ?? link.merchant
            ScrollView {
                VStack(spacing: 16) {
                    AwningStripe()
                    PixelArt(ArtName.merchant(link.merchant), size: 72, tint: Fleamark.awning, letter: merchantName)
                    Text("invite.title")
                        .font(Fleamark.pixel(30, relativeTo: .title))
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("invite.title")
                    Text(String(format: String(localized: "invite.body"), link.target.grouped, merchantName))
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(String(format: String(localized: "invite.detail"), link.difficulty, link.code))
                        .font(Fleamark.pixel(18, relativeTo: .body))
                        .foregroundStyle(Fleamark.inkSoft)
                    if session.hasActiveRun {
                        Text("invite.replaces")
                            .font(.subheadline)
                            .foregroundStyle(Fleamark.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if playable {
                        Button {
                            session.acceptInvitation()
                        } label: {
                            Text("invite.play")
                        }
                        .buttonStyle(.sign)
                        .accessibilityIdentifier("invite.play")
                    } else {
                        Text("invite.needsPro")
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                        Button {
                            showTicket = true
                        } label: {
                            Text("invite.pro")
                        }
                        .buttonStyle(.signMoss)
                        .accessibilityIdentifier("invite.pro")
                    }
                    Button {
                        session.dismissInvitation()
                    } label: {
                        Text("invite.dismiss")
                    }
                    .buttonStyle(.signQuiet)
                    .accessibilityIdentifier("invite.dismiss")
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(PaperBackground())
            .foregroundStyle(Fleamark.ink)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("invite.root")
            .sheet(isPresented: $showTicket) {
                ProTicketView()
                    .environmentObject(session)
                    .environmentObject(prefs)
                    .environmentObject(shop)
                    .environment(crier)
                    .dynamicTypeSize(prefs.textSize.range)
            }
        }
    }
}
