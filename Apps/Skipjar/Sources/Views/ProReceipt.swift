import JarCore
import SwiftUI

/// Pro-Seite als Kassenzettel: geschätzte Ersparnis der eigenen Runde gegen den Einmalpreis.
/// Preis, Wiederherstellen, Nutzungsbedingungen und Datenschutz stehen vor dem Kaufknopf.
struct ProReceipt: View {
    @Environment(Pantry.self) private var pantry
    @Environment(Till.self) private var till
    @Environment(\.dismiss) private var dismiss

    static let eulaLink = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacyLink = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/skipjar/privacy.html")!

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("pro.title").font(JarInk.display(34))
                    Text("pro.lead").font(.subheadline).opacity(0.85)
                    receipt
                    perks
                    if till.ownsPro {
                        Label("pro.active", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .foregroundStyle(JarInk.mint)
                            .accessibilityIdentifier("pro.active")
                    }
                }
                .padding(24)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            // Kennung nur an der Scrollfläche: am ganzen Blatt überdeckte sie die Knöpfe der Kaufleiste (UI-Test).
            .accessibilityIdentifier("pro.root")
            // Kaufleiste fest unten: Preis, Bedingungen, Wiederherstellen und Kaufknopf sind ohne Scrollen
            // sichtbar, auch im kleineren Sheet-Fenster auf dem iPad.
            .safeAreaInset(edge: .bottom, spacing: 0) { checkoutBar }
            .background(JarInk.aubergine.ignoresSafeArea())
            .foregroundStyle(JarInk.sugar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(Text("act.close"))
                    .accessibilityIdentifier("pro.close")
                }
            }
            .task { await till.stock() }
        }
    }

    private var receipt: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let pledge = pantry.focus {
                Text(RoundText.title(pledge)).font(JarInk.figures(14)).opacity(0.8)
                ForEach(ProReceipt.savingLines(pledge, habits: pantry.habits), id: \.self) { line in
                    receiptRow(line)
                }
            }
            receiptRow(Phrase.lookup("pro.receipt.price"), till.priceText ?? "…")
            dashes
            if let share = shareText {
                Text(share).font(JarInk.figures(14)).foregroundStyle(JarInk.mint).accessibilityIdentifier("pro.share")
            }
        }
        .padding(18)
        .background(JarInk.plum, in: RoundedRectangle(cornerRadius: 6))
        .overlay(alignment: .top) { dashes.offset(y: -1) }
    }

    private var shareText: String? {
        guard let pledge = pantry.focus, let price = till.priceAmount else { return nil }
        let saving = Thrift.fullRound(pledge, habits: pantry.habits).money
        guard let percent = Thrift.share(of: price, in: saving) else { return nil }
        return Phrase.format("pro.receipt.share", percent)
    }

    /// Zeilen „geschätzt vermieden / gespart, wenn du durchhältst“.
    static func savingLines(_ pledge: Pledge, habits: Habits) -> [Pair] {
        let full = Thrift.fullRound(pledge, habits: habits)
        var lines: [Pair] = []
        switch pledge.vice {
        case .sugar: lines.append(Pair(Phrase.lookup("pro.receipt.sugar"), Phrase.mass(full.sugarGrams)))
        case .alcohol: lines.append(Pair(Phrase.lookup("pro.receipt.drinks"), Int(full.drinks.rounded()).formatted()))
        case .scrolling: lines.append(Pair(Phrase.lookup("pro.receipt.hours"), Int(full.hours.rounded()).formatted() + " h"))
        case .custom: break
        }
        if full.money >= 1 { lines.append(Pair(Phrase.lookup("pro.receipt.money"), Phrase.money(full.money))) }
        return lines
    }

    struct Pair: Hashable {
        let label: String
        let value: String
        init(_ label: String, _ value: String) {
            self.label = label
            self.value = value
        }
    }

    private func receiptRow(_ pair: Pair) -> some View { receiptRow(pair.label, pair.value) }

    private func receiptRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(JarInk.figures(14))
            Spacer(minLength: 12)
            Text(value).font(JarInk.figures(16)).fontWeight(.semibold)
        }
    }

    private var dashes: some View {
        ReceiptRule()
            .stroke(JarInk.sugar.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .frame(height: 1)
    }

    private var perks: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(["pro.perk.ads", "pro.perk.buddy", "pro.perk.rounds", "pro.perk.custom", "pro.perk.looks"], id: \.self) { key in
                Label {
                    Text(LocalizedStringKey(key))
                } icon: {
                    Image(systemName: "checkmark").foregroundStyle(JarInk.mint)
                }
            }
            Text("pro.free.stays").font(.footnote).opacity(0.75)
        }
    }

    @ViewBuilder
    private var checkoutBar: some View {
        if !till.ownsPro || till.notice != nil {
            VStack(alignment: .leading, spacing: 12) {
                if !till.ownsPro {
                    legal
                    if till.shelf == .empty {
                        unreachable
                    } else {
                        buyButton
                    }
                }
                if let notice = till.notice {
                    Text(notice).font(.footnote).foregroundStyle(JarInk.coral)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 12)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
            .background(JarInk.aubergine.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) {
                Rectangle().fill(JarInk.sugar.opacity(0.12)).frame(height: 1)
            }
        }
    }

    private var legal: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("pro.once").font(.footnote).opacity(0.8)
            HStack(spacing: 18) {
                Link("pro.terms", destination: ProReceipt.eulaLink).accessibilityIdentifier("pro.terms")
                Link("pro.privacy", destination: ProReceipt.privacyLink).accessibilityIdentifier("pro.privacy")
                Button("pro.restore") { Task { await till.pullBackPurchase() } }
                    .disabled(till.working)
                    .accessibilityIdentifier("pro.restore")
            }
            .font(.footnote.weight(.semibold))
        }
    }

    /// Store lieferte kein Produkt (offline, Store-Störung): ehrlicher Hinweis statt endlosem „Preis wird geladen“.
    private var unreachable: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("pro.unreachable", systemImage: "wifi.exclamationmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(JarInk.coral)
                .accessibilityIdentifier("pro.unreachable")
            Button {
                Task { await till.stock() }
            } label: {
                Text("pro.retry")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
            }
            .buttonStyle(JarButtonStyle(tone: .mint))
            .accessibilityIdentifier("pro.retry")
        }
    }

    private var buyButton: some View {
        Button {
            Task { await till.checkout() }
        } label: {
            Group {
                if till.working {
                    ProgressView().tint(JarInk.aubergine)
                } else if let price = till.priceText {
                    Text(Phrase.format("pro.buy", price))
                } else {
                    Text("pro.loading")
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 54)
        }
        .buttonStyle(JarButtonStyle(tone: .mint))
        .disabled(till.working || till.priceText == nil)
        .accessibilityIdentifier("pro.buy")
    }
}

/// Waagrechte Linie für die gestrichelten Trenner des Kassenzettels.
struct ReceiptRule: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
