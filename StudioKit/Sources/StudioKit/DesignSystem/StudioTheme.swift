import SwiftUI

/// Zentrale Design-Tokens. Apps erben automatisch ein konsistentes Look & Feel;
/// die Akzentfarbe kommt aus `AppConfig`. Spacing/Radius/Typo sind studioweit gleich.
public enum StudioSpacing {
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 16
    public static let lg: CGFloat = 24
    public static let xl: CGFloat = 32
    public static let xxl: CGFloat = 48
}

public enum StudioRadius {
    public static let sm: CGFloat = 10
    public static let md: CGFloat = 16
    public static let lg: CGFloat = 24
    public static let pill: CGFloat = 999
}

public extension Font {
    static let studioLargeTitle = Font.system(.largeTitle, design: .rounded, weight: .bold)
    static let studioTitle = Font.system(.title2, design: .rounded, weight: .semibold)
    static let studioHeadline = Font.system(.headline, design: .rounded, weight: .semibold)
    static let studioBody = Font.system(.body, design: .rounded)
    static let studioCaption = Font.system(.footnote, design: .rounded)
}

public extension Color {
    /// Adaptive Hintergrundebenen.
    static let studioBackground = Color(.systemBackground)
    static let studioSecondaryBackground = Color(.secondarySystemBackground)
    static let studioGroupedBackground = Color(.systemGroupedBackground)
}

/// Karten-Container im Studio-Stil.
public struct StudioCard<Content: View>: View {
    private let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        content
            .padding(StudioSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.studioSecondaryBackground)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
    }
}

/// Primärer Button im Studio-Stil (nutzt die Akzentfarbe aus der Umgebung).
/// Hinweis: `@Environment` wird in einer inneren View gelesen — in `ButtonStyle` selbst
/// aktualisiert es nicht zuverlässig.
public struct StudioButtonStyle: ButtonStyle {
    private let prominent: Bool
    public init(prominent: Bool = true) { self.prominent = prominent }

    public func makeBody(configuration: Configuration) -> some View {
        StudioButtonBody(prominent: prominent, configuration: configuration)
    }

    private struct StudioButtonBody: View {
        @Environment(\.appConfig) private var config
        @Environment(\.isEnabled) private var isEnabled
        let prominent: Bool
        let configuration: Configuration

        var body: some View {
            configuration.label
                .font(.studioHeadline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, StudioSpacing.md)
                .foregroundStyle(prominent ? Color.white : config.accent)
                .background {
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .fill(prominent ? AnyShapeStyle(config.accent) : AnyShapeStyle(config.accent.opacity(0.12)))
                }
                .opacity(isEnabled ? 1 : 0.5)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
        }
    }
}

public extension ButtonStyle where Self == StudioButtonStyle {
    static var studio: StudioButtonStyle { StudioButtonStyle(prominent: true) }
    static var studioSecondary: StudioButtonStyle { StudioButtonStyle(prominent: false) }
}
