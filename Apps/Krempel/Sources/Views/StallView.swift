import SwiftUI
import KrempelCore

/// Stand legen: 3×4-Tischraster. Drag & Drop (Finger, Apple Pencil, Zeiger) UND Tippen-zum-Legen
/// (Stück antippen, dann Feld antippen). Vorschau-Werte und Synergien live aus `RunState.preview`.
struct StallView: View {
    @EnvironmentObject private var session: GameSession
    @State private var selectedUid: Int?

    var body: some View {
        if let run = session.run {
            let scores = Dictionary(uniqueKeysWithValues: session.previewScores.map { ($0.cell, $0) })
            let total = scores.values.reduce(0) { $0 + $1.value }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("stall.title")
                            .font(Fleamark.pixel(28, relativeTo: .title))
                        Spacer()
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("stall.total")
                                .font(.subheadline)
                                .foregroundStyle(Fleamark.inkSoft)
                            CoinLabel(amount: total, size: 26)
                                .accessibilityIdentifier("stall.total")
                        }
                    }
                    Text("stall.hint")
                        .font(.subheadline)
                        .foregroundStyle(Fleamark.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    grid(run: run, scores: scores)
                    stock(run: run)
                    HStack(spacing: 12) {
                        Button {
                            selectedUid = nil
                            session.autoArrange()
                        } label: {
                            Label("stall.auto", systemImage: "wand.and.stars")
                        }
                        .buttonStyle(.signQuiet)
                        .accessibilityIdentifier("stall.auto")
                        Button {
                            selectedUid = nil
                            session.openMarket()
                        } label: {
                            Text("stall.open")
                        }
                        .buttonStyle(.sign)
                        .accessibilityIdentifier("stall.open")
                    }
                }
                .padding(16)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("stall.root")
        }
    }

    // MARK: Raster

    private func grid(run: RunState, scores: [Int: CellScore]) -> some View {
        VStack(spacing: 6) {
            Text("stall.wall")
                .font(.subheadline)
                .foregroundStyle(Fleamark.inkSoft)
            ForEach([2, 1, 0], id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(0 ..< 4, id: \.self) { col in
                        let cell = row * 4 + col
                        StallCell(cell: cell,
                                  piece: cell < run.board.count ? run.board[cell] : nil,
                                  score: scores[cell],
                                  selectedUid: selectedUid,
                                  onTap: { tapCell(cell, run: run) },
                                  onDrop: { uid in
                                      session.place(uid: uid, at: cell)
                                      selectedUid = nil
                                  })
                    }
                }
            }
            Text("stall.front")
                .font(.subheadline)
                .foregroundStyle(Fleamark.inkSoft)
        }
        .padding(8)
        .background(woodTable)
        .overlay(Rectangle().strokeBorder(Fleamark.woodDark, lineWidth: 3))
    }

    @ViewBuilder
    private var woodTable: some View {
        if UIImage(named: "ui-wood") != nil {
            Image("ui-wood").resizable(resizingMode: .tile).interpolation(.none)
        } else {
            Fleamark.wood.opacity(0.35)
        }
    }

    private func tapCell(_ cell: Int, run: RunState) {
        let occupant = cell < run.board.count ? run.board[cell] : nil
        if let uid = selectedUid {
            if occupant?.uid == uid {
                selectedUid = nil
            } else {
                session.place(uid: uid, at: cell)
                selectedUid = nil
            }
        } else if let occupant {
            selectedUid = occupant.uid
            session.feedback.tap()
        }
    }

    // MARK: Lager

    private func stock(run: RunState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(String(format: String(localized: "stall.stock"), run.stock.count))
                    .font(.headline)
                Spacer()
                if let uid = selectedUid, let cell = run.board.firstIndex(where: { $0?.uid == uid }) {
                    Button {
                        session.unplace(cell: cell)
                        selectedUid = nil
                    } label: {
                        Label("stall.toStock", systemImage: "arrow.down.to.line")
                            .font(.headline)
                    }
                    .accessibilityIdentifier("stall.toStock")
                }
            }
            if run.stock.isEmpty {
                Text("stall.stock.empty")
                    .font(.subheadline)
                    .foregroundStyle(Fleamark.inkSoft)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 8)], spacing: 8) {
                    ForEach(Array(run.stock.enumerated()), id: \.element.uid) { index, piece in
                        stockTile(piece, run: run)
                            .accessibilityIdentifier("stall.stock.\(index)")
                    }
                }
            }
        }
        .plank(Fleamark.paperDeep)
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first, let uid = Int(raw),
                  let cell = run.board.firstIndex(where: { $0?.uid == uid }) else { return false }
            session.unplace(cell: cell)
            selectedUid = nil
            return true
        }
    }

    private func stockTile(_ piece: Owned, run: RunState) -> some View {
        let def = session.item(piece)
        let isSelected = selectedUid == piece.uid
        let base = def.map {
            BoardScorer.cellBase(item: $0, condition: piece.condition, act: run.act, curios: run.curios,
                                 catalog: session.catalog)
        } ?? 0
        return VStack(spacing: 2) {
            if let def {
                PixelArt(ArtName.item(def), size: 44, tint: Fleamark.tagColor(def.tag), letter: def.name(session.lang))
            }
            Text(base.grouped)
                .font(Fleamark.pixel(17, relativeTo: .subheadline))
                .monospacedDigit()
        }
        .frame(minWidth: 72, minHeight: 72)
        .background(isSelected ? Fleamark.awningCream : Fleamark.paper)
        .overlay(Rectangle().strokeBorder(isSelected ? Fleamark.awning : Fleamark.woodDark, lineWidth: isSelected ? 3 : 1))
        .contentShape(Rectangle())
        .onTapGesture {
            selectedUid = isSelected ? nil : piece.uid
            session.feedback.tap()
        }
        .draggable(String(piece.uid)) {
            if let def {
                PixelArt(ArtName.item(def), size: 56, tint: Fleamark.tagColor(def.tag), letter: def.name(session.lang))
            }
        }
        .hoverEffect()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(def?.name(session.lang) ?? piece.itemId), \(session.conditionName(piece.condition)), \(base)"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Ein Feld des Stands mit Vorschau-Wert und Synergie-Markern.
struct StallCell: View {
    @EnvironmentObject private var session: GameSession
    let cell: Int
    let piece: Owned?
    let score: CellScore?
    let selectedUid: Int?
    let onTap: () -> Void
    let onDrop: (Int) -> Void
    @State private var targeted = false

    private var boosts: [ChainStep] {
        (score?.chain ?? []).filter { $0.kind == .bonus || $0.kind == .mult || $0.kind == .boost }
    }

    var body: some View {
        let def = piece.flatMap { session.item($0) }
        let isSelected = piece != nil && piece?.uid == selectedUid
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 2) {
                if let def {
                    PixelArt(ArtName.item(def), size: 40, tint: Fleamark.tagColor(def.tag), letter: def.name(session.lang))
                    Text((score?.value ?? 0).grouped)
                        .font(Fleamark.pixel(17, relativeTo: .subheadline))
                        .monospacedDigit()
                        .foregroundStyle(boosts.isEmpty ? Fleamark.ink : Fleamark.moss)
                } else {
                    Image(systemName: selectedUid != nil ? "plus.square.dashed" : "square.dashed")
                        .font(.title2)
                        .foregroundStyle(Fleamark.inkSoft.opacity(0.7))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 78)
            if !boosts.isEmpty {
                synergyBadge
            }
        }
        .background(targeted ? Fleamark.awningCream : (piece == nil ? Fleamark.paper.opacity(0.75) : Fleamark.paper))
        .overlay(Rectangle().strokeBorder(isSelected ? Fleamark.awning : Fleamark.woodDark, lineWidth: isSelected ? 3 : 1))
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .modifier(CellDrag(piece: piece, def: def))
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first, let uid = Int(raw) else { return false }
            onDrop(uid)
            return true
        } isTargeted: { targeted = $0 }
        .hoverEffect()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(def))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("stall.cell.\(cell)")
    }

    /// Grün = Bonus, Rot = Abzug (z. B. Kitsch neben Kunst ×0,5).
    private var synergyBadge: some View {
        let negative = boosts.contains { $0.kind == .mult && $0.amount < 100 }
        return Text(verbatim: negative ? "−" : "+")
            .font(.headline.weight(.heavy))
            .foregroundStyle(.white)
            .frame(minWidth: 22, minHeight: 22)
            .background(negative ? Fleamark.awning : Fleamark.moss)
            .accessibilityIdentifier("stall.synergy.\(cell)")
    }

    private func accessibilityText(_ def: ItemDef?) -> Text {
        guard let def else { return Text("stall.cell.empty") }
        return Text(verbatim: "\(def.name(session.lang)), \((score?.value ?? 0).grouped)")
    }
}

/// Belegte Felder lassen sich auf andere Felder oder zurück ins Lager ziehen.
private struct CellDrag: ViewModifier {
    @EnvironmentObject private var session: GameSession
    let piece: Owned?
    let def: ItemDef?

    func body(content: Content) -> some View {
        if let piece {
            content.draggable(String(piece.uid)) {
                if let def {
                    PixelArt(ArtName.item(def), size: 56, tint: Fleamark.tagColor(def.tag), letter: def.name(session.lang))
                }
            }
        } else {
            content
        }
    }
}
