import SwiftUI

/// Wetter am letzten Standort (Ziel des Wetter-Widgets) mit Pflicht-Attribution.
struct WeatherView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pro: ProStore
    @State private var refreshing = false

    var body: some View {
        ScreenFrame(id: "screen.weather") {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    InstrumentSection(title: L("weather.now")) {
                        if let w = model.weather {
                            HStack(alignment: .center, spacing: 18) {
                                Image(systemName: w.symbolName)
                                    .symbolRenderingMode(.hierarchical)
                                    .font(.system(size: 52))
                                    .foregroundStyle(Palette.amber)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(Fmt.temperature(w.temperatureCelsius))
                                        .font(.system(size: 44, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(Palette.ink)
                                    Text(w.conditionText)
                                        .font(.headline)
                                        .foregroundStyle(Palette.inkDim)
                                }
                            }
                            Text(LF("weather.fetched", Fmt.clock(w.fetchedAt, style: model.settings.clockStyle)))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(w.isStale(at: model.now) ? Palette.amber : Palette.inkDim)
                        } else {
                            Text(pro.isPro ? L("weather.none.pro") : L("weather.none.free"))
                                .font(.subheadline)
                                .foregroundStyle(Palette.inkDim)
                        }
                    }
                    if pro.isPro && !LaunchFlags.isAutomation {
                        Button {
                            refreshing = true
                            Task {
                                await LocationService.shared.requestPermission()
                                if let location = await LocationService.shared.currentLocation(timeout: 10) {
                                    await WeatherRefresher.refresh(at: Coordinate(latitude: location.coordinate.latitude,
                                                                                  longitude: location.coordinate.longitude))
                                }
                                model.reload()
                                refreshing = false
                            }
                        } label: {
                            Text(refreshing ? L("weather.refreshing") : L("weather.refresh"))
                        }
                        .buttonStyle(AmberButtonStyle(filled: false))
                        .disabled(refreshing)
                    } else if !pro.isPro {
                        Button { model.showPaywall = true } label: {
                            HStack(spacing: 10) { ProBadge(); Text("weather.pro").foregroundStyle(Palette.ink) }
                        }
                        .buttonStyle(.plain)
                    }
                    Text("weather.privacy")
                        .font(.caption)
                        .foregroundStyle(Palette.inkDim)
                        .fixedSize(horizontal: false, vertical: true)
                    WeatherAttributionView()
                }
                .padding(20)
            }
        }
        .navigationTitle(Text("weather.title"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
