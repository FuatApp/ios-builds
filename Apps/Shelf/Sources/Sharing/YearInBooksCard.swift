import SwiftUI
import StudioKit

/// Das virale „Vorzeig-Artefakt": eine schöne, teilbare Jahres-Karte.
/// Kostenlos in 1 Stil; weitere Themes hinter der Paywall.
struct YearInBooksCard: View {
    let booksFinished: Int
    let pagesRead: Int
    let minutesRead: Int
    let streak: Int
    let activeDays: Set<Int>
    let year: Int
    var theme: CardTheme = .classic

    var body: some View {
        VStack(spacing: StudioSpacing.lg) {
            Text("card.year \(String(year))")
                .font(.system(.title, design: .rounded, weight: .heavy))
                .foregroundStyle(theme.foreground)

            HStack(spacing: StudioSpacing.xl) {
                stat("\(booksFinished)", "card.books")
                stat("\(pagesRead)", "card.pages")
                stat("\(streak)", "card.streak")
            }

            StreakGrid(activeDays: activeDays, color: theme.gridColor)
                .frame(height: 84)

            Text("card.hours \(minutesRead / 60)")
                .font(.studioCaption)
                .foregroundStyle(theme.foreground.opacity(0.8))
        }
    }

    private func stat(_ value: String, _ key: LocalizedStringKey) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(theme.foreground)
            Text(key).font(.caption2).foregroundStyle(theme.foreground.opacity(0.7))
        }
    }
}

/// GitHub-artiges Aktivitäts-Grid (wie HabitKit) — 53 Wochen × 7 Tage.
struct StreakGrid: View {
    let activeDays: Set<Int>
    var color: Color

    var body: some View {
        GeometryReader { geo in
            let columns = 53
            let spacing: CGFloat = 2
            let cell = (geo.size.width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
            HStack(spacing: spacing) {
                ForEach(0..<columns, id: \.self) { week in
                    VStack(spacing: spacing) {
                        ForEach(0..<7, id: \.self) { day in
                            let ordinal = week * 7 + day + 1
                            RoundedRectangle(cornerRadius: 2)
                                .fill(activeDays.contains(ordinal) ? color : color.opacity(0.15))
                                .frame(width: cell, height: cell)
                        }
                    }
                }
            }
        }
    }
}

enum CardTheme: String, CaseIterable, Identifiable {
    case classic, midnight, sunset
    var id: String { rawValue }

    /// Nur `classic` ist frei; die anderen sind Pro.
    var isPro: Bool { self != .classic }

    var foreground: Color {
        switch self {
        case .classic: return .primary
        case .midnight: return .white
        case .sunset: return .white
        }
    }
    var gridColor: Color {
        switch self {
        case .classic: return Color(red: 0.83, green: 0.45, blue: 0.27)
        case .midnight: return Color(red: 0.4, green: 0.7, blue: 1.0)
        case .sunset: return Color(red: 1.0, green: 0.7, blue: 0.3)
        }
    }
}
