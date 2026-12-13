import AVFoundation
import SwiftUI
import UIKit

/// Umschalter über dem Ergebnis: „Foto“ oder „So entstand es“.
struct FacetSwitch: View {
    @Binding var facet: DevelopSession.Facet

    var body: some View {
        HStack(spacing: 4) {
            half(.photo, titleKey: "clip.tab.photo", symbol: "photo", id: "develop.facet.photo")
            half(.clip, titleKey: "clip.tab.clip", symbol: "play.fill", id: "develop.facet.clip")
        }
        .padding(4)
        .background(Look.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func half(_ value: DevelopSession.Facet, titleKey: String, symbol: String, id: String) -> some View {
        let on = facet == value
        return Button { facet = value } label: {
            Label(LocalizedStringKey(titleKey), systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(on ? Look.night : Look.paper)
                .background(on ? Look.ember : Color.clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

/// Der Clip „So entstand es“: wird beim Öffnen gerechnet (man sieht ihm dabei zu) und läuft danach in Schleife.
struct ClipPanel: View {
    let session: DevelopSession
    let share: (URL) -> Void
    @Environment(Workbench.self) private var bench
    @Environment(\.horizontalSizeClass) private var widthClass

    var body: some View {
        VStack(spacing: 14) {
            stage
            switch session.clipStage {
            case .ready(let url): handOff(url)
            case .failed: failure
            default:
                Text("clip.rendering").font(.callout).foregroundStyle(Look.ash)
                    .accessibilityIdentifier("clip.rendering")
            }
            feedback
            versions
        }
        // Öffnen oder Regler geändert: Clip in der üblichen Fassung rechnen.
        .onChange(of: session.clipStage, initial: true) { _, _ in bench.openClip(session) }
        // Länge oder Beschriftung umgestellt, oder Pro gerade gekauft.
        .onChange(of: bench.usualClip) { _, wish in bench.makeClip(session, wish: wish) }
    }

    private var stage: some View {
        ZStack {
            Color.black
            if case .ready(let url) = session.clipStage, !bench.boot.showcase {
                LoopingReel(url: url, poster: session.clipPoster)
            } else if let frame = isReady ? session.clipPoster : session.clipFrame {
                Image(uiImage: frame).resizable().scaledToFit()
            } else if session.clipStage != .failed {
                ProgressView().tint(Look.ash)
            }
        }
        .overlay(alignment: .bottom) {
            if case .rendering(let done) = session.clipStage {
                ProgressView(value: done).tint(Look.ember).padding(12)
            }
        }
        .aspectRatio(9.0 / 16, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Look.seam, lineWidth: 1))
        .frame(maxHeight: widthClass == .regular ? 760 : 560)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("clip.stage")
    }

    private var isReady: Bool {
        if case .ready = session.clipStage { return true }
        return false
    }

    private func handOff(_ url: URL) -> some View {
        HStack(spacing: 10) {
            Button { share(url) } label: { Label("clip.share", systemImage: "square.and.arrow.up") }
                .buttonStyle(GlowPressStyle())
                .accessibilityIdentifier("clip.share")
            Button { Task { await session.saveClip(courier: bench.courier) } } label: {
                Label(LocalizedStringKey(session.clipSave == .saved ? "develop.saved" : "clip.save"),
                      systemImage: session.clipSave == .saved ? "checkmark" : "square.and.arrow.down")
            }
            .buttonStyle(HairlinePressStyle())
            .disabled(session.clipSave == .working || session.clipSave == .saved)
            .accessibilityIdentifier("clip.save")
        }
    }

    private var failure: some View {
        VStack(spacing: 10) {
            Text("clip.failed").font(.callout).foregroundStyle(Look.paper)
            Button { bench.makeClip(session, wish: session.clipWish ?? bench.usualClip) } label: { Text("develop.retry") }
                .buttonStyle(HairlinePressStyle())
                .accessibilityIdentifier("clip.retry")
        }
    }

    @ViewBuilder
    private var feedback: some View {
        if session.clipSave == .saved {
            Text(LocalizedStringKey(session.clipKept ? "clip.savedNote" : "develop.savedPlain")).font(Look.caption).foregroundStyle(Look.ash).accessibilityIdentifier("clip.savedNote")
        } else if case .failed(let snag) = session.clipSave {
            VStack(spacing: 8) {
                Text(LocalizedStringKey(DevelopScreen.snagKey(snag))).font(.callout).foregroundStyle(Look.paper)
                    .fixedSize(horizontal: false, vertical: true)
                if snag == .noAccess, let url = URL(string: UIApplication.openSettingsURLString) {
                    Button { UIApplication.shared.open(url) } label: { Text("finder.openSettings") }
                        .buttonStyle(HairlinePressStyle())
                }
            }
        }
    }

    /// Pro wählt Länge und Beschriftung; Gratis sieht, was Pro hier mehr kann.
    @ViewBuilder
    private var versions: some View {
        @Bindable var knobs = bench.knobs
        if bench.pro {
            VStack(spacing: 10) {
                Toggle(isOn: $knobs.longClip) { Text("clip.long") }.accessibilityIdentifier("clip.long")
                Toggle(isOn: $knobs.clipCaption) { Text("clip.caption") }.accessibilityIdentifier("clip.caption")
            }
            .font(.subheadline)
            .foregroundStyle(Look.paper)
            .tint(Look.ember)
            .insetPanel()
        } else if session.clipWish == ClipWish.free {
            Button { bench.makeClip(session, wish: .taster) } label: {
                HStack(spacing: 10) {
                    Text("clip.proOffer").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Text("home.proBadge").font(.caption.weight(.bold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Look.ember, in: Capsule()).foregroundStyle(Look.night)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }
            .buttonStyle(HairlinePressStyle())
            .accessibilityIdentifier("clip.proOffer")
        }
    }
}

/// Video ohne Ton in Schleife; antippen hält an. Mit „Bewegung reduzieren“ startet es erst auf Wunsch.
struct LoopingReel: View {
    let url: URL
    let poster: UIImage?
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.scenePhase) private var scenePhase
    @State private var playing: Bool?

    var body: some View {
        let running = playing ?? !calm
        ZStack {
            // iOS hält das Video beim Verlassen der App an; der Wechsel zurück auf „aktiv“ startet es wieder.
            ReelLayer(url: url, running: running && scenePhase == .active)
            if let poster, playing == nil, calm { Image(uiImage: poster).resizable().scaledToFit() }
            if !running {
                Image(systemName: "play.fill").font(.title).foregroundStyle(Look.paper)
                    .padding(22).background(Color.black.opacity(0.55), in: Circle())
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { playing = !running }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(running ? "clip.pause" : "clip.play"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("clip.reel")
    }
}

struct ReelLayer: UIViewRepresentable {
    let url: URL
    let running: Bool

    func makeUIView(context: Context) -> ReelPane { ReelPane(url: url) }

    func updateUIView(_ uiView: ReelPane, context: Context) {
        uiView.feature(url)
        if running { uiView.player.play() } else { uiView.player.pause() }
    }

    static func dismantleUIView(_ uiView: ReelPane, coordinator: ()) { uiView.player.pause() }

    final class ReelPane: UIView {
        override class var layerClass: AnyClass { return AVPlayerLayer.self }
        let player = AVQueuePlayer()
        private var looper: AVPlayerLooper?
        private var loaded: URL?

        init(url: URL) {
            super.init(frame: .zero)
            player.isMuted = true
            let screen = layer as? AVPlayerLayer
            screen?.player = player
            screen?.videoGravity = .resizeAspect
            feature(url)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        func feature(_ clip: URL) {
            guard loaded != clip else { return }
            loaded = clip
            looper?.disableLooping()
            player.removeAllItems()
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: clip))
        }
    }
}
