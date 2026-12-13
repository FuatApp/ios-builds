import LumenCore
import SwiftUI

/// Galerie: alle Belichtungen der App, lokal auf dem Gerät. Banner nur hier und in den Einstellungen.
struct ShelfScreen: View {
    @Environment(Workbench.self) private var bench
    @State private var opened: ArchivedExposure?

    private let columns = [GridItem(.adaptive(minimum: 104, maximum: 200), spacing: 6)]

    var body: some View {
        VStack(spacing: 0) {
            if bench.archive.items.isEmpty {
                ContentUnavailableView {
                    Label("shelf.empty.title", systemImage: "photo.on.rectangle")
                } description: {
                    Text("shelf.empty.body")
                }
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(bench.archive.items) { entry in
                            ShelfThumb(url: bench.archive.thumbURL(entry.id), hasClip: bench.archive.clipURL(entry.id) != nil)
                                .onTapGesture { opened = entry }
                                .accessibilityIdentifier("shelf.item")
                        }
                    }
                    .padding(6)
                }
            }
            LanternSlot(spot: .shelf)
        }
        .background(Look.night.ignoresSafeArea())
        .navigationTitle(Text("shelf.title"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $opened) { entry in ShelfDetail(entry: entry).environment(bench) }
        .accessibilityIdentifier("shelf.root")
    }
}

/// Vorschaubild, von der Platte geladen.
struct ShelfThumb: View {
    let url: URL
    var hasClip = false
    @State private var image: UIImage?

    var body: some View {
        Color.black
            .aspectRatio(0.75, contentMode: .fit)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .overlay(alignment: .bottomTrailing) {
                if hasClip {
                    Image(systemName: "play.circle.fill").font(.title3).foregroundStyle(Look.paper)
                        .shadow(color: .black, radius: 3).padding(6).accessibilityHidden(true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .task(id: url) { image = UIImage(contentsOfFile: url.path) }
    }
}

/// Einzelbild aus der Galerie, auf Wunsch mit seinem Clip: Teilen, nach „Fotos“ sichern, löschen.
struct ShelfDetail: View {
    let entry: ArchivedExposure
    @Environment(Workbench.self) private var bench
    @Environment(\.dismiss) private var dismiss
    @State private var outcome: String?
    @State private var sharing: SharedFile?
    @State private var facet = DevelopSession.Facet.photo

    /// Was gerade gezeigt, geteilt und gesichert wird.
    private var clip: URL? { facet == .clip ? bench.archive.clipURL(entry.id) : nil }
    private var shownFile: URL { clip ?? bench.archive.pictureURL(entry.id) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if bench.archive.clipURL(entry.id) != nil {
                    FacetSwitch(facet: $facet).onChange(of: facet) { _, _ in outcome = nil }
                }
                if let clip {
                    LoopingReel(url: clip, poster: nil).aspectRatio(9.0 / 16, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else if let image = UIImage(contentsOfFile: bench.archive.pictureURL(entry.id).path) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Text(verbatim: "\(entry.created.formatted(date: .abbreviated, time: .shortened)) · \(ClockText.span(entry.seconds))")
                    .font(Look.readout(12)).foregroundStyle(Look.ash)
                HStack(spacing: 10) {
                    Button {
                        Task {
                            let result = await bench.courier.deliver(shownFile, kind: clip == nil ? .still : .movie)
                            switch result {
                            case .success: outcome = "develop.saved"
                            case .failure(let snag): outcome = DevelopScreen.snagKey(snag)
                            }
                        }
                    } label: { Label("develop.save", systemImage: "square.and.arrow.down") }
                        .buttonStyle(GlowPressStyle())
                    Button { sharing = SharedFile(url: shownFile) } label: {
                        Label("develop.share", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(HairlinePressStyle())
                }
                if let outcome {
                    Text(LocalizedStringKey(outcome)).font(Look.caption).foregroundStyle(Look.ash)
                }
                Button(role: .destructive) {
                    bench.archive.remove(entry)
                    dismiss()
                } label: { Label("shelf.delete", systemImage: "trash") }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Look.night.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Text("develop.done") }
                }
            }
        }
        .sheet(item: $sharing) { file in HandOffSheet(items: [file.url]) }
    }
}
