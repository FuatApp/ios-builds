import SwiftUI

/// Die drei Card-Designs (1.1, Share-Cards) — ALLE frei, kein Pro-Gate:
/// Share-Cards sind der Wachstumskanal, keine Paywall davor.
///
/// Wichtig: Die Karten haben FESTE Paletten (kein `Color.studioBackground` o. Ä.),
/// damit `ImageRenderer` unabhängig von Dark Mode/Dynamic Type deterministisch rendert.
enum ShareCardDesign: String, CaseIterable, Identifiable {
    /// Dunkel-edel: tiefes Nachtblau, Eisblau-Akzent.
    case midnight
    /// Hell-clean: Papierweiß, See-Blau-Akzent.
    case daylight
    /// „Retro-Angelschein": Creme, Sepia, Serifen, Dokument-Rahmen.
    case permit

    var id: String { rawValue }

    /// 9:16 — ergibt mit `ShareCardRenderer` (scale 3) 1080×1920 px.
    static let size = CGSize(width: 360, height: 640)

    /// Lokalisierungs-Key als fertiger String (Konvention: LocalizedStringKey nie
    /// per Literal-Interpolation bauen).
    var localizedKey: String {
        switch self {
        case .midnight: return "share.design.midnight"
        case .daylight: return "share.design.daylight"
        case .permit: return "share.design.permit"
        }
    }

    var fontDesign: Font.Design {
        self == .permit ? .serif : .rounded
    }

    var textPrimary: Color {
        switch self {
        case .midnight: return .white
        case .daylight: return Color(red: 0.10, green: 0.13, blue: 0.17)
        case .permit: return Color(red: 0.28, green: 0.20, blue: 0.11)
        }
    }

    var textSecondary: Color { textPrimary.opacity(0.65) }

    var accent: Color {
        switch self {
        case .midnight: return Color(red: 0.45, green: 0.78, blue: 0.98) // Eisblau
        case .daylight: return Color(red: 0.10, green: 0.36, blue: 0.55) // See-Blau
        case .permit: return Color(red: 0.55, green: 0.34, blue: 0.16)   // Sepia-Braun
        }
    }

    /// Verlauf für den Foto-Fallback (Fisch-Silhouette auf Gradient).
    var heroGradient: [Color] {
        switch self {
        case .midnight:
            return [Color(red: 0.08, green: 0.20, blue: 0.34),
                    Color(red: 0.04, green: 0.10, blue: 0.18)]
        case .daylight:
            return [Color(red: 0.55, green: 0.75, blue: 0.88),
                    Color(red: 0.16, green: 0.42, blue: 0.60)]
        case .permit:
            return [Color(red: 0.87, green: 0.80, blue: 0.66),
                    Color(red: 0.76, green: 0.66, blue: 0.50)]
        }
    }

    /// Karten-Hintergrund inkl. Design-spezifischer Zier (Rahmen beim Angelschein).
    @ViewBuilder var background: some View {
        switch self {
        case .midnight:
            LinearGradient(colors: [Color(red: 0.05, green: 0.08, blue: 0.14),
                                    Color(red: 0.08, green: 0.15, blue: 0.25)],
                           startPoint: .top, endPoint: .bottom)
        case .daylight:
            LinearGradient(colors: [Color(red: 0.98, green: 0.98, blue: 0.97),
                                    Color(red: 0.90, green: 0.93, blue: 0.95)],
                           startPoint: .top, endPoint: .bottom)
        case .permit:
            ZStack {
                Color(red: 0.95, green: 0.92, blue: 0.83)
                // Doppelter Dokument-Rahmen wie auf einem alten Schein.
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(accent.opacity(0.55), lineWidth: 2)
                    .padding(12)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(accent.opacity(0.35), lineWidth: 1)
                    .padding(18)
            }
        }
    }
}

/// Dezentes „Fangbuch"-Branding am Kartenfuß — der Wachstumshebel, aber geschmackvoll.
struct ShareCardBranding: View {
    let design: ShareCardDesign

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "fish.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(design.accent)
            Text(verbatim: "Fangbuch")
                .font(.system(size: 13, weight: .semibold, design: design.fontDesign))
                .foregroundStyle(design.textSecondary)
                .kerning(0.5)
        }
        .accessibilityHidden(true)
    }
}

/// Gestrichelte Linie (Angelschein-Zier) bzw. Haarlinie für die anderen Designs.
struct ShareCardDivider: View {
    let design: ShareCardDesign

    var body: some View {
        Group {
            if design == .permit {
                DashedLine()
                    .stroke(design.accent.opacity(0.45),
                            style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
            } else {
                Rectangle()
                    .fill(design.textPrimary.opacity(0.12))
            }
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }

    private struct DashedLine: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
    }
}

/// Foto-Fallback: Gradient mit Fisch-Silhouette und weichen Lichtkreisen.
struct ShareCardHeroFallback: View {
    let design: ShareCardDesign

    var body: some View {
        ZStack {
            LinearGradient(colors: design.heroGradient,
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(Color.white.opacity(design == .permit ? 0.18 : 0.10))
                .frame(width: 220, height: 220)
                .blur(radius: 30)
                .offset(x: -90, y: -110)
            Circle()
                .fill(Color.white.opacity(design == .permit ? 0.12 : 0.08))
                .frame(width: 180, height: 180)
                .blur(radius: 26)
                .offset(x: 110, y: 120)
            Image(systemName: "fish.fill")
                .font(.system(size: 130, weight: .regular))
                .foregroundStyle(design == .daylight
                                 ? Color.white.opacity(0.85)
                                 : design.accent.opacity(0.75))
                .rotationEffect(.degrees(-12))
                .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
        }
        .accessibilityHidden(true)
    }
}
