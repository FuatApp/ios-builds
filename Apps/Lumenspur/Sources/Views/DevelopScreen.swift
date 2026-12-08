import LumenCore
import SwiftUI
import UIKit

/// Ergebnis: Vorher/Nachher (gedrückt halten), Regler für Spur und Schwarzpunkt, Sichern in „Fotos“,
/// Teilen und Entstehungsvideo.
struct DevelopScreen: View {
    let session: DevelopSession
    @Environment(Workbench.self) private var bench
    @Environment(AdLantern.self) private var lantern
    @State private var comparing = false
    @State private var sharing: SharedFile?
    @State private var movieSnag: CourierSnag?
    @State private var movieSaved = false

    var body: some View {
        @Bindable var session = session
        ZStack {
            Look.night.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    header
                    picture
                    if session.hitFreeLimit { limitCard }
                    sliders(gain: $session.gain, black: $session.blackPoint)
                    actions
                    saveFeedback
                    makingOfPanel
                }
                .padding(16)
                .frame(maxWidth: Look.columnWidth)
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(item: $sharing) { file in HandOffSheet(items: [file.url]) }
        .accessibilityIdentifier("develop.root")
    }

    private var header: some View {
        HStack {
            Button { bench.closeDevelop() } label: {
                Label("develop.done", systemImage: "chevron.left")
            }
            .foregroundStyle(Look.paper)
            .accessibilityIdentifier("develop.done")
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(LocalizedStringKey(session.mode.titleKey)).font(.subheadline.weight(.semibold))
                    .foregroundStyle(Look.paper)
                Text(verbatim: "\(ClockText.span(session.seconds)) · \(session.frames)")
                    .font(Look.readout(12)).foregroundStyle(Look.ash)
                    .accessibilityIdentifier("develop.stats")
            }
        }
    }

    private var picture: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            if let shown = (comparing ? session.before : nil) ?? session.picture {
                Image(uiImage: shown).resizable().scaledToFit()
                    .accessibilityIdentifier("develop.picture")
            } else {
                ProgressView().tint(Look.ash).frame(maxWidth: .infinity, minHeight: 300)
            }
            Text(LocalizedStringKey(comparing ? "develop.before" : "develop.after"))
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Color.black.opacity(0.6), in: Capsule())
                .foregroundStyle(Look.paper)
                .padding(10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onLongPressGesture(minimumDuration: 60, maximumDistance: 40, pressing: { comparing = $0 }, perform: {})
        .accessibilityHint(Text("develop.compareHint"))
    }

    private var limitCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("develop.limit.title").font(.headline).foregroundStyle(Look.paper)
            Text("develop.limit.body").font(.callout).foregroundStyle(Look.ash)
                .fixedSize(horizontal: false, vertical: true)
            Button { bench.leaflet = .longerExposure } label: { Text("develop.limit.cta") }
                .buttonStyle(GlowPressStyle())
                .accessibilityIdentifier("develop.limit.cta")
        }
        .insetPanel()
        .accessibilityIdentifier("develop.limit")
    }

    private func sliders(gain: Binding<Float>, black: Binding<Float>) -> some View {
        VStack(spacing: 14) {
            knob(titleKey: "develop.gain", value: gain, range: 0.25 ... 4, readout: String(format: "%.2f×", gain.wrappedValue))
            knob(titleKey: "develop.black", value: black, range: 0 ... 0.5,
                 readout: String(format: "%.0f %%", black.wrappedValue * 100))
        }
        .insetPanel()
    }

    private func knob(titleKey: String, value: Binding<Float>, range: ClosedRange<Float>, readout: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(LocalizedStringKey(titleKey)).font(.subheadline).foregroundStyle(Look.paper)
                Spacer()
                Text(verbatim: readout).font(Look.readout(13)).foregroundStyle(Look.ash)
            }
            Slider(value: value, in: range).tint(Look.ember)
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button {
                Task { await bench.save(session) }
            } label: {
                Label(LocalizedStringKey(session.saveStage == .saved ? "develop.saved" : "develop.save"),
                      systemImage: session.saveStage == .saved ? "checkmark" : "square.and.arrow.down")
            }
            .buttonStyle(GlowPressStyle())
            .disabled(session.saveStage == .working || session.saveStage == .saved)
            .accessibilityIdentifier("develop.save")
            Button {
                Task {
                    await session.prepareShare(heif: false)
                    sharing = session.shareFile.map(SharedFile.init(url:))
                }
            } label: {
                Label("develop.share", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(HairlinePressStyle())
            .frame(maxWidth: 140)
            .accessibilityIdentifier("develop.share")
        }
    }

    @ViewBuilder
    private var saveFeedback: some View {
        if case .failed(let snag) = session.saveStage {
            VStack(alignment: .leading, spacing: 8) {
                Text(LocalizedStringKey(Self.snagKey(snag))).font(.callout).foregroundStyle(Look.paper)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button { Task { await bench.save(session) } } label: { Text("develop.retry") }
                        .buttonStyle(HairlinePressStyle())
                        .accessibilityIdentifier("develop.retry")
                    if snag == .noAccess, let url = URL(string: UIApplication.openSettingsURLString) {
                        Button { UIApplication.shared.open(url) } label: { Text("finder.openSettings") }
                            .buttonStyle(HairlinePressStyle())
                    }
                }
                Text("develop.keptInGallery").font(Look.caption).foregroundStyle(Look.ash)
            }
            .padding(14)
            .background(Look.alarm.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityIdentifier("develop.saveFailed")
        } else if session.saveStage == .saved {
            Text("develop.savedNote").font(Look.caption).foregroundStyle(Look.ash)
                .accessibilityIdentifier("develop.savedNote")
        }
    }

    static func snagKey(_ snag: CourierSnag) -> String {
        switch snag {
        case .noAccess: return "develop.snag.noAccess"
        case .fileMissing: return "develop.snag.fileMissing"
        case .lowSpace: return "develop.snag.lowSpace"
        case .refused: return "develop.snag.refused"
        }
    }

    @ViewBuilder
    private var makingOfPanel: some View {
        if session.hasMakingOf {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("develop.movie.title").font(.headline).foregroundStyle(Look.paper)
                    Spacer()
                    if !bench.pro {
                        Text("home.proBadge").font(.caption.weight(.bold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Look.ember, in: Capsule()).foregroundStyle(Look.night)
                    }
                }
                Text("develop.movie.body").font(.callout).foregroundStyle(Look.ash)
                    .fixedSize(horizontal: false, vertical: true)
                switch session.movieStage {
                case .idle, .failed:
                    Button { Task { await bench.makingOf(session) } } label: {
                        Label("develop.movie.make", systemImage: "film")
                    }
                    .buttonStyle(HairlinePressStyle())
                    .accessibilityIdentifier("develop.movie")
                    if session.movieStage == .failed {
                        Text("develop.movie.failed").font(Look.caption).foregroundStyle(Look.alarm)
                    }
                case .rendering:
                    HStack { ProgressView().tint(Look.ember); Text("develop.movie.rendering").foregroundStyle(Look.ash) }
                case .ready(let url):
                    HStack(spacing: 10) {
                        Button {
                            Task {
                                movieSnag = await session.saveMovie(courier: bench.courier)
                                movieSaved = movieSnag == nil
                            }
                        } label: {
                            Label(LocalizedStringKey(movieSaved ? "develop.saved" : "develop.movie.save"),
                                  systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(GlowPressStyle())
                        .disabled(movieSaved)
                        Button { sharing = SharedFile(url: url) } label: { Label("develop.share", systemImage: "square.and.arrow.up") }
                            .buttonStyle(HairlinePressStyle())
                    }
                    .accessibilityIdentifier("develop.movie.ready")
                    if let movieSnag {
                        Text(LocalizedStringKey(Self.snagKey(movieSnag))).font(Look.caption).foregroundStyle(Look.alarm)
                    }
                }
            }
            .insetPanel()
        }
    }
}

/// Datei für das Teilen-Blatt.
struct SharedFile: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// System-Teilen-Blatt.
struct HandOffSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
