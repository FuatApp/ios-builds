import SwiftUI
import StudioKit

/// Vorzeig-Artefakt fürs Teilen: Karte „X € an Käufen geschützt".
/// Wird vom `ShareCardButton` in der Ablaufend-Übersicht gerendert; Teilen ist free
/// (kostenlose Vermarktung). Branding-Footer kommt automatisch aus `ShareCard`.
struct ProtectedValueCard: View {
    let protectedValue: Decimal
    let activeCount: Int

    var body: some View {
        VStack(spacing: StudioSpacing.md) {
            Image(systemName: "shield.checkered")
                .font(.system(size: 56))
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(red: 0.15, green: 0.38, blue: 0.72),   // Tresor-Blau
                            Color(red: 0.85, green: 0.65, blue: 0.25)    // Messing-Gold
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text("card.protected \(formattedCurrency(protectedValue))")
                .font(.studioLargeTitle)
                .multilineTextAlignment(.center)
            Text("card.subtitle \(activeCount)")
                .font(.studioBody)
                .foregroundStyle(.secondary)
            Text("card.hint")
                .font(.studioCaption)
                .foregroundStyle(.secondary)
        }
    }
}
