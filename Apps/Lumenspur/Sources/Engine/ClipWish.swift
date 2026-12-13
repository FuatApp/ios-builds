import CoreText
import Foundation
import LumenCore
import UIKit

/// Welche Fassung des Clips „So entstand es“ gewünscht ist.
struct ClipWish: Equatable {
    /// 12 statt 6 Sekunden.
    var long: Bool
    /// Mitlaufende Belichtungsuhr und Schlusszeile.
    var captioned: Bool
    /// Schriftzug „Lumenspur“ am Ende (Gratisversion).
    var signed: Bool

    static let free = ClipWish(long: false, captioned: true, signed: true)
    /// Was ein Probe-Gutschein zeigt.
    static let taster = ClipWish(long: true, captioned: true, signed: false)

    var needsPro: Bool { long || !captioned || !signed }

    func recipe(seconds: Double) -> StoryRecipe {
        StoryRecipe(motion: long ? 10.2 : 4.5, hold: long ? 1.8 : 1.5, caption: captioned ? caption(seconds: seconds) : nil)
    }

    private func caption(seconds: Double) -> StoryCaption {
        StoryCaption(clock: ClockText.span, closing: Self.closingLine(seconds: seconds),
                     signature: signed ? "Lumenspur" : nil,
                     clockFont: UIFont.monospacedSystemFont(ofSize: 52, weight: .medium) as CTFont,
                     textFont: UIFont.systemFont(ofSize: 62, weight: .semibold) as CTFont)
    }

    /// „Ein Foto aus 12 Sekunden“, ab einer Minute „Ein Foto aus 3:20 Minuten“.
    static func closingLine(seconds: Double) -> String {
        let whole = max(Int(seconds.rounded()), 1)
        if whole == 1 { return String(localized: "clip.closing.one") }
        if whole < 60 { return String(format: String(localized: "clip.closing.seconds"), "\(whole)") }
        return String(format: String(localized: "clip.closing.minutes"), String(format: "%d:%02d", whole / 60, whole % 60))
    }
}
