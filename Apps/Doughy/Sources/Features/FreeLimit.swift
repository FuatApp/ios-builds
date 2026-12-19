import Foundation

/// Free-Limit: 1 aktiver Starter, max. 10 Brote gesamt; Pro = unbegrenzt.
/// Der Kern (Füttern + Erinnerung für den 1. Starter) ist IMMER frei (3.1.1);
/// Bearbeiten/Löschen ist nie gesperrt. Muster wie Fangbuch: pures Enum, am
/// Aufrufort mit `subs.isPro` kombiniert.
enum FreeLimit {

    /// Maximal ein aktiver (nicht archivierter) Starter in Free.
    static let maxActiveStartersFree = 1

    /// Maximal 10 Brote gesamt in Free.
    static let maxBakesFree = 10

    /// True, wenn ein NEUER Starter das Free-Limit reißen würde.
    /// Archivierte Starter zählen nicht — Archivieren bleibt der faire Ausweg.
    static func blocksNewStarter(activeStarterCount: Int) -> Bool {
        activeStarterCount >= maxActiveStartersFree
    }

    /// True, wenn ein NEUES Brot das Free-Limit reißen würde.
    static func blocksNewBake(totalBakeCount: Int) -> Bool {
        totalBakeCount >= maxBakesFree
    }
}
