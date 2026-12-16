import SwiftUI
import SwiftData
import StudioKit

struct StatsView: View {
    @Environment(SubscriptionManager.self) private var subs
    @Query private var books: [Book]
    @Query private var sessions: [ReadingSession]

    @State private var selectedTheme: CardTheme = .classic
    @State private var showPaywall = false
    @State private var renderedCard: Image?
    @State private var cardAppeared = false   // Sanfter Auftritt der Year-in-Books-Karte.

    private var stats: ReadingStats { ReadingStats(books: books, sessions: sessions) }
    private var year: Int { Calendar.current.component(.year, from: .now) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: StudioSpacing.lg) {
                    // Live-Vorschau der teilbaren Karte.
                    ShareCard {
                        cardContent(theme: effectiveTheme)
                    }
                    .padding(.top, StudioSpacing.md)
                    // Karte tritt beim Öffnen des Tabs sanft auf (scale + opacity).
                    .scaleEffect(cardAppeared ? 1 : 0.92)
                    .opacity(cardAppeared ? 1 : 0)
                    .onAppear {
                        withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) {
                            cardAppeared = true
                        }
                    }

                    themePicker
                    shareButton

                    statsGrid
                    detailStats
                }
                .padding(StudioSpacing.lg)
            }
            // Kein Werbeplatz, solange die Paywall offen ist.
            .safeAreaInset(edge: .bottom, spacing: 0) { MarginStrip(paused: showPaywall) }
            .navigationTitle("tab.stats")
            .paywall(isPresented: $showPaywall)
        }
    }

    private var effectiveTheme: CardTheme {
        // Pro-Themes nur anwenden, wenn Pro — sonst zurück auf classic (Vorschau bleibt ehrlich).
        (selectedTheme.isPro && !subs.isPro) ? .classic : selectedTheme
    }

    private func cardContent(theme: CardTheme) -> some View {
        YearInBooksCard(
            booksFinished: stats.booksFinishedThisYear.count,
            pagesRead: stats.pagesReadThisYear,
            minutesRead: stats.minutesReadThisYear,
            streak: stats.currentStreak,
            activeDays: stats.activeDaysThisYear,
            year: year,
            theme: theme
        )
    }

    private var themePicker: some View {
        HStack(spacing: StudioSpacing.md) {
            ForEach(CardTheme.allCases) { theme in
                Button {
                    if theme.isPro && !subs.isPro {
                        showPaywall = true
                    } else {
                        selectedTheme = theme
                        Haptics.selection()
                    }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Circle().fill(theme.gridColor).frame(width: 36, height: 36)
                            .overlay(Circle().stroke(.primary, lineWidth: selectedTheme == theme ? 2 : 0))
                        if theme.isPro && !subs.isPro {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.white)
                        }
                    }
                }
            }
        }
    }

    private var shareButton: some View {
        Group {
            if let renderedCard {
                ShareLink(item: renderedCard,
                          preview: SharePreview("Shelf", image: renderedCard)) {
                    Label("share.button", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.studio)
            } else {
                ProgressView()
            }
        }
        .task(id: renderTrigger) { await render() }
    }

    private var statsGrid: some View {
        VStack(spacing: StudioSpacing.md) {
            StudioCard {
                LabeledContent("stats.booksThisYear", value: "\(stats.booksFinishedThisYear.count)")
            }
            StudioCard {
                LabeledContent("stats.pagesThisYear", value: "\(stats.pagesReadThisYear)")
            }
            StudioCard {
                LabeledContent("stats.currentStreak", value: "\(stats.currentStreak)")
            }
        }
        // Statistik-Zahlen rollen, wenn neue Sessions/Bücher dazukommen.
        .contentTransition(.numericText())
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: stats.pagesReadThisYear)
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: stats.booksFinishedThisYear.count)
    }

    // Pro-Bereich: Detail-Statistik (Paywall-Versprechen Nr. 2 — muss real bleiben).
    @ViewBuilder
    private var detailStats: some View {
        if subs.isPro {
            VStack(spacing: StudioSpacing.md) {
                StudioCard {
                    LabeledContent("stats.minutesThisYear", value: "\(stats.minutesReadThisYear)")
                }
                StudioCard {
                    LabeledContent("stats.activeDays", value: "\(stats.activeDaysThisYear.count)")
                }
                StudioCard {
                    LabeledContent("stats.avgPagesPerDay", value: "\(avgPagesPerActiveDay)")
                }
            }
        } else {
            Button {
                showPaywall = true
            } label: {
                StudioCard {
                    Label("stats.detail.locked", systemImage: "lock.fill")
                        .font(.studioBody)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("stats.detail.locked")
        }
    }

    private var avgPagesPerActiveDay: Int {
        let days = stats.activeDaysThisYear.count
        return days > 0 ? stats.pagesReadThisYear / days : 0
    }

    // Re-render der Karte, wenn sich Theme/Pro/Daten ändern.
    private var renderTrigger: String {
        "\(effectiveTheme.rawValue)-\(subs.isPro)-\(books.count)-\(sessions.count)"
    }

    @MainActor
    private func render() async {
        let view = ShareCard { cardContent(theme: effectiveTheme) }
            .appConfig(.shelf)
        if let ui = ShareCardRenderer.image(from: view) {
            renderedCard = Image(uiImage: ui)
        }
    }
}
