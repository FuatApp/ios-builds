import SwiftUI
import PhotosUI

/// Widget-Einstellungen: Fotos, Uhr, Countdown, Töne, Live Activity.
struct WidgetSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pro: ProStore
    let focus: WidgetFocus?

    @State private var picked: [PhotosPickerItem] = []
    @State private var isImporting = false
    @State private var countdownTitle = ""
    @State private var countdownDate = Date()

    private let rotationChoices = [15, 30, 60, 180]

    var body: some View {
        ScreenFrame(id: "screen.widgets") {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        photos.id(WidgetFocus.photo)
                        clock.id(WidgetFocus.clock)
                        countdown.id(WidgetFocus.countdown)
                        sounds.id(WidgetFocus.sounds)
                        liveActivity
                    }
                    .padding(20)
                }
                .onAppear {
                    if let focus {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            withAnimation { proxy.scrollTo(focus, anchor: .top) }
                        }
                    }
                }
            }
        }
        .navigationTitle(Text("widgets.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            countdownTitle = model.countdown?.title ?? ""
            countdownDate = model.countdown?.date ?? Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            isImporting = true
            Task {
                await model.addPhotos(items)
                picked = []
                isImporting = false
            }
        }
    }

    // MARK: Fotos

    private var photos: some View {
        InstrumentSection(title: L("widgets.photos")) {
            Text(LF("widgets.photos.count", model.photoFiles.count, model.photoLimit))
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(Palette.inkDim)
            if !model.photoFiles.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(model.photoFiles, id: \.self) { name in
                            thumbnail(name)
                        }
                    }
                }
            }
            let remaining = max(0, model.photoLimit - model.photoFiles.count)
            PhotosPicker(selection: $picked, maxSelectionCount: max(1, remaining), matching: .images) {
                Label(isImporting ? L("widgets.photos.importing") : L("widgets.photos.add"),
                      systemImage: "plus")
            }
            .buttonStyle(AmberButtonStyle(filled: false))
            .disabled(remaining == 0 || isImporting)
            .accessibilityIdentifier("widgets.photos.add")
            if remaining == 0 {
                Text(pro.isPro ? L("widgets.photos.full") : L("widgets.photos.freeLimit"))
                    .font(.caption)
                    .foregroundStyle(Palette.inkDim)
            }
            if pro.isPro {
                Picker(L("widgets.photos.rotation"), selection: model.binding(\.photoRotationMinutes)) {
                    ForEach(rotationChoices, id: \.self) { minutes in
                        Text(Fmt.duration(TimeInterval(minutes * 60))).tag(minutes)
                    }
                }
                .pickerStyle(.segmented)
            } else {
                proHint(L("widgets.photos.rotation.pro"))
            }
        }
    }

    private func thumbnail(_ name: String) -> some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let image = PhotoLibrary.image(name) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Palette.panelRaised
                }
            }
            .frame(width: 84, height: 84)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            Button {
                model.removePhoto(name)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 24, height: 24)
                    .background(Palette.panel, in: Circle())
            }
            .padding(4)
            .accessibilityLabel(Text("widgets.photos.remove"))
        }
    }

    // MARK: Uhr

    private var clock: some View {
        InstrumentSection(title: L("widgets.clock")) {
            Picker(L("widgets.clock"), selection: model.binding(\.clockStyle)) {
                Text("widgets.clock.system").tag(ClockStyle.system)
                Text("widgets.clock.h24").tag(ClockStyle.h24)
                Text("widgets.clock.h12").tag(ClockStyle.h12)
            }
            .pickerStyle(.segmented)
            Text(Fmt.clock(model.now, style: model.settings.clockStyle))
                .font(.system(size: 28, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
        }
    }

    // MARK: Countdown

    private var countdown: some View {
        InstrumentSection(title: L("widgets.countdown")) {
            TextField(L("widgets.countdown.placeholder"), text: $countdownTitle)
                .textFieldStyle(.plain)
                .padding(12)
                .raisedPlate()
                .foregroundStyle(Palette.ink)
            DatePicker(L("widgets.countdown.date"), selection: $countdownDate, displayedComponents: .date)
                .foregroundStyle(Palette.ink)
            HStack(spacing: 12) {
                Button {
                    let title = countdownTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    model.setCountdown(Countdown(title: title.isEmpty ? L("widgets.countdown.defaultTitle") : title,
                                                 date: countdownDate))
                } label: {
                    Text("widgets.countdown.save")
                }
                .buttonStyle(AmberButtonStyle())
                if model.countdown != nil {
                    Button {
                        model.setCountdown(nil)
                        countdownTitle = ""
                    } label: {
                        Text("widgets.countdown.clear")
                    }
                    .buttonStyle(AmberButtonStyle(filled: false))
                }
            }
            if let current = model.countdown {
                Text(LF("widgets.countdown.current", current.title, current.daysLeft(from: model.now)))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Palette.inkDim)
            }
            if !pro.isPro { proHint(L("widgets.countdown.pro")) }
        }
    }

    // MARK: Töne

    private var sounds: some View {
        InstrumentSection(title: L("widgets.sounds")) {
            Toggle(L("widgets.sounds.greeting"), isOn: model.binding(\.greetingSoundOn))
                .foregroundStyle(Palette.ink)
            Toggle(L("widgets.sounds.arrival"), isOn: model.binding(\.arrivalSoundOn))
                .foregroundStyle(Palette.ink)
            VStack(spacing: 8) {
                ForEach(SoundSet.allCases, id: \.self) { set in
                    soundRow(set)
                }
            }
            Text("widgets.sounds.note")
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
            Button { model.path.append(.sounds) } label: { Text("sounds.open") }
                .buttonStyle(AmberButtonStyle(filled: false))
                .accessibilityIdentifier("widgets.sounds.open")
        }
    }

    private func soundRow(_ set: SoundSet) -> some View {
        let available = set.isFree || pro.isPro
        let selected = model.settings.soundSet == set
        return HStack(spacing: 12) {
            Button {
                if available {
                    model.update { $0.soundSet = set }
                } else {
                    model.showPaywall = true
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                        .foregroundStyle(selected ? Palette.amber : Palette.scaleOff)
                    Text(L("sound.\(set.rawValue)"))
                        .foregroundStyle(available ? Palette.ink : Palette.inkDim)
                    if !available { ProBadge() }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            Button {
                SoundPlayer.shared.preview(set.greetingFile)
            } label: {
                Image(systemName: "play.fill")
                    .foregroundStyle(Palette.amber)
                    .frame(width: 36, height: 36)
                    .overlay(Circle().strokeBorder(Palette.amberDim, lineWidth: 1))
            }
            .accessibilityLabel(Text(LF("widgets.sounds.preview", L("sound.\(set.rawValue)"))))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .raisedPlate()
    }

    // MARK: Live Activity

    private var liveActivity: some View {
        InstrumentSection(title: L("widgets.live")) {
            if pro.isPro {
                Toggle(L("widgets.live.toggle"), isOn: model.binding(\.liveActivityOn))
                    .foregroundStyle(Palette.ink)
            } else {
                proHint(L("widgets.live.pro"))
            }
            Text("widgets.live.note")
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
        }
    }

    private func proHint(_ text: String) -> some View {
        Button {
            model.showPaywall = true
        } label: {
            HStack(spacing: 10) {
                ProBadge()
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkDim)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Palette.scaleOff)
            }
        }
        .buttonStyle(.plain)
    }
}
