import XCTest
import LotCore
@testable import Wortlot

/// Prüft die echten Wortdaten im App-Bundle (Vertrag SPEC § 4), sobald sie vorhanden sind.
@MainActor
final class LexiconFileTests: XCTestCase {
    private var bundle: Bundle { Bundle(for: Logbook.self) }

    func testSoundingFilesKeepTheContract() throws {
        for world in WordWorld.allCases {
            guard StockShelf.url("test-\(world.rawValue)", in: bundle) != nil else {
                throw XCTSkip("test-\(world.rawValue).json noch nicht gebündelt")
            }
            let stock = try XCTUnwrap(StockShelf.sounding(world, in: bundle), "test-\(world.rawValue).json lesbar")
            XCTAssertEqual(stock.lang, world.rawValue)
            XCTAssertTrue((12...16).contains(stock.bands.count), "\(world): \(stock.bands.count) Bänder")
            var lastTo = 0
            var seen = Set<String>()
            for band in stock.bands {
                XCTAssertTrue((120...200).contains(band.words.count), "\(world) Band \(band.id): \(band.words.count) Wörter")
                XCTAssertGreaterThan(band.rankFrom, lastTo, "\(world) Band \(band.id) überlappt")
                XCTAssertGreaterThanOrEqual(band.rankTo, band.rankFrom)
                lastTo = band.rankTo
                for word in band.words {
                    XCTAssertFalse(word.trimmingCharacters(in: .whitespaces).isEmpty)
                    XCTAssertTrue(seen.insert(word.lowercased()).inserted, "\(world): Dublette \(word)")
                }
            }
            XCTAssertLessThanOrEqual(lastTo, stock.universe)
            XCTAssertGreaterThanOrEqual(stock.pseudo.count, 400, "\(world): Pseudowörter")
            XCTAssertEqual(Set(stock.pseudo.map { $0.lowercased() }).count, stock.pseudo.count, "\(world): Pseudo-Dubletten")
            XCTAssertTrue(Set(stock.pseudo.map { $0.lowercased() }).isDisjoint(with: seen), "\(world): Pseudowort ist echtes Testwort")
        }
    }

    func testLearnFilesKeepTheContract() throws {
        for world in WordWorld.allCases {
            guard StockShelf.url("learn-\(world.rawValue)", in: bundle) != nil else {
                throw XCTSkip("learn-\(world.rawValue).json noch nicht gebündelt")
            }
            let entries = StockShelf.gloss(world, in: bundle)
            XCTAssertTrue((2_500...3_000).contains(entries.count), "\(world): \(entries.count) Lerneinträge")
            XCTAssertEqual(Set(entries.map(\.id)).count, entries.count, "\(world): doppelte IDs")
            XCTAssertEqual(Set(entries.map(\.headKey)).count, entries.count, "\(world): doppelte Stichwörter")
            for entry in entries {
                XCTAssertFalse(entry.w.isEmpty, "\(world) \(entry.id): Stichwort leer")
                XCTAssertFalse(entry.def.isEmpty, "\(world) \(entry.id): Bedeutung leer")
                XCTAssertFalse(entry.pos.isEmpty, "\(world) \(entry.id): Wortart leer")
                XCTAssertTrue(entry.safe, "\(world) \(entry.id): nicht familientauglich")
                XCTAssertTrue((1_000...80_000).contains(entry.rank), "\(world) \(entry.id): Rang \(entry.rank)")
            }
            // Genug Wörter für Duell und Tageswort.
            XCTAssertEqual(DuelDeck.questions(seed: 1, world: world, entries: entries).count, 10)
        }
    }

    func testAttributionNamesWiktionaryAndLicense() throws {
        guard let text = Logbook(shelf: WordShelf(bundle: bundle), inMemory: true).shelf.bundledText("ATTRIBUTION", "txt") else {
            throw XCTSkip("ATTRIBUTION.txt noch nicht gebündelt")
        }
        XCTAssertTrue(text.contains("Wiktionary"))
        XCTAssertTrue(text.contains("CC BY-SA"))
        XCTAssertNotNil(WordShelf(bundle: bundle).bundledText("Fraunces-OFL", "txt"), "Schrift-Lizenz gebündelt")
    }
}
