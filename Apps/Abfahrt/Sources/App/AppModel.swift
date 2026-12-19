import Foundation
import SwiftUI
import UIKit
import WidgetKit
import PhotosUI

/// Abschnitte der Widget-Einstellungen, auf die Deep-Links springen.
enum WidgetFocus: String, Hashable {
    case photo, clock, countdown, sounds
}

enum Route: Hashable {
    case setup
    case widgets(WidgetFocus?)
    case trips
    case parking
    case weather
    case settings
    /// Widget-Studio, optional direkt auf einem Widget (`WidgetKind`).
    case studio(String?)
    case sounds
}

/// App-Zustand: Spiegel des App-Group-Speichers + Navigation.
@MainActor
final class AppModel: ObservableObject {
    @Published var path: [Route] = []
    @Published var showPaywall = false
    @Published private(set) var park: ParkSpot?
    @Published private(set) var tripLog = TripLog()
    @Published private(set) var weather: WeatherSnapshot?
    @Published private(set) var countdown: Countdown?
    @Published private(set) var settings = Settings()
    @Published private(set) var photoFiles: [String] = []
    @Published private(set) var designBook = WidgetDesignBook()
    @Published private(set) var isSavingParking = false
    @Published private(set) var parkingReminder: ParkingReminder?
    @Published private(set) var customSounds: [CustomSound] = []
    @Published private(set) var soundAssignment = SoundAssignment()
    @Published var now = AppClock.now

    let store = SharedStore.shared
    let pro: ProStore
    /// Werbung der Gratis-Version (Unity LevelPlay oder Start.io, Schalter AbfahrtAdProvider). Entscheidet allein über `AdGate`.
    let ads: AdsManager
    private var observer: NSObjectProtocol?

    init() {
        ads = AdsManager()
        if LaunchFlags.isAutomation {
            DemoData.seed(into: SharedStore.shared, pro: DemoData.demoIsPro)
            DemoDesigns.seed(into: SharedStore.shared)
            let args = ProcessInfo.processInfo.arguments
            pro = ProStore(fixedStatus: DemoData.demoIsPro,
                           fixedLoadFails: args.contains("-uitestStoreFail"))
            // Jeder Testlauf beginnt wie eine frische Installation (Aha-Paywall noch nicht gezeigt).
            PaywallTrigger().reset()
        } else {
            pro = ProStore(fixedStatus: nil)
        }
        reload()
        observer = NotificationCenter.default.addObserver(
            forName: .abfahrtDataChanged, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    func reload() {
        park = store.parkSpot
        tripLog = store.tripLog
        weather = store.weather
        countdown = store.countdown
        settings = store.settings
        photoFiles = store.photoFiles
        designBook = store.designBook
        parkingReminder = store.parkingReminder
        customSounds = store.customSounds
        soundAssignment = store.soundAssignment
        now = AppClock.now
    }

    /// App kommt nach vorn: Kauf prüfen, Bewegungsdaten und Wetter nachziehen (nur wenn erlaubt).
    func becameActive() async {
        reload()
        // Kaufstatus lokal, dann sofort Werbung/iOS-Tracking-Abfrage; Preise laden nebenher übers Netz.
        // Pro/Tests/fehlende App-ID → SDK wird nie gestartet.
        let pro = self.pro
        let ads = self.ads
        await LaunchOrder.run(ownership: { await pro.syncEntitlement(); return pro.isPro },
                              ads: { await ads.update(isPro: $0) },
                              prices: { await pro.loadOffersIfMissing() })
        guard !LaunchFlags.isAutomation else { return }
        await MotionImporter.importIfAuthorized()
        await WeatherRefresher.refreshIfPossible()
        reload()
    }

    var isPro: Bool { pro.isPro }

    // MARK: Paywall nach dem ersten Aha-Moment

    /// In Smoke-/Screenshot-Läufen aus (sonst verdeckt die Paywall die Navigation);
    /// der eigene UI-Test schaltet sie mit `-uitestAutoPaywall` an.
    private var autoPaywallEnabled: Bool {
        !LaunchFlags.isAutomation || ProcessInfo.processInfo.arguments.contains("-uitestAutoPaywall")
    }

    /// Erster echter Nutzen erlebt (Parkplatz gesichert, Einrichtung fertig): Paywall einmal zeigen.
    func ahaMoment() {
        guard autoPaywallEnabled, !showPaywall, PaywallTrigger().consume(isPro: pro.isPro) else { return }
        Task { @MainActor in
            // Kurz warten, damit eine laufende Zurück-Navigation fertig ist und der Nutzer
            // das Ergebnis (Parkplatz/Häkchen) noch sieht, bevor das Blatt kommt.
            try? await Task.sleep(nanoseconds: 900_000_000)
            if !self.pro.isPro { self.showPaywall = true }
        }
    }

    // MARK: Fahrt

    var openTrip: Trip? { tripLog.openTrip }

    func toggleTrip() async {
        let ending = tripLog.openTrip != nil
        if ending {
            await TripActions.endTrip(source: .manual)
        } else {
            await TripActions.beginTrip(source: .manual)
        }
        reload()
        // Fahrt beendet + Parkplatz gesichert = erster Aha-Moment.
        if ending, park != nil { ahaMoment() }
        if ending { adBreak(.afterTripEnded) }
    }

    func saveParkingNow() async {
        guard !isSavingParking else { return }
        isSavingParking = true
        defer { isSavingParking = false }
        if !LaunchFlags.isAutomation { await LocationService.shared.requestPermission() }
        await TripActions.saveParking()
        reload()
        if park != nil { ahaMoment() }
        adBreak(.afterParkingSaved)
    }

    /// Interstitial-Moment (Gratis-Version): kurz warten, damit das Ergebnis sichtbar ist, dann neu
    /// prüfen. Nie über Paywall/Kauf (auch nicht über der Aha-Paywall, die nach 0,9 s kommt) und
    /// nie im Einrichtungs-Check. Abstand ≥ 3 min regelt `AdGate`.
    private func adBreak(_ placement: AdPlacement) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            let blocking = self.showPaywall || self.pro.activity != nil || self.path.contains(.setup)
            self.ads.interstitialMoment(placement, blockingUI: blocking)
        }
    }

    // MARK: Einstellungen

    func update(_ change: (inout Settings) -> Void) {
        var s = store.settings
        change(&s)
        store.settings = s
        settings = s
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.clock)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.photo)
    }

    func binding<T>(_ keyPath: WritableKeyPath<Settings, T>) -> Binding<T> {
        Binding(get: { self.settings[keyPath: keyPath] },
                set: { value in self.update { $0[keyPath: keyPath] = value } })
    }

    func setCountdown(_ value: Countdown?) {
        store.countdown = value
        countdown = value
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.countdown)
    }

    // MARK: Parkzeit

    /// Rückgabe false: iOS lässt keine Benachrichtigung zu (Countdown im Widget läuft trotzdem).
    func setParkingReminder(_ reminder: ParkingReminder) async -> Bool {
        let allowed = await ParkingReminders.set(reminder)
        parkingReminder = reminder
        return allowed
    }

    func clearParkingReminder() {
        ParkingReminders.clear()
        parkingReminder = nil
    }

    // MARK: Eigene Töne

    func addCustomSound(_ sound: CustomSound) {
        var all = store.customSounds
        all.append(sound)
        store.customSounds = all
        customSounds = all
    }

    func removeCustomSound(_ sound: CustomSound) {
        CustomSoundFiles.delete(sound.fileName)
        let all = store.customSounds.filter { $0.id != sound.id }
        store.customSounds = all
        customSounds = all
        var assignment = store.soundAssignment
        if assignment.start == .custom(sound.id) { assignment.start = nil }
        if assignment.end == .custom(sound.id) { assignment.end = nil }
        store.soundAssignment = assignment
        soundAssignment = assignment
    }

    func assignSound(_ choice: SoundChoice?, to event: SoundEvent) {
        var assignment = store.soundAssignment
        assignment[event] = choice
        store.soundAssignment = assignment
        soundAssignment = assignment
    }

    // MARK: Widget-Studio

    /// Speichert nur, was die Pro-Grenze erlaubt, und lädt nur das betroffene Widget neu.
    func saveDesign(_ design: WidgetDesign, kind: String) {
        guard DesignGate.isAllowed(design, kind: kind, isPro: isPro) else { return }
        var book = store.designBook
        guard book.design(for: kind) != design else { return }
        book.designs[kind] = design
        store.designBook = book
        designBook = book
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
        StudioReviewNudge().noteWidgetDesigned()
    }

    /// Widget-Studio verlassen: Erfolgsmoment für die (seltene) Bewertungsbitte, sobald der Nutzer
    /// wieder auf dem Dashboard steht. Nie in Tests, nie über Paywall/Kauf/Werbe-Abfrage.
    func studioClosed() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            let blocking = !self.path.isEmpty || self.showPaywall || self.pro.activity != nil
                || self.ads.needsConsentAnswer
            guard StudioReviewNudge().claim(automation: LaunchFlags.isAutomation, blockingUI: blocking) else { return }
            StudioReviewNudge.present()
        }
    }

    func setCockpit(kind: String, shown: Bool) {
        var book = store.designBook
        var kinds = book.cockpitKinds.filter { $0 != kind }
        if shown {
            // Feste Grundordnung beibehalten, damit ein Widget beim Wiedereinschalten nicht ans Ende springt.
            let order = WidgetKind.all
            let position = kinds.firstIndex { (order.firstIndex(of: $0) ?? 0) > (order.firstIndex(of: kind) ?? 0) }
            kinds.insert(kind, at: position ?? kinds.count)
        }
        book.cockpit = kinds
        store.designBook = book
        designBook = book
    }

    /// Räumt Hintergrundfotos weg, die kein gespeicherter Entwurf mehr braucht (ersetzt oder nur Vorschau).
    func sweepBackgrounds() {
        PhotoLibrary.removeBackgrounds(except: store.designBook.referencedBackgrounds.union(store.photoFiles))
    }

    // MARK: Fotos

    var photoLimit: Int { isPro ? PhotoFiles.proLimit : PhotoFiles.freeLimit }

    func addPhotos(_ items: [PhotosPickerItem]) async {
        var names = store.photoFiles
        for item in items {
            guard names.count < photoLimit else { break }
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            let saved = await Task.detached(priority: .userInitiated) { PhotoLibrary.save(data) }.value
            if let saved { names.append(saved) }
        }
        store.photoFiles = names
        photoFiles = names
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.photo)
    }

    func removePhoto(_ name: String) {
        PhotoLibrary.delete(name)
        let names = store.photoFiles.filter { $0 != name }
        store.photoFiles = names
        photoFiles = names
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.photo)
    }

    // MARK: Deep-Links (Widgets)

    func handle(_ url: URL) {
        guard url.scheme?.lowercased() == "abfahrt" else { return }
        let host = url.host?.lowercased() ?? ""
        let parts = url.pathComponents.filter { $0 != "/" }.map { $0.lowercased() }
        showPaywall = false
        switch host {
        case "pro":
            path = []
            showPaywall = true
        case "setup":
            path = [.setup]
        case "parking":
            path = [.parking]
            if parts.first == "save" {
                Task { await saveParkingNow() }
            }
        case "trips":
            path = [.trips]
        case "weather":
            path = [.weather]
        case "countdown":
            path = [.widgets(.countdown)]
        case "photo":
            path = [.widgets(.photo)]
        case "clock":
            path = [.widgets(.clock)]
        default:
            path = []
        }
    }
}

/// Reihenfolge beim Vordergrund (ab 1.1): Der Kaufstatus kommt lokal aus StoreKit
/// (`Transaction.currentEntitlements`), danach entscheidet sofort die Werbung (inkl. iOS-Tracking-
/// Abfrage). Die Preise (`Product.products`, Netz) laden parallel und halten davon nichts auf.
@MainActor
enum LaunchOrder {
    static func run(ownership: @MainActor () async -> Bool,
                    ads: @MainActor (Bool) async -> Void,
                    prices: @escaping @MainActor () async -> Void) async {
        let owned = await ownership()
        let loading = Task { @MainActor in await prices() }
        await ads(owned)
        await loading.value
    }
}

/// Widget-Fotos: verkleinert, JPEG, Dateischutz bis zum ersten Entsperren (Widget im Auto
/// läuft bei gesperrtem iPhone).
enum PhotoLibrary {
    static func save(_ data: Data) -> String? {
        guard let image = UIImage(data: data), let dir = PhotoFiles.directory else { return nil }
        let small = downscale(image, maxPixel: PhotoFiles.maxPixel)
        guard let jpeg = small.jpegData(compressionQuality: 0.82) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try jpeg.write(to: dir.appendingPathComponent(name),
                           options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return name
        } catch {
            return nil
        }
    }

    /// Bereits zugeschnittenes Hintergrundfoto. Gleicher Ordner und Dateischutz wie die Widget-Fotos.
    static func saveBackground(_ image: UIImage) -> String? {
        guard let dir = PhotoFiles.directory, let jpeg = image.jpegData(compressionQuality: 0.85) else { return nil }
        let name = PhotoCrop.filePrefix + UUID().uuidString + ".jpg"
        do {
            try jpeg.write(to: dir.appendingPathComponent(name),
                           options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return name
        } catch {
            return nil
        }
    }

    static func removeBackgrounds(except keep: Set<String>) {
        guard let dir = PhotoFiles.directory,
              let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        for name in names where name.hasPrefix(PhotoCrop.filePrefix) && !keep.contains(name) {
            delete(name)
        }
    }

    static func delete(_ name: String) {
        guard let url = PhotoFiles.url(for: name) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func image(_ name: String) -> UIImage? {
        guard let url = PhotoFiles.url(for: name) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    static func downscale(_ image: UIImage, maxPixel: CGFloat) -> UIImage {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let longest = max(pixels.width, pixels.height)
        guard longest > 0 else { return image }
        let factor = min(1, maxPixel / longest)
        let target = CGSize(width: max(1, (pixels.width * factor).rounded()),
                            height: max(1, (pixels.height * factor).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
