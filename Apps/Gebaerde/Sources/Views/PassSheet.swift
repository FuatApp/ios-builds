import SwiftUI
import SwiftData
import StoreKit
import GebaerdeCore

/// Paywall nur für Fingra: oben das eigene Fortschrittsband (bestandene Buchstaben), darunter
/// die drei Preise aus dem Store, Jahresabo vorausgewählt. Schließen sofort sichtbar, kein
/// Countdown, kein Durchstreichen. Preis, Laufzeit, Verlängerung, EULA, Datenschutz und
/// Wiederherstellen stehen vor dem Kaufknopf (3.1.2).
struct PassSheet: View {
    @EnvironmentObject private var store: FingraPurchases
    @EnvironmentObject private var model: FingraModel
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<LetterRecord> { $0.successes > 0 }, sort: \LetterRecord.key, order: .forward)
    private var passed: [LetterRecord]
    @State private var selected = FingraPurchases.yearlyID

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .foregroundStyle(PetrolPaper.graphite)
                            .background(Circle().fill(PetrolPaper.paperDeep))
                    }
                    .accessibilityLabel(Text("ui.close"))
                    .accessibilityIdentifier("pass.close")
                }
                band
                VStack(alignment: .leading, spacing: 8) {
                    Text("pass.title")
                        .font(Letterface.display())
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("pass.body")
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                offers
                legal
                buyButton
                Button {
                    Task { await store.recoverPurchases() }
                } label: {
                    Text("pass.restore")
                }
                .buttonStyle(InkPressStyle(prominent: false))
                .disabled(store.busy)
                .accessibilityIdentifier("pass.restore")
            }
            .padding(20)
        }
        .background(PetrolPaper.paper.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pass.root")
        .task {
            if store.loadState != .loaded { await store.load() }
        }
        .onChange(of: store.isPro) { _, pro in
            if pro { dismiss() }
        }
        .alert(Text(verbatim: "Fingra"), isPresented: Binding(get: { store.message != nil },
                                                             set: { if !$0 { store.message = nil } })) {
            Button("ui.ok") { store.message = nil }
        } message: {
            Text(verbatim: store.message ?? "")
        }
    }

    // MARK: Fortschrittsband

    private var band: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("pass.band.title")
                .font(Letterface.caps)
                .foregroundStyle(PetrolPaper.graphiteSoft)
            let own = passed.filter { $0.alphabet == model.alphabet.rawValue }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(own, id: \.key) { r in
                        Text(verbatim: r.glyph)
                            .font(Letterface.display(.title3))
                            .frame(minWidth: 40, minHeight: 40)
                            .background(Circle().fill(PetrolPaper.petrol))
                            .foregroundStyle(PetrolPaper.paper)
                    }
                    let remaining = max(0, (model.course?.letters(model.alphabet).count ?? 26) - own.count)
                    Text(String(format: String(localized: "pass.band.remaining"), remaining))
                        .font(.subheadline)
                        .foregroundStyle(PetrolPaper.graphiteSoft)
                        .padding(.leading, 4)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(String(format: String(localized: "a11y.band"),
                                            own.map(\.glyph).joined(separator: ", "))))
        }
        .paperCard(fill: PetrolPaper.paperDeep)
    }

    // MARK: Angebote

    @ViewBuilder
    private var offers: some View {
        switch store.loadState {
        case .loaded:
            VStack(spacing: 10) {
                ForEach(store.offers) { offer in
                    offerRow(offer)
                }
            }
        case .failed:
            VStack(alignment: .leading, spacing: 10) {
                Text("pass.loadFailed")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                Button { Task { await store.load() } } label: { Text("pass.retry") }
                    .buttonStyle(InkPressStyle(prominent: false))
                    .accessibilityIdentifier("pass.retry")
            }
        case .idle, .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("pass.loading").font(.body)
            }
        }
    }

    private func offerRow(_ product: FingraPurchases.Offer) -> some View {
        let isSelected = selected == product.id
        return Button {
            selected = product.id
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.title3)
                    .foregroundStyle(PetrolPaper.petrol)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(planName(product)).font(.headline)
                    Text(verbatim: planDetail(product))
                        .font(.subheadline)
                        .foregroundStyle(PetrolPaper.graphiteSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Text(verbatim: product.displayPrice)
                    .font(.headline.monospacedDigit())
            }
            .foregroundStyle(PetrolPaper.graphite)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isSelected ? PetrolPaper.paperDeep : PetrolPaper.paper))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? PetrolPaper.petrol : PetrolPaper.hairline, lineWidth: isSelected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pass.product.\(product.id.components(separatedBy: ".").last ?? product.id)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func planName(_ product: FingraPurchases.Offer) -> LocalizedStringKey {
        switch product.id {
        case FingraPurchases.yearlyID: return "pass.plan.yearly"
        case FingraPurchases.monthlyID: return "pass.plan.monthly"
        default: return "pass.plan.lifetime"
        }
    }

    private func planDetail(_ product: FingraPurchases.Offer) -> String {
        switch product.id {
        case FingraPurchases.yearlyID:
            if store.trialEligible {
                return String(format: String(localized: "pass.detail.yearlyTrial"), product.displayPrice)
            }
            return String(format: String(localized: "pass.detail.yearly"), product.displayPrice)
        case FingraPurchases.monthlyID:
            return String(format: String(localized: "pass.detail.monthly"), product.displayPrice)
        default:
            return String(localized: "pass.detail.lifetime")
        }
    }

    // MARK: Pflichtangaben + Kauf

    private var legal: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("pass.legal")
                .font(.footnote)
                .foregroundStyle(PetrolPaper.graphiteSoft)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Link(destination: FingraLinks.terms) { Text("pass.terms") }
                    .accessibilityIdentifier("pass.terms")
                Link(destination: FingraLinks.privacy) { Text("pass.privacy") }
                    .accessibilityIdentifier("pass.privacy")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(PetrolPaper.petrol)
        }
    }

    private var buyButton: some View {
        let product = store.offer(selected)?.product
        let trial = selected == FingraPurchases.yearlyID && store.trialEligible
        return Button {
            guard let product else { return }
            Task { await store.purchase(product) }
        } label: {
            if store.busy {
                ProgressView().tint(PetrolPaper.paper)
            } else {
                Text(trial ? LocalizedStringKey("pass.buy.trial") : LocalizedStringKey("pass.buy"))
            }
        }
        .buttonStyle(InkPressStyle())
        .disabled(store.offer(selected) == nil || store.busy)
        .accessibilityIdentifier("pass.buy")
    }
}
