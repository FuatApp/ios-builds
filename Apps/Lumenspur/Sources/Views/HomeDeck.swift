import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Startbildschirm: Modus wählen (Kacheln mit echten Beispielbildern), Kurz-Anleitung, dann Kamera,
/// Video aus der Mediathek oder das mitgelieferte Beispiel. Funktioniert vollständig ohne Kamera.
struct HomeDeck: View {
    @Environment(Workbench.self) private var bench
    @State private var pickedVideo: PhotosPickerItem?
    @State private var pickerShown = false
    @State private var loadingVideo = false
    @State private var importFailed = false

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(ShotMode.allCases) { mode in
                        ModeTile(mode: mode, selected: bench.selected == mode, locked: !AccessRules.modeOpen(mode, pro: bench.pro),
                                 picture: bench.demos.picture(for: mode))
                            .onTapGesture {
                                withAnimation(.easeOut(duration: 0.15)) { bench.selected = mode }
                            }
                    }
                }
                guideCard(bench.selected)
            }
            .padding(16)
            .frame(maxWidth: Look.columnWidth)
            .frame(maxWidth: .infinity)
        }
        .background(Look.night.ignoresSafeArea())
        .navigationTitle("")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { bench.pages.append(.shelf) } label: { Image(systemName: "photo.stack") }
                    .accessibilityLabel(Text("home.shelf"))
                    .accessibilityIdentifier("home.shelf")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { bench.pages.append(.knobs) } label: { Image(systemName: "slider.horizontal.3") }
                    .accessibilityLabel(Text("home.knobs"))
                    .accessibilityIdentifier("home.knobs")
            }
        }
        .photosPicker(isPresented: $pickerShown, selection: $pickedVideo, matching: .videos,
                      preferredItemEncoding: .current)
        .onChange(of: pickedVideo) { _, item in
            guard let item else { return }
            Task { await bring(item) }
        }
        .alert(Text("home.import.failed"), isPresented: $importFailed) {
            Button("home.ok", role: .cancel) {}
        }
        .accessibilityIdentifier("home.root")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Lumenspur")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(Look.paper)
                .accessibilityIdentifier(bench.demos.finished ? "home.ready" : "home.title")
            Text("home.motto")
                .font(.subheadline)
                .foregroundStyle(Look.ash)
        }
        .padding(.top, 4)
    }

    private func guideCard(_ mode: ShotMode) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: mode.symbol).foregroundStyle(Look.ember)
                Text(LocalizedStringKey(mode.titleKey)).font(Look.heading).foregroundStyle(Look.paper)
                Spacer()
                if !AccessRules.modeOpen(mode, pro: bench.pro) {
                    Text("home.proBadge")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Look.ember, in: Capsule())
                        .foregroundStyle(Look.night)
                }
            }
            ForEach(Array(mode.stepKeys.enumerated()), id: \.offset) { index, key in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: "\(index + 1)")
                        .font(Look.readout(13))
                        .foregroundStyle(Look.ember)
                        .frame(width: 16)
                    Text(LocalizedStringKey(key))
                        .font(.callout)
                        .foregroundStyle(Look.paper.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button { bench.openFinder(mode) } label: {
                Label("home.camera", systemImage: "camera.aperture")
            }
            .buttonStyle(GlowPressStyle())
            .accessibilityIdentifier("home.camera")
            HStack(spacing: 10) {
                Button {
                    if bench.gateImport(mode) { pickerShown = true }
                } label: {
                    Label(LocalizedStringKey(loadingVideo ? "home.import.loading" : "home.import"), systemImage: "film.stack")
                }
                .buttonStyle(HairlinePressStyle())
                .disabled(loadingVideo)
                .accessibilityIdentifier("home.import")
                Button { bench.runSample(mode) } label: {
                    Label("home.sample", systemImage: "play.rectangle")
                }
                .buttonStyle(HairlinePressStyle())
                .accessibilityIdentifier("home.sample")
            }
            if !bench.pro && !bench.knobs.firstImportUsed {
                Text("home.import.firstFree").font(Look.caption).foregroundStyle(Look.ash)
            }
        }
        .insetPanel()
        .accessibilityIdentifier("home.guide")
    }

    /// Video aus der Mediathek als Datei holen (Kopie im Temp-Ordner) und rechnen.
    private func bring(_ item: PhotosPickerItem) async {
        loadingVideo = true
        defer {
            loadingVideo = false
            pickedVideo = nil
        }
        do {
            guard let footage = try await item.loadTransferable(type: ImportedFootage.self) else {
                importFailed = true
                return
            }
            bench.runImport(footage.url, mode: bench.selected)
        } catch {
            importFailed = true
        }
    }
}

/// Kachel eines Modus mit dem Beispielbild aus der eigenen Pipeline.
struct ModeTile: View {
    let mode: ShotMode
    let selected: Bool
    let locked: Bool
    let picture: UIImage?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black
            if let picture {
                Image(uiImage: picture)
                    .resizable()
                    .scaledToFill()
            } else {
                ProgressView().tint(Look.ash).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 6) {
                Text(LocalizedStringKey(mode.titleKey))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if locked {
                    Image(systemName: "lock.fill").font(.caption).foregroundStyle(Look.ember)
                }
            }
            .padding(10)
            .background(Color.black.opacity(0.55))
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(selected ? Look.ember : Look.seam, lineWidth: selected ? 2 : 1))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("tile.\(mode.rawValue)")
    }
}

/// Video aus der Mediathek, als Kopie in einem eigenen Temp-Ordner.
struct ImportedFootage: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { footage in
            SentTransferredFile(footage.url)
        } importing: { received in
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("imports", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let copy = folder.appendingPathComponent("\(UUID().uuidString).\(received.file.pathExtension)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return ImportedFootage(url: copy)
        }
    }
}
