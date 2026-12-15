import Foundation

/// Free-Grenzen (3.1.1: Kern-Nutzen bleibt dauerhaft gratis, Pro ist die Mehrwert-Schicht).
/// Die 10-Einträge-Grenze zählt ALLE Items inkl. Archiv; Löschen macht Platz frei.
enum FreeLimits {
    static let maxItems = 10
    static let maxPhotosPerItem = 1
}
