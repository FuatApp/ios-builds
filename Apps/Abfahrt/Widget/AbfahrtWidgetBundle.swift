import WidgetKit
import SwiftUI

/// Alle Widgets der Extension. CarPlay (iOS 26) zeigt jedes Widget mit `systemSmall` —
/// ohne Entitlement und ohne Opt-in-Modifier. Bewusst KEIN `.disfavoredLocations([.carPlay], …)`:
/// alle sechs sind für den Blick im Auto gebaut (eine Information, große Schrift).
@main
struct AbfahrtWidgetBundle: WidgetBundle {
    var body: some Widget {
        ClockWidget()
        PhotoWidget()
        ParkingWidget()
        TripsWidget()
        // Ein WidgetBundle-Body nimmt sicher nur fünf Einträge; der Rest steckt im zweiten Bündel.
        AbfahrtMoreWidgets().body
    }
}

struct AbfahrtMoreWidgets: WidgetBundle {
    var body: some Widget {
        WeatherWidget()
        CountdownWidget()
        TripLiveActivity()
    }
}

// MARK: - Vorschauen (reine Ansichten mit festen Einträgen, ohne App-Group-Daten)

#Preview("Uhr", as: .systemSmall) {
    ClockWidget()
} timeline: {
    ClockEntry(date: .now, style: .h24)
    ClockEntry(date: .now, style: .h12)
}

#Preview("Wetter", as: .systemSmall) {
    WeatherWidget()
} timeline: {
    WeatherEntry(date: .now, locked: false, snapshot: WeatherProvider.sample)
    WeatherEntry(date: .now, locked: true, snapshot: nil)
}

#Preview("Countdown", as: .systemSmall) {
    CountdownWidget()
} timeline: {
    CountdownEntry(date: .now, locked: false, countdown: CountdownProvider.sample)
}
