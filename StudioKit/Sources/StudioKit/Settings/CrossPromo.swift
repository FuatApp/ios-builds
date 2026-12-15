import SwiftUI
import StoreKit

/// Eine Portfolio-App für die „Mehr von uns"-Sektion (Cross-Promo in den Einstellungen).
/// Der Tap öffnet die Produktseite als natives Store-Sheet IN der App — kein App-Wechsel,
/// der Nutzer verliert seinen Kontext nicht.
public struct CrossPromoApp: Sendable, Identifiable {
    /// App-Store-Adam-ID (Ziffernfolge aus der App-Store-URL / ASC).
    public let id: String
    /// Angezeigter Name, z.B. "DeductDrive". EN-Literal = Localizable-Key wie üblich.
    public let name: LocalizedStringResource
    /// Ein-Zeilen-Nutzen, z.B. "Mileage log for business trips".
    public let tagline: LocalizedStringResource
    /// SF-Symbol als Mini-Icon der Zeile.
    public let symbol: String

    public init(id: String, name: LocalizedStringResource,
                tagline: LocalizedStringResource, symbol: String) {
        self.id = id
        self.name = name
        self.tagline = tagline
        self.symbol = symbol
    }
}

/// Settings-Sektion „Mehr von uns": listet die konfigurierten Portfolio-Apps
/// (AppConfig.crossPromo) und öffnet die Produktseite als Sheet.
struct CrossPromoSection: View {
    @Environment(\.appConfig) private var config
    @State private var presentedAppID: String?

    var body: some View {
        Section {
            ForEach(config.crossPromo) { app in
                Button {
                    presentedAppID = app.id
                } label: {
                    HStack(spacing: StudioSpacing.sm) {
                        Image(systemName: app.symbol)
                            .font(.title3)
                            .foregroundStyle(config.accent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name)
                                .foregroundStyle(.primary)
                            Text(app.tagline)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.down.app")
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        } header: {
            Text("settings.section.moreFromUs")
        } footer: {
            Text("settings.moreFromUs.footer")
        }
        .sheet(item: Binding(
            get: { presentedAppID.map(StoreProductID.init) },
            set: { presentedAppID = $0?.raw }
        )) { productID in
            StoreProductSheet(appStoreID: productID.raw)
                .ignoresSafeArea()
        }
    }
}

private struct StoreProductID: Identifiable {
    let raw: String
    var id: String { raw }
    init(_ raw: String) { self.raw = raw }
}

/// SKStoreProductViewController als SwiftUI-Sheet: native Produktseite in der App.
private struct StoreProductSheet: UIViewControllerRepresentable {
    let appStoreID: String

    func makeUIViewController(context: Context) -> SKStoreProductViewController {
        let controller = SKStoreProductViewController()
        controller.loadProduct(withParameters: [
            SKStoreProductParameterITunesItemIdentifier: appStoreID
        ])
        return controller
    }

    func updateUIViewController(_ controller: SKStoreProductViewController, context: Context) {}
}
