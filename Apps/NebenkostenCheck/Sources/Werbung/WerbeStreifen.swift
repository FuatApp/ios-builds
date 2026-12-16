import SwiftUI
import StudioKit
import UIKit

/// Werbefläche am unteren Rand der Wissens-Übersicht. Steht nur dort, wenn der Wissens-Tab
/// aktiv ist (`aktiv`), und nie auf Detailseiten, weil sie an der Wurzel-Liste hängt.
/// Vor dem ersten SDK-Start steht hier eine Aufklärung mit „Weiter“, danach fragt iOS,
/// dann kommt das Banner.
struct WerbeStreifen: View {
    @Environment(WerbeSteuerung.self) private var werbung
    let aktiv: Bool

    var body: some View {
        if aktiv {
            inhalt
        }
    }

    @ViewBuilder
    private var inhalt: some View {
        switch werbung.anzeige {
        case .nichts:
            EmptyView()
        case .aufklaerung:
            aufklaerungsLeiste
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("werbung.platz")
        case .reserviert:
            Color.clear
                .frame(height: 50)
                .accessibilityIdentifier("werbung.platz")
        case .banner(let einheit):
            banner(einheit)
                .frame(width: 320, height: 50)
                .frame(maxWidth: .infinity)
                .background(.bar)
                .accessibilityIdentifier("werbung.platz")
        case .attrappe:
            Text("werbung.attrappe")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 320, height: 50)
                .overlay(Rectangle().stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 3])).foregroundStyle(.tertiary))
                .frame(maxWidth: .infinity)
                .background(.bar)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("werbung.platz")
        }
    }

    @ViewBuilder
    private func banner(_ einheit: String) -> some View {
        #if canImport(IronSource)
        LevelPlayBannerFlaeche(einheit: einheit)
        #else
        Color.clear
        #endif
    }

    /// Schlichte Leiste im Stil der App statt eines Dialogs, genau dort, wo später das Banner sitzt.
    /// Keine Wahl in der App, nur „Weiter“. Über die Werbe-ID entscheidet danach der iOS-Dialog.
    private var aufklaerungsLeiste: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.xs) {
            Label("werbung.aufklaerung.titel", systemImage: "megaphone")
                .font(.footnote.weight(.semibold))
            Text("werbung.aufklaerung.text")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Task { await werbung.aufklaerungAbschliessen() }
            } label: {
                Text("werbung.aufklaerung.weiter").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityIdentifier("werbung.aufklaerung.weiter")
        }
        .padding(.horizontal, StudioSpacing.md)
        .padding(.vertical, StudioSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }
}

/// Abschnitt „Werbung“ in den Einstellungen: nur für Gratisnutzer, solange es Werbung gibt.
/// Zeigt den echten iOS-Stand der Werbe-ID-Freigabe; ändern lässt er sich nur in iOS.
struct WerbeEinstellungen: View {
    @Environment(WerbeSteuerung.self) private var werbung
    @Environment(\.openURL) private var openURL

    var body: some View {
        if werbung.einstellungSichtbar {
            Section {
                LabeledContent {
                    Text(freigabeText)
                } label: {
                    Text("werbung.einstellung.freigabe")
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("werbung.einstellung.freigabe")
                Button {
                    if let ziel = URL(string: UIApplication.openSettingsURLString) {
                        openURL(ziel)
                    }
                } label: {
                    Label("werbung.einstellung.ios", systemImage: "gear")
                }
                .accessibilityIdentifier("werbung.einstellung.ios")
            } header: {
                Text("werbung.einstellung.titel")
            } footer: {
                Text("werbung.einstellung.hinweis")
            }
        }
    }

    private var freigabeText: LocalizedStringKey {
        switch werbung.freigabe {
        case .erteilt: "werbung.einstellung.freigabe.erteilt"
        case .verweigert: "werbung.einstellung.freigabe.verweigert"
        case .ungefragt: "werbung.einstellung.freigabe.ungefragt"
        }
    }
}
