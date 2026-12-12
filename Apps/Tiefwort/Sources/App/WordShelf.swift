import Foundation
import LotCore

/// Hält die Wortdaten beider Welten, einmal geladen.
@MainActor
final class WordShelf {
    private var glossCache: [WordWorld: [GlossEntry]] = [:]
    private var indexCache: [WordWorld: [String: GlossEntry]] = [:]
    private var stockCache: [WordWorld: SoundingStock] = [:]
    private let bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    func gloss(_ world: WordWorld) -> [GlossEntry] {
        if let cached = glossCache[world] { return cached }
        let loaded = StockShelf.gloss(world, in: bundle)
        glossCache[world] = loaded
        return loaded
    }

    func entry(_ id: String, in world: WordWorld) -> GlossEntry? {
        if indexCache[world] == nil {
            indexCache[world] = Dictionary(gloss(world).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
        return indexCache[world]?[id]
    }

    func stock(_ world: WordWorld) -> SoundingStock? {
        if let cached = stockCache[world] { return cached }
        guard let loaded = StockShelf.sounding(world, in: bundle) else { return nil }
        stockCache[world] = loaded
        return loaded
    }

    /// Offene Wortdaten samt Lizenzhinweis: genau die Dateien aus dem App-Paket, zum Weitergeben (CC BY-SA 4.0).
    var openWordFiles: [URL] {
        [("test-de", "json"), ("test-en", "json"), ("learn-de", "json"), ("learn-en", "json"), ("ATTRIBUTION", "txt")]
            .compactMap { name, ext in
                bundle.url(forResource: name, withExtension: ext)
                    ?? bundle.url(forResource: name, withExtension: ext, subdirectory: "Lexicon")
            }
    }

    /// Text der Quellen-Datei (ATTRIBUTION.txt) und des Schrift-Lizenztexts.
    func bundledText(_ name: String, _ ext: String) -> String? {
        let url = bundle.url(forResource: name, withExtension: ext)
            ?? bundle.url(forResource: name, withExtension: ext, subdirectory: "Lexicon")
            ?? bundle.url(forResource: name, withExtension: ext, subdirectory: "Fonts")
        guard let url else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}
