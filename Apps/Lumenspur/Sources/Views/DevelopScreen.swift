import LumenCore
import SwiftUI
import UIKit

/// Ergebnis: Vorher/Nachher (gedrückt halten), Regler für Spur und Schwarzpunkt, Sichern in „Fotos“,
/// Teilen. Zweite Ansicht: der Clip „So entstand es“ (ClipPanel).
struct DevelopScreen: View {
    let session: DevelopSession
    @Environment(Workbench.self) private var bench
    @Environment(\.scenePhase) private var scenePhase
    @State private var comparing = false
    @State private var sharing: SharedFile?

    var body: some View {
        @Bindable var session = session
        ZStack {
            Look.night.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    header
                    if let halt = session.halt, session.archived != nil { haltCard(halt) }
                    if session.hasClip { FacetSwitch(facet: $session.facet) }
                    if session.facet == .clip {
                        ClipPanel(session: session) { url in sharing = SharedFile(url: url) }
                    } else {
                        picture
                        if session.hitFreeLimit, session.archived != nil { limitCard }
                        sliders(gain: $session.gain, black: $session.blackPoint)
                        actions
                        saveFeedback
                    }
                }
                .padding(16)
                .frame(maxWidth: Look.columnWidth)
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(item: $sharing) { file in HandOffSheet(items: [file.url]) }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Endete die Belichtung im Hintergrund, wird das Bild jetzt entwickelt und abgelegt.
            if phase == .active { Task { await session.settle(into: bench.archive) } }
        }
        .accessibilityIdentifier("develop.root")
    }

    private func haltCard(_ halt: FinderModel.Halt) -> some View {
        Label(LocalizedStringKey(halt.noteKey), systemImage: "exclamationmark.circle")
            .font(.footnote)
            .foregroundStyle(Look.paper)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .insetPanel()
            .accessibilityIdentifier("develop.halt")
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
                if session.archived != nil {
                    Text("develop.keptInGallery").font(Look.caption).foregroundStyle(Look.ash)
                }
            }
            .padding(14)
            .background(Look.alarm.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
        } else if session.saveStage == .saved {
            Text(LocalizedStringKey(session.archived != nil ? "develop.savedNote" : "develop.savedPlain")).font(Look.caption).foregroundStyle(Look.ash)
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
