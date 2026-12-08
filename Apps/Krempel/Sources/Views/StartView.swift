import SwiftUI
import KrempelCore

/// Start: Weiterspielen, Neuer Lauf, Tageslauf, Sammelbuch, Einstellungen. Banner nur hier und im Sammelbuch.
struct StartView: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var shop: ProShop

    var body: some View {
        VStack(spacing: 0) {
            AwningStripe()
            ScrollView {
                VStack(spacing: 18) {
                    header
                    VStack(spacing: 14) {
                        if session.hasActiveRun, let run = session.run {
                            Button {
                                session.continueRun()
                            } label: {
                                VStack(spacing: 2) {
                                    Text("start.continue")
                                    Text(String(format: String(localized: "start.continue.detail"), run.act, run.day))
                                        .font(.subheadline)
                                }
                            }
                            .buttonStyle(.signMoss)
                            .accessibilityIdentifier("start.continue")
                        }
                        Button("start.newRun") {
                            session.route = .merchants
                        }
                        .buttonStyle(.sign)
                        .accessibilityIdentifier("start.newRun")

                        Button {
                            if UnlockRules.dailyOpen(pro: shop.proInHand) {
                                session.startRun(merchant: "hilde", difficulty: 1, daily: true)
                            } else {
                                session.showPaywall = true
                            }
                        } label: {
                            HStack {
                                Text("start.daily")
                                if !UnlockRules.dailyOpen(pro: shop.proInHand) {
                                    Text("start.proBadge")
                                        .font(.subheadline.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .background(Fleamark.coin)
                                        .foregroundStyle(Fleamark.ink)
                                }
                            }
                        }
                        .buttonStyle(.signWood)
                        .accessibilityIdentifier("start.daily")

                        HStack(spacing: 14) {
                            Button("start.book") {
                                session.route = .book
                            }
                            .buttonStyle(.signQuiet)
                            .accessibilityIdentifier("start.book")

                            Button("start.settings") {
                                session.showSettings = true
                            }
                            .buttonStyle(.signQuiet)
                            .accessibilityIdentifier("start.settings")
                        }
                        if !shop.proInHand {
                            Button("start.pro") {
                                session.showPaywall = true
                            }
                            .buttonStyle(.signQuiet)
                            .accessibilityIdentifier("start.pro")
                        }
                    }
                    .frame(maxWidth: 520)
                    stats
                }
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            CrierPost(venue: .lobby)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("start.root")
    }

    private var header: some View {
        VStack(spacing: 8) {
            PixelArt(ArtName.merchant("hilde"), size: 96, tint: Fleamark.awning, letter: "K")
            Text("app.title")
                .font(Fleamark.pixel(44, relativeTo: .largeTitle))
                .foregroundStyle(Fleamark.woodDark)
            Text("start.tagline")
                .font(.headline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Fleamark.inkSoft)
        }
        .padding(.top, 12)
    }

    private var stats: some View {
        HStack(spacing: 16) {
            statCell("start.stat.stamps", "\(session.meta.stamps.count)/\(session.catalog.items.count)")
            statCell("start.stat.runs", session.meta.runs.grouped)
            statCell("start.stat.best", session.meta.bestEarned.grouped)
        }
        .frame(maxWidth: 520)
        .plank(Fleamark.paperDeep)
    }

    private func statCell(_ key: LocalizedStringKey, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(Fleamark.pixel(22, relativeTo: .title3))
                .monospacedDigit()
            Text(key)
                .font(.subheadline)
                .foregroundStyle(Fleamark.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
