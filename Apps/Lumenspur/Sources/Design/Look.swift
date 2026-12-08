import SwiftUI

/// Gestaltung: dunkle, ruhige Kamera-Oberfläche, ein warmes Orange als einziger Akzent,
/// SF Mono für Messwerte. Keine Verläufe, keine Glas-Effekte.
enum Look {
    static let night = Color(red: 0.043, green: 0.039, blue: 0.035)
    static let panel = Color(red: 0.086, green: 0.082, blue: 0.078)
    static let seam = Color(red: 0.17, green: 0.16, blue: 0.15)
    static let ember = Color(red: 1.0, green: 0.541, blue: 0.239)
    static let paper = Color(red: 0.95, green: 0.937, blue: 0.918)
    static let ash = Color(red: 0.61, green: 0.59, blue: 0.56)
    static let alarm = Color(red: 0.94, green: 0.36, blue: 0.30)

    static func readout(_ size: CGFloat = 15) -> Font { .system(size: size, weight: .medium, design: .monospaced) }
    static let heading = Font.system(.title2, design: .default).weight(.semibold)
    static let caption = Font.system(.footnote)

    /// Begrenzt Inhalte auf dem iPad auf eine lesbare Breite.
    static let columnWidth: CGFloat = 640
}

/// Rahmen um Inhalte in einer Fläche mit feiner Kante.
struct InsetPanel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(Look.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Look.seam, lineWidth: 1))
    }
}

extension View {
    func insetPanel() -> some View { modifier(InsetPanel()) }
}

/// Hauptknopf: gefülltes Orange, dunkle Schrift.
struct GlowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Look.night)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Look.ember.opacity(configuration.isPressed ? 0.75 : 1),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Nebenknopf: Kontur, helle Schrift.
struct HairlinePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Look.paper)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Look.seam, lineWidth: 1)
                .background(Look.panel.opacity(configuration.isPressed ? 1 : 0.6),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)))
    }
}

/// Belichtungsdauer als „0:07.4“ bzw. „12:03“.
enum ClockText {
    static func span(_ seconds: Double) -> String {
        let whole = max(Int(seconds), 0)
        let minutes = whole / 60
        let rest = whole % 60
        if minutes >= 10 { return String(format: "%d:%02d", minutes, rest) }
        let tenth = Int((seconds - Double(whole)) * 10)
        return String(format: "%d:%02d.%d", minutes, rest, max(tenth, 0))
    }
}
