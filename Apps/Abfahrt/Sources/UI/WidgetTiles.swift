import SwiftUI

// In-App-Vorschauen der Widgets mit echten Daten. Gleiche Grundregel wie im Auto:
// eine Information pro Fläche, große Ziffern, hoher Kontrast.

struct TileFrame<Content: View>: View {
    var label: String
    var locked: Bool = false
    var size: CGFloat = 150
    @ViewBuilder var content: Content

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Palette.panelRaised)
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Palette.scaleOff.opacity(0.5), lineWidth: 0.5)
            content
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if locked {
                ProBadge()
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(label))
    }
}

private struct TileCaption: View {
    let key: String
    var body: some View {
        Text(L(key).uppercased())
            .font(.caption2.weight(.semibold))
            .tracking(1.2)
            .foregroundStyle(Palette.inkDim)
            .lineLimit(1)
    }
}

struct ClockTile: View {
    let now: Date
    let style: ClockStyle

    var body: some View {
        TileFrame(label: L("tile.clock")) {
            VStack(alignment: .leading, spacing: 6) {
                TileCaption(key: "tile.clock")
                Spacer(minLength: 0)
                Text(Fmt.clock(now, style: style))
                    .font(.system(size: 36, weight: .semibold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(Palette.ink)
                Text(now.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.footnote)
                    .foregroundStyle(Palette.amber)
                ScaleTicks(count: 13, majorEvery: 3, lit: Double(Calendar.current.component(.hour, from: now)) / 23, height: 6)
            }
        }
    }
}

struct PhotoTile: View {
    let fileName: String?
    var locked: Bool = false

    var body: some View {
        let image = fileName.flatMap { PhotoLibrary.image($0) }
        ZStack(alignment: .topTrailing) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 150, height: 150)
                    .clipped()
                    .accessibilityLabel(Text(L("tile.photo")))
            } else {
                TileFrame(label: L("tile.photo")) {
                    VStack(alignment: .leading, spacing: 6) {
                        TileCaption(key: "tile.photo")
                        Spacer(minLength: 0)
                        Image(systemName: "photo")
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(Palette.amberDim)
                        Text("tile.photo.empty")
                            .font(.footnote)
                            .foregroundStyle(Palette.inkDim)
                    }
                }
            }
            if locked {
                ProBadge().padding(10)
            }
        }
        .frame(width: 150, height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct ParkingTile: View {
    let spot: ParkSpot?
    let now: Date
    let style: ClockStyle
    var reminder: ParkingReminder? = SharedStore.shared.parkingReminder

    private func caption(_ spot: ParkSpot) -> String {
        if spot.needsLocation { return L("tile.parking.tapToSave") }
        if let reminder, !reminder.isExpired(at: now) {
            return LF("tile.parking.left", Fmt.duration(reminder.remaining(at: now)))
        }
        return LF("tile.parking.since", Fmt.clock(spot.parkedAt, style: style))
    }

    var body: some View {
        TileFrame(label: L("tile.parking")) {
            VStack(alignment: .leading, spacing: 6) {
                TileCaption(key: "tile.parking")
                Spacer(minLength: 0)
                if let spot {
                    Image(systemName: spot.needsLocation ? "location.slash" : "parkingsign")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Palette.amber)
                    Text(Fmt.duration(now.timeIntervalSince(spot.parkedAt)))
                        .font(.system(size: 26, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(caption(spot))
                        .font(.caption)
                        .foregroundStyle(Palette.inkDim)
                        .lineLimit(2)
                } else {
                    Text("tile.parking.none")
                        .font(.footnote)
                        .foregroundStyle(Palette.inkDim)
                }
            }
        }
    }
}

struct TripsTile: View {
    let summary: TripLog.DaySummary
    var locked: Bool = false

    var body: some View {
        TileFrame(label: L("tile.trips"), locked: locked) {
            VStack(alignment: .leading, spacing: 6) {
                TileCaption(key: "tile.trips")
                Spacer(minLength: 0)
                Text(Fmt.duration(summary.duration))
                    .font(.system(size: 30, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(LF("tile.trips.count", summary.count))
                    .font(.footnote)
                    .foregroundStyle(Palette.amber)
                ScaleTicks(count: 13, majorEvery: 4, lit: min(1, summary.duration / 7_200), height: 6)
            }
        }
    }
}

struct WeatherTile: View {
    let weather: WeatherSnapshot?
    let now: Date
    var locked: Bool = false

    var body: some View {
        TileFrame(label: L("tile.weather"), locked: locked) {
            VStack(alignment: .leading, spacing: 6) {
                TileCaption(key: "tile.weather")
                Spacer(minLength: 0)
                if let weather {
                    Image(systemName: weather.symbolName)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 26))
                        .foregroundStyle(Palette.amber)
                    Text(Fmt.temperature(weather.temperatureCelsius))
                        .font(.system(size: 32, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                    Text(weather.isStale(at: now) ? L("tile.weather.stale") : weather.conditionText)
                        .font(.caption)
                        .foregroundStyle(Palette.inkDim)
                        .lineLimit(1)
                } else {
                    Text("tile.weather.none")
                        .font(.footnote)
                        .foregroundStyle(Palette.inkDim)
                }
            }
        }
    }
}

struct CountdownTile: View {
    let countdown: Countdown?
    let now: Date
    var locked: Bool = false

    var body: some View {
        TileFrame(label: L("tile.countdown"), locked: locked) {
            VStack(alignment: .leading, spacing: 6) {
                TileCaption(key: "tile.countdown")
                Spacer(minLength: 0)
                if let countdown {
                    let days = countdown.daysLeft(from: now)
                    Text(verbatim: "\(max(0, days))")
                        .font(.system(size: 44, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                    Text(days == 0 ? L("tile.countdown.today") : LF("tile.countdown.days", countdown.title))
                        .font(.caption)
                        .foregroundStyle(Palette.amber)
                        .lineLimit(2)
                } else {
                    Text("tile.countdown.none")
                        .font(.footnote)
                        .foregroundStyle(Palette.inkDim)
                }
            }
        }
    }
}
