import SwiftUI

/// Werbefläche unten in Galerie und Einstellungen. Vor dem ersten Start des SDK steht hier ein neutraler
/// Hinweis mit genau einem Knopf „Weiter“; danach fragt iOS selbst nach der Tracking-Erlaubnis.
struct LanternSlot: View {
    let spot: LanternSpot
    @Environment(AdLantern.self) private var lantern
    @State private var confirming = false

    var body: some View {
        if spot.takesBanner && lantern.showsNotice {
            noticeCard
        } else if let unit = lantern.bannerSlotID(at: spot) {
            bannerStrip(unit)
        }
    }

    private var noticeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text("adnote.title").font(.subheadline.weight(.semibold))
            } icon: {
                Image(systemName: "info.circle")
            }
            .foregroundStyle(Look.paper)
            Text("adnote.body")
                .font(Look.caption)
                .foregroundStyle(Look.ash)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                confirming = true
                Task {
                    await lantern.noticeConfirmed()
                    confirming = false
                }
            } label: {
                Text("adnote.continue")
            }
            .buttonStyle(GlowPressStyle())
            .disabled(confirming)
            .accessibilityIdentifier("adnote.continue")
        }
        .insetPanel()
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .accessibilityIdentifier("adnote.card")
    }

    @ViewBuilder
    private func bannerStrip(_ unit: String) -> some View {
        #if canImport(IronSource)
        LanternBannerStrip(slotID: unit)
            .frame(width: 320, height: 50)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 4)
        #else
        EmptyView()
        #endif
    }
}
