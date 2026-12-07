import SwiftUI
import KrempelCore

/// Ein laufender Lauf: Kopfleiste (Akt, Tag, Wetter, Kasse, Miete) und der Screen zur Phase.
struct RunView: View {
    @EnvironmentObject private var session: GameSession
    @State private var confirmAbandon = false

    var body: some View {
        if let run = session.run {
            VStack(spacing: 0) {
                AwningStripe()
                if run.phase != .ended {
                    topBar(run)
                }
                phaseView(run)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay {
                if let pieces = session.unpacking, !pieces.isEmpty {
                    UnpackView(pieces: pieces)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: session.unpacking?.count)
            .confirmationDialog(Text("run.abandon.title"), isPresented: $confirmAbandon, titleVisibility: .visible) {
                Button("run.abandon.confirm", role: .destructive) { session.abandonRun() }
                Button("common.cancel", role: .cancel) {}
            } message: {
                Text("run.abandon.body")
            }
        } else {
            VStack(spacing: 16) {
                Text("run.none")
                Button("common.back") { session.route = .start }
                    .buttonStyle(.sign)
            }
            .padding(24)
        }
    }

    @ViewBuilder
    private func phaseView(_ run: RunState) -> some View {
        switch run.phase {
        case .shopping:
            ShopView()
        case .arranging:
            StallView()
        case .market:
            MarketView()
        case .evening:
            EveningView()
        case .ended:
            RunEndView()
        }
    }

    private func topBar(_ run: RunState) -> some View {
        HStack(spacing: 10) {
            Button {
                session.leaveRun()
            } label: {
                Image(systemName: "house.fill")
                    .font(.title3.weight(.bold))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("run.menu.start"))
            .accessibilityIdentifier("run.home")
            Button {
                confirmAbandon = true
            } label: {
                Image(systemName: "flag.fill")
                    .font(.title3.weight(.bold))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("run.menu.abandon"))
            .accessibilityIdentifier("run.abandon")

            VStack(alignment: .leading, spacing: 0) {
                Text(String(format: String(localized: "run.actDay"), run.act, run.day))
                    .font(Fleamark.pixel(20, relativeTo: .headline))
                if let weather = session.weatherDef(run.weatherId) {
                    HStack(spacing: 4) {
                        PixelArt(ArtName.weather(weather.id), size: 18, tint: Fleamark.slate, letter: weather.name(session.lang))
                        Text(weather.name(session.lang))
                            .font(.subheadline)
                            .foregroundStyle(Fleamark.inkSoft)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                CoinLabel(amount: run.cash, size: 24)
                    .accessibilityIdentifier("run.cash")
                Text(String(format: String(localized: "run.rentDue"), run.rentDue.grouped, run.daysLeftInAct))
                    .font(.subheadline)
                    .foregroundStyle(run.cash >= run.rentDue ? Fleamark.moss : Fleamark.awning)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Fleamark.paperDeep)
        .overlay(alignment: .bottom) { Rectangle().fill(Fleamark.woodDark).frame(height: 2) }
    }
}
