import SwiftUI
import UIKit
import LotCore

/// Ergebnis: Tiefenstufe und Bereich (keine große Einzelzahl, SPEC § 5), Profil, Kante. Gratis und sofort sichtbar.
struct SoundingResultScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var kasse: Kasse
    @EnvironmentObject private var helm: Helm
    let record: SoundingRecord
    let freshFromSounding: Bool
    @State private var planOpen = false
    @State private var cardImage: UIImage?
    @State private var cardOpen = false

    private var reading: SoundingReading { record.reading }
    private var bands: [SoundingBand] { logbook.shelf.stock(record.world)?.bands ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            if freshFromSounding {
                HStack {
                    Spacer()
                    Button {
                        helm.sounding = nil
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Lingo.t("common.close"))
                    .accessibilityIdentifier("result.close")
                }
                .padding(.horizontal, 8)
            }
            PageScroll {
                ReadingColumn {
                    VStack(alignment: .leading, spacing: 0) {
                        if reading.trust == .void {
                            voidNotice
                        } else {
                            numbers
                            profile
                            edgeBlock
                            actions
                        }
                        Text(Lingo.t("result.method"))
                            .font(Letter.serif(12))
                            .foregroundStyle(ChartHue.faint)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 26)
                            .padding(.bottom, 30)
                    }
                    .padding(.horizontal, 24)
                }
            }
        }
        .sheet(isPresented: $planOpen, onDismiss: {
            if freshFromSounding { helm.sounding = nil }
        }) {
            PaywallScreen(door: .plan)
                .environmentObject(logbook)
                .environmentObject(kasse)
                .modifier(RoomySheet())
        }
        .task(id: record.id) {
            cardImage = SoundingCard.image(record: record, bands: bands)
        }
    }

    private var numbers: some View {
        VStack(alignment: .leading, spacing: 0) {
            LegendCaption(text: Lingo.t(record.precise ? "result.caption.precise" : "result.caption"))
            Text(DepthWords.name(reading.depthStage))
                .font(Letter.display(54))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.top, 12)
                .accessibilityIdentifier("result.stage")
            Text(Lingo.t("card.about"))
                .font(Letter.serifItalic(19))
                .foregroundStyle(ChartHue.pencil)
                .padding(.top, 10)
            Text(verbatim: Lingo.span(reading.shownLow, reading.shownHigh))
                .font(Letter.display(40))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("result.estimate")
            Text(Lingo.t("result.words"))
                .font(Letter.serif(20))
            Text(Lingo.f("result.middle", Lingo.count(reading.shownMiddle)))
                .font(Letter.sounding(13))
                .foregroundStyle(ChartHue.faint)
                .padding(.top, 8)
            if reading.trust == .shaky {
                Text(Lingo.t("result.shaky"))
                    .font(Letter.serifItalic(15))
                    .foregroundStyle(ChartHue.pencil)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .accessibilityIdentifier("result.shaky")
            }
        }
    }

    private var profile: some View {
        VStack(alignment: .leading, spacing: 10) {
            DepthProfile(reading: reading, bands: bands)
                .frame(height: 170)
            HStack(alignment: .firstTextBaseline) {
                Text(Lingo.t("profile.common")).font(Letter.sounding(10)).foregroundStyle(ChartHue.faint)
                Spacer()
                Text(Lingo.t("profile.rare")).font(Letter.sounding(10)).foregroundStyle(ChartHue.faint)
            }
            Hairline()
            Text(DepthWords.note(reading.depthStage))
                .font(Letter.serif(16))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .padding(.top, 26)
    }

    private var edgeBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            LegendCaption(text: Lingo.t("result.edge.caption"), tint: ChartHue.pencil)
            Text(Lingo.f("result.edge", Lingo.count(reading.edgeShown)))
                .font(Letter.serif(17))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 16)
        .overlay(alignment: .bottom) { Hairline() }
        .padding(.top, 20)
    }

    private var actions: some View {
        VStack(spacing: 10) {
            if freshFromSounding {
                Button(Lingo.t("result.plan")) {
                    if kasse.isPro {
                        helm.sounding = nil
                    } else {
                        planOpen = true
                    }
                }
                .buttonStyle(StampButton())
                .accessibilityIdentifier("result.plan")
            }
            if let cardImage {
                Button(Lingo.t("result.share")) { cardOpen = true }
                    .buttonStyle(StampButton(filled: false))
                    .accessibilityIdentifier("result.card.share")
                    .sheet(isPresented: $cardOpen) { CardSendSheet(picture: cardImage) }
            }
            Button(Lingo.t("result.challenge")) {
                helm.challengeRequested = true
                helm.tab = .duel
                helm.sounding = nil
            }
            .buttonStyle(StampButton(filled: false, tint: ChartHue.pencil))
            .accessibilityIdentifier("result.challenge")
        }
        .padding(.top, 22)
    }

    private var voidNotice: some View {
        VStack(alignment: .leading, spacing: 14) {
            LegendCaption(text: Lingo.t("result.caption"))
            Text(Lingo.t("result.void.title"))
                .font(Letter.display(32))
            Text(Lingo.t("result.void.body"))
                .font(Letter.serif(17))
                .fixedSize(horizontal: false, vertical: true)
            Button(Lingo.t("result.void.again")) {
                helm.sounding = nil
                let world = record.world
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    helm.startSounding(world)
                }
            }
            .buttonStyle(StampButton())
            .accessibilityIdentifier("result.again")
        }
    }
}

/// Vorschau der Ergebniskarte, darunter Teilen (Story, Nachrichten, „Bild sichern“).
struct CardSendSheet: View {
    @Environment(\.dismiss) private var putAway
    let picture: UIImage

    var body: some View {
        ChartPage {
            VStack(spacing: 16) {
                HStack {
                    Spacer()
                    Button { putAway() } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Lingo.t("common.close"))
                    .accessibilityIdentifier("card.away")
                }
                Image(uiImage: picture)
                    .resizable()
                    .scaledToFit()
                    .shadow(color: ChartHue.ink.opacity(0.25), radius: 14, y: 6)
                    .accessibilityLabel(Lingo.t("card.caption"))
                    .accessibilityIdentifier("card.picture")
                ShareLink(item: Image(uiImage: picture),
                          preview: SharePreview(Lingo.t("card.caption"), image: Image(uiImage: picture))) {
                    Text(Lingo.t("card.send"))
                }
                .buttonStyle(StampButton())
                .frame(maxWidth: 460)
                .accessibilityIdentifier("card.send")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
    }
}
