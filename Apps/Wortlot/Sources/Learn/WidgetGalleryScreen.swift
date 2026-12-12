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

                        HStack(alignment: .top, spacing: 18) {
                            lockPhone
                            VStack(alignment: .leading, spacing: 8) {
                                homeTile(.small).frame(width: 158, height: 158)
                                LegendCaption(text: Lingo.t("gallery.home"), tint: ChartHue.ink)
                                Spacer(minLength: 0)
                                LegendCaption(text: Lingo.t("gallery.lock"), tint: ChartHue.ink)
                                Image(systemName: "arrow.left").foregroundStyle(ChartHue.pencil).accessibilityHidden(true)
                            }
                            .padding(.vertical, 4)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 20)
                        homeTile(.medium).frame(height: 158).padding(.top, 18)

                        section(Lingo.t("gallery.home"))
                        steps(["gallery.home.1", "gallery.home.2", "gallery.home.3"])
                        section(Lingo.t("gallery.lock"))
                        steps(["gallery.lock.1", "gallery.lock.2", "gallery.lock.3"])
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 30)
                }
            }
        }
        .toolbar(.visible, for: .navigationBar)
        // Unterseite ohne Reiterleiste: die Vorschauen brauchen die ganze Höhe.
        .toolbar(.hidden, for: .tabBar)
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

    /// Ganzer Sperrbildschirm im Kleinen: Zeile über der Uhr, Uhr, rechteckiges Widget darunter.
    private var lockPhone: some View {
        VStack(spacing: 0) {
            Capsule().fill(Color.black.opacity(0.55)).frame(width: 58, height: 16).padding(.top, 10)
            SlipFace(shape: .inline, word: word)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 20)
            Text(verbatim: "9:41")
                .font(.system(size: 60, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            SlipFace(shape: .rectangular, word: word)
                .frame(maxWidth: .infinity, minHeight: 60, maxHeight: 60, alignment: .leading)
                .padding(.horizontal, 9)
                .background(Color.white.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.top, 6)
            Spacer(minLength: 40)
            HStack {
                Image(systemName: "flashlight.off.fill")
                Spacer()
                Image(systemName: "camera.fill")
            }
            .font(.system(size: 14))
            .accessibilityHidden(true)
            Capsule().fill(Color.white.opacity(0.8)).frame(width: 74, height: 4).padding(.vertical, 9)
        }
        .padding(.horizontal, 14)
        .dynamicTypeSize(.large)
        .foregroundStyle(Color.white)
        .frame(minWidth: 180, maxWidth: 250, minHeight: 360)
        .background(LinearGradient(colors: [ChartHue.deep, ChartHue.ink], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous).stroke(Color.black, lineWidth: 5))
        .shadow(color: ChartHue.ink.opacity(0.2), radius: 10, y: 5)
        .accessibilityIdentifier("gallery.lock")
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
    }
}
