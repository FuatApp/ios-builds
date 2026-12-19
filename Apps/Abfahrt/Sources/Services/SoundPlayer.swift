import Foundation
import AVFoundation

/// Spielt die eigenen Klänge (Resources/Sounds/*.wav) und importierte Töne (App Group).
/// AVAudioSession/AVAudioPlayer laufen ausschließlich auf einer eigenen Queue —
/// im Main-Thread friert der Start auf CI-Simulatoren ohne Audiogerät ein.
final class SoundPlayer {
    static let shared = SoundPlayer()

    private let queue = DispatchQueue(label: "de.appsjedewoche.abfahrt.sound", qos: .userInitiated)
    private var player: AVAudioPlayer?   // nur auf `queue` anfassen
    private var token = 0                // nur auf `queue` anfassen

    private struct Started {
        var duration: TimeInterval
        var token: Int
    }

    /// Startet den Klang und kehrt erst nach seinem Ende zurück. In App Intents nötig:
    /// kehrt `perform()` zu früh zurück, kann iOS den Prozess anhalten und den Ton abschneiden.
    /// Rückgabe: wurde wirklich etwas abgespielt?
    @discardableResult
    func playAndWait(_ name: String) async -> Bool {
        await playAndWait(url: Self.url(for: name))
    }

    @discardableResult
    func playAndWait(source: SoundSource) async -> Bool {
        switch source {
        case .bundled(let name): return await playAndWait(url: Self.url(for: name))
        case .file(let fileName): return await playAndWait(url: CustomSoundFiles.url(for: fileName))
        }
    }

    /// Spielt `length` Sekunden ab `start` (Vorhören beim Zuschneiden).
    @discardableResult
    func playAndWait(url: URL?, start: TimeInterval = 0, length: TimeInterval? = nil) async -> Bool {
        let started: Started = await withCheckedContinuation { cont in
            queue.async {
                cont.resume(returning: self.startOnQueue(url, start: start, length: length))
            }
        }
        guard started.duration > 0 else { return false }
        try? await Task.sleep(nanoseconds: UInt64((started.duration + 0.3) * 1_000_000_000))
        queue.async { self.stopOnQueue(token: started.token) }
        return true
    }

    /// Probehören in der App (Rückkehr sofort, Abspielen im Hintergrund).
    func preview(_ name: String) {
        Task.detached(priority: .userInitiated) { await self.playAndWait(name) }
    }

    func preview(source: SoundSource) {
        Task.detached(priority: .userInitiated) { await self.playAndWait(source: source) }
    }

    func preview(url: URL, start: TimeInterval, length: TimeInterval) {
        Task.detached(priority: .userInitiated) { await self.playAndWait(url: url, start: start, length: length) }
    }

    private static func url(for name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "wav")
            ?? Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds")
    }

    private func startOnQueue(_ url: URL?, start: TimeInterval, length: TimeInterval?) -> Started {
        token += 1
        guard let url else { return Started(duration: 0, token: token) }
        do {
            player?.stop()
            let session = AVAudioSession.sharedInstance()
            // Andere Wiedergabe (Musik, Navigation) kurz leiser statt sie zu stoppen.
            try session.setCategory(.playback, mode: .default, options: [.duckOthers])
            try session.setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            p.volume = 0.9
            p.prepareToPlay()
            if start > 0 { p.currentTime = start }
            guard p.play() else { return Started(duration: 0, token: token) }
            player = p
            let rest = max(0, p.duration - start)
            return Started(duration: min(rest, length ?? rest), token: token)
        } catch {
            return Started(duration: 0, token: token)
        }
    }

    private func stopOnQueue(token: Int) {
        guard token == self.token else { return } // ein neuerer Klang läuft
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
