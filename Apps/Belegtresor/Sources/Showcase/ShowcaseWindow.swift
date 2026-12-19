import SwiftUI
import StudioKit
import UIKit

/// Werbeleiste unten auf den Übersichten „Tresor“ und „Ablaufend“ (über der Tab-Leiste).
/// Nie auf Beleg-Details, Scans, Formularen, Paywall oder Onboarding: Diese Ansichten werden
/// gepusht oder als Sheet gezeigt und liegen damit außerhalb dieser Leiste.
/// Ab 1.3 fragt iOS schon beim ersten aktiven Start; die Erklärung mit „Weiter“ steht hier nur noch,
/// falls iOS dabei still blieb. Danach kommt das Banner.
/// Pro: nichts.
struct ShowcaseWindow: View {
    @Environment(ShowcaseCoordinator.self) private var flow
    @Environment(\.appConfig) private var config

    var body: some View {
        switch flow.stage {
        case .off:
            EmptyView()
        case .intro:
            introStrip
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("showcase.slot")
        case .starting:
            Color.clear
                .frame(height: 50)
                .accessibilityIdentifier("showcase.slot")
        case .live(let bannerID):
            banner(bannerID)
                .frame(width: 320, height: 50)
                .frame(maxWidth: .infinity)
                .padding(.vertical, StudioSpacing.xs)
                .background(.bar)
                .accessibilityIdentifier("showcase.slot")
        case .mock:
            Text("showcase.mock")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: 320, height: 50)
                .background(Rectangle().strokeBorder(.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [4])))
                .frame(maxWidth: .infinity)
                .padding(.vertical, StudioSpacing.xs)
                .background(.bar)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("showcase.slot")
        }
    }

    @ViewBuilder
    private func banner(_ bannerID: String) -> some View {
        #if canImport(IronSource)
        VaultBannerView(bannerID: bannerID)
        #else
        Color.clear
        #endif
    }

    /// Kompakte Leiste statt Pop-up: steht genau dort, wo später das Banner erscheint.
    /// Keine Wahl in der App, nur ein Knopf. Ob die Werbe-ID genutzt werden darf, entscheidet
    /// danach ausschließlich der iOS-Dialog.
    private var introStrip: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: StudioSpacing.sm) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(config.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("showcase.intro.title")
                        .font(.studioCaption.weight(.semibold))
                    Text("showcase.intro.body")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button {
                Task { await flow.introAccepted() }
            } label: {
                Text("showcase.intro.continue")
                    .font(.studioCaption.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .foregroundStyle(config.accent)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(config.accent.opacity(0.12))
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("showcase.intro.continue")
        }
        .padding(StudioSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}

/// Abschnitt „Werbung“ in den Einstellungen: nur für Gratisnutzer mit eingerichteter Werbung.
/// Zeigt den echten iOS-Stand der Werbe-ID-Freigabe; geändert wird er in den iOS-Einstellungen.
struct ShowcaseSettingsRows: View {
    @Environment(ShowcaseCoordinator.self) private var flow
    @Environment(\.openURL) private var openURL

    var body: some View {
        if flow.offersControls {
            Section {
                LabeledContent {
                    Text(permissionText)
                } label: {
                    Label("showcase.settings.permission", systemImage: "person.crop.circle.badge.checkmark")
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("showcase.settings.permission")
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Label("showcase.settings.system", systemImage: "arrow.up.forward.app")
                }
                .accessibilityIdentifier("showcase.settings.system")
            } header: {
                Text("showcase.settings.header")
            } footer: {
                Text("showcase.settings.footer")
            }
        }
    }

    private var permissionText: LocalizedStringKey {
        switch flow.permission {
        case .granted: "showcase.settings.permission.granted"
        case .withheld: "showcase.settings.permission.withheld"
        case .notAskedYet: "showcase.settings.permission.notAskedYet"
        }
    }
}
