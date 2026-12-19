import SwiftUI
import WeatherKit

/// Pflicht-Attribution für WeatherKit: Apple-Weather-Marke + Link zur Rechtsseite
/// (`WeatherService.attribution` → `combinedMarkDarkURL`, `legalPageURL`).
/// Ohne Netz (oder in UI-Tests) Textmarke + feste Rechtsseite, damit der Link nie fehlt.
struct WeatherAttributionView: View {
    @State private var attribution: WeatherAttribution?

    static let fallbackLegalURL = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!

    var body: some View {
        HStack(spacing: 10) {
            if let attribution {
                AsyncImage(url: attribution.combinedMarkDarkURL) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    textMark
                }
                .frame(height: 14)
                .accessibilityLabel(Text(attribution.serviceName))
            } else {
                textMark
            }
            Link(destination: attribution?.legalPageURL ?? Self.fallbackLegalURL) {
                Text("weather.attribution.link")
                    .font(.caption)
                    .underline()
            }
            .accessibilityIdentifier("weather.attribution")
        }
        .foregroundStyle(Palette.inkDim)
        .task {
            guard !LaunchFlags.isAutomation, attribution == nil else { return }
            attribution = try? await WeatherService.shared.attribution
        }
    }

    private var textMark: some View {
        Text(verbatim: "\u{F8FF}Weather")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Palette.ink)
    }
}
