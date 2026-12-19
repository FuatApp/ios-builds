import SwiftUI

/// Startseite: Cockpit-Vorschau zuerst, dann Navigation, Fahrt-Knopf, Rundinstrument, Widgets.
struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pro: ProStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var gaugeSweep: Double = 0

    private let columns = [GridItem(.fixed(150), spacing: 14), GridItem(.fixed(150), spacing: 14)]

    var body: some View {
        ScreenFrame(id: "screen.dashboard") {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    CockpitPreviewView()
                    navigation
                    tripButton
                    gauge
                    InstrumentSection(title: L("dashboard.widgets")) {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                            tiles
                        }
                        .frame(maxWidth: .infinity)
                        WeatherAttributionView()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
        }
        .navigationTitle(Text("app.name"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // Skala läuft beim Öffnen einmal auf den heutigen Wert. Weniger Bewegung/Test: sofort.
            if reduceMotion || LaunchFlags.isAutomation {
                gaugeSweep = 1
            } else {
                gaugeSweep = 0
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: 0.3)) { gaugeSweep = 1 }
                }
            }
        }
    }

    // MARK: Navigation (Setup und Pro zuerst, gut sichtbar)

    private var navigation: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                navButton("nav.setup", title: "nav.setup.title", symbol: "checklist") {
                    model.path.append(.setup)
                }
                navButton("nav.pro", title: pro.isPro ? "nav.pro.owned" : "nav.pro.title", symbol: "seal") {
                    model.showPaywall = true
                }
            }
            HStack(spacing: 10) {
                navButton("nav.widgets", title: "nav.widgets.title", symbol: "square.grid.2x2") {
                    model.path.append(.widgets(nil))
                }
                navButton("nav.trips", title: "nav.trips.title", symbol: "chart.bar.xaxis") {
                    model.path.append(.trips)
                }
            }
            HStack(spacing: 10) {
                navButton("nav.parking", title: "nav.parking.title", symbol: "parkingsign") {
                    model.path.append(.parking)
                }
                navButton("nav.settings", title: "nav.settings.title", symbol: "gearshape") {
                    model.path.append(.settings)
                }
            }
        }
    }

    private func navButton(_ id: String, title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Palette.amber)
                    .frame(width: 22)
                Text(L(title))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 46)
            .raisedPlate()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    // MARK: Rundinstrument

    private var gauge: some View {
        let today = model.tripLog.summary(for: model.now, now: model.now)
        let minutes = Int(today.duration / 60)
        return HStack(spacing: 20) {
            ZStack {
                ArcScale(fraction: min(1, today.duration / 7_200) * gaugeSweep)
                VStack(spacing: 0) {
                    Text(verbatim: "\(minutes)")
                        .font(.system(size: 40, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                    Text("dashboard.gauge.unit")
                        .font(.caption)
                        .foregroundStyle(Palette.inkDim)
                }
            }
            .frame(width: 150, height: 150)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(LF("dashboard.gauge.a11y", minutes, today.count)))

            VStack(alignment: .leading, spacing: 8) {
                Text("dashboard.today")
                    .font(.caption.weight(.semibold))
                    .tracking(1.4)
                    .foregroundStyle(Palette.inkDim)
                Text(LF("tile.trips.count", today.count))
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                Text("dashboard.gauge.scale")
                    .font(.caption)
                    .foregroundStyle(Palette.inkDim)
            }
        }
    }

    // MARK: Fahrt manuell

    private var tripButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await model.toggleTrip() }
            } label: {
                if let open = model.openTrip {
                    HStack {
                        Text("dashboard.trip.end")
                        Spacer()
                        Text(open.start, style: .timer)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 16)
                } else {
                    Text("dashboard.trip.start")
                }
            }
            .buttonStyle(AmberButtonStyle(filled: model.openTrip == nil))
            .accessibilityIdentifier("dashboard.tripToggle")
            Text("dashboard.trip.hint")
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
        }
    }

    // MARK: Widget-Vorschau

    @ViewBuilder
    private var tiles: some View {
        let isPro = pro.isPro
        designedTile(WidgetKind.clock)
            .onTapGesture { model.path.append(.studio(WidgetKind.clock)) }
        designedTile(WidgetKind.photo)
            .onTapGesture { model.path.append(.widgets(.photo)) }
        designedTile(WidgetKind.parking)
            .onTapGesture { model.path.append(.parking) }
        lockable(designedTile(WidgetKind.trips), isPro: isPro) {
            model.path.append(.trips)
        }
        lockable(designedTile(WidgetKind.weather), isPro: isPro) {
            model.path.append(.weather)
        }
        lockable(designedTile(WidgetKind.countdown), isPro: isPro) {
            model.path.append(.widgets(.countdown))
        }
    }

    /// Dieselbe Darstellung wie im echten Widget, mit Pro-Schild, wo das Widget Pro braucht.
    private func designedTile(_ kind: String) -> some View {
        let design = model.liveDesign(kind: kind)
        return DesignedTile(kind: kind, design: design,
                            content: model.faceContent(kind: kind),
                            photo: model.facePhoto(kind: kind, design: design),
                            side: 150,
                            proBadge: !pro.isPro && !WidgetKind.free.contains(kind))
    }

    private func lockable<V: View>(_ view: V, isPro: Bool, open: @escaping () -> Void) -> some View {
        view.onTapGesture {
            if isPro { open() } else { model.showPaywall = true }
        }
    }
}
