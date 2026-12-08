import SwiftUI
import KrempelCore

/// Händlerwahl: 3 Figuren mit Startvorteil, Schwierigkeit („Marktaufsicht“).
struct MerchantPickView: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var shop: ProShop
    @State private var selected = "hilde"
    @State private var difficulty = 1

    var body: some View {
        VStack(spacing: 0) {
            AwningStripe()
            HStack {
                Button {
                    session.route = .start
                } label: {
                    Label("plain.back", systemImage: "chevron.left")
                        .font(.headline)
                }
                .accessibilityIdentifier("merchant.back")
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("merchant.title")
                        .font(Fleamark.pixel(30, relativeTo: .title))
                    ForEach(session.catalog.merchants) { merchant in
                        merchantCard(merchant)
                    }
                    difficultyPicker
                    Button {
                        session.startRun(merchant: selected, difficulty: difficulty, daily: false)
                    } label: {
                        Text("merchant.go")
                    }
                    .buttonStyle(.sign)
                    .accessibilityIdentifier("merchant.go")
                }
                .padding(20)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("merchant.root")
    }

    private func merchantCard(_ merchant: MerchantDef) -> some View {
        let open = UnlockRules.merchantOpen(merchant, pro: shop.proInHand)
        let isSelected = selected == merchant.id
        return Button {
            if open {
                selected = merchant.id
                session.feedback.tap()
            } else {
                session.showPaywall = true
            }
        } label: {
            HStack(spacing: 14) {
                PixelArt(ArtName.merchant(merchant.id), size: 72, tint: Fleamark.awning, letter: merchant.name(session.lang))
                    .opacity(open ? 1 : 0.55)
                VStack(alignment: .leading, spacing: 4) {
                    Text(merchant.name(session.lang))
                        .font(Fleamark.pixel(24, relativeTo: .title2))
                    Text(merchant.perk(session.lang))
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                    if !open {
                        Text("merchant.locked")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Fleamark.awning)
                    }
                }
                Spacer(minLength: 0)
                if isSelected && open {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(Fleamark.moss)
                }
            }
            .foregroundStyle(Fleamark.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plank(isSelected && open ? Fleamark.awningCream : Fleamark.paperDeep)
        }
        .buttonStyle(.plain)
        .hoverEffect()
        .accessibilityIdentifier("merchant.\(merchant.id)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var difficultyPicker: some View {
        let range = UnlockRules.difficulties(pro: shop.proInHand, unlocked: session.meta.difficultyUnlocked)
        return VStack(alignment: .leading, spacing: 8) {
            Text("merchant.difficulty")
                .font(.headline)
            Stepper(value: $difficulty, in: range) {
                Text(String(format: String(localized: "merchant.difficulty.value"), difficulty))
                    .font(Fleamark.pixel(22, relativeTo: .title3))
            }
            .accessibilityIdentifier("merchant.difficulty")
            Text(String(format: String(localized: "merchant.rent"),
                        Economy.rent(act: 1, difficulty: difficulty, curios: [], catalog: session.catalog).grouped))
                .font(.subheadline)
                .foregroundStyle(Fleamark.inkSoft)
        }
        .plank()
    }
}
