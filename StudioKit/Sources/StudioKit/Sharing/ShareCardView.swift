import SwiftUI
import UIKit   // UIImage wird im Funktionssignatur-Typ genannt → UIKit muss importiert sein.

/// Rahmen für das virale „Vorzeig-Artefakt". Jede App füllt `content` mit ihrer eigenen Grafik
/// (Streak-Grid, „Year in Books", „du hast X € gespart" …). `ShareCardRenderer` macht daraus ein Bild.
public struct ShareCard<Content: View>: View {
    @Environment(\.appConfig) private var config
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        VStack(spacing: StudioSpacing.lg) {
            content
            // Dezentes Branding → kostenlose Vermarktung beim Teilen.
            HStack(spacing: StudioSpacing.xs) {
                Image(systemName: "app.fill").foregroundStyle(config.accent)
                Text(config.appName).font(.studioCaption.weight(.semibold))
            }
            .foregroundStyle(.secondary)
        }
        .padding(StudioSpacing.xl)
        .frame(width: 360)
        .background {
            LinearGradient(colors: [config.accent.opacity(0.18), config.accentSecondary.opacity(0.10)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Color.studioBackground.opacity(0.7)
        }
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.lg, style: .continuous))
    }
}

/// Rendert eine SwiftUI-View in ein teilbares `UIImage` (für `ShareLink`/Activity-Sheet).
@MainActor
public enum ShareCardRenderer {
    public static func image<V: View>(from view: V, scale: CGFloat = 3) -> UIImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return renderer.uiImage
    }
}

/// Convenience: ein `ShareLink`, der die gerenderte Karte als Bild teilt.
public struct ShareCardButton<Content: View>: View {
    @Environment(\.appConfig) private var config
    private let card: Content
    @State private var rendered: Image?

    public init(@ViewBuilder card: () -> Content) { self.card = card() }

    public var body: some View {
        Group {
            if let rendered {
                ShareLink(item: rendered,
                          preview: SharePreview(config.appName, image: rendered)) {
                    Label("share.button", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.studio)
            } else {
                Button("share.button") {}.buttonStyle(.studio).disabled(true)
            }
        }
        .task {
            let wrapped = ShareCard { card }.appConfig(config)
            if let ui = ShareCardRenderer.image(from: wrapped) {
                rendered = Image(uiImage: ui)
            }
        }
    }
}
