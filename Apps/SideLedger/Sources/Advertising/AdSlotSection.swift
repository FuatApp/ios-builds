import SwiftUI
import StudioKit
import UIKit

/// Der Werbeplatz als eigene Listen-Sektion. Steht nur auf neutralen Übersichten
/// (Ende der Einnahmen-Liste, Einstellungen) und scrollt mit dem Inhalt – er liegt nie
/// über Beträgen, Detail-, Export- oder Kaufansichten.
/// Vollversion, Tests ohne Attrappe, ungeprüfte Käufe: Die Sektion existiert gar nicht.
/// Zuerst steht hier ein Hinweis mit „Weiter“, danach fragt iOS, dann kommt das Banner.
struct AdSlotSection: View {
    /// In den Einstellungen zusätzlich den iOS-Stand der Werbe-ID und den Weg in die iOS-Einstellungen zeigen.
    var showsAdIDStatus = false

    @Environment(BannerSlotModel.self) private var ads
    @Environment(\.openURL) private var openURL

    var body: some View {
        switch ads.slot {
        case .off, .preparing:
            if showsAdIDStatus, ads.adSettingsVisible, ads.primerDone {
                Section { adIDRows } header: { Text("adslot.header") } footer: { Text("adslot.settings.footer") }
            }
        case .adPrimer:
            Section {
                primer
            } header: {
                Text("adslot.header")
            } footer: {
                Text("adslot.footer.pro")
            }
        case .live(let bannerUnit):
            Section {
                banner(bannerUnit)
                if showsAdIDStatus { adIDRows }
            } header: {
                Text("adslot.header")
            } footer: {
                Text(showsAdIDStatus ? LocalizedStringKey("adslot.settings.footer") : LocalizedStringKey("adslot.footer.pro"))
            }
        case .stub:
            Section {
                Text("adslot.stub")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(width: 320, height: 50)
                    .background(RoundedRectangle(cornerRadius: 4).stroke(.tertiary, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("ledger.ad.banner")
                if showsAdIDStatus { adIDRows }
            } header: {
                Text("adslot.header")
            } footer: {
                Text(showsAdIDStatus ? LocalizedStringKey("adslot.settings.footer") : LocalizedStringKey("adslot.footer.pro"))
            }
        }
    }

    @ViewBuilder
    private func banner(_ bannerUnit: String) -> some View {
        Group {
            #if canImport(IronSource)
            LedgerBannerHost(bannerUnit: bannerUnit)
            #else
            Color.clear
            #endif
        }
        .frame(width: 320, height: 50)
        .frame(maxWidth: .infinity)
        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
        .accessibilityIdentifier("ledger.ad.banner")
    }

    /// Hinweis genau dort, wo später das Banner sitzt – kein Pop-up und keine Wahl in der App.
    /// Ob die Werbe-ID genutzt werden darf, entscheidet danach ausschließlich der iOS-Dialog.
    private var primer: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.sm) {
            Label("adslot.primer.title", systemImage: "rectangle.badge.person.crop")
                .font(.studioHeadline)
            Text("adslot.primer.body")
                .font(.studioCaption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Task { await ads.primerConfirmed() }
            } label: {
                Text("adslot.primer.next")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("ledger.ad.primer.next")
        }
        .padding(.vertical, StudioSpacing.xs)
    }

    /// Echter iOS-Stand statt eigenem Schalter; geändert wird er nur in den iOS-Einstellungen.
    @ViewBuilder
    private var adIDRows: some View {
        LabeledContent {
            Text(adIDStatusText)
        } label: {
            Text("adslot.adid")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ledger.ad.adid")
        Button {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        } label: {
            Label("adslot.openTracking", systemImage: "gear")
        }
        .accessibilityIdentifier("ledger.ad.openTracking")
    }

    private var adIDStatusText: LocalizedStringKey {
        switch ads.adIDStatus {
        case .shared: "adslot.adid.shared"
        case .notShared: "adslot.adid.notShared"
        case .pendingSystemAsk: "adslot.adid.pending"
        }
    }
}
