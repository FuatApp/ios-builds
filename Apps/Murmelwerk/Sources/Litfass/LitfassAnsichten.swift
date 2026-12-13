import SwiftUI
import UIKit

/// Orte im Spiel, an denen Litfaß gefragt wird. Nur Eingang und Weltkarte tragen einen Streifen.
enum Litfassort: Equatable {
    case eingang, weltkarte, spielfeld, ergebnis

    var traegtStreifen: Bool {
        switch self {
        case .eingang, .weltkarte: return true
        case .spielfeld, .ergebnis: return false
        }
    }
}

/// Streifen am unteren Rand von Eingang und Weltkarte. Solange die Vorab-Karte aussteht, steht
/// sie hier statt des Banners. Pro und alle anderen Orte bleiben leer.
struct LitfassStreifen: View {
    @Environment(Litfass.self) private var litfass
    let ort: Litfassort

    var body: some View {
        if !ort.traegtStreifen {
            EmptyView()
        } else if litfass.brauchtHinweis {
            LitfassHinweis()
        } else if litfass.streifenSichtbar {
            bannerFlaeche
        } else if litfass.streifenUnterwegs {
            Color.clear
                .frame(height: 50)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var bannerFlaeche: some View {
        #if canImport(IronSource)
        if let einheit = litfass.konzession?.streifenEinheit {
            LitfassPlakatwand(einheit: einheit)
                .frame(width: 320, height: 50)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .accessibilityIdentifier("aushang.streifen")
        }
        #else
        EmptyView()
        #endif
    }
}

/// Neutrale Vorab-Karte: reine Auskunft und genau ein Knopf „Weiter“. Danach stellt iOS selbst die
/// Tracking-Frage; eine eigene Ja/Nein-Vorfrage gibt es bewusst nicht (Guideline 5.1.1(iv)).
struct LitfassHinweis: View {
    @Environment(Litfass.self) private var litfass
    @State private var gedrueckt = false
    private let kartenform = RoundedRectangle(cornerRadius: 16, style: .continuous)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text("aushang.hinweis.titel")
                    .font(.system(.headline, design: .rounded))
            } icon: {
                Image(systemName: "megaphone").foregroundStyle(.tint)
            }
            Text("aushang.hinweis.text")
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                guard !gedrueckt else { return }
                gedrueckt = true
                Task { await litfass.hinweisBestaetigt() }
            } label: {
                Text("aushang.weiter")
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(gedrueckt)
            .accessibilityIdentifier("aushang.weiter")
        }
        .padding(16)
        .background(.background, in: kartenform)
        .overlay { kartenform.strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1) }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("aushang.karte")
    }
}

/// Abschnitt für die Einstellungen (nur Gratisversion mit Werbung): echter iOS-Status der
/// Tracking-Erlaubnis und der Weg in die iOS-Einstellungen. Einen eigenen Schalter gibt es nicht.
struct LitfassSchrankZeilen: View {
    @Environment(Litfass.self) private var litfass
    @Environment(\.scenePhase) private var szenenphase

    var body: some View {
        if litfass.schrankSichtbar {
            Section {
                LabeledContent {
                    spurText
                        .accessibilityIdentifier("aushang.spur.wert")
                } label: {
                    Text("aushang.schrank.zeile")
                }
                if let einstellungen = URL(string: UIApplication.openSettingsURLString) {
                    Link(destination: einstellungen) {
                        Text("aushang.schrank.oeffnen")
                    }
                    .accessibilityIdentifier("aushang.schrank.oeffnen")
                }
            } header: {
                Text("aushang.schrank.kopf")
            } footer: {
                Text("aushang.schrank.fuss")
            }
            .onAppear { litfass.neuGelesen() }
            .onChange(of: szenenphase) { _, neu in
                if neu == .active { litfass.neuGelesen() }
            }
        }
    }

    private var spurText: Text {
        switch litfass.freigabe {
        case .erlaubt: return Text("aushang.spur.erlaubt")
        case .abgelehnt: return Text("aushang.spur.abgelehnt")
        case .eingeschraenkt: return Text("aushang.spur.eingeschraenkt")
        case .offen: return Text("aushang.spur.offen")
        }
    }
}
