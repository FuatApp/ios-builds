import SwiftUI
import KrempelCore

/// Auspacken: Jedes Stück steckt in Zeitungspapier. Antippen oder Wischen reißt es auf (Haptik + Knistern).
struct UnpackView: View {
    @EnvironmentObject private var session: GameSession
    let pieces: [Owned]
    @State private var opened: Set<Int> = []

    private var allOpen: Bool { pieces.allSatisfy { opened.contains($0.uid) } }

    var body: some View {
        ZStack {
            Fleamark.woodDark.opacity(0.55).ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: 16) {
                Text("unpack.title")
                    .font(Fleamark.pixel(28, relativeTo: .title))
                    .foregroundStyle(Fleamark.ink)
                Text("unpack.hint")
                    .font(.subheadline)
                    .foregroundStyle(Fleamark.inkSoft)
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                        ForEach(Array(pieces.enumerated()), id: \.element.uid) { index, piece in
                            WrappedPiece(piece: piece, isOpen: opened.contains(piece.uid)) {
                                tear(piece)
                            }
                            .accessibilityIdentifier("unpack.piece.\(index)")
                        }
                    }
                    .padding(4)
                }
                .frame(maxHeight: 460)
                HStack(spacing: 12) {
                    if !allOpen {
                        Button("unpack.all") {
                            for piece in pieces where !opened.contains(piece.uid) { tear(piece) }
                        }
                        .buttonStyle(.signWood)
                        .accessibilityIdentifier("unpack.all")
                    }
                    Button {
                        if !allOpen {
                            for piece in pieces where !opened.contains(piece.uid) { tear(piece) }
                        }
                        session.unpacking = nil
                    } label: {
                        Text("unpack.done")
                    }
                    .buttonStyle(.sign)
                    .accessibilityIdentifier("unpack.done")
                }
            }
            .padding(18)
            .frame(maxWidth: 620)
            .plank(Fleamark.paper)
            .padding(16)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("unpack.root")
    }

    private func tear(_ piece: Owned) {
        guard !opened.contains(piece.uid) else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            _ = opened.insert(piece.uid)
        }
        session.feedback.tear()
        session.feedback.play(.crackle)
    }
}

/// Ein eingewickeltes Stück. Tippen oder Wischen (auch Pencil/Zeiger) reißt das Papier in zwei Hälften auf.
struct WrappedPiece: View {
    @EnvironmentObject private var session: GameSession
    let piece: Owned
    let isOpen: Bool
    let onTear: () -> Void

    var body: some View {
        let def = session.item(piece)
        ZStack {
            VStack(spacing: 6) {
                if let def {
                    PixelArt(ArtName.item(def), size: 64, tint: Fleamark.tagColor(def.tag), letter: def.name(session.lang))
                    Text(def.name(session.lang))
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.9)
                    Text(verbatim: "\(session.catalog.tagName(def.tag, session.lang)) · \(session.conditionName(piece.condition))")
                        .font(.subheadline)
                        .foregroundStyle(Fleamark.inkSoft)
                    CoinLabel(amount: BoardScorer.cellBase(item: def, condition: piece.condition,
                                                           act: session.run?.act ?? 1,
                                                           curios: session.run?.curios ?? [],
                                                           catalog: session.catalog), size: 20)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 170)
            .background(Fleamark.awningCream)
            .opacity(isOpen ? 1 : 0)

            // Zeitungspapier in zwei Hälften.
            HStack(spacing: 0) {
                paperHalf.offset(x: isOpen ? -90 : 0).rotationEffect(.degrees(isOpen ? -14 : 0))
                paperHalf.offset(x: isOpen ? 90 : 0).rotationEffect(.degrees(isOpen ? 12 : 0))
            }
            .opacity(isOpen ? 0 : 1)
            .allowsHitTesting(!isOpen)
            .overlay {
                if !isOpen {
                    Text("unpack.tap")
                        .font(.headline)
                        .foregroundStyle(Fleamark.ink)
                        .padding(6)
                        .background(Fleamark.paper)
                }
            }
        }
        .frame(minHeight: 170)
        .clipped()
        .overlay(Rectangle().strokeBorder(Fleamark.woodDark, lineWidth: 2))
        .contentShape(Rectangle())
        .onTapGesture { onTear() }
        .gesture(DragGesture(minimumDistance: 12).onEnded { _ in onTear() })
        .hoverEffect()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTear() }
    }

    private var paperHalf: some View {
        ZStack {
            if UIImage(named: "ui-paper") != nil {
                Image("ui-paper")
                    .resizable(resizingMode: .tile)
                    .interpolation(.none)
            } else {
                Fleamark.paperDeep
                VStack(spacing: 7) {
                    ForEach(0 ..< 9, id: \.self) { _ in
                        Rectangle().fill(Fleamark.inkSoft.opacity(0.35)).frame(height: 3)
                    }
                }
                .padding(10)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 170)
        .overlay(Rectangle().strokeBorder(Fleamark.inkSoft.opacity(0.5), lineWidth: 1))
    }
}
