import SwiftUI
import UIKit
import StudioKit

/// Vorschau-Screen für Share-Cards (1.1): Segmented Control für die drei Designs,
/// live skalierte Karten-Vorschau, Teilen-Button rendert via `ShareCardRenderer`
/// (StudioKit) in 1080×1920 und öffnet das Share-Sheet. Alles FREE — kein Pro-Gate.
struct ShareCardPreviewSheet<Card: View>: View {
    @Environment(\.dismiss) private var dismiss

    private let cardBuilder: (ShareCardDesign) -> Card

    @State private var design: ShareCardDesign = .midnight
    @State private var shareItem: RenderedCardImage?

    init(@ViewBuilder card: @escaping (ShareCardDesign) -> Card) {
        self.cardBuilder = card
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: StudioSpacing.md) {
                Picker("share.design.picker", selection: $design) {
                    ForEach(ShareCardDesign.allCases) { candidate in
                        // Konvention: Key erst materialisieren, dann LocalizedStringKey.
                        let key = candidate.localizedKey
                        Text(LocalizedStringKey(key)).tag(candidate)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("share.designPicker")

                GeometryReader { geo in
                    let scale = min(geo.size.width / ShareCardDesign.size.width,
                                    geo.size.height / ShareCardDesign.size.height)
                    cardBuilder(design)
                        .frame(width: ShareCardDesign.size.width,
                               height: ShareCardDesign.size.height)
                        // Rundung nur in der Vorschau — das geteilte Bild bleibt full-bleed.
                        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.lg,
                                                    style: .continuous))
                        .scaleEffect(scale)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
                        .animation(.snappy, value: design)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Die Karte ist ein Bild-Artefakt — für VoiceOver EIN Element mit Label.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("share.preview.a11y"))

                Button {
                    share()
                } label: {
                    Label("share.button", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.studio)
                .accessibilityIdentifier("share.card.shareButton")
            }
            .padding(StudioSpacing.md)
            .background(Color.studioGroupedBackground)
            .navigationTitle("share.preview.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(Text("common.cancel"))
                    .accessibilityIdentifier("share.card.close")
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.image])
            }
        }
    }

    /// Rendert die aktuelle Karte in voller Qualität (360×640 pt × 3 = 1080×1920 px).
    private func share() {
        let card = cardBuilder(design)
        guard let image = ShareCardRenderer.image(from: card, scale: 3) else { return }
        shareItem = RenderedCardImage(image: image)
    }
}

/// Identifizierbarer Wrapper fürs `.sheet(item:)` mit dem gerenderten Bild.
private struct RenderedCardImage: Identifiable {
    let id = UUID()
    let image: UIImage
}
