import Foundation
import CoreLocation
import WeatherKit
import WidgetKit

/// Aktuelles Wetter über WeatherKit. Übergeben wird nur der auf ~1 km gerundete Standort
/// (so auch im Privacy Manifest deklariert). Nur für Pro (Wetter-Widget + Live Activity).
@MainActor
enum WeatherRefresher {
    /// Frischer als das → kein neuer Abruf.
    static let minimumAge: TimeInterval = 30 * 60

    static func refreshIfPossible(now: Date = Date()) async {
        let store = SharedStore.shared
        guard !LaunchFlags.isAutomation, store.isPro, LocationService.shared.isAuthorized else { return }
        if let w = store.weather, now.timeIntervalSince(w.fetchedAt) < minimumAge { return }
        guard let location = await LocationService.shared.currentLocation(timeout: 10) else { return }
        await refresh(at: Coordinate(latitude: location.coordinate.latitude,
                                     longitude: location.coordinate.longitude))
    }

    static func refresh(at coordinate: Coordinate) async {
        let rounded = coordinate.rounded
        let store = SharedStore.shared
        store.lastLocation = rounded
        do {
            let current = try await WeatherService.shared.weather(
                for: CLLocation(latitude: rounded.latitude, longitude: rounded.longitude),
                including: .current)
            store.weather = WeatherSnapshot(
                temperatureCelsius: current.temperature.converted(to: .celsius).value,
                symbolName: current.symbolName,
                conditionText: current.condition.description,
                fetchedAt: Date(),
                coordinate: rounded)
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.weather)
            TripActions.notifyChanged()
        } catch {
            // Ohne Netz bleibt der letzte Wert stehen; das Widget kennzeichnet ihn als veraltet.
        }
    }
}
