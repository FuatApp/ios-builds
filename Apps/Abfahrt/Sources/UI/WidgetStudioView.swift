import SwiftUI
import PhotosUI
import UIKit

/// Widget-Studio: jedes Widget selbst gestalten, mit Live-Vorschau auf den eigenen Daten.
/// Pro-Optionen lassen sich gratis vollständig ansehen. Gespeichert wird nur, was `DesignGate`
/// erlaubt; bis dahin sagt die Leiste unten ehrlich, dass das Widget beim alten Stand bleibt.
struct WidgetStudioView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pro: ProStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var kind: String
    @State private var draft: WidgetDesign
    @State private var picked: PhotosPickerItem?
    @State private var cropSource: CropSource?
    @State private var isLoadingPhoto = false
    @State private var sweep: Double = 1
    @State private var commitTask: Task<Void, Never>?
    @State private var loaded = false

    private static let previewSide: CGFloat = 176
    private static let thumbSide: CGFloat = 96

    init(kind: String?) {
        let start = kind.flatMap { WidgetKind.all.contains($0) ? $0 : nil } ?? WidgetKind.clock
        _kind = State(initialValue: start)
        _draft = State(initialValue: WidgetDesign.initial(for: start))
    }

    private var isAllowed: Bool { DesignGate.isAllowed(draft, kind: kind, isPro: pro.isPro) }
    private var isPhotoKind: Bool { kind == WidgetKind.photo }
    private var hasSamples: Bool { model.usesSampleContent(kind: kind) }

    var body: some View {
        ScreenFrame(id: "screen.studio") {
            VStack(spacing: 0) {
                preview
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        kindPicker
                        faces
                        accents
                        background
                        if kind == WidgetKind.clock || isPhotoKind { clockSection }
                        cockpitSection
                        Text("studio.note")
                            .font(.caption)
                            .foregroundStyle(Palette.inkDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(20)
                }
            }
        }
        .navigationTitle(Text("studio.title"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isAllowed { gateBar }
        }
        .onAppear {
            if !loaded {
                draft = model.designBook.design(for: kind)
                loaded = true
            }
            runSweep()
        }
        .onDisappear {
            commitTask?.cancel()
            model.saveDesign(draft, kind: kind)
            model.sweepBackgrounds()
            model.studioClosed()
        }
        .onChange(of: draft) { _, _ in scheduleCommit() }
        .onChange(of: pro.isPro) { _, _ in model.saveDesign(draft, kind: kind) }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            isLoadingPhoto = true
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                    guard let data, let raw = UIImage(data: data) else { return nil }
                    return PhotoLibrary.downscale(raw, maxPixel: 1_600)
                }.value
                isLoadingPhoto = false
                picked = nil
                if let image { cropSource = CropSource(image: image) }
            }
        }
        .sheet(item: $cropSource) { source in
            PhotoCropSheet(image: source.image) { cropped in
                if let name = PhotoLibrary.saveBackground(cropped) {
                    change { $0.photoFile = name }
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    // MARK: Speichern

    /// Regler lösen viele Änderungen aus: erst nach einer kurzen Pause schreiben und das Widget neu laden.
    private func scheduleCommit() {
        guard loaded else { return }
        commitTask?.cancel()
        let design = draft
        let target = kind
        commitTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            model.saveDesign(design, kind: target)
        }
    }

    private func change(_ edit: (inout WidgetDesign) -> Void) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            edit(&draft)
        }
    }

    private func select(kind next: String) {
        guard next != kind else { return }
        commitTask?.cancel()
        model.saveDesign(draft, kind: kind)
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            kind = next
            draft = model.designBook.design(for: next)
        }
        runSweep()
    }

    private func runSweep() {
        if reduceMotion || LaunchFlags.isAutomation {
            sweep = 1
            return
        }
        sweep = 0
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.3)) { sweep = 1 }
        }
    }

    // MARK: Vorschau

    private var preview: some View {
        VStack(spacing: 6) {
            tile(design: draft, side: Self.previewSide, sweep: sweep)
                .id(draft.face)
                .transition(.opacity)
                .accessibilityIdentifier("studio.preview")
            if hasSamples {
                Text("studio.sample")
                    .font(.caption2)
                    .foregroundStyle(Palette.inkDim)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(Palette.panel)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Palette.scaleOff.opacity(0.4)).frame(height: 0.5)
        }
    }

    private func tile(design: WidgetDesign, side: CGFloat, sweep: Double = 1) -> some View {
        DesignedTile(kind: kind, design: design,
                     content: model.faceContent(kind: kind, samples: true),
                     photo: model.facePhoto(kind: kind, design: design),
                     side: side,
                     sweep: sweep)
    }

    // MARK: Welches Widget

    private var kindPicker: some View {
        InstrumentSection(title: L("studio.widget")) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(WidgetKind.all, id: \.self) { candidate in
                        kindChip(candidate)
                    }
                }
            }
        }
    }

    private func kindChip(_ candidate: String) -> some View {
        let selected = candidate == kind
        return Button {
            select(kind: candidate)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: WidgetKind.symbol(candidate))
                    .foregroundStyle(selected ? Palette.panel : Palette.amber)
                Text(L(Self.kindTitleKey(candidate)))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(selected ? Palette.panel : Palette.ink)
                    .lineLimit(1)
                if !WidgetKind.free.contains(candidate) && !pro.isPro {
                    Image(systemName: "lock.fill")
                        .font(.caption2)
                        .foregroundStyle(selected ? Palette.panel : Palette.inkDim)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(selected ? Palette.amber : Palette.panelRaised,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("studio.kind.\(candidate)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private static func kindTitleKey(_ kind: String) -> String {
        switch kind {
        case WidgetKind.photo: return "tile.photo"
        case WidgetKind.parking: return "tile.parking"
        case WidgetKind.trips: return "tile.trips"
        case WidgetKind.weather: return "tile.weather"
        case WidgetKind.countdown: return "tile.countdown"
        default: return "tile.clock"
        }
    }

    // MARK: Zifferblatt

    private var faces: some View {
        InstrumentSection(title: L("studio.face")) {
            if isPhotoKind {
                Toggle(isOn: Binding(get: { draft.showsInfoOnPhoto },
                                     set: { value in change { $0.showsInfoOnPhoto = value } })) {
                    HStack(spacing: 8) {
                        Text("studio.photoClock").foregroundStyle(Palette.ink)
                        if !pro.isPro { ProBadge() }
                    }
                }
                .accessibilityIdentifier("studio.photoClock")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.thumbSide), spacing: 10)],
                      alignment: .leading, spacing: 12) {
                ForEach(WidgetFace.allCases, id: \.self) { face in
                    faceButton(face)
                }
            }
            if draft.face == .photoOverlay && draft.photoFile == nil && !isPhotoKind {
                Text("studio.face.photoHint")
                    .font(.caption)
                    .foregroundStyle(Palette.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func faceButton(_ face: WidgetFace) -> some View {
        var candidate = draft
        candidate.face = face
        if isPhotoKind { candidate.showsInfoOnPhoto = true }
        let selected = draft.face == face && (!isPhotoKind || draft.showsInfoOnPhoto)
        let name = L("studio.face.\(face.rawValue)")
        return Button {
            change {
                $0.face = face
                if isPhotoKind { $0.showsInfoOnPhoto = true }
            }
            runSweep()
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                tile(design: candidate, side: Self.thumbSide)
                    .overlay(RoundedRectangle(cornerRadius: Self.thumbSide * 0.14, style: .continuous)
                        .strokeBorder(selected ? Palette.amber : Color.clear, lineWidth: 2))
                HStack(spacing: 4) {
                    Text(verbatim: name)
                        .font(.caption)
                        .foregroundStyle(selected ? Palette.amber : Palette.ink)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if !face.isFree && !pro.isPro {
                        Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Palette.inkDim)
                    }
                }
            }
            .frame(width: Self.thumbSide, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(!face.isFree && !pro.isPro ? Text("studio.a11y.pro") : Text(verbatim: ""))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("studio.face.\(face.rawValue)")
    }

    // MARK: Farbe

    private var accents: some View {
        InstrumentSection(title: L("studio.accent")) {
            HStack(spacing: 12) {
                ForEach(DashAccent.allCases, id: \.self) { accent in
                    swatch(color: accent.color,
                           selected: draft.accent == accent,
                           locked: !accent.isFree && !pro.isPro,
                           id: "studio.accent.\(accent.rawValue)",
                           name: L("studio.accent.\(accent.rawValue)")) {
                        change { $0.accent = accent }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func swatch(color: Color, selected: Bool, locked: Bool, id: String, name: String,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(color)
                Circle().strokeBorder(selected ? Palette.ink : Palette.scaleOff, lineWidth: selected ? 2.5 : 0.8)
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .padding(4)
                        .background(Palette.panel.opacity(0.7), in: Circle())
                }
            }
            .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(locked ? Text("studio.a11y.pro") : Text(verbatim: ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    // MARK: Hintergrund

    private var background: some View {
        InstrumentSection(title: L("studio.background")) {
            if isPhotoKind {
                Text("studio.background.photoWidget")
                    .font(.caption)
                    .foregroundStyle(Palette.inkDim)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(BackgroundTone.allCases, id: \.self) { tone in
                            swatch(color: tone.color,
                                   selected: draft.tone == tone && draft.photoFile == nil,
                                   locked: !tone.isFree && !pro.isPro,
                                   id: "studio.tone.\(tone.rawValue)",
                                   name: L("studio.tone.\(tone.rawValue)")) {
                                change {
                                    $0.tone = tone
                                    $0.photoFile = nil
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                PhotosPicker(selection: $picked, matching: .images) {
                    HStack(spacing: 8) {
                        Label(isLoadingPhoto ? L("studio.background.loading") : L("studio.background.photo"),
                              systemImage: "photo")
                        if !pro.isPro { ProBadge() }
                    }
                }
                .buttonStyle(AmberButtonStyle(filled: false))
                .disabled(isLoadingPhoto)
                .accessibilityIdentifier("studio.background.photo")
            }
            if draft.photoFile != nil || isPhotoKind {
                VStack(alignment: .leading, spacing: 4) {
                    Text(LF("studio.background.dim", Int((draft.dim * 100).rounded())))
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                    Slider(value: $draft.dim, in: 0...WidgetDesign.maxDim)
                        .accessibilityIdentifier("studio.background.dimSlider")
                    Text("studio.background.dim.note")
                        .font(.caption)
                        .foregroundStyle(Palette.inkDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Uhr und Cockpit

    private var clockSection: some View {
        InstrumentSection(title: L("widgets.clock")) {
            Picker(L("widgets.clock"), selection: model.binding(\.clockStyle)) {
                Text("widgets.clock.system").tag(ClockStyle.system)
                Text("widgets.clock.h24").tag(ClockStyle.h24)
                Text("widgets.clock.h12").tag(ClockStyle.h12)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("studio.clockStyle")
        }
    }

    private var cockpitSection: some View {
        InstrumentSection(title: L("studio.cockpit")) {
            Toggle(L("studio.cockpit.toggle"),
                   isOn: Binding(get: { model.designBook.cockpitKinds.contains(kind) },
                                 set: { model.setCockpit(kind: kind, shown: $0) }))
                .foregroundStyle(Palette.ink)
                .accessibilityIdentifier("studio.cockpit.toggle")
        }
    }

    // MARK: Pro-Leiste

    private var gateBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("studio.gate.text")
                .font(.footnote)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.showPaywall = true
            } label: {
                Text("studio.gate.button")
            }
            .buttonStyle(AmberButtonStyle())
            .accessibilityIdentifier("studio.unlock")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Palette.panelRaised)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// MARK: - Zuschnitt

private struct CropSource: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// Quadratischer Zuschnitt: Ziehen und Zoomen; der Regler macht Zoomen ohne zwei Finger möglich.
private struct PhotoCropSheet: View {
    let image: UIImage
    let onDone: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var zoom: CGFloat = 1
    @State private var baseZoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero

    private static let viewport: CGFloat = 300
    private static let maxZoom: CGFloat = 4

    private var pixelSize: CGSize {
        CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
    }

    var body: some View {
        NavigationStack {
            ScreenFrame(id: "screen.studio.crop") {
                VStack(spacing: 18) {
                    cropArea
                    VStack(alignment: .leading, spacing: 4) {
                        Text("studio.crop.zoom")
                            .font(.subheadline)
                            .foregroundStyle(Palette.ink)
                        Slider(value: Binding(get: { zoom },
                                              set: { value in
                                                  zoom = value
                                                  baseZoom = value
                                                  offset = clamp(offset)
                                                  baseOffset = offset
                                              }),
                               in: 1...Self.maxZoom)
                    }
                    .padding(.horizontal, 24)
                    Text("studio.crop.hint")
                        .font(.caption)
                        .foregroundStyle(Palette.inkDim)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Spacer(minLength: 0)
                }
                .padding(.top, 16)
            }
            .navigationTitle(Text("studio.crop.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("studio.crop.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("studio.crop.done") {
                        onDone(render())
                        dismiss()
                    }
                    .accessibilityIdentifier("studio.crop.done")
                }
            }
        }
    }

    private var cropArea: some View {
        let scale = PhotoCrop.baseScale(image: pixelSize, viewport: Self.viewport) * zoom
        return Image(uiImage: image)
            .resizable()
            .frame(width: pixelSize.width * scale, height: pixelSize.height * scale)
            .offset(offset)
            .frame(width: Self.viewport, height: Self.viewport)
            .clipped()
            .contentShape(Rectangle())
            .overlay(Rectangle().strokeBorder(Palette.amber, lineWidth: 1))
            .gesture(
                DragGesture()
                    .onChanged { value in
                        offset = clamp(CGSize(width: baseOffset.width + value.translation.width,
                                              height: baseOffset.height + value.translation.height))
                    }
                    .onEnded { _ in baseOffset = offset }
                    .simultaneously(with: MagnifyGesture()
                        .onChanged { value in
                            zoom = min(Self.maxZoom, max(1, baseZoom * value.magnification))
                            offset = clamp(offset)
                        }
                        .onEnded { _ in
                            baseZoom = zoom
                            baseOffset = offset
                        })
            )
            .accessibilityLabel(Text("studio.crop.title"))
    }

    private func clamp(_ value: CGSize) -> CGSize {
        PhotoCrop.clampedOffset(value, image: pixelSize, viewport: Self.viewport, zoom: zoom)
    }

    private func render() -> UIImage {
        let rect = PhotoCrop.pixelRect(image: pixelSize, viewport: Self.viewport, zoom: zoom, offset: offset)
        guard let cg = image.cgImage?.cropping(to: rect) else { return image }
        let cropped = UIImage(cgImage: cg)
        return PhotoLibrary.downscale(cropped, maxPixel: PhotoCrop.outputPixel)
    }
}
