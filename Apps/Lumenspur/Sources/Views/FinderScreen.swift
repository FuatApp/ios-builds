import AVFoundation
import SwiftUI

/// Sucher: Kamerabild vor dem Start, danach das wachsende Langzeitbild. Laufzeit offen, Stopp jederzeit.
/// Keine Werbung auf diesem Bildschirm.
struct FinderScreen: View {
    let model: FinderModel
    @Environment(Workbench.self) private var bench
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var widthClass

    /// Auf dem iPad das ganze Bild zeigen: gefüllt fehlte oben und unten rund ein Viertel der Aufnahme.
    private var showsWhole: Bool { widthClass == .regular }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            viewfinder
            VStack(spacing: 0) {
                topBar
                Spacer()
                if let halt = model.halt { haltNote(halt) }
                bottomBar
            }
            .padding(.horizontal, 16)
        }
        .task { await model.appear() }
        .onChange(of: model.phase.keepsScreenAwake, initial: true) { _, awake in
            UIApplication.shared.isIdleTimerDisabled = awake
        }
        .onDisappear {
            model.disappear()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.movedToBackground() }
            if phase == .active { model.returnedToForeground() }
        }
        .statusBarHidden()
    }

    @ViewBuilder
    private var viewfinder: some View {
        switch model.phase {
        case .noCamera: blockedCard(titleKey: "finder.noCamera.title", bodyKey: "finder.noCamera.body", settings: false)
        case .denied: blockedCard(titleKey: "finder.denied.title", bodyKey: "finder.denied.body", settings: true)
        case .broken: blockedCard(titleKey: "finder.broken.title", bodyKey: "finder.broken.body", settings: false)
        default:
            ZStack {
                if !bench.boot.showcase { LensPreview(model: model, whole: showsWhole) }
                if let live = model.live {
                    // Als Auflage: Ein bildfüllendes Foto ist größer als der Bildschirm und schöbe sonst
                    // Auslöser und Schließen-Knopf über den Rand.
                    Color.clear
                        .overlay {
                            Image(uiImage: live)
                                .resizable()
                                .aspectRatio(contentMode: showsWhole ? .fit : .fill)
                        }
                        .clipped()
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("finder.live")
                }
                if case .counting(let n) = model.phase {
                    Text(verbatim: "\(n)")
                        .font(.system(size: 120, weight: .thin, design: .monospaced))
                        .foregroundStyle(Look.paper)
                        .accessibilityIdentifier("finder.countdown")
                }
            }
            .ignoresSafeArea()
        }
    }

    private var topBar: some View {
        HStack {
            Button { bench.closeFinder() } label: {
                Image(systemName: "xmark").font(.headline).frame(width: 40, height: 40)
            }
            .foregroundStyle(Look.paper)
            .background(Color.black.opacity(0.45), in: Circle())
            .accessibilityLabel(Text("finder.close"))
            .accessibilityIdentifier("finder.close")
            Spacer()
            Text(LocalizedStringKey(model.mode.titleKey))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Look.paper)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Color.black.opacity(0.45), in: Capsule())
            Spacer()
            steadyBadge
        }
        .padding(.top, 8)
    }

    private var steadyBadge: some View {
        let reading = model.steady.reading
        return HStack(spacing: 4) {
            Image(systemName: reading == .steady ? "checkmark.circle.fill" : "hand.raised")
            Text(LocalizedStringKey(reading == .steady ? "finder.steady" : (reading == .moving ? "finder.moving" : "finder.steadyUnknown")))
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(reading == .steady ? Look.ember : Look.ash)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Color.black.opacity(0.45), in: Capsule())
        .accessibilityIdentifier("finder.steadyBadge")
    }

    private var bottomBar: some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                Text(ClockText.span(model.seconds))
                    .font(Look.readout(22))
                    .foregroundStyle(model.phase == .exposing ? Look.ember : Look.paper)
                    .accessibilityIdentifier("finder.clock")
                if let cap = model.cap {
                    Text(verbatim: "/ \(ClockText.span(cap))").font(Look.readout(15)).foregroundStyle(Look.ash)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(Color.black.opacity(0.5), in: Capsule())
            HStack {
                Button {
                    bench.closeFinder()
                    bench.pages = [.shelf]
                } label: {
                    Image(systemName: "photo.stack").font(.title3).frame(width: 52, height: 52)
                }
                .foregroundStyle(Look.paper)
                .background(Color.black.opacity(0.45), in: Circle())
                .accessibilityLabel(Text("home.shelf"))
                .disabled(model.phase == .exposing)
                Spacer()
                shutterButton
                Spacer()
                Color.clear.frame(width: 52, height: 52)
            }
            Text(LocalizedStringKey(hintKey))
                .font(Look.caption)
                .foregroundStyle(Look.ash)
                .multilineTextAlignment(.center)
        }
        .padding(.bottom, 12)
    }

    private var hintKey: String {
        switch model.phase {
        case .exposing: return "finder.hint.exposing"
        case .counting: return "finder.hint.counting"
        case .finishing: return "finder.hint.finishing"
        default: return "finder.hint.ready"
        }
    }

    private var shutterButton: some View {
        let exposing = model.phase == .exposing
        return Button { model.shutter() } label: {
            ZStack {
                Circle().strokeBorder(Look.paper, lineWidth: 4).frame(width: 78, height: 78)
                if exposing {
                    RoundedRectangle(cornerRadius: 6).fill(Look.ember).frame(width: 30, height: 30)
                } else {
                    Circle().fill(Look.ember).frame(width: 62, height: 62)
                }
            }
        }
        .disabled(!(model.phase == .ready || exposing || isCounting))
        .accessibilityLabel(Text(LocalizedStringKey(exposing ? "finder.stop" : "finder.start")))
        .accessibilityIdentifier("finder.shutter")
    }

    private var isCounting: Bool {
        if case .counting = model.phase { return true }
        return false
    }

    private func haltNote(_ halt: FinderModel.Halt) -> some View {
        Text(LocalizedStringKey(halt.noteKey))
            .font(.footnote)
            .foregroundStyle(Look.paper)
            .padding(12)
            .background(Look.alarm.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
            .padding(.bottom, 10)
            .accessibilityIdentifier("finder.halt")
    }

    private func blockedCard(titleKey: String, bodyKey: String, settings: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(LocalizedStringKey(titleKey)).font(Look.heading).foregroundStyle(Look.paper)
                .accessibilityIdentifier("finder.blocked")
            Text(LocalizedStringKey(bodyKey)).font(.callout).foregroundStyle(Look.ash)
                .fixedSize(horizontal: false, vertical: true)
            if settings, let url = URL(string: UIApplication.openSettingsURLString) {
                Button { UIApplication.shared.open(url) } label: { Text("finder.openSettings") }
                    .buttonStyle(GlowPressStyle())
            }
            Button {
                let mode = model.mode
                bench.closeFinder()
                bench.runSample(mode)
            } label: { Text("finder.trySample") }
                .buttonStyle(HairlinePressStyle())
                .accessibilityIdentifier("finder.trySample")
        }
        .insetPanel()
        .padding(24)
        .frame(maxWidth: Look.columnWidth)
    }
}

/// Kamerabild vor dem Start (AVCaptureVideoPreviewLayer).
struct LensPreview: UIViewRepresentable {
    let model: FinderModel
    let whole: Bool

    func makeUIView(context: Context) -> PreviewPane {
        let pane = PreviewPane()
        pane.glass.session = model.rig.session
        model.show(on: pane.glass)
        return pane
    }

    func updateUIView(_ uiView: PreviewPane, context: Context) {
        uiView.glass.videoGravity = whole ? .resizeAspect : .resizeAspectFill
    }

    final class PreviewPane: UIView {
        override class var layerClass: AnyClass { return AVCaptureVideoPreviewLayer.self }
        var glass: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
