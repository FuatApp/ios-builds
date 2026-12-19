import Testing
@testable import Doughy

/// Free = 1 aktiver Starter, max. 10 Brote gesamt. Bearbeiten/Löschen ist nie
/// gesperrt (wird an den Aufruforten nicht geprüft) — hier nur die pure Zähllogik.
struct FreeLimitTests {

    @Test func firstStarterIsAlwaysFree() {
        #expect(!FreeLimit.blocksNewStarter(activeStarterCount: 0))
    }

    @Test func secondStarterIsBlocked() {
        #expect(FreeLimit.blocksNewStarter(activeStarterCount: 1))
        #expect(FreeLimit.blocksNewStarter(activeStarterCount: 5))
    }

    @Test func bakesAreFreeUpToTen() {
        #expect(!FreeLimit.blocksNewBake(totalBakeCount: 0))
        #expect(!FreeLimit.blocksNewBake(totalBakeCount: 9))
    }

    @Test func eleventhBakeIsBlocked() {
        #expect(FreeLimit.blocksNewBake(totalBakeCount: 10))
        #expect(FreeLimit.blocksNewBake(totalBakeCount: 42))
    }

    @Test func limitsMatchDocumentedValues() {
        #expect(FreeLimit.maxActiveStartersFree == 1)
        #expect(FreeLimit.maxBakesFree == 10)
    }
}
