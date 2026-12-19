import SwiftUI
import UniformTypeIdentifiers

/// Töne: Zuordnung zu Fahrtbeginn/Fahrtende und eigene Audiodateien (Pro).
/// Import, Zuschnitt und Abspielen laufen abseits des Main-Threads (`CustomSoundFiles`, `SoundPlayer`).
struct SoundsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pro: ProStore

    @State private var showImporter = false
    @State private var isWorking = false
    @State private var trimming: CustomSoundFiles.Prepared?
    @State private var errorKey: String?

    var body: some View {
        ScreenFrame(id: "screen.sounds") {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    InstrumentSection(title: L("sounds.assign")) {
                        assignmentRow(.start, titleKey: "sounds.event.start", toggle: model.binding(\.greetingSoundOn))
                        assignmentRow(.end, titleKey: "sounds.event.end", toggle: model.binding(\.arrivalSoundOn))
                    }
                    InstrumentSection(title: L("sounds.custom")) {
                        customList
                        importButton
                        Text("sounds.note")
                            .font(.caption)
                            .foregroundStyle(Palette.inkDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle(Text("sounds.title"))
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [UTType.audio]) { result in
            handlePicked(result)
        }
        .sheet(item: $trimming) { prepared in
            SoundTrimSheet(prepared: prepared,
                           onSave: { selection in
                               trimming = nil
                               save(prepared, selection: selection)
                           },
                           onCancel: {
                               trimming = nil
                               Task.detached(priority: .utility) { CustomSoundFiles.discard(prepared) }
                           })
                .preferredColorScheme(.dark)
                .tint(Palette.amber)
        }
        .alert(L("sounds.error.title"),
               isPresented: Binding(get: { errorKey != nil }, set: { if !$0 { errorKey = nil } })) {
            Button("common.ok") { errorKey = nil }
        } message: {
            Text(L(errorKey ?? "sounds.error.unreadable"))
        }
    }

    // MARK: Zuordnung

    private func currentName(_ event: SoundEvent) -> String {
        let setName = L("sound.\(model.settings.soundSet.rawValue)")
        switch model.soundAssignment[event] {
        case .none:
            return LF("sounds.choice.default", setName)
        case .some(.set(let set)):
            return L("sound.\(set.rawValue)")
        case .some(.custom(let id)):
            return model.customSounds.first(where: { $0.id == id })?.name ?? LF("sounds.choice.default", setName)
        }
    }

    private func assignmentRow(_ event: SoundEvent, titleKey: String, toggle: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(L(titleKey), isOn: toggle)
                .foregroundStyle(Palette.ink)
            HStack(spacing: 12) {
                Menu {
                    menuItems(event)
                } label: {
                    HStack(spacing: 8) {
                        Text(currentName(event))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption)
                            .foregroundStyle(Palette.amberDim)
                    }
                }
                .accessibilityIdentifier(event == .start ? "sounds.assign.start" : "sounds.assign.end")
                playButton(label: currentName(event)) {
                    SoundPlayer.shared.preview(source: TripActions.soundSource(event, settings: model.settings))
                }
            }
        }
        .padding(12)
        .raisedPlate()
    }

    @ViewBuilder
    private func menuItems(_ event: SoundEvent) -> some View {
        Button(LF("sounds.choice.default", L("sound.\(model.settings.soundSet.rawValue)"))) {
            model.assignSound(nil, to: event)
        }
        ForEach(SoundSet.allCases, id: \.self) { set in
            Button {
                if set.isFree || pro.isPro {
                    model.assignSound(.set(set), to: event)
                } else {
                    model.showPaywall = true
                }
            } label: {
                if set.isFree || pro.isPro {
                    Text(L("sound.\(set.rawValue)"))
                } else {
                    Label(L("sound.\(set.rawValue)"), systemImage: "lock")
                }
            }
        }
        ForEach(model.customSounds) { sound in
            Button {
                if pro.isPro {
                    model.assignSound(.custom(sound.id), to: event)
                } else {
                    model.showPaywall = true
                }
            } label: {
                Text(sound.name)
            }
        }
    }

    // MARK: Eigene Töne

    @ViewBuilder
    private var customList: some View {
        if model.customSounds.isEmpty {
            Text("sounds.custom.empty")
                .font(.subheadline)
                .foregroundStyle(Palette.inkDim)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(LF("sounds.count", model.customSounds.count, CustomSoundFiles.maxCount))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(Palette.inkDim)
            VStack(spacing: 8) {
                ForEach(model.customSounds) { sound in
                    customRow(sound)
                }
            }
        }
    }

    private func customRow(_ sound: CustomSound) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(sound.name)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                Text(SoundTrim.clock(sound.duration))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Palette.inkDim)
            }
            Spacer(minLength: 0)
            playButton(label: sound.name) {
                SoundPlayer.shared.preview(source: .file(sound.fileName))
            }
            Button {
                model.removeCustomSound(sound)
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(Palette.inkDim)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(LF("sounds.delete", sound.name)))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .raisedPlate()
    }

    private func playButton(label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "play.fill")
                .foregroundStyle(Palette.amber)
                .frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(Palette.amberDim, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LF("sounds.preview", label)))
    }

    @ViewBuilder
    private var importButton: some View {
        if pro.isPro {
            Button {
                if model.customSounds.count >= CustomSoundFiles.maxCount {
                    errorKey = CustomSoundError.libraryFull.messageKey
                } else {
                    showImporter = true
                }
            } label: {
                Label(isWorking ? L("sounds.import.working") : L("sounds.import"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(AmberButtonStyle(filled: false))
            .disabled(isWorking)
            .accessibilityIdentifier("sounds.import")
        } else {
            Button {
                model.showPaywall = true
            } label: {
                HStack(spacing: 10) {
                    ProBadge()
                    Text("sounds.import.pro")
                        .font(.subheadline)
                        .foregroundStyle(Palette.inkDim)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.scaleOff)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sounds.import.pro")
        }
    }

    // MARK: Import

    private func handlePicked(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else {
            errorKey = CustomSoundError.unreadable.messageKey
            return
        }
        isWorking = true
        Task {
            do {
                let prepared = try await CustomSoundFiles.prepare(picked: url)
                if prepared.duration > SoundTrim.maxLength {
                    isWorking = false
                    trimming = prepared
                } else {
                    save(prepared, selection: SoundTrim.selection(start: 0, total: prepared.duration))
                }
            } catch {
                isWorking = false
                errorKey = (error as? CustomSoundError ?? .unreadable).messageKey
            }
        }
    }

    private func save(_ prepared: CustomSoundFiles.Prepared, selection: SoundTrim.Selection) {
        isWorking = true
        Task {
            do {
                let sound = try await CustomSoundFiles.commit(prepared, selection: selection)
                model.addCustomSound(sound)
            } catch {
                errorKey = (error as? CustomSoundError ?? .exportFailed).messageKey
            }
            isWorking = false
        }
    }
}

/// Wählt aus einer längeren Datei einen Ausschnitt von höchstens 10 s.
private struct SoundTrimSheet: View {
    let prepared: CustomSoundFiles.Prepared
    let onSave: (SoundTrim.Selection) -> Void
    let onCancel: () -> Void

    @State private var start: TimeInterval = 0

    private var selection: SoundTrim.Selection {
        SoundTrim.selection(start: start, total: prepared.duration)
    }

    var body: some View {
        ScreenFrame(id: "screen.soundTrim") {
            VStack(alignment: .leading, spacing: 24) {
                Text("sounds.trim.title")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(prepared.name)
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkDim)
                    .lineLimit(2)
                VStack(alignment: .leading, spacing: 8) {
                    Text(LF("sounds.trim.range",
                            SoundTrim.clock(selection.start),
                            SoundTrim.clock(selection.start + selection.length)))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(Palette.amber)
                    Slider(value: $start, in: 0...max(1, SoundTrim.latestStart(total: prepared.duration))) {
                        Text("sounds.trim.start")
                    }
                    .accessibilityIdentifier("sounds.trim.slider")
                }
                Button {
                    SoundPlayer.shared.preview(url: prepared.url, start: selection.start, length: selection.length)
                } label: {
                    Label("sounds.trim.preview", systemImage: "play.fill")
                }
                .buttonStyle(AmberButtonStyle(filled: false))
                Spacer(minLength: 0)
                Button { onSave(selection) } label: { Text("sounds.trim.save") }
                    .buttonStyle(AmberButtonStyle())
                    .accessibilityIdentifier("sounds.trim.save")
                Button { onCancel() } label: { Text("sounds.trim.cancel") }
                    .buttonStyle(AmberButtonStyle(filled: false))
            }
            .padding(20)
        }
        .interactiveDismissDisabled()
    }
}
