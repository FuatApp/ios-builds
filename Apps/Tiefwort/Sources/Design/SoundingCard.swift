import SwiftUI
import UIKit
import LotCore

/// Ergebniskarte als Tiefenkarte mit Stufe und Bereich. Im Format 9:16, als Bild 1080×1920.
struct SoundingCard: View {
    let record: SoundingRecord
    let bands: [SoundingBand]

    var body: some View {
        let reading = record.reading
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                LegendCaption(text: Lingo.t("card.caption"), tint: ChartHue.ink)
                Spacer()
                Text(verbatim: record.world == .de ? "DE" : "EN")
                    .font(Letter.caps(10))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .overlay(Rectangle().stroke(ChartHue.ink, lineWidth: 0.8))
            }
            Spacer(minLength: 18)
            Text(DepthWords.name(reading.depthStage))
                .font(Letter.display(52))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Text(Lingo.t("card.about"))
                .font(Letter.serifItalic(17))
                .foregroundStyle(ChartHue.pencil)
                .padding(.top, 10)
            Text(verbatim: Lingo.span(reading.shownLow, reading.shownHigh))
                .font(Letter.display(36))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Text(Lingo.t("card.words"))
                .font(Letter.serif(18))
            Spacer(minLength: 18)
            DepthProfile(reading: reading, bands: bands)
                .frame(height: 150)
            HStack(alignment: .firstTextBaseline) {
                Text(Lingo.t("profile.common")).font(Letter.sounding(11)).foregroundStyle(ChartHue.faint)
                Spacer()
                Text(Lingo.f("card.edge", Lingo.count(reading.edgeShown)))
                    .font(Letter.sounding(11))
                    .foregroundStyle(ChartHue.pencil)
            }
            .padding(.top, 14)
            Spacer(minLength: 18)
            Hairline(color: ChartHue.ink)
            HStack {
                Text(Lingo.t("card.footer"))
                    .font(Letter.serif(13))
                Spacer()
                PlumbGlyph().frame(width: 8, height: 22)
            }
            .padding(.top, 10)
        }
        .padding(28)
        .foregroundStyle(ChartHue.ink)
        .frame(width: 360, height: 640)
        .background(ChartHue.water)
        .overlay(Rectangle().stroke(ChartHue.ink.opacity(0.5), lineWidth: 1).padding(12))
    }

    /// 1080×1920-Bild für Story und Fotos.
    @MainActor
    static func image(record: SoundingRecord, bands: [SoundingBand]) -> UIImage? {
        let renderer = ImageRenderer(content: SoundingCard(record: record, bands: bands))
        renderer.scale = 3
        return renderer.uiImage
    }
}
