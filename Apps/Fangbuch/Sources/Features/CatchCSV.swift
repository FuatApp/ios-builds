import Foundation

/// CSV-Export der Fangliste (B5, Pro): RFC 4180, bewusst NICHT lokalisiert —
/// ISO-8601-Daten, Punkt-Dezimal und rohe Bezeichner sind maschinenlesbar
/// (Muster: Belegtresor CSVExporter).
enum CatchCSV {

    static let header = "Date,Time,Water,Species,Count,LengthCm,WeightGrams,Bait,Weather,AirTempCelsius,MoonPhase,Notes"

    /// Zeilen chronologisch aufsteigend (Tie-Break `createdAt`).
    static func csv(catches: [CatchInput], calendar: Calendar = .current) -> String {
        let dayFormatter = isoFormatter("yyyy-MM-dd", timeZone: calendar.timeZone)
        let timeFormatter = isoFormatter("HH:mm", timeZone: calendar.timeZone)

        var lines = [header]
        let sorted = catches.sorted {
            if $0.date != $1.date { return $0.date < $1.date }
            return $0.createdAt < $1.createdAt
        }
        for entry in sorted {
            let fields = [
                dayFormatter.string(from: entry.date),
                timeFormatter.string(from: entry.date),
                entry.waterName ?? "",
                entry.speciesName,
                String(entry.count),
                // String(format:) ohne Locale ist POSIX (Punkt-Dezimal) — maschinenlesbar.
                entry.lengthCm.map { String(format: "%.1f", $0) } ?? "",
                entry.weightGrams.map(String.init) ?? "",
                entry.bait ?? "",
                entry.weatherRaw ?? "",
                entry.airTempCelsius.map(String.init) ?? "",
                MoonPhase.phase(for: entry.date).rawValue,
                entry.notes ?? ""
            ]
            lines.append(fields.map(escaped).joined(separator: ","))
        }
        // RFC 4180: CRLF als Zeilentrenner.
        return lines.joined(separator: "\r\n")
    }

    /// Dateiname „Fangbuch-Export-2026-07-26.csv".
    static func fileName(now: Date = .now, calendar: Calendar = .current) -> String {
        "Fangbuch-Export-\(isoFormatter("yyyy-MM-dd", timeZone: calendar.timeZone).string(from: now)).csv"
    }

    /// RFC-4180-Quoting: Felder mit Komma, Anführungszeichen oder Zeilenumbruch werden
    /// gequotet; innere Anführungszeichen verdoppelt.
    static func escaped(_ field: String) -> String {
        let needsQuoting = field.contains(",") || field.contains("\"")
            || field.contains("\n") || field.contains("\r")
        guard needsQuoting else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func isoFormatter(_ format: String, timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }
}
