import SwiftUI
import SwiftData
import StudioKit

/// Tab 1 „Prüfen": Liste der Abrechnungen + Anlage-Flow.
/// Free: genau 1 Abrechnung (Kern-Mehrwert bleibt gratis — 3.1.1);
/// weitere Abrechnungen (Wohnungen/Jahre) sind Pro.
struct PruefenView: View {
    @Environment(SubscriptionManager.self) private var subs
    @Query(sort: \Abrechnung.zeitraumEnde, order: .reverse)
    private var abrechnungen: [Abrechnung]

    @State private var showForm = false
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            Group {
                if abrechnungen.isEmpty {
                    emptyState
                } else {
                    liste
                }
            }
            .navigationTitle("pruefen.title")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        addTapped()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("pruefen.add")
                }
            }
            .sheet(isPresented: $showForm) {
                NavigationStack { AbrechnungFormView() }
            }
            .paywall(isPresented: $showPaywall)
        }
    }

    private func addTapped() {
        // Free-Limit: 1 Abrechnung. Die zweite ist der logische Kaufmoment
        // (mehrere Wohnungen/Jahre = Pro).
        if abrechnungen.isEmpty || subs.isPro {
            showForm = true
        } else {
            showPaywall = true
        }
    }

    private var emptyState: some View {
        ScrollView {
            VStack(spacing: StudioSpacing.lg) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 56))
                    .foregroundStyle(.secondary)
                    .padding(.top, StudioSpacing.xxl)
                Text("pruefen.empty.title")
                    .font(.studioTitle)
                    .multilineTextAlignment(.center)
                Text("pruefen.empty.subtitle")
                    .font(.studioBody)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("pruefen.empty.cta") { addTapped() }
                    .buttonStyle(.studio)
                    .accessibilityIdentifier("pruefen.empty.cta")
                // Privacy-Versprechen prominent (Wohn-/Kostendaten sind sensibel).
                Label("pruefen.empty.privacy", systemImage: "iphone.and.arrow.forward")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
            .padding(StudioSpacing.lg)
        }
    }

    private var liste: some View {
        List {
            ForEach(abrechnungen) { abrechnung in
                NavigationLink {
                    AbrechnungDetailView(abrechnung: abrechnung)
                } label: {
                    AbrechnungRow(abrechnung: abrechnung)
                }
                .accessibilityIdentifier("pruefen.row")
            }
        }
    }
}

private struct AbrechnungRow: View {
    let abrechnung: Abrechnung

    var body: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.xs) {
            Text(abrechnung.titel)
                .font(.studioHeadline)
            Text("\(Format.datumKurz(abrechnung.zeitraumBeginn)) – \(Format.datumKurz(abrechnung.zeitraumEnde))")
                .font(.studioCaption)
                .foregroundStyle(.secondary)
            HStack(spacing: StudioSpacing.sm) {
                Text("pruefen.row.positionen \(abrechnung.positionen.count)")
                Text(Format.eur(abrechnung.summeMieteranteile))
            }
            .font(.studioCaption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
