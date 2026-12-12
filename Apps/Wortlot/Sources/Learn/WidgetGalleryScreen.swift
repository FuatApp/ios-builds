import SwiftUI
import LotCore

/// Vorschau aller Widget-Größen mit dem heutigen Wort und eine kurze Anleitung.
struct WidgetGalleryScreen: View {
    @EnvironmentObject private var logbook: Logbook

    private var word: SlipWord? {
        guard let world = logbook.world, let entry = logbook.todayEntries(in: world).first else { return nil }
        return SlipWord(entry: entry, world: world, edgeRank: logbook.edge(in: world) ?? 0)
    }

    var body: some View {
        ChartPage {
            PageScroll {
                ReadingColumn(width: 600) {
                    VStack(alignment: .leading, spacing: 0) {
                        LegendCaption(text: Lingo.t("gallery.caption"))
                            .padding(.top, 12)
                        Text(Lingo.t("gallery.title"))
                            .font(Letter.display(34))
                            .padding(.top, 4)
                        Text(Lingo.t("gallery.free"))
                            .font(Letter.serif(16))
                            .foregroundStyle(ChartHue.faint)
                            .padding(.top, 6)

                        section(Lingo.t("gallery.home"))
                        HStack(alignment: .top, spacing: 16) {
                            homeTile(.small).frame(width: 158, height: 158)
                            Spacer(minLength: 0)
                        }
                        homeTile(.medium).frame(height: 158).padding(.top, 16)
                        steps(["gallery.home.1", "gallery.home.2", "gallery.home.3"])

                        section(Lingo.t("gallery.lock"))
                        lockPreview
                        steps(["gallery.lock.1", "gallery.lock.2", "gallery.lock.3"])
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 30)
                }
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("gallery.root")
    }

    private func section(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Hairline(color: ChartHue.ink)
            LegendCaption(text: title, tint: ChartHue.ink)
        }
        .padding(.top, 26)
        .padding(.bottom, 14)
    }

    private func homeTile(_ shape: SlipShape) -> some View {
        SlipFace(shape: shape, word: word)
            .dynamicTypeSize(.large)
            .padding(16)
            .background(ChartHue.water)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(ChartHue.ink.opacity(0.35), lineWidth: 1))
            .shadow(color: ChartHue.ink.opacity(0.12), radius: 8, y: 4)
    }

    /// Sperrbildschirm: hell auf dunkler Uhrzeit-Fläche, wie iOS sie einfärbt.
    private var lockPreview: some View {
        VStack(spacing: 10) {
            SlipFace(shape: .inline, word: word)
                .font(.system(size: 14, weight: .medium))
                .lineLimit(1)
            Text(verbatim: "9:41")
                .font(.system(size: 64, weight: .semibold, design: .rounded))
            SlipFace(shape: .rectangular, word: word)
                .frame(width: 170, height: 64, alignment: .leading)
                .padding(.horizontal, 10)
                .background(Color.white.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .dynamicTypeSize(.large)
        .foregroundStyle(Color.white)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: [ChartHue.deep, ChartHue.ink], startPoint: .top, endPoint: .bottom)
        )
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func steps(_ keys: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(keys.enumerated()), id: \.offset) { index, key in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: "\(index + 1)")
                        .font(Letter.sounding(13, weight: .bold))
                        .foregroundStyle(ChartHue.pencil)
                    Text(Lingo.t(key))
                        .font(Letter.serif(16))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, 16)
    }
}
