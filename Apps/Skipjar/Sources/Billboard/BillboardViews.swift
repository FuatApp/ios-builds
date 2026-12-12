import SwiftUI

/// Platz für das Banner am unteren Rand. Ohne Werbung (Pro, Test, kein SDK) nimmt er keinen Raum ein.
struct BillboardStrip: View {
    @Environment(Billboard.self) private var billboard
    let spot: AdSpot

    var body: some View {
        if let unit = billboard.bannerUnit(for: spot) {
            bannerView(unit)
                .frame(width: 320, height: 50)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(JarInk.aubergine)
                .accessibilityIdentifier("billboard.strip")
        }
    }

    @ViewBuilder
    private func bannerView(_ unit: String) -> some View {
        #if canImport(IronSource)
        IronBanner(unit: unit)
        #else
        EmptyView()
        #endif
    }
}

/// Eigener Hinweis vor der iOS-Tracking-Frage. Genau ein Knopf: „Weiter“ (Apple 5.1.2, kein Vorab-Filter).
struct BillboardNotice: View {
    @Environment(Billboard.self) private var billboard
    @Environment(\.dismiss) private var closeNotice
    @State private var tappedOnward = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "rectangle.on.rectangle")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(JarInk.mint)
            Text("billboard.notice.title")
                .font(JarInk.display(26))
                .foregroundStyle(JarInk.sugar)
            Text("billboard.notice.body")
                .font(.body)
                .foregroundStyle(JarInk.sugar.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                tappedOnward = true
                Task {
                    await billboard.noticeAccepted()
                    closeNotice()
                }
            } label: {
                Text("billboard.notice.continue")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(JarButtonStyle(tone: .mint))
            .disabled(tappedOnward)
            .accessibilityIdentifier("billboard.notice.continue")
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(JarInk.plum.ignoresSafeArea())
        .interactiveDismissDisabled()
    }
}
