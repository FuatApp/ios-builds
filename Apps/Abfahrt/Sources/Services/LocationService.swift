import Foundation
import CoreLocation

/// Einmaliger Standortabruf (When-In-Use). Kein Dauer-Tracking.
/// Im Hintergrund (Kurzbefehle-Automation bei gesperrtem iPhone) liefert iOS bei
/// When-In-Use meist keinen Standort → Aufrufer bekommen `nil` und speichern ohne Koordinate.
@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
    static let shared = LocationService()

    private let manager = CLLocationManager()
    private var waiters: [CheckedContinuation<CLLocation?, Never>] = []
    private var authWaiters: [CheckedContinuation<Void, Never>] = []
    private var generation = 0

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    var status: CLAuthorizationStatus { manager.authorizationStatus }

    var isAuthorized: Bool {
        status == .authorizedWhenInUse || status == .authorizedAlways
    }

    /// Fragt nur, wenn noch nie gefragt wurde — und nie in UI-Tests.
    func requestPermission() async {
        guard status == .notDetermined, !LaunchFlags.isAutomation else { return }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            authWaiters.append(c)
            manager.requestWhenInUseAuthorization()
        }
    }

    /// Ein Standort oder `nil` nach `timeout` Sekunden.
    func currentLocation(timeout: TimeInterval) async -> CLLocation? {
        guard isAuthorized, !LaunchFlags.isAutomation else { return nil }
        return await withCheckedContinuation { (c: CheckedContinuation<CLLocation?, Never>) in
            waiters.append(c)
            if waiters.count == 1 {
                generation += 1
                let gen = generation
                manager.requestLocation()
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                    guard let self, self.generation == gen else { return }
                    self.finish(nil)
                }
            }
        }
    }

    private func finish(_ location: CLLocation?) {
        generation += 1
        let pending = waiters
        waiters = []
        pending.forEach { $0.resume(returning: location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in self.finish(last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard self.status != .notDetermined else { return }
            let pending = self.authWaiters
            self.authWaiters = []
            pending.forEach { $0.resume() }
        }
    }
}
