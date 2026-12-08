import AVFoundation
import CoreGraphics
import CoreVideo
import MurmelCore
import UIKit

/// Video-Export einer Bahn: Lauf neu rechnen (deterministisch), jedes Bild mit dem Zeichenwerk malen,
/// die Töne offline synthetisieren und beides zu einer MP4 zusammenlegen. Ohne ReplayKit, ohne Netz.
enum Bandaufnahme {
    enum Panne: Error {
        case schreiber
        case zusammenlegen
    }

    static let breite = 720
    static let hoehe = 1200
    static let bilderJeSekunde = 30

    /// Bild der aktuellen Szene (zum Teilen als PNG).
    static func standbild(_ szene: Brettszene) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let groesse = CGSize(width: 360, height: 600)
        return UIGraphicsImageRenderer(size: groesse, format: format).image { kontext in
            Zeichenwerk.zeichne(kontext.cgContext, rahmen: CGRect(origin: .zero, size: groesse), szene: szene)
        }
    }

    static func drehen(plan: Bahnplan, gesetzt: [Setzling]) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            try Bandaufnahme.aufnehmen(plan: plan, gesetzt: gesetzt)
        }.value
    }

    private static func aufnehmen(plan: Bahnplan, gesetzt: [Setzling]) throws -> URL {
        let ordner = FileManager.default.temporaryDirectory
        let stempel = Int(Date().timeIntervalSince1970)
        let bildDatei = ordner.appendingPathComponent("murmelwerk-bild-\(stempel).mov")
        let tonDatei = ordner.appendingPathComponent("murmelwerk-ton-\(stempel).caf")
        let ziel = ordner.appendingPathComponent("Murmelwerk-\(stempel).mp4")
        for datei in [bildDatei, tonDatei, ziel] { try? FileManager.default.removeItem(at: datei) }

        // 1. Lauf rechnen und Bildfolge schreiben
        let werk = Rollwerk(plan: plan, gesetzt: gesetzt)
        let schreiber = try AVAssetWriter(outputURL: bildDatei, fileType: .mov)
        let einstellungen: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.h264,
                                            AVVideoWidthKey: breite, AVVideoHeightKey: hoehe]
        let spur = AVAssetWriterInput(mediaType: .video, outputSettings: einstellungen)
        spur.expectsMediaDataInRealTime = false
        let adapter = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: spur,
            sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                                          kCVPixelBufferWidthKey as String: breite,
                                          kCVPixelBufferHeightKey as String: hoehe])
        guard schreiber.canAdd(spur) else { throw Panne.schreiber }
        schreiber.add(spur)
        guard schreiber.startWriting() else { throw Panne.schreiber }
        schreiber.startSession(atSourceTime: .zero)

        let schritteJeBild = Int((1.0 / Double(bilderJeSekunde)) / Rollwerk.dt)
        var bild = 0
        var nachlauf = bilderJeSekunde  // eine Sekunde Ausklang nach dem Ende
        while nachlauf > 0 {
            if werk.fertig { nachlauf -= 1 } else { werk.schritte(schritteJeBild) }
            let szene = szeneZumZeitpunkt(werk, plan: plan, gesetzt: gesetzt)
            while !spur.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }
            if let puffer = malen(szene, pool: adapter.pixelBufferPool) {
                adapter.append(puffer, withPresentationTime: CMTime(value: CMTimeValue(bild), timescale: CMTimeScale(bilderJeSekunde)))
            }
            bild += 1
        }
        spur.markAsFinished()
        let fertigSignal = DispatchSemaphore(value: 0)
        schreiber.finishWriting { fertigSignal.signal() }
        fertigSignal.wait()
        guard schreiber.status == .completed else { throw Panne.schreiber }

        // 2. Tonspur offline
        let dauer = Double(bild) / Double(bilderJeSekunde)
        try tonspur(werk.klaenge, dauer: dauer, nach: tonDatei)

        // 3. Zusammenlegen
        try zusammenlegen(bild: bildDatei, ton: tonDatei, nach: ziel)
        try? FileManager.default.removeItem(at: bildDatei)
        try? FileManager.default.removeItem(at: tonDatei)
        return ziel
    }

    private static func szeneZumZeitpunkt(_ werk: Rollwerk, plan: Bahnplan, gesetzt: [Setzling]) -> Brettszene {
        var s = Brettszene(plan: plan)
        s.gesetzt = gesetzt
        s.kanten = werk.kanten
        s.uhr = werk.zeit
        s.kugeln = werk.kugeln.filter { $0.lage != .draussen }.map { (x: $0.x, y: $0.y, farbe: $0.farbe) }
        let teile = plan.fest + gesetzt
        for k in werk.klaenge {
            let alter = werk.zeit - Double(k.schritt) * Rollwerk.dt
            guard alter < 1.3 else { continue }
            if k.quelle >= 1000 {
                let gi = k.quelle - 1000
                s.glut[gi] = alter
                s.noten.append((x: plan.glocken[gi].x, y: plan.glocken[gi].y, alter: alter, ton: k.ton))
            } else if k.quelle < teile.count {
                s.noten.append((x: teile[k.quelle].x, y: teile[k.quelle].y, alter: alter, ton: k.ton))
            }
        }
        return s
    }

    private static func malen(_ szene: Brettszene, pool: CVPixelBufferPool?) -> CVPixelBuffer? {
        var puffer: CVPixelBuffer?
        if let pool {
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &puffer)
        } else {
            CVPixelBufferCreate(nil, breite, hoehe, kCVPixelFormatType_32BGRA, nil, &puffer)
        }
        guard let puffer else { return nil }
        CVPixelBufferLockBaseAddress(puffer, [])
        defer { CVPixelBufferUnlockBaseAddress(puffer, []) }
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(puffer), width: breite, height: hoehe,
                                  bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(puffer),
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        // Zeichenwerk erwartet den Ursprung oben links.
        ctx.translateBy(x: 0, y: CGFloat(hoehe))
        ctx.scaleBy(x: 1, y: -1)
        Zeichenwerk.zeichne(ctx, rahmen: CGRect(x: 0, y: 0, width: breite, height: hoehe), szene: szene)
        return puffer
    }

    private static func tonspur(_ klaenge: [Rollwerk.Klang], dauer: Double, nach datei: URL) throws {
        let rate = 44_100.0
        let anzahl = Int(dauer * rate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let puffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(1, anzahl))),
              let kanal = puffer.floatChannelData?[0] else { throw Panne.schreiber }
        puffer.frameLength = AVAudioFrameCount(max(1, anzahl))
        var mischer = Klangmischer()
        let block = 441
        var naechster = 0
        var pos = 0
        while pos < anzahl {
            let jetzt = Double(pos) / rate
            while naechster < klaenge.count && Double(klaenge[naechster].schritt) * Rollwerk.dt <= jetzt {
                let k = klaenge[naechster]
                mischer.anschlaege.append(Anschlag(frequenz: Anschlag.frequenz(stufe: k.ton),
                                                   art: k.quelle >= 1000 ? .glocke : .holzplatte, staerke: 1.0))
                naechster += 1
            }
            let n = min(block, anzahl - pos)
            mischer.fuelle(kanal + pos, anzahl: n, rate: rate)
            pos += n
        }
        let ausgabe = try AVAudioFile(forWriting: datei, settings: format.settings)
        try ausgabe.write(from: puffer)
    }

    private static func zusammenlegen(bild: URL, ton: URL, nach ziel: URL) throws {
        let mischung = AVMutableComposition()
        let bildQuelle = AVURLAsset(url: bild)
        let tonQuelle = AVURLAsset(url: ton)
        guard let bildSpur = bildQuelle.tracks(withMediaType: .video).first,
              let neueBildSpur = mischung.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw Panne.zusammenlegen }
        let laenge = bildQuelle.duration
        try neueBildSpur.insertTimeRange(CMTimeRange(start: .zero, duration: laenge), of: bildSpur, at: .zero)
        if let tonSpur = tonQuelle.tracks(withMediaType: .audio).first,
           let neueTonSpur = mischung.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let tonLaenge = CMTimeMinimum(laenge, tonQuelle.duration)
            try neueTonSpur.insertTimeRange(CMTimeRange(start: .zero, duration: tonLaenge), of: tonSpur, at: .zero)
        }
        guard let ausfuhr = AVAssetExportSession(asset: mischung, presetName: AVAssetExportPresetHighestQuality) else {
            throw Panne.zusammenlegen
        }
        ausfuhr.outputURL = ziel
        ausfuhr.outputFileType = .mp4
        let signal = DispatchSemaphore(value: 0)
        ausfuhr.exportAsynchronously { signal.signal() }
        signal.wait()
        guard ausfuhr.status == .completed else { throw Panne.zusammenlegen }
    }
}
