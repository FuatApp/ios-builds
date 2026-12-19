import SwiftUI
import SwiftData
import StudioKit

/// Tab 1 — das Zuhause des Charakters: großes JarView, Name + Alter, Live-Countdown,
/// Füttern-Button (öffnet FeedSheet), Kühlschrank-Umzug, Fütterungs-Historie.
/// Mehrere Starter = Pro (ProActionGate am Plus-Button).
struct StarterHomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(SubscriptionManager.self) private var subs
    // `== false` statt `!` — #Predicate-Falle bei Bool-Negation.
    @Query(filter: #Predicate<Starter> { $0.isArchived == false }, sort: \Starter.createdAt)
    private var starters: [Starter]

    @AppStorage("doughy.selectedStarterID") private var selectedIDString = ""
    @AppStorage("doughy.reminders.enabled") private var remindersEnabled = true
    /// IDs bereits gefeierter Meilensteine (komma-getrennt) — Cards erscheinen nur einmal.
    @AppStorage("doughy.milestones.seen") private var seenMilestonesRaw = ""

    @State private var showFeedSheet = false
    @State private var showNewStarter = false
    @State private var showPaywall = false
    @State private var showShareCards = false
    @State private var showCustomize = false
    @State private var presentedMilestone: MilestoneEngine.Milestone?
    @State private var milestoneQueue: [MilestoneEngine.Milestone] = []
    @State private var didRunOpenMilestoneCheck = false
    /// Kurze „isst gerade"-Squash-Animation nach dem Füttern.
    @State private var feedSquash = false

    var body: some View {
        NavigationStack {
            Group {
                if let starter = selectedStarter {
                    content(for: starter)
                } else {
                    emptyState
                }
            }
            .navigationTitle("tab.starter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if starters.count > 1 {
                    ToolbarItem(placement: .topBarLeading) { switcherMenu }
                }
                if selectedStarter != nil {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            showShareCards = true
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityIdentifier("starter.home.share")
                        .accessibilityLabel(Text("share.button"))
                        Button {
                            showCustomize = true
                        } label: {
                            Image(systemName: "paintbrush")
                        }
                        .accessibilityIdentifier("starter.home.customize")
                        .accessibilityLabel(Text("customize.title"))
                        Button {
                            addStarterTapped()
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityIdentifier("starter.home.add")
                        .accessibilityLabel(Text("starter.add"))
                    }
                }
            }
        }
        .sheet(isPresented: $showFeedSheet) {
            if let starter = selectedStarter {
                FeedSheetView(starter: starter) { feeding in
                    apply(feeding: feeding, to: starter)
                }
            }
        }
        .sheet(isPresented: $showNewStarter) {
            NewStarterView { starter in
                selectedIDString = starter.id.uuidString
                syncAfterChange(starter)
            }
        }
        .sheet(isPresented: $showCustomize, onDismiss: {
            // Rhythmus kann sich geändert haben → Erinnerungen/Widget nachziehen.
            if let starter = selectedStarter { syncAfterChange(starter) }
        }) {
            if let starter = selectedStarter {
                CustomizeSheet(starter: starter)
            }
        }
        .sheet(isPresented: $showShareCards) {
            if let starter = selectedStarter {
                ShareCardsSheet(starter: starter)
            }
        }
        .sheet(item: $presentedMilestone, onDismiss: {
            presentNextMilestone()
            // Letzte Meilenstein-Karte zu: echter Erfolgsmoment für die (seltene) Bewertungsbitte.
            if presentedMilestone == nil { OvenCheer.celebrate(.milestone) }
        }) { milestone in
            if let starter = selectedStarter {
                MilestoneCardSheet(milestone: milestone, starter: starter)
            }
        }
        .paywall(isPresented: $showPaywall)
        .task {
            // App-Start: Widget + Erinnerungen mit dem echten Zustand synchronisieren.
            if let starter = selectedStarter {
                WidgetBridge.update(starter: starter)
                // Geburtstage/Alters-Meilensteine feuern auch beim bloßen Öffnen — aber
                // NUR EINMAL pro App-Start: .task feuert bei jedem Tab-Wechsel erneut,
                // und ein spontanes Milestone-Sheet mitten in einem Flow würde Taps
                // schlucken (hat genau so den Smoke-Test gebrochen). Nicht in
                // Screenshot-Läufen (Sheet würde das Home-Motiv verdecken).
                if !didRunOpenMilestoneCheck,
                   !CommandLine.arguments.contains("-uiScreenshots"),
                   !CommandLine.arguments.contains("-uitest") {
                    didRunOpenMilestoneCheck = true
                    checkMilestones(for: starter, agesOnly: true)
                }
            }
            await rescheduleReminders()
        }
    }

    // MARK: - Auswahl

    private var selectedStarter: Starter? {
        if let id = UUID(uuidString: selectedIDString),
           let match = starters.first(where: { $0.id == id }) {
            return match
        }
        return starters.first
    }

    private var switcherMenu: some View {
        Menu {
            ForEach(starters) { starter in
                Button {
                    selectedIDString = starter.id.uuidString
                    WidgetBridge.update(starter: starter)
                } label: {
                    if starter.id == selectedStarter?.id {
                        Label(starter.name, systemImage: "checkmark")
                    } else {
                        Text(starter.name)
                    }
                }
            }
        } label: {
            HStack(spacing: StudioSpacing.xs) {
                Text(selectedStarter?.name ?? "")
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
        }
        .accessibilityIdentifier("starter.home.switcher")
    }

    // MARK: - Inhalt

    private func content(for starter: Starter) -> some View {
        // Minutengenau reicht: Mood/Countdown ändern sich nicht schneller.
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let now = timeline.date
            let mood = starter.mood(now: now)
            let health = starter.healthPercent(now: now)

            ScrollView {
                VStack(spacing: StudioSpacing.lg) {
                    JarView(mood: mood, healthPercent: health,
                            jarStyle: starter.jarStyle, accessory: starter.accessory)
                        .frame(maxWidth: 300)
                        .padding(.top, StudioSpacing.lg)
                        .scaleEffect(x: feedSquash ? 1.08 : 1, y: feedSquash ? 0.9 : 1,
                                     anchor: .bottom)
                        .accessibilityElement()
                        .accessibilityLabel(voiceOverStatus(for: starter, mood: mood, now: now))

                    VStack(spacing: StudioSpacing.xs) {
                        Text(verbatim: "\(starter.name) · \(ageText(for: starter, now: now))")
                            .font(.studioTitle)
                        Text(moodText(mood))
                            .font(.studioBody)
                            .foregroundStyle(.secondary)
                        countdown(for: starter, mood: mood, now: now)
                    }

                    Button {
                        showFeedSheet = true
                    } label: {
                        Label("starter.feed.button", systemImage: "fork.knife")
                    }
                    .buttonStyle(.studio)
                    .accessibilityIdentifier("starter.feed.button")
                    .padding(.horizontal, StudioSpacing.lg)

                    locationPicker(for: starter)
                        .padding(.horizontal, StudioSpacing.lg)

                    feedingHistory(for: starter)
                        .padding(.horizontal, StudioSpacing.lg)
                }
                .padding(.bottom, StudioSpacing.xl)
            }
        }
    }

    private func countdown(for starter: Starter, mood: StarterMood.Mood, now: Date) -> some View {
        let next = starter.nextFeedDate
        let overdue = next <= now
        let relative = RelativeDateTimeFormatter
            .localizedRelative(from: next, relativeTo: now)
        let key = overdue ? "starter.overdue %@" : "starter.nextFeed %@"
        let text = String(format: NSLocalizedString(key, comment: ""), relative)
        return Text(text)
            .font(.studioHeadline)
            .foregroundStyle(overdue && mood != .sleeping ? Color.orange : Color.secondary)
            .accessibilityIdentifier("starter.countdown")
    }

    private func locationPicker(for starter: Starter) -> some View {
        VStack(alignment: .leading, spacing: StudioSpacing.xs) {
            Picker("starter.location.title", selection: Binding(
                get: { starter.location },
                set: { moveStarter(starter, to: $0) }
            )) {
                Text("location.counter").tag(StarterLocation.counter)
                Text("location.fridge").tag(StarterLocation.fridge)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("starter.location.picker")
            Text(starter.location == .fridge
                 ? "starter.location.fridge.footer"
                 : "starter.location.counter.footer")
                .font(.studioCaption)
                .foregroundStyle(.secondary)
        }
    }

    private func feedingHistory(for starter: Starter) -> some View {
        let feedings = starter.feedings.sorted { $0.date > $1.date }.prefix(14)
        return VStack(alignment: .leading, spacing: StudioSpacing.sm) {
            if !feedings.isEmpty {
                Text("starter.history.title")
                    .font(.studioHeadline)
                ForEach(Array(feedings)) { feeding in
                    StudioCard {
                        HStack(spacing: StudioSpacing.sm) {
                            Image(systemName: "fork.knife")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: StudioSpacing.xs) {
                                    Text(verbatim: feeding.ratioText)
                                        .font(.studioBody.weight(.semibold))
                                    Text(flourText(feeding.flourKind))
                                        .font(.studioCaption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(feeding.date.formatted(date: .abbreviated,
                                                            time: .shortened))
                                    .font(.studioCaption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if feeding.riseObserved {
                                Image(systemName: "arrow.up.circle.fill")
                                    .foregroundStyle(.green)
                                    .accessibilityLabel(Text("feed.rise.observed"))
                            }
                        }
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("starter.empty.title", systemImage: "face.dashed")
        } description: {
            Text("starter.empty.subtitle")
        } actions: {
            Button("starter.empty.cta") { showNewStarter = true }
                .buttonStyle(.studio)
                .accessibilityIdentifier("starter.empty.cta")
        }
    }

    // MARK: - Texte

    private func ageText(for starter: Starter, now: Date) -> String {
        StarterAge.localizedDescription(from: starter.createdAt, to: now, calendar: .current)
    }

    private func moodText(_ mood: StarterMood.Mood) -> String {
        // Dynamischer Key → NSLocalizedString (Konvention).
        NSLocalizedString(mood.localizedKey, comment: "")
    }

    private func flourText(_ kind: FlourKind) -> String {
        NSLocalizedString(kind.localizedKey, comment: "")
    }

    /// VoiceOver: „Herbert ist hungrig, Fütterung überfällig seit 3 Stunden."
    private func voiceOverStatus(for starter: Starter, mood: StarterMood.Mood,
                                 now: Date) -> String {
        let moodPart = String(format: NSLocalizedString("a11y.mood %@ %@", comment: ""),
                              starter.name, moodText(mood))
        let next = starter.nextFeedDate
        let relative = RelativeDateTimeFormatter.localizedRelative(from: next, relativeTo: now)
        let key = next <= now ? "starter.overdue %@" : "starter.nextFeed %@"
        let feedPart = String(format: NSLocalizedString(key, comment: ""), relative)
        return "\(moodPart). \(feedPart)."
    }

    // MARK: - Aktionen

    private func addStarterTapped() {
        if FreeLimit.blocksNewStarter(activeStarterCount: starters.count), !subs.isPro {
            showPaywall = true
        } else {
            showNewStarter = true
        }
    }

    private func moveStarter(_ starter: Starter, to location: StarterLocation) {
        guard starter.location != location else { return }
        withAnimation(.spring(response: 0.6, dampingFraction: 0.75)) {
            starter.location = location
            starter.feedIntervalHours = starter.preferredIntervalHours(for: location)
        }
        Haptics.selection()
        syncAfterChange(starter)
    }

    private func apply(feeding: Feeding, to starter: Starter) {
        context.insert(feeding)
        feeding.starter = starter
        starter.lastFedAt = feeding.date
        try? context.save()

        Haptics.success()
        // Das Glas „isst": kurzer Squash, Füllstand steigt über den Health-Wert.
        withAnimation(.spring(response: 0.25, dampingFraction: 0.55)) { feedSquash = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { feedSquash = false }
        }

        syncAfterChange(starter)
        checkMilestones(for: starter)
    }

    private func syncAfterChange(_ starter: Starter) {
        WidgetBridge.update(starter: selectedStarter ?? starter)
        // Berechtigung höflich nach dem ersten echten Nutzwert anfragen — aber nie in
        // UI-Tests/Screenshot-Läufen (System-Dialog würde den Ablauf blockieren).
        let args = CommandLine.arguments
        let mayAskPermission = !args.contains("-uitest") && !args.contains("-uiScreenshots")
        Task {
            if remindersEnabled, mayAskPermission {
                _ = await NotificationManager.requestAuthorization()
            }
            await rescheduleReminders()
        }
    }

    private func rescheduleReminders() async {
        let payload = starters.map {
            (id: $0.id, name: $0.name, lastFedAt: $0.lastFedAt,
             intervalHours: $0.feedIntervalHours)
        }
        await FeedReminderScheduler.rescheduleAll(starters: payload,
                                                  enabled: remindersEnabled)
    }

    /// `agesOnly` (App-Öffnen): nur Geburtstage/Alter feiern — und auch nur diese als
    /// gesehen markieren, damit Zähl-Meilensteine (Fütterungen/Brote/Streak) nicht stumm
    /// verloren gehen; die feiern beim nächsten Füttern.
    private func checkMilestones(for starter: Starter, agesOnly: Bool = false) {
        #if DOUGHY_MARKETING
        // Reel-Aufnahme: kein Meilenstein-Sheet über dem Glas (nur Marketing-Konfiguration).
        if MarketingMode.suppressesMilestones { return }
        #endif
        var achieved = MilestoneEngine.milestones(
            birthday: starter.createdAt,
            feedingDates: starter.feedings.map(\.date),
            bakeDates: starter.bakes.map(\.date),
            intervalHours: starter.feedIntervalHours,
            now: .now,
            calendar: .current)
        if agesOnly { achieved = achieved.filter { $0.id.hasPrefix("age.") } }
        var seen = Set(seenMilestonesRaw.split(separator: ",").map(String.init))
        let fresh = achieved.filter { !seen.contains($0.id) }
        for milestone in achieved { seen.insert(milestone.id) }
        seenMilestonesRaw = seen.sorted().joined(separator: ",")

        if !fresh.isEmpty {
            // Alle neuen Meilensteine feiern — nacheinander, keiner geht verloren.
            milestoneQueue.append(contentsOf: fresh)
            // Die Bewertungsbitte kommt erst nach dem Schließen der letzten Karte (OvenCheer).
            presentNextMilestone()
        }
    }

    private func presentNextMilestone() {
        guard presentedMilestone == nil, !milestoneQueue.isEmpty else { return }
        presentedMilestone = milestoneQueue.removeFirst()
    }
}

extension RelativeDateTimeFormatter {
    /// „in 5 Stunden" / „vor 3 Stunden" — automatisch DE/EN lokalisiert.
    static func localizedRelative(from date: Date, relativeTo now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }
}

// MARK: - FeedSheet

/// Fütterungs-Formular: Verhältnis-Stepper 1:x:x, Mehlsorte, „hat sich verdoppelt", Notiz.
struct FeedSheetView: View {
    let starter: Starter
    let onSave: (Feeding) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var ratioStarter = 1
    @State private var ratioFlour = 5
    @State private var ratioWater = 5
    @State private var flourKind: FlourKind
    @State private var riseObserved = false
    @State private var note = ""

    enum CalcMode: Hashable { case target, available }
    @State private var calcMode: CalcMode = .target
    @State private var calcGrams = 150

    private var calcAmounts: FeedCalculator.Amounts? {
        switch calcMode {
        case .target:
            return FeedCalculator.forTargetTotal(ratioStarter: ratioStarter,
                                                 ratioFlour: ratioFlour,
                                                 ratioWater: ratioWater,
                                                 targetTotal: calcGrams)
        case .available:
            return FeedCalculator.forAvailableStarter(ratioStarter: ratioStarter,
                                                      ratioFlour: ratioFlour,
                                                      ratioWater: ratioWater,
                                                      availableStarter: calcGrams)
        }
    }

    init(starter: Starter, onSave: @escaping (Feeding) -> Void) {
        self.starter = starter
        self.onSave = onSave
        _flourKind = State(initialValue: starter.flourKind)
        // Letztes Verhältnis vorschlagen — Füttern in 3 Sekunden.
        if let last = starter.feedings.sorted(by: { $0.date > $1.date }).first {
            _ratioStarter = State(initialValue: last.ratioStarter)
            _ratioFlour = State(initialValue: last.ratioFlour)
            _ratioWater = State(initialValue: last.ratioWater)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("feed.form.ratio") {
                        Text(verbatim: "\(ratioStarter):\(ratioFlour):\(ratioWater)")
                            .font(.studioHeadline)
                    }
                    Stepper(value: $ratioStarter, in: 1...10) {
                        LabeledContent("feed.form.ratioStarter", value: "\(ratioStarter)")
                    }
                    .accessibilityIdentifier("feed.form.ratioStarter")
                    Stepper(value: $ratioFlour, in: 1...20) {
                        LabeledContent("feed.form.ratioFlour", value: "\(ratioFlour)")
                    }
                    .accessibilityIdentifier("feed.form.ratioFlour")
                    Stepper(value: $ratioWater, in: 1...20) {
                        LabeledContent("feed.form.ratioWater", value: "\(ratioWater)")
                    }
                    .accessibilityIdentifier("feed.form.ratioWater")
                } header: {
                    Text("feed.form.section.ratio")
                } footer: {
                    Text("feed.form.ratio.footer")
                }

                Section {
                    Picker("feed.calc.mode", selection: $calcMode) {
                        Text("feed.calc.mode.target").tag(CalcMode.target)
                        Text("feed.calc.mode.available").tag(CalcMode.available)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("feed.calc.mode")
                    Stepper(value: $calcGrams, in: 20...2000, step: 10) {
                        LabeledContent("feed.calc.grams", value: "\(calcGrams) g")
                    }
                    .accessibilityIdentifier("feed.calc.grams")
                    if let amounts = calcAmounts {
                        LabeledContent("feed.calc.keep", value: "\(amounts.keepStarter) g")
                        LabeledContent("feed.calc.flour", value: "\(amounts.flour) g")
                        LabeledContent("feed.calc.water", value: "\(amounts.water) g")
                        if calcMode == .available {
                            LabeledContent("feed.calc.total", value: "\(amounts.total) g")
                                .font(.studioHeadline)
                        }
                    }
                } header: {
                    Text("feed.calc.section")
                } footer: {
                    Text("feed.calc.footer")
                }

                Section {
                    Picker("feed.form.flour", selection: $flourKind) {
                        ForEach(FlourKind.allCases, id: \.self) { kind in
                            Text(LocalizedStringKey(kind.localizedKey)).tag(kind)
                        }
                    }
                    Toggle("feed.form.rise", isOn: $riseObserved)
                        .accessibilityIdentifier("feed.form.rise")
                    TextField("feed.form.note", text: $note, axis: .vertical)
                        .lineLimit(1...3)
                        .accessibilityIdentifier("feed.form.note")
                } footer: {
                    Text("feed.form.rise.footer")
                }
            }
            .navigationTitle("feed.form.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") {
                        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(Feeding(date: .now,
                                       ratioStarter: ratioStarter,
                                       ratioFlour: ratioFlour,
                                       ratioWater: ratioWater,
                                       flourKind: flourKind,
                                       note: trimmed.isEmpty ? nil : trimmed,
                                       riseObserved: riseObserved))
                        dismiss()
                    }
                    .accessibilityIdentifier("feed.form.save")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Milestone-Card

extension MilestoneEngine.Milestone {
    /// Fertiger, lokalisierter Titel („50. Fütterung", „Herbert wird 2").
    func localizedTitle() -> String {
        if titleValue > 0 {
            return String(format: NSLocalizedString(titleKey, comment: ""), titleValue)
        }
        return NSLocalizedString(titleKey, comment: "")
    }
}

/// Feier-Sheet für einen frisch erreichten Meilenstein — mit Share-Option (Pro-Design).
struct MilestoneCardSheet: View {
    let milestone: MilestoneEngine.Milestone
    let starter: Starter

    @Environment(\.dismiss) private var dismiss
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.appConfig) private var config
    @State private var showPaywall = false
    @State private var shareImage: Image?

    var body: some View {
        NavigationStack {
            VStack(spacing: StudioSpacing.lg) {
                Spacer()
                Image(systemName: milestone.symbol)
                    .font(.system(size: 64))
                    .foregroundStyle(config.accent)
                    .symbolRenderingMode(.hierarchical)
                Text(milestone.localizedTitle())
                    .font(.studioLargeTitle)
                    .multilineTextAlignment(.center)
                Text("milestone.card.subtitle \(starter.name)")
                    .font(.studioBody)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
                if let shareImage {
                    ShareLink(item: shareImage,
                              preview: SharePreview(milestone.localizedTitle(),
                                                    image: shareImage)) {
                        Label("share.button", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.studio)
                } else {
                    Button {
                        showPaywall = true
                    } label: {
                        Label("share.milestone.pro", systemImage: "sparkles")
                    }
                    .buttonStyle(.studioSecondary)
                }
                Button("common.ok") { dismiss() }
                    .buttonStyle(.studio)
            }
            .padding(StudioSpacing.lg)
        }
        .paywall(isPresented: $showPaywall)
        .task { renderIfAllowed() }
        .onChange(of: subs.isPro) { renderIfAllowed() }
        .presentationDetents([.large])
    }

    /// Meilenstein-Design ist Pro (Geburtstags-Card ist das freie Design).
    private func renderIfAllowed() {
        guard subs.isPro else { return }
        let card = MilestoneShareCard(starter: starter,
                                      title: milestone.localizedTitle(),
                                      symbol: milestone.symbol)
            .appConfig(config)
        if let ui = ShareCardRenderer.image(from: card) {
            shareImage = Image(uiImage: ui)
        }
    }
}

// MARK: - Customize (Kosmetik, teils Pro)

/// Glas-Optik + Accessoires. `classic`/`none` sind frei, alles andere Pro
/// („Jar outfits & accessories").
struct CustomizeSheet: View {
    let starter: Starter

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(SubscriptionManager.self) private var subs
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("customize.rhythm.counter", selection: counterInterval) {
                        Text("customize.rhythm.h12").tag(12)
                        Text("customize.rhythm.h24").tag(24)
                        Text("customize.rhythm.h48").tag(48)
                    }
                    .accessibilityIdentifier("customize.rhythm.counter")
                    Picker("customize.rhythm.fridge", selection: fridgeInterval) {
                        Text("customize.rhythm.d3").tag(72)
                        Text("customize.rhythm.d5").tag(120)
                        Text("customize.rhythm.d7").tag(168)
                        Text("customize.rhythm.d10").tag(240)
                    }
                    .accessibilityIdentifier("customize.rhythm.fridge")
                } header: {
                    Text("customize.section.rhythm")
                } footer: {
                    Text("customize.rhythm.footer")
                }
                Section("customize.section.jar") {
                    ForEach(JarStyle.allCases, id: \.self) { style in
                        row(titleKey: style.localizedKey,
                            isSelected: starter.jarStyle == style,
                            isLocked: style.isPro && !subs.isPro) {
                            select(style: style)
                        }
                    }
                }
                Section("customize.section.accessory") {
                    ForEach(Accessory.allCases, id: \.self) { accessory in
                        row(titleKey: accessory.localizedKey,
                            isSelected: starter.accessory == accessory,
                            isLocked: accessory.isPro && !subs.isPro) {
                            select(accessory: accessory)
                        }
                    }
                }
                Section {
                    JarView(mood: .content, healthPercent: 80,
                            jarStyle: starter.jarStyle, accessory: starter.accessory,
                            isAnimated: false)
                        .frame(maxWidth: 180)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, StudioSpacing.sm)
                } header: {
                    Text("customize.preview")
                }
            }
            .navigationTitle("customize.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.ok") { dismiss() }
                }
            }
        }
        .paywall(isPresented: $showPaywall)
    }

    private var counterInterval: Binding<Int> {
        Binding(get: { starter.preferredIntervalHours(for: .counter) },
                set: { hours in
                    starter.setCustomInterval(hours, for: .counter)
                    try? context.save()
                    Haptics.selection()
                    WidgetBridge.update(starter: starter)
                })
    }

    private var fridgeInterval: Binding<Int> {
        Binding(get: { starter.preferredIntervalHours(for: .fridge) },
                set: { hours in
                    starter.setCustomInterval(hours, for: .fridge)
                    try? context.save()
                    Haptics.selection()
                    WidgetBridge.update(starter: starter)
                })
    }

    private func row(titleKey: String, isSelected: Bool, isLocked: Bool,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(LocalizedStringKey(titleKey))
                    .foregroundStyle(.primary)
                Spacer()
                if isLocked {
                    Image(systemName: "lock.fill").foregroundStyle(.secondary)
                } else if isSelected {
                    Image(systemName: "checkmark").foregroundStyle(.tint)
                }
            }
        }
    }

    private func select(style: JarStyle) {
        if style.isPro, !subs.isPro {
            showPaywall = true
            return
        }
        starter.jarStyle = style
        try? context.save()
        Haptics.selection()
        WidgetBridge.update(starter: starter)
    }

    private func select(accessory: Accessory) {
        if accessory.isPro, !subs.isPro {
            showPaywall = true
            return
        }
        starter.accessory = accessory
        try? context.save()
        Haptics.selection()
    }
}
