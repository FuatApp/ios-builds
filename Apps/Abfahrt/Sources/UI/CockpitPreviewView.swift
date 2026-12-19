import SwiftUI
import UIKit

// Cockpit-Vorschau: die Signatur der App und das Erste auf dem Dashboard.
// Zeigt die gewählten Widgets des Nutzers mit SEINEN Daten in einer selbst gezeichneten Armatur.
// Bewusst keine Nachbildung einer Hersteller-Oberfläche: keine Leisten, keine fremden Symbole,
// und die Beschriftung sagt, dass iOS das echte Layout im Auto bestimmt.

// MARK: - Fotos für Vorschauen

/// Verkleinerte Fotos für Vorschauen, Dateinamen sind eindeutig (UUID), also nie veraltet.
enum FacePhotoCache {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ name: String) -> UIImage? {
        if let hit = cache.object(forKey: name as NSString) { return hit }
        guard let image = PhotoLoader.load(named: name, maxPixel: 480) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }
}

// MARK: - Inhalte aus dem App-Zustand

extension AppModel {
    /// Entwurf, wie ihn das Widget gerade wirklich zeichnet.
    func liveDesign(kind: String) -> WidgetDesign {
        DesignGate.resolved(designBook.design(for: kind), kind: kind, isPro: isPro)
    }

    /// Foto, das zu diesem Widget und Entwurf gehört.
    func facePhoto(kind: String, design: WidgetDesign) -> UIImage? {
        if kind == WidgetKind.photo {
            guard !photoFiles.isEmpty else { return nil }
            let slot = PhotoFiles.index(at: now, count: photoFiles.count,
                                        rotationMinutes: isPro ? settings.photoRotationMinutes : 0)
            return photoFiles.indices.contains(slot) ? FacePhotoCache.image(photoFiles[slot]) : nil
        }
        return design.photoFile.flatMap { FacePhotoCache.image($0) }
    }

    /// Echte Daten des Nutzers. Mit `samples` springen Beispielwerte ein, wenn noch keine da sind.
    func faceContent(kind: String, samples: Bool = false) -> FaceContent {
        switch kind {
        case WidgetKind.parking:
            let spot = park ?? (samples ? ParkSpot(parkedAt: now.addingTimeInterval(-47 * 60),
                                                   coordinate: DemoData.parkingCoordinate,
                                                   placeName: nil, accuracyMeters: nil) : nil)
            return .parking(spot: spot, reminder: parkingReminder, now: now)
        case WidgetKind.trips:
            return .trips(summary: tripLog.summary(for: now, now: now), driving: openTrip != nil)
        case WidgetKind.weather:
            return .weather(snapshot: weather ?? (samples ? DemoData.sampleWeather(now: now) : nil), now: now)
        case WidgetKind.countdown:
            return .countdown(countdown ?? (samples ? DemoData.sampleCountdown(now: now) : nil), now: now)
        default:
            return .clock(date: now, style: settings.clockStyle)
        }
    }

    /// Fehlen für dieses Widget echte Daten (dann zeigt das Studio beschriftete Beispielwerte)?
    func usesSampleContent(kind: String) -> Bool {
        switch kind {
        case WidgetKind.parking: return park == nil
        case WidgetKind.weather: return weather == nil
        case WidgetKind.countdown: return countdown == nil
        default: return false
        }
    }
}

// MARK: - Eine Kachel

/// Dieselben Bausteine wie im echten Widget (`FaceView`, `FaceBackdrop`), nur in App-Größe.
struct DesignedTile: View {
    let kind: String
    let design: WidgetDesign
    let content: FaceContent
    let photo: UIImage?
    let side: CGFloat
    var sweep: Double = 1
    var proBadge: Bool = false

    /// Foto-Widget ohne Uhr zeigt nur das Bild, ohne Foto den Hinweis.
    private var showsFace: Bool {
        kind != WidgetKind.photo || design.showsInfoOnPhoto || photo == nil
    }

    private var shownContent: FaceContent {
        if kind == WidgetKind.photo && photo == nil { return .photoHint(missing: false) }
        return content
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            FaceBackdrop(design: design, photo: photo,
                         hasTextOnPhoto: kind != WidgetKind.photo || design.showsInfoOnPhoto)
                .frame(width: side, height: side)
                .clipped()
            if showsFace {
                FaceView(face: design.face, accent: design.accent.color, content: shownContent, sweep: sweep)
                    .frame(width: side, height: side)
            }
            if proBadge {
                ProBadge()
                    .scaleEffect(min(1, side / 150), anchor: .topTrailing)
                    .padding(side * 0.05)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: side * 0.14, style: .continuous)
            .strokeBorder(Palette.scaleOff.opacity(0.35), lineWidth: 0.5))
    }
}

// MARK: - Cockpit

struct CockpitPreviewView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pro: ProStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var page = 0
    @State private var sweep: Double = 0

    /// Rahmen um die Anzeige, in Punkten des Anzeige-Modells.
    private static let bezel: CGFloat = 10
    private static let console: CGFloat = 26
    private static var frameWidth: CGFloat { CockpitGeometry.displayWidth + bezel * 2 }
    private static var frameHeight: CGFloat { CockpitGeometry.displayHeight + bezel * 2 + console }

    private var pages: [[String]] { CockpitGeometry.pages(of: model.designBook.cockpitKinds) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("cockpit.label")
                    .font(.caption.weight(.semibold))
                    .tracking(1.6)
                    .foregroundStyle(Palette.amber)
                    .accessibilityIdentifier("cockpit.label")
                Spacer(minLength: 0)
                if pages.count > 1 {
                    Text(LF("cockpit.page", min(page, pages.count - 1) + 1, pages.count))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Palette.inkDim)
                }
            }
            dashFrame
            Text("cockpit.note")
                .font(.caption)
                .foregroundStyle(Palette.inkDim)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.path.append(.studio(nil))
            } label: {
                Text("cockpit.design")
            }
            .buttonStyle(AmberButtonStyle(filled: false))
            .accessibilityIdentifier("nav.studio")
        }
        .onAppear(perform: runSweep)
    }

    /// Zeiger laufen beim Öffnen einmal ein. Weniger Bewegung oder Testlauf: sofort am Ziel.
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

    // MARK: Armatur

    private var dashFrame: some View {
        GeometryReader { geo in
            let s = geo.size.width / Self.frameWidth
            ZStack(alignment: .top) {
                DashHousing(scale: s, bezel: Self.bezel * s, console: Self.console * s,
                            pageCount: pages.count, page: min(page, max(0, pages.count - 1)))
                display(scale: s)
                    .frame(width: CockpitGeometry.displayWidth * s, height: CockpitGeometry.displayHeight * s)
                    .clipShape(RoundedRectangle(cornerRadius: 8 * s, style: .continuous))
                    .padding(.top, Self.bezel * s)
            }
        }
        .aspectRatio(Self.frameWidth / Self.frameHeight, contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cockpit")
    }

    @ViewBuilder
    private func display(scale s: CGFloat) -> some View {
        ZStack {
            Color.black
            if pages.isEmpty {
                Text("cockpit.empty")
                    .font(.footnote)
                    .foregroundStyle(Palette.inkDim)
                    .multilineTextAlignment(.center)
                    .padding()
            } else {
                TabView(selection: $page) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, kinds in
                        HStack(spacing: CockpitGeometry.gap * s) {
                            ForEach(kinds, id: \.self) { kind in
                                tile(kind, scale: s)
                            }
                        }
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
        }
    }

    private func tile(_ kind: String, scale s: CGFloat) -> some View {
        let design = model.liveDesign(kind: kind)
        let locked = !pro.isPro && !WidgetKind.free.contains(kind)
        return Button {
            model.path.append(.studio(kind))
        } label: {
            DesignedTile(kind: kind, design: design,
                         content: model.faceContent(kind: kind),
                         photo: model.facePhoto(kind: kind, design: design),
                         side: CockpitGeometry.tile * s,
                         sweep: sweep,
                         proBadge: locked)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("cockpit.tile.\(kind)")
    }
}

// MARK: - Gehäuse (eigene Zeichnung, kein Vorbild aus einem echten Fahrzeug)

private struct DashHousing: View {
    let scale: CGFloat
    let bezel: CGFloat
    let console: CGFloat
    let pageCount: Int
    let page: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(spacing: 18 * scale) {
                vent
                indicator
                vent
            }
            .frame(height: console)
            .padding(.bottom, bezel * 0.2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 16 * scale, style: .continuous).fill(Palette.panelRaised))
        .overlay(RoundedRectangle(cornerRadius: 16 * scale, style: .continuous)
            .strokeBorder(Palette.scaleOff.opacity(0.6), lineWidth: 0.8))
        .accessibilityHidden(true)
    }

    /// Lüftungslamellen als flache Striche.
    private var vent: some View {
        VStack(spacing: 2.5 * scale) {
            ForEach(0..<3, id: \.self) { _ in
                Rectangle().fill(Palette.scaleOff.opacity(0.7)).frame(height: 1.5 * scale)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16 * scale)
    }

    /// Seitenanzeige als Skalenstriche: Die aktive Seite leuchtet wie eine Zeigerbeleuchtung.
    private var indicator: some View {
        HStack(spacing: 5 * scale) {
            ForEach(0..<max(pageCount, 1), id: \.self) { index in
                Rectangle()
                    .fill(index == page ? Palette.amber : Palette.scaleOff)
                    .frame(width: 2 * scale, height: index == page ? 12 * scale : 7 * scale)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: page)
    }
}
