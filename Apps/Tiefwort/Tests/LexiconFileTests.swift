import XCTest
import LotCore
@testable import Tiefwort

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
            XCTAssertTrue((2_500...6_000).contains(entries.count), "\(world): \(entries.count) Lerneinträge")
            XCTAssertEqual(Set(entries.map(\.id)).count, entries.count, "\(world): doppelte IDs")
            XCTAssertEqual(Set(entries.map(\.headKey)).count, entries.count, "\(world): doppelte Stichwörter")
            for entry in entries {
                XCTAssertFalse(entry.w.isEmpty, "\(world) \(entry.id): Stichwort leer")
                XCTAssertFalse(entry.def.isEmpty, "\(world) \(entry.id): Bedeutung leer")
                XCTAssertFalse(entry.pos.isEmpty, "\(world) \(entry.id): Wortart leer")
                XCTAssertTrue(entry.safe, "\(world) \(entry.id): nicht familientauglich")
                XCTAssertTrue((1_000...80_000).contains(entry.rank), "\(world) \(entry.id): Rang \(entry.rank)")
            }
            // Genug Duell-Vorrat ohne Stamm-Hinweis: je Rang-Schicht mindestens 80 Wörter, aus jedem Rang-Zehntel der Datei etwas.
            let supply = DuelDeck.supply(entries)
            XCTAssertGreaterThanOrEqual(supply.count / DuelDeck.questionCount, 80, "\(world): Duell-Vorrat \(supply.count)")
            let ordered = entries.sorted { ($0.rank, $0.id) < ($1.rank, $1.id) }
            let usable = Set(supply.map(\.id))
            for tenth in 0..<10 {
                let slice = ordered[(tenth * ordered.count / 10)..<((tenth + 1) * ordered.count / 10)]
                XCTAssertGreaterThanOrEqual(slice.filter { usable.contains($0.id) }.count, 50, "\(world): Rang-Zehntel \(tenth)")
            }
            let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
            for seed in UInt32(1)...8 {
                let questions = DuelDeck.questions(seed: seed, world: world, entries: entries)
                XCTAssertEqual(questions, DuelDeck.questions(seed: seed, world: world, entries: entries.reversed()))
                XCTAssertEqual(questions.count, 10)
                for question in questions {
                    XCTAssertEqual(Set(question.options).count, 4)
                    for option in question.options {
                        XCTAssertFalse(StemGuard.reveals(question.prompt, in: option), "\(world): \(question.prompt) – \(option)")
                    }
                }
            }
            for question in GlossQuiz.evening(Array(entries.prefix(60)), pool: entries, seed: 7) {
                guard let word = byID[question.entryID]?.w else { return XCTFail("Eintrag fehlt") }
                XCTAssertEqual(question.options.count, 4)
                XCTAssertFalse(StemGuard.reveals(word, in: question.prompt), "\(world) Abendrunde: \(word) – \(question.prompt)")
            }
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
