import Foundation
import ActivityKit

/// Live Activity „Fahrt läuft". Erscheint auf dem Sperrbildschirm und automatisch im
/// CarPlay-Dashboard. Start aus dem Hintergrund nur über ein `LiveActivityIntent`
/// (Apple-Doku LiveActivityIntent: „the system launches your app process without opening
/// the app, performs the intent, and starts the Live Activity").
@MainActor
enum TripLiveActivity {
    static func start(trip: Trip, now: Date = Date()) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let running = Activity<TripActivityAttributes>.activities
        // Idempotent: dieselbe Fahrt bekommt keine zweite Aktivität.
        if running.contains(where: { $0.attributes.tripID == trip.id }) { return }
        for old in running {
            await old.end(nil, dismissalPolicy: .immediate)
        }
        let content = ActivityContent(
            state: state(for: trip, now: now),
            staleDate: trip.start.addingTimeInterval(TripLog.staleOpenTrip))
        do {
            _ = try Activity<TripActivityAttributes>.request(
                attributes: TripActivityAttributes(tripID: trip.id),
                content: content,
                pushType: nil)
        } catch {
            // Nutzer hat Live Activities abgeschaltet o. Ä. — Fahrt läuft trotzdem.
        }
    }

    static func endAll() async {
        for activity in Activity<TripActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    static var isRunning: Bool { !Activity<TripActivityAttributes>.activities.isEmpty }

    static func state(for trip: Trip, now: Date) -> TripActivityAttributes.ContentState {
        let store = SharedStore.shared
        let weather = store.weather.flatMap { $0.isStale(at: now) ? nil : $0 }
        let countdown = store.countdown.flatMap { $0.daysLeft(from: now) >= 0 ? $0 : nil }
        return TripActivityAttributes.ContentState(
            startedAt: trip.start,
            temperatureCelsius: weather?.temperatureCelsius,
            weatherSymbol: weather?.symbolName,
            countdownTitle: countdown?.title,
            countdownDays: countdown?.daysLeft(from: now))
    }
}
