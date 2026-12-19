import SwiftUI
import MapKit
import UIKit

/// Parkplatz auf der Karte + „Route zum Auto" (Apple Karten, zu Fuß).
struct ParkingView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openURL) private var openURL
    @State private var camera: MapCameraPosition = .automatic
    @State private var reminderKind: ParkingReminder.Kind = .disc
    @State private var allowedMinutes = 120
    @State private var meterEnd = Date().addingTimeInterval(3_600)
    @State private var notificationsDenied = false
    @State private var isSettingReminder = false

    var body: some View {
        ScreenFrame(id: "screen.parking") {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    map
                    details
                    actions
                    reminderSection
                }
                .padding(20)
            }
        }
        .navigationTitle(Text("parking.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: centerOnSpot)
        .onChange(of: model.park) { _, _ in centerOnSpot() }
    }

    private var coordinate: CLLocationCoordinate2D? {
        guard let c = model.park?.coordinate else { return nil }
        return CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude)
    }

    private func centerOnSpot() {
        guard let coordinate else { return }
        camera = .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 500, longitudinalMeters: 500))
    }

    @ViewBuilder
    private var map: some View {
        if let coordinate {
            Map(position: $camera) {
                Marker(L("parking.marker"), systemImage: "car.fill", coordinate: coordinate)
                    .tint(Palette.amber)
            }
            .mapStyle(.standard(emphasis: .muted))
            .frame(height: 300)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Palette.scaleOff.opacity(0.5), lineWidth: 0.5))
            .accessibilityIdentifier("parking.map")
        } else {
            VStack(spacing: 12) {
                Image(systemName: "location.slash")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Palette.amberDim)
                Text(model.park == nil ? L("parking.empty") : L("parking.noLocation"))
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette.inkDim)
            }
            .frame(maxWidth: .infinity, minHeight: 220)
            .raisedPlate()
        }
    }

    @ViewBuilder
    private var details: some View {
        if let spot = model.park {
            InstrumentSection(title: L("parking.since")) {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(Fmt.clock(spot.parkedAt, style: model.settings.clockStyle))
                        .font(.system(size: 34, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                    Text(Fmt.duration(model.now.timeIntervalSince(spot.parkedAt)))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(Palette.amber)
                }
                if let accuracy = spot.accuracyMeters, spot.coordinate != nil {
                    Text(LF("parking.accuracy", Int(accuracy.rounded())))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Palette.inkDim)
                }
            }
        }
    }

    // MARK: Parkscheibe / Parkuhr

    private var arrival: Date { model.park?.parkedAt ?? model.now }

    private var discTime: Date { ParkingDisc.discTime(arrival: arrival) }

    private var plannedEnd: Date {
        if reminderKind == .disc {
            return ParkingDisc.endTime(arrival: arrival, allowedMinutes: allowedMinutes)
        }
        // Die Uhr-Auswahl kennt keinen Tag: Eine Zeit, die heute schon vorbei ist, meint morgen.
        if meterEnd > model.now { return meterEnd }
        return Calendar.current.date(byAdding: .day, value: 1, to: meterEnd) ?? meterEnd
    }

    private func clock(_ date: Date) -> String {
        Fmt.clock(date, style: model.settings.clockStyle)
    }

    private var reminderSection: some View {
        InstrumentSection(title: L("parking.reminder")) {
            if let reminder = model.parkingReminder {
                activeReminder(reminder)
            } else {
                reminderForm
            }
            if notificationsDenied {
                Text("parking.reminder.denied")
                    .font(.caption)
                    .foregroundStyle(Palette.amber)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                } label: {
                    Text("parking.reminder.openNotifications")
                }
                .font(.subheadline)
            }
            Text("parking.reminder.note")
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func activeReminder(_ reminder: ParkingReminder) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(reminder.isExpired(at: model.now)
                 ? L("parking.reminder.expired")
                 : LF("parking.reminder.left", Fmt.duration(reminder.remaining(at: model.now))))
                .font(.system(size: 30, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(reminder.isExpired(at: model.now) ? Palette.amber : Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityIdentifier("parking.reminder.active")
            Text(LF("parking.reminder.until", clock(reminder.endsAt)))
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(Palette.inkDim)
            if let disc = reminder.discTime {
                Text(verbatim: "\(L("parking.reminder.disc.set")) \(clock(disc))")
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Palette.amber)
            }
            Button {
                model.clearParkingReminder()
                notificationsDenied = false
            } label: {
                Text("parking.reminder.remove")
            }
            .buttonStyle(AmberButtonStyle(filled: false))
            .accessibilityIdentifier("parking.reminder.remove")
        }
    }

    private var reminderForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(L("parking.reminder"), selection: $reminderKind) {
                Text("parking.reminder.kind.disc").tag(ParkingReminder.Kind.disc)
                Text("parking.reminder.kind.meter").tag(ParkingReminder.Kind.meter)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("parking.reminder.kind")

            if reminderKind == .disc {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("parking.reminder.disc.set")
                        .font(.subheadline)
                        .foregroundStyle(Palette.inkDim)
                    Text(clock(discTime))
                        .font(.system(size: 30, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.amber)
                        .accessibilityIdentifier("parking.reminder.discTime")
                }
                Text(LF("parking.reminder.disc.rule", clock(arrival)))
                    .font(.caption)
                    .foregroundStyle(Palette.inkDim)
                    .fixedSize(horizontal: false, vertical: true)
                Picker(L("parking.reminder.allowed"), selection: $allowedMinutes) {
                    ForEach(ParkingDisc.allowedChoices, id: \.self) { minutes in
                        Text(Fmt.duration(TimeInterval(minutes * 60))).tag(minutes)
                    }
                }
                .pickerStyle(.menu)
                .foregroundStyle(Palette.ink)
            } else {
                DatePicker(L("parking.reminder.meter.end"), selection: $meterEnd, displayedComponents: .hourAndMinute)
                    .foregroundStyle(Palette.ink)
            }

            Text(LF("parking.reminder.when", clock(plannedEnd)))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(Palette.inkDim)

            Button {
                setReminder()
            } label: {
                Text("parking.reminder.set")
            }
            .buttonStyle(AmberButtonStyle(filled: false))
            .disabled(isSettingReminder || plannedEnd <= model.now)
            .accessibilityIdentifier("parking.reminder.set")
        }
    }

    /// Erst hier fragt iOS nach der Mitteilungs-Erlaubnis.
    private func setReminder() {
        let reminder = ParkingReminder(kind: reminderKind,
                                       endsAt: plannedEnd,
                                       discTime: reminderKind == .disc ? discTime : nil)
        isSettingReminder = true
        Task {
            let allowed = await model.setParkingReminder(reminder)
            notificationsDenied = !allowed
            isSettingReminder = false
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            if let coordinate {
                Button {
                    let lat = String(format: "%.6f", coordinate.latitude)
                    let lon = String(format: "%.6f", coordinate.longitude)
                    if let url = URL(string: "https://maps.apple.com/?daddr=\(lat),\(lon)&dirflg=w") {
                        openURL(url)
                    }
                } label: {
                    Label("parking.route", systemImage: "figure.walk")
                }
                .buttonStyle(AmberButtonStyle())
                .accessibilityIdentifier("parking.route")
            }
            Button {
                Task { await model.saveParkingNow() }
            } label: {
                Label(model.isSavingParking ? L("parking.saving") : L("parking.saveNow"), systemImage: "parkingsign")
            }
            .buttonStyle(AmberButtonStyle(filled: coordinate == nil))
            .disabled(model.isSavingParking)
            .accessibilityIdentifier("parking.save")
            Text("parking.note")
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
