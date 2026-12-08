import SwiftUI
import UIKit

/// Aushang-Brett unten auf Start und im Sammelbuch. Zuerst hängt hier ein Zettel mit „Weiter“,
/// danach das Banner; Pro und alle übrigen Bildschirme bleiben leer.
struct CrierPost: View {
    @Environment(Crier.self) private var crier
    let venue: CrierVenue

    var body: some View {
        if venue.postsBill {
            switch crier.board {
            case .none:
                EmptyView()
            case .notice:
                PinnedNote { Task { await crier.confirmNotice() } }
            case .blank:
                Spacer().frame(height: 50).accessibilityHidden(true)
            case .bill:
                bill
            case .mockBill:
                mock
            }
        }
    }

    private var bill: some View {
        ZStack {
            Fleamark.paperDeep
            #if canImport(IronSource)
            if let unit = crier.licence?.billUnit {
                CrierBillCanvas(unit: unit).frame(width: 320, height: 50)
            }
            #endif
        }
        .frame(height: 62)
        .overlay(alignment: .top) { Fleamark.woodDark.frame(height: 2) }
        .accessibilityIdentifier("crier.bill")
    }

    private var mock: some View {
        ZStack {
            Fleamark.paperDeep
            Text("crier.mock")
                .font(.subheadline)
                .foregroundStyle(Fleamark.inkSoft)
                .frame(width: 320, height: 50)
                .border(Fleamark.inkSoft, width: 2)
        }
        .frame(height: 62)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("crier.bill")
    }
}

/// Zettel am Aushang-Brett. Reine Auskunft, ein einziger Knopf „Weiter“; danach stellt iOS selbst
/// die Tracking-Frage (Guideline 5.1.1(iv)).
private struct PinnedNote: View {
    let onNext: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(Fleamark.awning)
                .frame(width: 10, height: 10)
                .padding(.top, 6)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text("crier.notice.title")
                    .font(Fleamark.pixel(18, relativeTo: .headline))
                Text("crier.notice.body")
                    .font(.subheadline)
                    .foregroundStyle(Fleamark.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: onNext) {
                    Text("crier.notice.next")
                }
                .buttonStyle(.signMoss)
                .accessibilityIdentifier("crier.notice.next")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Fleamark.awningCream)
        .overlay(alignment: .top) { Fleamark.woodDark.frame(height: 2) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("crier.notice")
    }
}

/// Einstellungen, Abschnitt „Werbung“ (nur Gratisversion mit Lizenz): echter iOS-Status der
/// Tracking-Erlaubnis und der Weg zu den iOS-Einstellungen. Einen eigenen Schalter gibt es nicht.
struct CrierSettingsRows: View {
    @Environment(Crier.self) private var crier
    @Environment(\.scenePhase) private var scene

    var body: some View {
        if crier.showsSettingsRows {
            Section {
                HStack {
                    Text("crier.att.row")
                    Spacer(minLength: 12)
                    Text(LocalizedStringKey(crier.grant.rowKey))
                        .foregroundStyle(Fleamark.inkSoft)
                        .accessibilityIdentifier("crier.att.value")
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("crier.att")
                if let iosSettings = URL(string: UIApplication.openSettingsURLString) {
                    Link("crier.att.open", destination: iosSettings)
                        .accessibilityIdentifier("crier.att.open")
                }
            } header: {
                Text("crier.att.header")
            } footer: {
                Text("crier.att.footer")
            }
            .onAppear { crier.rereadGrant() }
            .onChange(of: scene) { _, now in
                guard now == .active else { return }
                crier.rereadGrant()
            }
        }
    }
}
