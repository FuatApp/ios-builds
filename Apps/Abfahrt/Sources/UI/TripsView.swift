import SwiftUI
import Charts
import CoreMotion

/// Fahrten-Woche: eigenes Balkendiagramm (Swift Charts) + Fahrten von heute.
struct TripsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pro: ProStore
    @State private var motionStatus: CMAuthorizationStatus = .notDetermined
    @State private var importing = false

    struct DayPoint: Identifiable {
        var day: Date
        var minutes: Double
        var count: Int
        var id: Date { day }
    }

    private var points: [DayPoint] {
        model.tripLog.week(endingOn: model.now).map {
            DayPoint(day: $0.day, minutes: $0.summary.duration / 60, count: $0.summary.count)
        }
    }

    var body: some View {
        ScreenFrame(id: "screen.trips") {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    InstrumentSection(title: L("trips.week")) {
                        weekTotals
                        chart
                    }
                    InstrumentSection(title: L("trips.today")) {
                        todayList
                    }
                    InstrumentSection(title: L("trips.source")) {
                        sourceInfo
                    }
                }
                .padding(20)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { AdBannerSlot() }
        .navigationTitle(Text("trips.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { motionStatus = MotionImporter.status }
    }

    private var weekTotals: some View {
        let total = points.reduce(0) { $0 + $1.minutes }
        let count = points.reduce(0) { $0 + $1.count }
        return HStack(alignment: .firstTextBaseline, spacing: 18) {
            Text(Fmt.duration(total * 60))
                .font(.system(size: 32, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
            Text(LF("tile.trips.count", count))
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(Palette.amber)
        }
        .redacted(reason: pro.isPro ? [] : .placeholder)
    }

    private var chart: some View {
        // Ohne Pro: gleiche Achsen, aber neutrale Platzhalterbalken + Hinweis — keine echten Werte.
        var shown = points
        if !pro.isPro {
            let filler: [Double] = [20, 35, 15, 45, 25, 30, 40]
            for index in shown.indices {
                shown[index].minutes = filler[index % filler.count]
                shown[index].count = 0
            }
        }
        return ZStack {
            Chart(shown) { point in
                BarMark(
                    x: .value("trips.axis.day", point.day, unit: .day),
                    y: .value("trips.axis.minutes", point.minutes),
                    width: .ratio(0.45)
                )
                .foregroundStyle(pro.isPro ? Palette.amber : Palette.scaleOff)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisTick()
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                    AxisValueLabel()
                }
            }
            // Einheit sichtbar an der Achse (Beschriftung: „Minuten"/„Minutes").
            .chartYAxisLabel("trips.axis.minutes", position: .top, alignment: .leading)
            .frame(height: 220)
            .accessibilityIdentifier("trips.chart")

            if !pro.isPro {
                Button {
                    model.showPaywall = true
                } label: {
                    HStack(spacing: 10) {
                        ProBadge()
                        Text("trips.locked")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Palette.ink)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Palette.panel, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.amberDim, lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var todayList: some View {
        let today = model.tripLog.trips.filter { Calendar.current.isDate($0.start, inSameDayAs: model.now) }
        if today.isEmpty {
            Text("trips.none")
                .font(.subheadline)
                .foregroundStyle(Palette.inkDim)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(today.reversed())) { trip in
                    HStack {
                        Text(timeRange(trip))
                            .monospacedDigit()
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        Text(Fmt.duration(trip.duration(until: model.now)))
                            .monospacedDigit()
                            .foregroundStyle(Palette.amber)
                    }
                    .font(.subheadline)
                    .padding(.vertical, 10)
                    Rectangle().fill(Palette.scaleOff.opacity(0.4)).frame(height: 0.5)
                }
            }
        }
    }

    private func timeRange(_ trip: Trip) -> String {
        let style = model.settings.clockStyle
        let start = Fmt.clock(trip.start, style: style)
        guard let end = trip.end else { return LF("trips.running", start) }
        return "\(start) – \(Fmt.clock(end, style: style))"
    }

    @ViewBuilder
    private var sourceInfo: some View {
        Text("trips.source.text")
            .font(.subheadline)
            .foregroundStyle(Palette.inkDim)
            .fixedSize(horizontal: false, vertical: true)
        if MotionImporter.isAvailable && !LaunchFlags.isAutomation {
            switch motionStatus {
            case .notDetermined, .authorized:
                Button {
                    importing = true
                    Task {
                        await MotionImporter.importRecent()
                        motionStatus = MotionImporter.status
                        importing = false
                    }
                } label: {
                    Text(LocalizedStringKey(motionStatus == .authorized ? "trips.motion.refresh" : "trips.motion.enable"))
                }
                .buttonStyle(AmberButtonStyle(filled: false))
                .disabled(importing)
            default:
                Text("trips.motion.denied")
                    .font(.caption)
                    .foregroundStyle(Palette.inkDim)
            }
        }
    }
}
