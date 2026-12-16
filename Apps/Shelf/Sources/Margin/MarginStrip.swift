import SwiftUI
import StudioKit
import UIKit

/// Der Werbeplatz: eine schmale Leiste unten in Bibliothek und Statistik, über der Tab-Leiste.
/// Vor dem ersten SDK-Start steht hier das Vorsatzblatt (Erklärung + „Weiter“), danach fragt iOS,
/// dann kommt das Banner.
/// `paused` blendet die Leiste aus, solange darüber ein Kauf-Fenster offen ist.
struct MarginStrip: View {
    @Environment(MarginDesk.self) private var desk
    var paused = false

    var body: some View {
        if !paused {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        switch desk.decision {
        case .noSlot, .launchSDK:
            EmptyView()
        case .flyleaf:
            flyleaf
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("margin.slot")
        case .waitForSDK:
            Color.clear
                .frame(height: 50)
                .accessibilityIdentifier("margin.slot")
        case .showBanner:
            banner
                .frame(height: 50)
                .frame(maxWidth: .infinity)
                .background(.bar)
                .accessibilityIdentifier("margin.slot")
        case .placeholder:
            Label("margin.placeholder", systemImage: "megaphone")
                .font(.studioCaption)
                .foregroundStyle(.secondary)
                .frame(width: 320, height: 50)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.secondary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(.bar)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("margin.placeholder")
        }
    }

    @ViewBuilder
    private var banner: some View {
        #if canImport(IronSource)
        if let unit = desk.liveBannerUnit {
            MarginBannerHost(adUnitID: unit)
                .frame(width: 320, height: 50)
        }
        #else
        EmptyView()
        #endif
    }

    /// Vorsatzblatt im Stil einer Lesezeichen-Notiz: Erklärung und genau ein Knopf, keine Wahl.
    /// Ob die Werbe-ID genutzt werden darf, entscheidet danach ausschließlich der iOS-Dialog.
    private var flyleaf: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "bookmark.fill")
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text("margin.flyleaf.title")
                    .font(.footnote.weight(.semibold))
            }
            Text("margin.flyleaf.message")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Task { await desk.turnFlyleaf() }
            } label: {
                Text("margin.flyleaf.next")
                    .font(.footnote.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("margin.flyleaf.next")
        }
        .padding(StudioSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }
}

/// Abschnitt „Werbung“ in den Einstellungen. Nur in der Gratisversion sichtbar.
/// Zeigt den echten iOS-Stand der Werbe-ID; geändert wird er in den iOS-Einstellungen.
struct MarginSettingsSection: View {
    @Environment(MarginDesk.self) private var desk
    @Environment(\.openURL) private var openURL

    var body: some View {
        if desk.offersSettings {
            Section {
                LabeledContent {
                    Text(accessLabel)
                } label: {
                    Text("margin.settings.idAccess")
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("settings.margin.idAccess")
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Label("margin.settings.openSystem", systemImage: "gear")
                }
                .accessibilityIdentifier("settings.margin.openSystem")
            } header: {
                Text("margin.settings.header")
            } footer: {
                Text("margin.settings.footer")
            }
        }
    }

    private var accessLabel: LocalizedStringKey {
        switch desk.idAccess {
        case .shared: "margin.settings.idAccess.shared"
        case .notShared: "margin.settings.idAccess.notShared"
        case .unanswered: "margin.settings.idAccess.unanswered"
        }
    }
}
