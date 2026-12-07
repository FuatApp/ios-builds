import SwiftUI

/// Bannerplatz unten auf der Startseite (Gratisversion). Vor der ersten Antwort steht hier die
/// Werbe-Frage, danach das Banner; in Pro nichts. `suspended` = über der Startseite liegt gerade
/// eine Übung, ein Werkzeug, die Paywall oder die Einstellungen: dann wird das Banner abgebaut,
/// damit nie eine Anzeige unsichtbar im Hintergrund lädt.
struct PlacardShelf: View {
    @EnvironmentObject private var board: PlacardBoard
    let suspended: Bool

    var body: some View {
        if !suspended {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        switch board.phase {
        case .hidden:
            EmptyView()
        case .asking:
            question
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("placard.shelf")
        case .starting:
            Color.clear
                .frame(height: 50)
                .accessibilityHidden(true)
        case .showing(let unit):
            banner(unit: unit)
                .frame(width: 320, height: 50)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(PetrolPaper.paperDeep)
                .overlay(alignment: .top) { Rectangle().fill(PetrolPaper.hairline).frame(height: 1) }
                .accessibilityIdentifier("placard.shelf")
        case .dummy:
            Text("placard.dummy")
                .font(.caption)
                .foregroundStyle(PetrolPaper.graphiteSoft)
                .frame(width: 320, height: 50)
                .overlay(Rectangle().strokeBorder(PetrolPaper.graphiteSoft.opacity(0.4),
                                                  style: StrokeStyle(lineWidth: 1, dash: [5, 3])))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(PetrolPaper.paperDeep)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("placard.banner")
        }
    }

    @ViewBuilder
    private func banner(unit: String) -> some View {
        #if canImport(IronSource)
        PlacardBannerHost(unit: unit)
        #else
        Color.clear
        #endif
    }

    /// Keine Pop-up-Abfrage: die Frage steht genau dort, wo später das Banner sitzt.
    private var question: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("placard.ask.title")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PetrolPaper.graphite)
            Text("placard.ask.body")
                .font(.caption)
                .foregroundStyle(PetrolPaper.graphiteSoft)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    Task { await board.answer(.tailored) }
                } label: {
                    Text("placard.ask.tailored")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("placard.ask.tailored")

                Button {
                    Task { await board.answer(.plain) }
                } label: {
                    Text("placard.ask.plain")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("placard.ask.plain")
            }
            .font(.caption.weight(.semibold))
            .tint(PetrolPaper.petrol)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PetrolPaper.paperDeep)
        .overlay(alignment: .top) { Rectangle().fill(PetrolPaper.hairline).frame(height: 1) }
    }
}

/// Abschnitt „Werbung“ in den Einstellungen: nur in der Gratisversion mit aktiver Einrichtung.
struct PlacardPreference: View {
    @EnvironmentObject private var board: PlacardBoard

    var body: some View {
        if board.offersPreference {
            Section {
                Toggle("prefs.placard.tailored", isOn: Binding(
                    get: { board.choice == .tailored },
                    set: { wants in Task { await board.answer(wants ? .tailored : .plain) } }
                ))
                .tint(PetrolPaper.petrol)
                .accessibilityIdentifier("prefs.placard.tailored")
            } header: {
                Text("prefs.placard")
            } footer: {
                Text("prefs.placard.footer")
            }
        }
    }
}
