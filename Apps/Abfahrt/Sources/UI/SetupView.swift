import SwiftUI
import UIKit
import CoreLocation
import CoreMotion
import WidgetKit
import ActivityKit
import UserNotifications

/// Einrichtungs-Check: die Antwort auf „Widgets erscheinen nicht im Auto".
/// Jeder Schritt zeigt, was die App wirklich messen kann (`SetupDoctor`), gezielte Hilfe, wenn etwas
/// fehlt, und nennt ehrlich, was iOS nicht verrät. Tiefe Links nur, wo Apple sie erlaubt: die
/// CarPlay-Einstellungen sind kein öffentliches Ziel, dort steht der genaue Pfad.
struct SetupView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pro: ProStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    enum Step: Int, CaseIterable {
        case system, carplayWidgets, automationConnect, automationDisconnect, permissions, limits
    }

    @State private var step: Step = .system
    @State private var locationStatus: CLAuthorizationStatus = .notDetermined
    @State private var motionStatus: CMAuthorizationStatus = .notDetermined
    @State private var liveActivitiesEnabled = true
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var placedWidgets: Int?
    @State private var testLines: [TripActions.TestLine] = []
    @State private var testRunning = false

    var body: some View {
        ScreenFrame(id: "screen.setup") {
            VStack(spacing: 0) {
                progress
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        illustration
                            .frame(maxWidth: .infinity)
                            .frame(height: 170)
                        Text(L(titleKey))
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(Palette.ink)
                        instructions
                        status
                        if step == .system { board }
                        if step == .limits { worksPlate }
                        fixes
                        extraActions
                    }
                    .padding(20)
                }
                footer
            }
        }
        .navigationTitle(Text("setup.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refreshStatus)
        .task { await refreshDetectedState() }
        .onChange(of: step) { _, _ in
            testLines = []
            refreshStatus()
        }
    }

    // MARK: Fortschritt als Skala

    private var progress: some View {
        let total = Step.allCases.count
        return VStack(alignment: .leading, spacing: 6) {
            Text(LF("setup.progress", step.rawValue + 1, total))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.inkDim)
            ScaleTicks(count: total * 6 + 1, majorEvery: 6,
                       lit: Double(step.rawValue + 1) / Double(total), height: 10)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
    }

    // MARK: Inhalt je Schritt

    private var titleKey: String {
        switch step {
        case .system: return "setup.system.title"
        case .carplayWidgets: return "setup.widgets.title"
        case .automationConnect: return "setup.connect.title"
        case .automationDisconnect: return "setup.disconnect.title"
        case .permissions: return "setup.permissions.title"
        case .limits: return "setup.limits.title"
        }
    }

    private var lineKeys: [String] {
        switch step {
        case .system: return ["setup.system.line1", "setup.system.line2"]
        case .carplayWidgets:
            return ["setup.widgets.line1", "setup.widgets.line2", "setup.widgets.line3", "setup.widgets.line4"]
        case .automationConnect:
            return ["setup.connect.line1", "setup.connect.line2", "setup.connect.line3", "setup.connect.line4", "setup.connect.line5"]
        case .automationDisconnect:
            return ["setup.disconnect.line1", "setup.disconnect.line2", "setup.disconnect.line3", "setup.disconnect.line4"]
        case .permissions: return ["setup.permissions.line1", "setup.permissions.line2"]
        case .limits: return ["setup.limits.line1", "setup.limits.line2", "setup.limits.line3"]
        }
    }

    private var numbered: Bool {
        step == .carplayWidgets || step == .automationConnect || step == .automationDisconnect
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(lineKeys.enumerated()), id: \.offset) { index, key in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: numbered ? String(format: "%02d", index + 1) : "—")
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.amber)
                        .frame(width: 24, alignment: .leading)
                    Text(L(key))
                        .font(.body)
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Gemessener Zustand

    private var isDemo: Bool { LaunchFlags.screenshots }
    private var osVersion: OperatingSystemVersion { ProcessInfo.processInfo.operatingSystemVersion }
    private var locationOK: Bool { isDemo || locationStatus == .authorizedWhenInUse || locationStatus == .authorizedAlways }
    private var motionOK: Bool { isDemo || motionStatus == .authorized }

    private var widgetVerdict: SetupDoctor.WidgetVerdict {
        SetupDoctor.widget(seen: WidgetKind.all.compactMap { model.store.widgetSeen(kind: $0) },
                           trips: model.tripLog.trips, now: model.now)
    }

    private func automationVerdict(_ event: IntentLedger.Event) -> SetupDoctor.AutomationVerdict {
        SetupDoctor.automation(lastRun: IntentLedger.last(event), trips: model.tripLog.trips, now: model.now)
    }

    private func refreshStatus() {
        locationStatus = LocationService.shared.status
        motionStatus = MotionImporter.status
        liveActivitiesEnabled = isDemo || ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// Was iOS nur asynchron verrät. Fragt nichts beim Nutzer an, liest nur.
    private func refreshDetectedState() async {
        if isDemo {
            notificationStatus = .authorized
            placedWidgets = 3
            return
        }
        notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        placedWidgets = await withCheckedContinuation { (cont: CheckedContinuation<Int?, Never>) in
            WidgetCenter.shared.getCurrentConfigurations { result in
                if case .success(let infos) = result {
                    cont.resume(returning: infos.count)
                } else {
                    cont.resume(returning: nil)
                }
            }
        }
    }

    private func stamp(_ date: Date) -> String {
        let day = Calendar.current.isDate(date, inSameDayAs: model.now)
            ? L("common.today")
            : date.formatted(.dateTime.day().month(.abbreviated))
        return "\(day), \(Fmt.clock(date, style: model.settings.clockStyle))"
    }

    // MARK: Statuszeilen je Schritt

    private struct StatusLine {
        var light: SetupDoctor.Light
        var text: String
    }

    private var statusLines: [StatusLine] {
        switch step {
        case .system:
            let version = "\(osVersion.majorVersion).\(osVersion.minorVersion)"
            let light = SetupDoctor.system(major: osVersion.majorVersion)
            var lines = [StatusLine(light: light, text: LF("setup.system.status", version))]
            if light == .action { lines.append(StatusLine(light: .action, text: L("setup.system.update"))) }
            return lines
        case .carplayWidgets:
            return widgetLines
        case .automationConnect:
            return automationLines(.start, seenKey: "setup.connect.status.seen", noneKey: "setup.connect.status.none")
        case .automationDisconnect:
            return automationLines(.end, seenKey: "setup.disconnect.status.seen", noneKey: "setup.disconnect.status.none")
        case .permissions:
            var lines = [
                StatusLine(light: locationOK ? .ok : .action,
                           text: locationOK ? L("setup.permissions.location.on") : L("setup.permissions.location.off")),
                StatusLine(light: motionOK ? .ok : .action,
                           text: motionOK ? L("setup.permissions.motion.on") : L("setup.permissions.motion.off")),
            ]
            if pro.isPro {
                lines.append(StatusLine(light: liveActivitiesEnabled ? .ok : .action,
                                        text: liveActivitiesEnabled ? L("setup.permissions.live.on") : L("setup.permissions.live.off")))
            }
            return lines
        case .limits:
            return []
        }
    }

    private var widgetLines: [StatusLine] {
        var lines: [StatusLine]
        switch widgetVerdict {
        case .never:
            lines = [StatusLine(light: .action, text: L("setup.widgets.status.none"))]
        case .activeDuringTrip(let date):
            lines = [StatusLine(light: .ok, text: LF("setup.widgets.status.trip", stamp(date)))]
        case .active(let date):
            lines = [StatusLine(light: .ok, text: LF("setup.widgets.status.seen", stamp(date)))]
        case .stale(let date):
            lines = [StatusLine(light: .action, text: LF("setup.widgets.status.stale", stamp(date)))]
        }
        if let placedWidgets {
            lines.append(placedWidgets > 0
                ? StatusLine(light: .ok, text: LF("setup.widgets.status.placed", placedWidgets))
                : StatusLine(light: .unknown, text: L("setup.widgets.status.placedNone")))
        }
        lines.append(StatusLine(light: .unknown, text: L("setup.widgets.status.car")))
        return lines
    }

    private func automationLines(_ event: IntentLedger.Event, seenKey: String, noneKey: String) -> [StatusLine] {
        switch automationVerdict(event) {
        case .never:
            return [StatusLine(light: .action, text: L(noneKey))]
        case .ran(let date):
            return [StatusLine(light: .ok, text: LF(seenKey, stamp(date)))]
        case .missedDrives(let lastRun, let count):
            var lines = [StatusLine(light: .action, text: LF("setup.automation.status.missed", count))]
            if let lastRun { lines.append(StatusLine(light: .unknown, text: LF(seenKey, stamp(lastRun)))) }
            return lines
        }
    }

    private func dot(_ light: SetupDoctor.Light) -> some View {
        Circle()
            .fill(light == .ok ? Palette.amber : Color.clear)
            .overlay(Circle().strokeBorder(light == .unknown ? Palette.scaleOff : Palette.amber, lineWidth: 1))
            .frame(width: 9, height: 9)
    }

    @ViewBuilder
    private var status: some View {
        let lines = statusLines
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        dot(line.light)
                        Text(line.text)
                            .font(.subheadline)
                            .foregroundStyle(line.light == .ok ? Palette.ink : Palette.inkDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .raisedPlate()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("setup.status")
        }
    }

    // MARK: Gesamtübersicht (erster Schritt)

    private struct BoardRow: Identifiable {
        var id: String
        var step: Step
        var light: SetupDoctor.Light
        var titleKey: String
        var value: String
    }

    private var boardRows: [BoardRow] {
        let widget = widgetVerdict
        let widgetValue: String
        switch widget {
        case .never: widgetValue = L("setup.board.never")
        case .activeDuringTrip(let date), .active(let date), .stale(let date): widgetValue = stamp(date)
        }
        return [
            BoardRow(id: "ios", step: .system, light: SetupDoctor.system(major: osVersion.majorVersion),
                     titleKey: "setup.board.ios", value: "\(osVersion.majorVersion).\(osVersion.minorVersion)"),
            BoardRow(id: "widget", step: .carplayWidgets, light: widget.light,
                     titleKey: "setup.board.widget", value: widgetValue),
            BoardRow(id: "car", step: .carplayWidgets, light: .unknown,
                     titleKey: "setup.board.car", value: L("setup.board.unknown")),
            automationRow(.start, id: "start", step: .automationConnect, titleKey: "setup.board.start"),
            automationRow(.end, id: "end", step: .automationDisconnect, titleKey: "setup.board.end"),
            permissionRow(id: "location", titleKey: "setup.board.location", ok: locationOK,
                          asked: locationStatus != .notDetermined),
            permissionRow(id: "motion", titleKey: "setup.board.motion", ok: motionOK,
                          asked: motionStatus != .notDetermined),
            liveRow,
            notifyRow,
        ]
    }

    private func automationRow(_ event: IntentLedger.Event, id: String, step: Step, titleKey: String) -> BoardRow {
        let verdict = automationVerdict(event)
        let value: String
        switch verdict {
        case .never: value = L("setup.board.never")
        case .ran(let date): value = stamp(date)
        case .missedDrives: value = L("setup.board.action")
        }
        return BoardRow(id: id, step: step, light: verdict.light, titleKey: titleKey, value: value)
    }

    private func permissionRow(id: String, titleKey: String, ok: Bool, asked: Bool) -> BoardRow {
        BoardRow(id: id, step: .permissions, light: ok ? .ok : .action, titleKey: titleKey,
                 value: ok ? L("setup.board.on") : (asked ? L("setup.board.off") : L("setup.board.ask")))
    }

    private var liveRow: BoardRow {
        if !pro.isPro {
            return BoardRow(id: "live", step: .permissions, light: .unknown,
                            titleKey: "setup.board.live", value: L("setup.board.pro"))
        }
        return BoardRow(id: "live", step: .permissions, light: liveActivitiesEnabled ? .ok : .action,
                        titleKey: "setup.board.live",
                        value: liveActivitiesEnabled ? L("setup.board.on") : L("setup.board.off"))
    }

    private var notifyRow: BoardRow {
        switch notificationStatus {
        case .notDetermined:
            return BoardRow(id: "notify", step: .permissions, light: .unknown,
                            titleKey: "setup.board.notify", value: L("setup.board.notify.unset"))
        case .denied:
            return BoardRow(id: "notify", step: .permissions, light: .action,
                            titleKey: "setup.board.notify", value: L("setup.board.off"))
        default:
            return BoardRow(id: "notify", step: .permissions, light: .ok,
                            titleKey: "setup.board.notify", value: L("setup.board.on"))
        }
    }

    private var board: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("setup.board.title")
                .font(.headline)
                .foregroundStyle(Palette.ink)
            VStack(spacing: 0) {
                ForEach(boardRows) { row in
                    Button {
                        step = row.step
                    } label: {
                        HStack(spacing: 10) {
                            dot(row.light)
                            Text(L(row.titleKey))
                                .font(.subheadline)
                                .foregroundStyle(Palette.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Spacer(minLength: 8)
                            Text(row.value)
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(row.light == .action ? Palette.amber : Palette.inkDim)
                                .multilineTextAlignment(.trailing)
                                .lineLimit(2)
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(Palette.scaleOff)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("setup.check.\(row.id)")
                    if row.id != "notify" {
                        Rectangle().fill(Palette.scaleOff.opacity(0.4)).frame(height: 0.5)
                    }
                }
            }
            .padding(.horizontal, 14)
            .raisedPlate()
            Text("setup.board.hint")
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
        }
    }

    // MARK: Was stattdessen geht (letzter Schritt)

    private var worksPlate: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("setup.limits.works.title")
                .font(.headline)
                .foregroundStyle(Palette.ink)
            ForEach(["setup.limits.works.1", "setup.limits.works.2", "setup.limits.works.3"], id: \.self) { key in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    dot(.ok)
                    Text(L(key))
                        .font(.subheadline)
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .raisedPlate()
    }

    // MARK: Gezielte Hilfe

    @ViewBuilder
    private var fixes: some View {
        switch step {
        case .carplayWidgets:
            // Immer sichtbar: Auch ein aktives Widget kann im Auto fehlen, das meldet iOS nicht.
            fixCard(titleKey: "setup.widgets.fix.title",
                    keys: ["setup.widgets.fix.1", "setup.widgets.fix.2", "setup.widgets.fix.3", "setup.widgets.fix.4"])
        case .automationConnect:
            if automationVerdict(.start).light == .action { automationFix }
        case .automationDisconnect:
            if automationVerdict(.end).light == .action { automationFix }
        default:
            EmptyView()
        }
    }

    private var automationFix: some View {
        fixCard(titleKey: "setup.automation.fix.title",
                keys: ["setup.automation.fix.1", "setup.automation.fix.2", "setup.automation.fix.3"])
    }

    private func fixCard(titleKey: String, keys: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L(titleKey))
                .font(.headline)
                .foregroundStyle(Palette.amber)
            ForEach(Array(keys.enumerated()), id: \.offset) { index, key in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: "\(index + 1)")
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.amber)
                    Text(L(key))
                        .font(.subheadline)
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .raisedPlate()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("setup.fix")
    }

    // MARK: Aktionen

    @ViewBuilder
    private var extraActions: some View {
        switch step {
        case .automationConnect:
            automationActions(event: .start, testKey: "setup.test.start", testID: "setup.test.start")
        case .automationDisconnect:
            automationActions(event: .end, testKey: "setup.test.end", testID: "setup.test.end")
        case .permissions:
            permissionActions
        default:
            EmptyView()
        }
    }

    private func automationActions(event: SoundEvent, testKey: String, testID: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                runTest(event)
            } label: {
                Label(testRunning ? L("setup.test.running") : L(testKey), systemImage: "play.circle")
            }
            .buttonStyle(AmberButtonStyle())
            .disabled(testRunning)
            .accessibilityIdentifier(testID)
            Text("setup.test.note")
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
                .fixedSize(horizontal: false, vertical: true)
            if !testLines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(testLines.enumerated()), id: \.offset) { _, line in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            dot(line.ok ? .ok : .action)
                            Text(line.text)
                                .font(.subheadline)
                                .foregroundStyle(Palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .raisedPlate()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("setup.test.result")
            }
            Button {
                if let url = URL(string: "shortcuts://") { openURL(url) }
            } label: {
                Label("setup.openShortcuts", systemImage: "arrow.up.forward.app")
            }
            .buttonStyle(AmberButtonStyle(filled: false))
            ShareLink(item: L("setup.share.text"), subject: Text("setup.share.subject")) {
                Label("setup.share.button", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(AmberButtonStyle(filled: false))
            .accessibilityIdentifier("setup.share")
        }
    }

    private var permissionActions: some View {
        VStack(spacing: 10) {
            Button {
                Task {
                    await LocationService.shared.requestPermission()
                    refreshStatus()
                }
            } label: {
                Text("setup.permissions.location.ask")
            }
            .buttonStyle(AmberButtonStyle(filled: false))
            .disabled(locationStatus != .notDetermined || LaunchFlags.isAutomation)

            Button {
                Task {
                    await MotionImporter.importRecent()
                    refreshStatus()
                }
            } label: {
                Text("setup.permissions.motion.ask")
            }
            .buttonStyle(AmberButtonStyle(filled: false))
            .disabled(motionStatus != .notDetermined || LaunchFlags.isAutomation || !MotionImporter.isAvailable)

            if locationStatus == .denied || motionStatus == .denied || !liveActivitiesEnabled {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Text("setup.permissions.openSettings")
                }
                .font(.subheadline)
            }
            if notificationStatus == .denied {
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                } label: {
                    Text("parking.reminder.openNotifications")
                }
                .font(.subheadline)
            }
        }
    }

    private func runTest(_ event: SoundEvent) {
        guard !testRunning else { return }
        testRunning = true
        testLines = []
        Task {
            let lines: [TripActions.TestLine]
            if event == .start {
                lines = await TripActions.testStart()
            } else {
                lines = await TripActions.testEnd()
            }
            testLines = lines
            testRunning = false
        }
    }

    // MARK: Fußleiste

    private var footer: some View {
        HStack(spacing: 12) {
            if step != .system {
                Button {
                    if let prev = Step(rawValue: step.rawValue - 1) { step = prev }
                } label: {
                    Text("setup.back")
                }
                .buttonStyle(AmberButtonStyle(filled: false))
                .frame(width: 120)
                .accessibilityIdentifier("setup.back")
            }
            if let next = Step(rawValue: step.rawValue + 1) {
                Button {
                    step = next
                } label: {
                    Text("setup.next")
                }
                .buttonStyle(AmberButtonStyle())
                .accessibilityIdentifier("setup.next")
            } else {
                Button {
                    dismiss()
                    model.ahaMoment()
                } label: {
                    Text("setup.done")
                }
                .buttonStyle(AmberButtonStyle())
                .accessibilityIdentifier("setup.done")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Palette.panel)
    }

    // MARK: Illustrationen (in SwiftUI gezeichnet)

    @ViewBuilder
    private var illustration: some View {
        switch step {
        case .system:
            SystemDialIllustration(major: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
        case .carplayWidgets:
            CarDisplayIllustration()
        case .automationConnect:
            AutomationIllustration(trigger: L("setup.illu.connected"), action: L("intent.start.title"), symbol: "car.fill")
        case .automationDisconnect:
            AutomationIllustration(trigger: L("setup.illu.disconnected"), action: L("intent.end.title"), symbol: "parkingsign")
        case .permissions:
            PermissionIllustration()
        case .limits:
            LimitsIllustration()
        }
    }
}

// MARK: - Illustrationen

/// Rundinstrument mit der iOS-Hauptversion als Zeigerwert (Skala 20…30).
private struct SystemDialIllustration: View {
    let major: Int

    var body: some View {
        ZStack {
            ArcScale(fraction: min(1, max(0, Double(major - 20) / 10)), ticks: 40, majorEvery: 4)
            VStack(spacing: 0) {
                Text(verbatim: "iOS")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.inkDim)
                Text(verbatim: "\(major)")
                    .font(.system(size: 44, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
            }
        }
        .frame(width: 160, height: 160)
        .accessibilityHidden(true)
    }
}

/// Breites Fahrzeug-Display mit Widget-Spalte; ein Feld leuchtet bernsteinfarben.
private struct CarDisplayIllustration: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Palette.panelRaised)
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Palette.scaleOff, lineWidth: 1)
            HStack(spacing: 10) {
                VStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 4).fill(Palette.scaleOff.opacity(0.6))
                            .frame(width: 18, height: 18)
                    }
                }
                VStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Palette.amber, lineWidth: 2)
                        .overlay(
                            Text(verbatim: "12:40")
                                .font(.system(size: 18, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Palette.ink))
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Palette.panel)
                        .overlay(Image(systemName: "parkingsign").foregroundStyle(Palette.amberDim))
                }
                .frame(width: 92)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Palette.panel)
                    .overlay(
                        VStack(spacing: 6) {
                            Image(systemName: "map").font(.title2).foregroundStyle(Palette.scaleOff)
                            ScaleTicks(count: 21, majorEvery: 5, lit: 0, height: 6).padding(.horizontal, 20)
                        })
            }
            .padding(12)
        }
        .frame(width: 300, height: 160)
        .accessibilityHidden(true)
    }
}

/// Kurzbefehle-Automation: Auslöser → Aktion, als zwei Blöcke mit Leitung.
private struct AutomationIllustration: View {
    let trigger: String
    let action: String
    let symbol: String

    var body: some View {
        VStack(spacing: 0) {
            block(icon: "antenna.radiowaves.left.and.right", text: trigger, lit: false)
            ZStack {
                Rectangle().fill(Palette.amberDim).frame(width: 1.5, height: 34)
                Image(systemName: "arrowtriangle.down.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.amber)
                    .offset(y: 13)
            }
            block(icon: symbol, text: action, lit: true)
        }
        .accessibilityHidden(true)
    }

    private func block(icon: String, text: String, lit: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(lit ? Palette.panel : Palette.amber)
                .frame(width: 30, height: 30)
                .background(lit ? Palette.amber : Palette.panel, in: RoundedRectangle(cornerRadius: 7))
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: 260)
        .raisedPlate()
    }
}

private struct PermissionIllustration: View {
    var body: some View {
        HStack(spacing: 28) {
            dial(symbol: "location.fill")
            dial(symbol: "figure.walk.motion")
        }
        .accessibilityHidden(true)
    }

    private func dial(symbol: String) -> some View {
        ZStack {
            ArcScale(fraction: 0.6, ticks: 30, majorEvery: 5)
            Image(systemName: symbol)
                .font(.system(size: 30))
                .foregroundStyle(Palette.amber)
        }
        .frame(width: 110, height: 110)
    }
}

/// Was iOS nicht erlaubt: Hintergrundbild und Systemton — durchgestrichen gezeichnet.
private struct LimitsIllustration: View {
    var body: some View {
        HStack(spacing: 34) {
            crossed(symbol: "photo.on.rectangle")
            crossed(symbol: "speaker.wave.2")
        }
        .accessibilityHidden(true)
    }

    private func crossed(symbol: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Palette.scaleOff, lineWidth: 1)
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Palette.inkDim)
            Canvas { ctx, size in
                var p = Path()
                p.move(to: CGPoint(x: 14, y: size.height - 14))
                p.addLine(to: CGPoint(x: size.width - 14, y: 14))
                ctx.stroke(p, with: .color(Palette.amber), lineWidth: 2)
            }
        }
        .frame(width: 110, height: 110)
    }
}
