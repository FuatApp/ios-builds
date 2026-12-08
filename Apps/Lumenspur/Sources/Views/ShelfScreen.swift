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
                            ShelfThumb(url: bench.archive.thumbURL(entry.id))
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
    @State private var image: UIImage?

    var body: some View {
        Color.black
            .aspectRatio(0.75, contentMode: .fit)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .task(id: url) { image = UIImage(contentsOfFile: url.path) }
    }
}

/// Einzelbild aus der Galerie: Teilen, nach „Fotos“ sichern, löschen.
struct ShelfDetail: View {
    let entry: ArchivedExposure
    @Environment(Workbench.self) private var bench
    @Environment(\.dismiss) private var dismiss
    @State private var outcome: String?
    @State private var sharing: SharedFile?

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if let image = UIImage(contentsOfFile: bench.archive.pictureURL(entry.id).path) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Text(verbatim: "\(entry.created.formatted(date: .abbreviated, time: .shortened)) · \(ClockText.span(entry.seconds))")
                    .font(Look.readout(12)).foregroundStyle(Look.ash)
                HStack(spacing: 10) {
                    Button {
                        Task {
                            let result = await bench.courier.deliver(bench.archive.pictureURL(entry.id), kind: .still)
                            switch result {
                            case .success: outcome = "develop.saved"
                            case .failure(let snag): outcome = DevelopScreen.snagKey(snag)
                            }
                        }
                    } label: { Label("develop.save", systemImage: "square.and.arrow.down") }
                        .buttonStyle(GlowPressStyle())
                    Button { sharing = SharedFile(url: bench.archive.pictureURL(entry.id)) } label: {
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
