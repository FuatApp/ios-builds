import Foundation

/// Texte aus Localizable.strings des jeweiligen Bundles (App bzw. Widget).
enum Lingo {
    static func t(_ key: String) -> String {
        NSLocalizedString(key, tableName: nil, bundle: .main, value: key, comment: "")
    }

    static func f(_ key: String, _ values: CVarArg...) -> String {
        String(format: t(key), locale: Locale.current, arguments: values)
    }

    /// Zahl mit Tausenderpunkt der aktuellen Sprache (27.400 / 27,400).
    static func count(_ value: Int) -> String {
        value.formatted(.number.grouping(.automatic))
    }

    /// „18.000–27.000“
    static func span(_ low: Int, _ high: Int) -> String {
        count(low) + "–" + count(high)
    }
}
