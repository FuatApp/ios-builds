import SwiftUI

@main
struct AbfahrtApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.pro)
                .environmentObject(model.ads)
                .preferredColorScheme(.dark)
                .tint(Palette.amber)
                .onOpenURL { model.handle($0) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        Task { await model.becameActive() }
                    }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pro: ProStore
    @EnvironmentObject private var ads: AdsManager

    private let ticker = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack(path: $model.path) {
            DashboardView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .setup: SetupView()
                    case .widgets(let focus): WidgetSettingsView(focus: focus)
                    case .trips: TripsView()
                    case .parking: ParkingView()
                    case .weather: WeatherView()
                    case .settings: SettingsView()
                    case .studio(let kind): WidgetStudioView(kind: kind)
                    case .sounds: SoundsView()
                    }
                }
        }
        .toolbarBackground(Palette.panel, for: .navigationBar)
        .sheet(isPresented: $model.showPaywall) {
            PaywallView()
                .environmentObject(model)
                .environmentObject(pro)
                .preferredColorScheme(.dark)
        }
        .alert(L("store.alert.title"),
               isPresented: Binding(get: { pro.message != nil && !model.showPaywall },
                                    set: { if !$0 { pro.message = nil } })) {
            Button("common.ok") { pro.message = nil }
        } message: {
            Text(pro.message ?? "")
        }
        .onReceive(ticker) { _ in model.now = AppClock.now }
        // Eigene Werbe-Einwilligung (nur Gratis-Version, nur EWR/UK/CH/unbekannt). Nie über der Paywall.
        .overlay {
            if ads.needsConsentAnswer && !model.showPaywall && !pro.isPro {
                AdConsentView()
            }
        }
        .onChange(of: pro.isPro) { _, isPro in
            Task { await ads.update(isPro: isPro) }
        }
    }
}
