import WidgetKit
import SwiftUI
import ActivityKit

/// Live Activity „Fahrt läuft". Erscheint auf dem Sperrbildschirm, in der Dynamic Island und
/// automatisch im CarPlay-Dashboard. CarPlay nutzt die Aktivitäts-Familie `.small`
/// (WWDC25 Session 216); ohne sie fiele es auf compact leading/trailing zurück.
/// Nicht interaktiv — Antippen öffnet höchstens die App.
struct TripLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivityAttributes.self) { context in
            TripActivityLockView(state: context.state)
                .activityBackgroundTint(Palette.panel)
                .activitySystemActionForegroundColor(Palette.amber)
                .widgetURL(DeepLink.trips)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("activity.driving").uppercased())
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(Palette.inkDim)
                        TripTimerText(start: context.state.startedAt, size: 26)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let temp = context.state.temperatureCelsius {
                        VStack(alignment: .trailing, spacing: 2) {
                            HStack(spacing: 4) {
                                if let symbol = context.state.weatherSymbol {
                                    Image(systemName: symbol).foregroundStyle(Palette.amber)
                                }
                                Text(Fmt.temperature(temp))
                                    .font(.system(size: 20, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.ink)
                            }
                            Text(verbatim: appleWeatherMark)
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.inkDim)
                        }
                        .padding(.trailing, 4)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        ScaleTicks(count: 41, lit: 0, height: 6)
                        if let line = CountdownLine(state: context.state) {
                            line
                        }
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: "car.fill")
                    .foregroundStyle(Palette.amber)
            } compactTrailing: {
                TripTimerText(start: context.state.startedAt, size: 14)
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "car.fill")
                    .foregroundStyle(Palette.amber)
            }
            .widgetURL(DeepLink.trips)
            .keylineTint(Palette.amber)
        }
        .supplementalActivityFamilies([.small])
    }
}

/// Fahrtdauer, vom System hochgezählt (kein Timeline-Update nötig).
struct TripTimerText: View {
    let start: Date
    let size: CGFloat

    var body: some View {
        Text(start, style: .timer)
            .font(.system(size: size, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .multilineTextAlignment(.leading)
    }
}

/// „Urlaub · 23 Tage" — nur wenn ein Countdown mitgeschickt wurde.
struct CountdownLine: View {
    let title: String
    let days: Int

    init?(state: TripActivityAttributes.ContentState) {
        guard let title = state.countdownTitle, let days = state.countdownDays else { return nil }
        self.title = title
        self.days = days
    }

    private var daysText: String {
        switch days {
        case ..<0: return L("countdown.passed")
        case 0: return L("countdown.today")
        case 1: return "1 " + L("countdown.day.one")
        default: return "\(days) " + L("countdown.day.other")
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "calendar").foregroundStyle(Palette.amber)
            Text(verbatim: title).foregroundStyle(Palette.inkDim).lineLimit(1)
            Spacer(minLength: 4)
            Text(verbatim: daysText)
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
        }
        .font(.system(size: 14, weight: .medium))
    }
}

/// Sperrbildschirm (`.medium`) und CarPlay/Smart Stack (`.small`).
struct TripActivityLockView: View {
    let state: TripActivityAttributes.ContentState
    @Environment(\.activityFamily) private var activityFamily

    var body: some View {
        switch activityFamily {
        case .small:
            // CarPlay: eine Information — die Fahrtdauer; darunter höchstens der Countdown.
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: "car.fill").foregroundStyle(Palette.amber)
                    Text(L("activity.driving").uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.inkDim)
                        .lineLimit(1)
                }
                TripTimerText(start: state.startedAt, size: 28)
                if let line = CountdownLine(state: state) {
                    line.font(.system(size: 12, weight: .medium))
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("activity.driving").uppercased())
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(Palette.inkDim)
                        TripTimerText(start: state.startedAt, size: 34)
                    }
                    Spacer(minLength: 8)
                    if let temp = state.temperatureCelsius {
                        VStack(alignment: .trailing, spacing: 2) {
                            HStack(spacing: 4) {
                                if let symbol = state.weatherSymbol {
                                    Image(systemName: symbol).foregroundStyle(Palette.amber)
                                }
                                Text(Fmt.temperature(temp))
                                    .font(.system(size: 22, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.ink)
                            }
                            Text(verbatim: appleWeatherMark)
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.inkDim)
                        }
                    }
                }
                ScaleTicks(count: 41, lit: 0, height: 6)
                if let line = CountdownLine(state: state) {
                    line
                }
            }
            .padding(16)
        }
    }
}
