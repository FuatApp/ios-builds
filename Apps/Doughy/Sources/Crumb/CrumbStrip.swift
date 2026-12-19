import SwiftUI
import StudioKit

/// Der Werbestreifen am unteren Rand von Backjournal und Teig-Rechner. Ab 1.2 ohne eigene Vorfrage:
/// Bis iOS die Tracking-Frage entschieden hat, bleibt er leer, danach kommt das Banner.
/// Für Pro bleibt er leer und nimmt keinen Platz ein.
struct CrumbStrip: View {
    @Environment(CrumbController.self) private var crumb

    var body: some View {
        switch crumb.stage {
        case .off, .waitingForSystem:
            EmptyView()
        case .starting:
            Color.clear
                .frame(height: 50)
                .accessibilityIdentifier("crumb.pending")
        case .live(let unit):
            banner(unit)
                .frame(width: 320, height: 50)
                .frame(maxWidth: .infinity)
                .padding(.vertical, StudioSpacing.xs)
                .background(.bar)
                .accessibilityIdentifier("crumb.banner")
        case .mock:
            Label("crumb.mock", systemImage: "rectangle.dashed")
                .font(.studioCaption)
                .foregroundStyle(.secondary)
                .frame(width: 320, height: 50)
                .background(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.tertiary))
                .frame(maxWidth: .infinity)
                .padding(.vertical, StudioSpacing.xs)
                .background(.bar)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("crumb.banner")
        }
    }

    @ViewBuilder
    private func banner(_ unit: String) -> some View {
        #if canImport(IronSource)
        LevelPlayStrip(unit: unit)
        #else
        Color.clear
        #endif
    }
}

extension View {
    /// Hängt den Werbestreifen unten an, solange `suppressed` nicht gilt (z. B. Paywall oder
    /// Eingabe-Sheet offen: dann wird hinter dem Fenster auch nichts geladen).
    func crumbStrip(suppressed: Bool = false) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if !suppressed {
                CrumbStrip()
            }
        }
    }
}
