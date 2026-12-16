import SwiftUI
import SwiftData
import StudioKit

/// Der Prüfbericht (Kern-Loop 3): Formal-Check (FREE), Umlage-Check + Ampel +
/// §35a-Auszug (PRO), PDF-Export (PRO). Alle Ergebnisse neutral formuliert (RDG) —
/// „fällt auf — kläre mit Vermieter/Mieterverein", nie „unzulässig/Anspruch".
struct PruefberichtView: View {
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.appConfig) private var config

    let abrechnung: Abrechnung

    @State private var showPaywall = false
    @State private var pdfURL: URL?
    @State private var pdfLaeuft = false
    @State private var showShare = false

    private var calendar: Calendar { .current }

    // MARK: Engine-Aufrufe (pure — hier nur zusammengesteckt)

    private var formal: FormalCheck.Ergebnis {
        FormalCheck.pruefe(.init(zeitraumBeginn: abrechnung.zeitraumBeginn,
                                 zeitraumEnde: abrechnung.zeitraumEnde,
                                 zugangsdatum: abrechnung.zugangsdatum),
                           calendar: calendar)
    }

    private var monate: Int {
        FormalCheck.abrechnungsmonate(beginn: abrechnung.zeitraumBeginn,
                                      ende: abrechnung.zeitraumEnde,
                                      calendar: calendar)
    }

    private var sortiertePositionen: [Kostenposition] {
        abrechnung.positionen.sorted { $0.sortOrder < $1.sortOrder }
    }

    private var umlageBefunde: [UmlageCheck.Befund] {
        UmlageCheck.pruefe(positionen: sortiertePositionen.map {
            .init(id: $0.id, kategorieID: $0.kategorieID,
                  bezeichnung: $0.bezeichnung, mieteranteil: $0.mieteranteil)
        })
    }

    private var ampel: AmpelCheck.Gesamtergebnis {
        AmpelCheck.pruefe(positionen: sortiertePositionen.map {
            .init(id: $0.id, kategorieID: $0.kategorieID,
                  bezeichnung: $0.bezeichnung, mieteranteil: $0.mieteranteil)
        },
                          wohnflaeche: abrechnung.wohnflaeche,
                          monate: monate,
                          zeitraumEnde: abrechnung.zeitraumEnde,
                          calendar: calendar)
    }

    private var para35a: Para35aExtraktor.Ergebnis {
        Para35aExtraktor.extrahiere(positionen: sortiertePositionen.map {
            .init(id: $0.id, kategorieID: $0.kategorieID,
                  bezeichnung: $0.bezeichnung, mieteranteil: $0.mieteranteil,
                  lohnanteil: $0.lohnanteil)
        })
    }

    // MARK: Body

    /// Store-Screenshots (-uiScreenshots): Pro-Flächen sichtbar machen, damit
    /// Ampel/§35a aufgenommen werden können (Portfolio-Muster Absetzbar).
    /// Das Flag ist im normalen Betrieb nie gesetzt.
    private var zeigtProInhalte: Bool {
        subs.isPro || CommandLine.arguments.contains("-uiScreenshots")
    }

    var body: some View {
        List {
            formalSection
            if zeigtProInhalte {
                umlageSection
                ampelSection
                para35aSection
                pdfSection
            } else {
                proTeaserSection
            }
            disclaimerSection
        }
        .navigationTitle("bericht.title")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showShare) {
            if let pdfURL {
                ShareSheet(items: [pdfURL])
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !zeigtProInhalte {
                proCTAInset
            }
        }
        // Paywall als LETZTER Presentation-Modifier — exakt das Muster von
        // Belegtresor/PurchaseDetailView, dem einzigen CI-bewiesenen Fall einer
        // Paywall auf einer gepushten Detail-View.
        .paywall(isPresented: $showPaywall)
    }

    // MARK: Formal-Check (FREE)

    private var formalSection: some View {
        Section {
            checkRow(ok: formal.zeitraumOK && formal.zeitraumPlausibel,
                     titleKey: "bericht.formal.zeitraum",
                     detail: "\(Format.datumKurz(abrechnung.zeitraumBeginn)) – \(Format.datumKurz(abrechnung.zeitraumEnde))")
            checkRow(ok: formal.vermieterFristGewahrt,
                     titleKey: "bericht.formal.vermieterfrist",
                     detail: String(format: NSLocalizedString("bericht.formal.vermieterfrist.detail %@", comment: ""),
                                    Format.datum(formal.vermieterFrist)))
            einwendungsRow

            if let differenz = FormalCheck.vorauszahlungsDifferenz(
                geleistet: abrechnung.vorauszahlungenGeleistet,
                abgezogen: abrechnung.vorauszahlungenAbgezogen) {
                Label {
                    Text("bericht.formal.vzDifferenz \(Format.eur(differenz))")
                        .font(.studioCaption)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }

            ForEach(formal.hinweisKeys, id: \.self) { key in
                Text(LocalizedStringKey(key))
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("bericht.section.formal")
        } footer: {
            Text("bericht.formal.hinweis")
        }
    }

    private var einwendungsRow: some View {
        let tage = FormalCheck.tageVerbleibend(bis: formal.einwendungsfrist,
                                               heute: .now, calendar: calendar)
        return Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("bericht.formal.einwendung")
                    .font(.studioBody)
                Text(tage >= 0
                     ? String(format: NSLocalizedString("fristen.tage %lld", comment: ""), tage)
                     : NSLocalizedString("fristen.abgelaufen", comment: ""))
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: "calendar.badge.clock")
                .foregroundStyle(tage >= 0 ? Color.accentColor : .red)
        }
    }

    private func checkRow(ok: Bool, titleKey: String, detail: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(titleKey))
                    .font(.studioBody)
                Text(detail)
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(ok ? .green : .orange)
        }
    }

    // MARK: Umlage-Check (PRO)

    private var umlageSection: some View {
        Section {
            if umlageBefunde.isEmpty {
                Label("bericht.umlage.keine", systemImage: "checkmark.circle")
                    .font(.studioBody)
                    .foregroundStyle(.secondary)
            }
            ForEach(umlageBefunde, id: \.positionID) { befund in
                VStack(alignment: .leading, spacing: StudioSpacing.xs) {
                    HStack {
                        Text(befund.bezeichnung)
                            .font(.studioHeadline)
                        Spacer()
                        Text(Format.eur(befund.mieteranteil))
                    }
                    UmlagestatusBadge(status: badgeStatus(befund.art))
                    Text(LocalizedStringKey(befund.art.hinweisKey))
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
        } header: {
            Text("bericht.section.umlage")
        } footer: {
            let summe = UmlageCheck.summeAuffaellig(umlageBefunde)
            if summe > 0 {
                Text("bericht.umlage.summe \(Format.eur(summe))")
            }
        }
    }

    private func badgeStatus(_ art: UmlageCheck.BefundArt) -> Umlagestatus {
        switch art {
        case .nichtUmlagefaehig: return .nichtUmlagefaehig
        case .nurWennVereinbart: return .nurWennVereinbart
        case .haeufigStrittig: return .haeufigStrittig
        }
    }

    // MARK: Ampel (PRO)

    private var ampelSection: some View {
        Section {
            ForEach(ampel.einzel, id: \.positionID) { ergebnis in
                AmpelRow(ergebnis: ergebnis)
            }
            HStack {
                Text("bericht.ampel.gesamt")
                    .font(.studioHeadline)
                Spacer()
                Text("\(Format.zahl(ampel.gesamtEurProQmMonat)) €/m²")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
                AmpelPunkt(stufe: ampel.gesamtStufe)
            }
            ForEach(ampel.gesamtHinweisKeys, id: \.self) { key in
                Text(LocalizedStringKey(key))
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("bericht.section.ampel")
        } footer: {
            // Pflicht-Hinweis (BGH VIII ZR 340/10) + Referenzjahr — bei JEDEM Ergebnis.
            Text("ampel.pflichthinweis")
        }
    }

    // MARK: §35a (PRO)

    private var para35aSection: some View {
        Section {
            if para35a.istLeer {
                Text("bericht.35a.leer")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            } else {
                if !para35a.haushaltsnah.isEmpty {
                    posten35a(titelKey: "bericht.35a.haushaltsnah",
                              posten: para35a.haushaltsnah,
                              summe: para35a.summeHaushaltsnah)
                }
                if !para35a.handwerker.isEmpty {
                    posten35a(titelKey: "bericht.35a.handwerker",
                              posten: para35a.handwerker,
                              summe: para35a.summeHandwerker)
                }
                if !para35a.ohneLohnanteil.isEmpty {
                    VStack(alignment: .leading, spacing: StudioSpacing.xs) {
                        Text("bericht.35a.ohneLohn")
                            .font(.studioHeadline)
                        ForEach(para35a.ohneLohnanteil, id: \.positionID) { posten in
                            Text(posten.bezeichnung)
                                .font(.studioCaption)
                                .foregroundStyle(.secondary)
                        }
                        Text("para35a.hinweis.aufschluesselung")
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                    }
                }
                if para35a.beispielErmaessigung > 0 {
                    Text("bericht.35a.beispiel \(Format.eur(para35a.beispielErmaessigung))")
                        .font(.studioBody)
                }
            }
        } header: {
            Text("bericht.section.35a")
        } footer: {
            // StBerG/RDG: allgemeine Information, kein Einzelfall-Rat.
            Text("para35a.disclaimer")
        }
    }

    private func posten35a(titelKey: String,
                           posten: [Para35aExtraktor.Posten],
                           summe: Decimal) -> some View {
        VStack(alignment: .leading, spacing: StudioSpacing.xs) {
            HStack {
                Text(LocalizedStringKey(titelKey))
                    .font(.studioHeadline)
                Spacer()
                Text(Format.eur(summe))
            }
            ForEach(posten, id: \.positionID) { eintrag in
                HStack {
                    Text(eintrag.bezeichnung)
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Format.eur(eintrag.betrag))
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: PDF (PRO)

    private var pdfSection: some View {
        Section {
            Button {
                exportierePDF()
            } label: {
                if pdfLaeuft {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else {
                    Label("bericht.pdf", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
            }
            .disabled(pdfLaeuft || sortiertePositionen.isEmpty)
            .accessibilityIdentifier("bericht.pdf")
        } footer: {
            Text("bericht.pdf.hinweis")
        }
    }

    // MARK: Pro-Teaser (FREE-Sicht)

    private var proTeaserSection: some View {
        Section {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                Label("bericht.pro.ampel", systemImage: "circle.fill")
                Label("bericht.pro.umlage", systemImage: "exclamationmark.shield")
                Label("bericht.pro.35a", systemImage: "eurosign.circle")
                Label("bericht.pro.pdf", systemImage: "square.and.arrow.up")
            }
            .font(.studioBody)
            .foregroundStyle(.secondary)

            // Paywall-Psychologie: Social Proof (DMB-Statistik, als Verbandsangabe
            // formuliert) + der konkrete eigene Abrechnungsbetrag.
            Text("bericht.pro.socialproof \(Format.eur(abrechnung.summeMieteranteile))")
                .font(.studioCaption)
                .foregroundStyle(.secondary)

        } header: {
            Text("bericht.section.pro")
        }
    }

    /// Sticky-CTA unterhalb der List: List-eingebettete volle-Breite-Buttons
    /// liefern ihre Action unter XCUITest nicht zuverlässig aus (CI-Befund
    /// Lauf 1–6); als safeAreaInset ist der Kaufmoment zudem immer sichtbar.
    private var proCTAInset: some View {
        Button {
            showPaywall = true
        } label: {
            Text("bericht.pro.cta")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.studio)
        .accessibilityIdentifier("bericht.pro.cta")
        .padding(.horizontal, StudioSpacing.lg)
        .padding(.vertical, StudioSpacing.sm)
        .background(.bar)
    }

    private var disclaimerSection: some View {
        Section {
            EmptyView()
        } footer: {
            // RDG-Disclaimer (Standard auf jeder Ergebnisseite).
            Text("rdg.disclaimer")
        }
    }

    // MARK: PDF-Erzeugung

    private func exportierePDF() {
        guard !pdfLaeuft else { return }
        pdfLaeuft = true
        // Modell auf dem MainActor bauen (SwiftData-Zugriff), dann im Hintergrund
        // rendern — exakt das ReportView-Idiom aus SkinDiary (§Swift 6).
        let input = baueBerichtInput()
        Task {
            let url = await Task.detached(priority: .userInitiated) {
                PruefberichtPDF.writeTemporaryPDF(input)
            }.value
            pdfLaeuft = false
            if let url {
                pdfURL = url
                showShare = true
                // Glücksmoment: Der Prüfbericht ist fertig.
                ReviewMoment.celebrate()
            }
        }
    }

    /// Baut das komplett vor-lokalisierte, Sendable PDF-Modell auf dem MainActor.
    private func baueBerichtInput() -> PruefberichtPDFInput {
        func text(_ key: String) -> String { NSLocalizedString(key, comment: "") }

        let formal = formal
        let ampel = ampel
        let umlage = umlageBefunde
        let para = para35a

        var formalZeilen: [String] = []
        formalZeilen.append(String(
            format: text("pdf.formal.zeitraum %@ %@"),
            "\(Format.datumKurz(abrechnung.zeitraumBeginn)) – \(Format.datumKurz(abrechnung.zeitraumEnde))",
            text(formal.zeitraumOK ? "pdf.ok" : "pdf.auffaellig")))
        formalZeilen.append(String(
            format: text("pdf.formal.vermieterfrist %@ %@"),
            Format.datum(formal.vermieterFrist),
            text(formal.vermieterFristGewahrt ? "pdf.ok" : "pdf.auffaellig")))
        formalZeilen.append(String(
            format: text("pdf.formal.einwendung %@"),
            Format.datum(formal.einwendungsfrist)))
        formalZeilen.append(contentsOf: formal.hinweisKeys.map(text))

        let umlageZeilen: [String] = umlage.isEmpty
            ? [text("bericht.umlage.keine")]
            : umlage.map { befund in
                "\(befund.bezeichnung) (\(Format.eur(befund.mieteranteil))): \(text(befund.art.hinweisKey))"
            }

        let ampelZeilen: [PruefberichtPDFInput.Zeile] = ampel.einzel.map { ergebnis in
            PruefberichtPDFInput.Zeile(
                bezeichnung: ergebnis.bezeichnung,
                betrag: Format.eur(ergebnis.mieteranteil),
                proQm: Format.zahl(ergebnis.eurProQmMonat),
                referenz: ergebnis.referenzwert.map { Format.zahl($0) } ?? "—",
                stufe: ergebnis.stufe,
                stufeLabel: ergebnis.stufe.map { text($0.titelKey) } ?? "—")
        }

        var paraZeilen: [String] = []
        if !para.haushaltsnah.isEmpty {
            paraZeilen.append(String(format: text("pdf.35a.haushaltsnah %@"),
                                     Format.eur(para.summeHaushaltsnah)))
            paraZeilen.append(contentsOf: para.haushaltsnah.map {
                "  \($0.bezeichnung): \(Format.eur($0.betrag))"
            })
        }
        if !para.handwerker.isEmpty {
            paraZeilen.append(String(format: text("pdf.35a.handwerker %@"),
                                     Format.eur(para.summeHandwerker)))
            paraZeilen.append(contentsOf: para.handwerker.map {
                "  \($0.bezeichnung): \(Format.eur($0.betrag))"
            })
        }
        if !para.ohneLohnanteil.isEmpty {
            paraZeilen.append(text("pdf.35a.ohneLohn"))
            paraZeilen.append(contentsOf: para.ohneLohnanteil.map { "  \($0.bezeichnung)" })
        }
        if para.beispielErmaessigung > 0 {
            paraZeilen.append(String(format: text("pdf.35a.beispiel %@"),
                                     Format.eur(para.beispielErmaessigung)))
        }
        if paraZeilen.isEmpty { paraZeilen.append(text("bericht.35a.leer")) }
        paraZeilen.append(text("para35a.disclaimer"))

        var stammdaten: [String] = [
            String(format: text("pdf.stamm.flaeche %@"),
                   Format.zahl(Decimal(abrechnung.wohnflaeche), nachkommastellen: 0)),
            String(format: text("pdf.stamm.zugang %@"), Format.datum(abrechnung.zugangsdatum)),
            String(format: text("pdf.stamm.summe %@"), Format.eur(abrechnung.summeMieteranteile))
        ]
        if let differenz = FormalCheck.vorauszahlungsDifferenz(
            geleistet: abrechnung.vorauszahlungenGeleistet,
            abgezogen: abrechnung.vorauszahlungenAbgezogen) {
            stammdaten.append(String(format: text("pdf.stamm.vzDifferenz %@"),
                                     Format.eur(differenz)))
        }

        let accent = PruefberichtPDFInput.RGB(red: 0.18, green: 0.37, blue: 0.55)
        let datumSlug: String = {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd"
            formatter.locale = Locale(identifier: "en_US_POSIX")
            return formatter.string(from: .now)
        }()

        return PruefberichtPDFInput(
            titel: text("pdf.titel"),
            untertitel: "\(abrechnung.titel) · \(Format.datumKurz(abrechnung.zeitraumBeginn)) – \(Format.datumKurz(abrechnung.zeitraumEnde))",
            erstelltText: String(format: text("pdf.erstellt %@"), Format.datum(.now)),
            stammdatenZeilen: stammdaten,
            formalAbschnitt: .init(titel: text("bericht.section.formal"), zeilen: formalZeilen),
            umlageAbschnitt: .init(titel: text("bericht.section.umlage"), zeilen: umlageZeilen),
            ampelTitel: text("bericht.section.ampel"),
            ampelKopf: (text("pdf.kopf.position"), text("pdf.kopf.betrag"),
                        text("pdf.kopf.proQm"), text("pdf.kopf.referenz"),
                        text("pdf.kopf.stufe")),
            ampelZeilen: ampelZeilen,
            ampelQuelle: text("katalog.quelle.dmb"),
            gesamtZeile: String(format: text("pdf.gesamt %@ %@"),
                                Format.zahl(ampel.gesamtEurProQmMonat),
                                text(ampel.gesamtStufe.titelKey)),
            para35aAbschnitt: .init(titel: text("bericht.section.35a"), zeilen: paraZeilen),
            pflichtHinweis: text("ampel.pflichthinweis"),
            disclaimer: text("rdg.disclaimer"),
            footerText: text("pdf.footer"),
            accent: accent,
            fileName: "Pruefbericht-\(datumSlug).pdf")
    }
}

// MARK: - Ampel-Bausteine

private struct AmpelRow: View {
    let ergebnis: AmpelCheck.Ergebnis

    var body: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.xs) {
            HStack {
                Text(ergebnis.bezeichnung)
                    .font(.studioBody)
                    .lineLimit(1)
                Spacer()
                Text(Format.eur(ergebnis.mieteranteil))
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
                if let stufe = ergebnis.stufe {
                    AmpelPunkt(stufe: stufe)
                }
            }
            HStack(spacing: StudioSpacing.sm) {
                Text("\(Format.zahl(ergebnis.eurProQmMonat)) €/m²")
                if let referenz = ergebnis.referenzwert {
                    Text("ampel.referenz \(Format.zahl(referenz))")
                } else {
                    Text("ampel.keineReferenz")
                }
            }
            .font(.studioCaption)
            .foregroundStyle(.secondary)
            ForEach(ergebnis.hinweisKeys, id: \.self) { key in
                Text(LocalizedStringKey(key))
                    .font(.studioCaption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 2)
    }
}

struct AmpelPunkt: View {
    let stufe: AmpelCheck.Stufe

    private var farbe: Color {
        switch stufe {
        case .gruen: return .green
        case .gelb: return .yellow
        case .rot: return .red
        }
    }

    var body: some View {
        Circle()
            .fill(farbe)
            .frame(width: 12, height: 12)
            .accessibilityLabel(Text(LocalizedStringKey(stufe.titelKey)))
    }
}
