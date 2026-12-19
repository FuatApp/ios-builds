import SwiftUI
import SwiftData
import UIKit
import StudioKit

/// Drei Share-Card-Designs (9:16) über StudioKits `ShareCard`-Rahmen:
/// Geburtstag (FREI) · Meilenstein (Pro) · Brot (Pro).
/// „1 Design frei, alle = Pro" — das freie Geburtstags-Design ist der virale Kern
/// („mein Starter heißt Herbert").

// MARK: - Card-Designs

/// Geburtstags-Card: „Herbert wird 2 🎂" mit Jar-Snapshot.
struct BirthdayShareCard: View {
    let starter: Starter

    var body: some View {
        ShareCard {
            VStack(spacing: StudioSpacing.lg) {
                JarView(mood: .birthday, healthPercent: 90,
                        jarStyle: starter.jarStyle, accessory: starter.accessory,
                        isAnimated: false)
                    .frame(width: 220)
                Text("share.birthday.title \(starter.name) \(currentAgeYears)")
                    .font(.studioLargeTitle)
                    .multilineTextAlignment(.center)
                Text("share.birthday.subtitle")
                    .font(.studioBody)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(height: 500)
        }
    }

    private var currentAgeYears: Int {
        let years = Calendar.current.dateComponents([.year], from: starter.createdAt,
                                                    to: .now).year ?? 0
        return max(1, years)
    }
}

/// Meilenstein-Card: Symbol + Titel + Starter-Zeile.
struct MilestoneShareCard: View {
    let starter: Starter
    let title: String
    let symbol: String

    @Environment(\.appConfig) private var config

    var body: some View {
        ShareCard {
            VStack(spacing: StudioSpacing.lg) {
                Image(systemName: symbol)
                    .font(.system(size: 84))
                    .foregroundStyle(config.accent)
                    .symbolRenderingMode(.hierarchical)
                Text(verbatim: title)
                    .font(.studioLargeTitle)
                    .multilineTextAlignment(.center)
                Text("share.milestone.subtitle \(starter.name)")
                    .font(.studioBody)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                JarView(mood: .bubbly, healthPercent: 85,
                        jarStyle: starter.jarStyle, accessory: starter.accessory,
                        isAnimated: false)
                    .frame(width: 150)
            }
            .frame(height: 500)
        }
    }
}

/// Brot-Card: Foto + Titel + Sterne + „gebacken mit Herbert, 2 Jahre alt".
struct BakeShareCard: View {
    let bake: Bake
    let starter: Starter?

    var body: some View {
        ShareCard {
            VStack(spacing: StudioSpacing.md) {
                Group {
                    if let data = bake.photoData, let image = UIImage(data: data) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            Rectangle().fill(Color.studioSecondaryBackground)
                            Image(systemName: "birthday.cake")
                                .font(.system(size: 64))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .frame(width: 280, height: 280)
                .clipShape(RoundedRectangle(cornerRadius: StudioRadius.lg, style: .continuous))

                Text(verbatim: bake.title)
                    .font(.studioLargeTitle)
                    .multilineTextAlignment(.center)
                HStack(spacing: 4) {
                    ForEach(1...5, id: \.self) { star in
                        Image(systemName: star <= bake.rating ? "star.fill" : "star")
                            .foregroundStyle(star <= bake.rating ? Color.yellow : Color.secondary)
                    }
                }
                if let starter {
                    Text("share.bake.with \(starter.name) \(ageText(for: starter))")
                        .font(.studioBody)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(height: 500)
        }
    }

    private func ageText(for starter: Starter) -> String {
        StarterAge.localizedDescription(from: starter.createdAt, to: .now,
                                        calendar: .current)
    }
}

// MARK: - Auswahl-Sheet

/// Share-Sheet vom Starter-Home: Design wählen → Vorschau → Teilen.
/// Geburtstag ist frei; Meilenstein + Brot öffnen ohne Pro die Paywall.
struct ShareCardsSheet: View {
    let starter: Starter

    private enum Design: Hashable {
        case birthday
        case milestone
        case bake
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.appConfig) private var config
    @Query(sort: \Bake.date, order: .reverse) private var bakes: [Bake]
    @State private var design: Design = .birthday
    @State private var showPaywall = false
    @State private var rendered: Image?

    var body: some View {
        NavigationStack {
            VStack(spacing: StudioSpacing.md) {
                Picker("share.design", selection: $design) {
                    Text("share.design.birthday").tag(Design.birthday)
                    Text("share.design.milestone").tag(Design.milestone)
                    Text("share.design.bake").tag(Design.bake)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("share.design.picker")
                .padding(.horizontal, StudioSpacing.md)

                ScrollView {
                    cardPreview
                        .scaleEffect(0.8)
                        .frame(maxWidth: .infinity)
                }

                shareButton
                    .padding(.horizontal, StudioSpacing.lg)
                    .padding(.bottom, StudioSpacing.md)
            }
            .navigationTitle("share.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
            }
        }
        .paywall(isPresented: $showPaywall)
        .task(id: design) { render() }
        .onChange(of: subs.isPro) { render() }
    }

    private var isLocked: Bool {
        design != .birthday && !subs.isPro
    }

    private var latestBake: Bake? { bakes.first }

    @ViewBuilder
    private var cardPreview: some View {
        switch design {
        case .birthday:
            BirthdayShareCard(starter: starter)
        case .milestone:
            MilestoneShareCard(starter: starter,
                               title: milestoneTitle,
                               symbol: "flame.fill")
        case .bake:
            if let bake = latestBake {
                BakeShareCard(bake: bake, starter: starter)
            } else {
                ContentUnavailableView {
                    Label("share.bake.empty.title", systemImage: "birthday.cake")
                } description: {
                    Text("share.bake.empty.subtitle")
                }
                .frame(height: 400)
            }
        }
    }

    @ViewBuilder
    private var shareButton: some View {
        if isLocked {
            Button {
                showPaywall = true
            } label: {
                Label("share.unlock.pro", systemImage: "lock.fill")
            }
            .buttonStyle(.studio)
            .accessibilityIdentifier("share.unlock.pro")
        } else if let rendered {
            ShareLink(item: rendered,
                      preview: SharePreview(config.appName, image: rendered)) {
                Label("share.button", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.studio)
            .accessibilityIdentifier("share.card.share")
        } else {
            Button("share.button") {}
                .buttonStyle(.studio)
                .disabled(true)
        }
    }

    /// Jüngster erreichter Meilenstein als Card-Titel (Fallback: aktueller Streak).
    private var milestoneTitle: String {
        let achieved = MilestoneEngine.milestones(
            birthday: starter.createdAt,
            feedingDates: starter.feedings.map(\.date),
            bakeDates: starter.bakes.map(\.date),
            intervalHours: starter.feedIntervalHours,
            now: .now,
            calendar: .current)
        if let latest = achieved.last {
            return latest.localizedTitle()
        }
        let streak = max(1, MilestoneEngine.currentStreak(
            feedingDates: starter.feedings.map(\.date),
            intervalHours: starter.feedIntervalHours))
        return String(format: NSLocalizedString("milestone.streak %lld", comment: ""), streak)
    }

    private func render() {
        rendered = nil
        guard !isLocked else { return }
        let card: AnyView
        switch design {
        case .birthday:
            card = AnyView(BirthdayShareCard(starter: starter))
        case .milestone:
            card = AnyView(MilestoneShareCard(starter: starter,
                                              title: milestoneTitle,
                                              symbol: "flame.fill"))
        case .bake:
            guard let bake = latestBake else { return }
            card = AnyView(BakeShareCard(bake: bake, starter: starter))
        }
        if let ui = ShareCardRenderer.image(from: card.appConfig(config)) {
            rendered = Image(uiImage: ui)
        }
    }
}
