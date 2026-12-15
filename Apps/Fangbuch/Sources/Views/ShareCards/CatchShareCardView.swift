import SwiftUI
import UIKit

/// Fang-Card (1.1, 9:16, ImageRenderer-tauglich): Foto als Hero (sonst Gradient mit
/// Fisch-Silhouette), Art, Maße groß, Gewässer + Datum, dezentes Branding unten.
/// Reine Wert-View — bekommt nur Daten, kein SwiftData, keine Environment-Abhängigkeit.
struct CatchShareCardView: View {
    let design: ShareCardDesign
    /// Anzeige-Text der Art, ggf. mit Anzahl („Hecht ×3").
    let speciesText: String
    /// „92 cm · 7,4 kg" — nil, wenn keine Maße erfasst sind.
    let measurements: String?
    let waterName: String?
    let date: Date
    let photo: UIImage?

    var body: some View {
        VStack(spacing: 0) {
            hero
                .frame(width: 312, height: 336)
                .clipShape(RoundedRectangle(cornerRadius: design == .permit ? 8 : 24,
                                            style: .continuous))
                .overlay {
                    if design == .permit {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(design.accent.opacity(0.5), lineWidth: 1.5)
                    }
                }
                .padding(.top, 36)

            VStack(spacing: 8) {
                Text(verbatim: speciesText)
                    .font(.system(size: 32, weight: .bold, design: design.fontDesign))
                    .foregroundStyle(design.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)

                if let measurements {
                    Text(verbatim: measurements)
                        .font(.system(size: 38, weight: .heavy, design: design.fontDesign))
                        .foregroundStyle(design.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }

                if design == .permit {
                    ShareCardDivider(design: design)
                        .frame(width: 160)
                        .padding(.vertical, 4)
                }

                VStack(spacing: 2) {
                    if let waterName, !waterName.isEmpty {
                        Text(verbatim: waterName)
                            .font(.system(size: 17, weight: .semibold,
                                          design: design.fontDesign))
                            .foregroundStyle(design.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Text(verbatim: date.formatted(date: .long, time: .omitted))
                        .font(.system(size: 15, weight: .regular,
                                      design: design.fontDesign))
                        .foregroundStyle(design.textSecondary)
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 24)

            Spacer(minLength: 0)

            ShareCardBranding(design: design)
                .padding(.bottom, 30)
        }
        .frame(width: ShareCardDesign.size.width, height: ShareCardDesign.size.height)
        .background { design.background }
    }

    @ViewBuilder private var hero: some View {
        if let photo {
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
                .frame(width: 312, height: 336)
                .clipped()
        } else {
            ShareCardHeroFallback(design: design)
        }
    }
}
