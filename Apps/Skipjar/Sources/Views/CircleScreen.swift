import JarCore
import SwiftUI

/// Freunde-Runde: Rangliste „wer bricht zuerst“, Einladen, Stand teilen, Codes einfügen. Kein Server:
/// jeder teilt seinen Stand in den Gruppenchat, die anderen fügen ihn ein.
struct CircleScreen: View {
    @Environment(Pantry.self) private var pantry
    @State private var pasted = ""
    @State private var feedback: String?
    @Environment(\.horizontalSizeClass) private var widthClass

    var body: some View {
        NavigationStack {
            BalancedScroll {
                VStack(alignment: .leading, spacing: 18) {
                    if let pledge = pantry.focus {
                        Text(RoundText.title(pledge)).font(JarInk.display(26))
                        Text("circle.lead").font(.subheadline).opacity(0.8)
                        board(pledge)
                        shareRow(pledge)
                        pasteBox
                    } else {
                        Text("circle.none").font(.headline)
                    }
                }
                .padding(20)
                .frame(maxWidth: JarRoom.column(widthClass), alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(JarInk.aubergine.ignoresSafeArea())
            .foregroundStyle(JarInk.sugar)
            .navigationTitle(Text("tab.circle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(JarInk.aubergine, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) { BillboardStrip(spot: .circle) }
        }
    }

    private func board(_ pledge: Pledge) -> some View {
        let rows = pantry.standings(for: pledge)
        return Slab {
            VStack(spacing: 12) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { place, mate in
                    HStack(spacing: 12) {
                        Text("\(place + 1)").font(JarInk.figures(15)).frame(width: 22).opacity(0.7)
                        JarPicture(kept: mate.kept, slips: min(mate.slips, 3), capacity: pledge.length)
                            .frame(width: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mate.isSelf ? Phrase.format("circle.me", mate.nickname) : mate.nickname).font(.headline)
                            Text(MateText.line(mate, length: pledge.length)).font(.caption)
                                .foregroundStyle(mate.isBroken ? JarInk.coral : JarInk.sugar.opacity(0.75))
                        }
                        Spacer()
                        if !mate.isSelf {
                            Menu {
                                Button("circle.remove", role: .destructive) { pantry.dropMate(mate.nickname, from: pledge) }
                            } label: {
                                Image(systemName: "ellipsis").padding(8)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("circle.row.\(place + 1)")
                }
                if rows.count == 1 {
                    Text("circle.alone").font(.footnote).opacity(0.75)
                }
            }
        }
    }

    private func shareRow(_ pledge: Pledge) -> some View {
        let invite = Invitation(pledge: pledge, host: pantry.myStanding(for: pledge).nickname)
        let stand = pantry.myStanding(for: pledge)
        let inviteText = Phrase.format("circle.invite.message", RoundText.title(pledge), DayText.short(pledge.start),
                                       RoundCode.link(for: invite).absoluteString, RoundCode.text(for: invite))
        let standText = Phrase.format("circle.stand.message", stand.dayNumber, stand.kept, stand.slips,
                                      RoundCode.link(for: stand).absoluteString, RoundCode.text(for: stand))
        return VStack(spacing: 10) {
            ShareLink(item: inviteText) {
                Label("circle.invite", systemImage: "person.badge.plus").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(JarButtonStyle(tone: .mint))
            .accessibilityIdentifier("circle.invite")
            ShareLink(item: standText) {
                Label("circle.stand", systemImage: "arrow.up.message").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(JarButtonStyle(tone: .quiet))
            .accessibilityIdentifier("circle.stand")
            Text(RoundCode.text(for: invite))
                .font(JarInk.figures(12))
                .opacity(0.6)
                .textSelection(.enabled)
                .accessibilityIdentifier("circle.code")
        }
    }

    private var pasteBox: some View {
        Slab {
            VStack(alignment: .leading, spacing: 10) {
                Text("circle.paste.title").font(.headline)
                Text("circle.paste.hint").font(.footnote).opacity(0.75)
                HStack {
                    TextField("circle.paste.placeholder", text: $pasted, axis: .vertical)
                        .lineLimit(1...3)
                        .font(JarInk.figures(14))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("circle.paste.field")
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first { Task { @MainActor in pasted = first; take() } }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.capsule)
                }
                Button("circle.paste.use") { take() }
                    .buttonStyle(JarButtonStyle(tone: .quiet))
                    .accessibilityIdentifier("circle.paste.use")
                if let feedback {
                    Text(feedback).font(.footnote).foregroundStyle(JarInk.mint).accessibilityIdentifier("circle.feedback")
                }
            }
        }
    }

    private func take() {
        switch RoundCode.read(pasted) {
        case .standing(let stand)?:
            feedback = MateText.verdict(pantry.absorb(stand))
            pasted = ""
        case .invitation?:
            feedback = Phrase.lookup("circle.paste.isInvite")
        case nil:
            feedback = Phrase.lookup("code.problem")
        }
    }
}

/// Texte zu Freunden und eingefügten Ständen.
enum MateText {
    static func line(_ mate: Mate, length: Int) -> String {
        if mate.isBroken { return Phrase.format("mate.broken", mate.kept) }
        if mate.dayNumber == 0 { return Phrase.lookup("mate.waiting") }
        return Phrase.format("mate.line", mate.kept, mate.dayNumber, length, max(0, Pledge.standardJokers - mate.slips))
    }

    static func verdict(_ verdict: Huddle.Verdict) -> String {
        switch verdict {
        case .joined(let name): return Phrase.format("verdict.joined", name)
        case .refreshed(let name): return Phrase.format("verdict.refreshed", name)
        case .outdated(let name): return Phrase.format("verdict.outdated", name)
        case .otherRound: return Phrase.lookup("verdict.other")
        case .mine: return Phrase.lookup("verdict.mine")
        }
    }
}

/// Blatt für einen geöffneten Link: Einladung annehmen oder Stand übernehmen.
struct InboxSheet: View {
    @Environment(Pantry.self) private var pantry
    @Environment(Till.self) private var till
    @Environment(\.dismiss) private var dismiss
    let message: RoundMessage
    let done: (Bool) -> Void

    @State private var result: String?
    @State private var proOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch message {
            case .invitation(let invite):
                Text("inbox.invite.title").font(JarInk.display(28))
                Text(Phrase.format("inbox.invite.body", invite.host, Phrase.lookup("vice.\(invite.vice.rawValue).title"),
                                   DayText.span(invite.start, length: invite.length)))
                if pantry.setupDone {
                    Button {
                        switch pantry.join(invite, pro: till.ownsPro) {
                        case .joined, .alreadyIn:
                            done(true)
                            dismiss()
                        case .needsPro:
                            result = Phrase.lookup("inbox.needsPro")
                        }
                    } label: {
                        Text("inbox.join").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(JarButtonStyle(tone: .mint))
                } else {
                    Text("inbox.setupFirst").font(.subheadline).opacity(0.8)
                }
            case .standing(let stand):
                Text("inbox.stand.title").font(JarInk.display(28))
                Text(Phrase.format("inbox.stand.body", stand.nickname, stand.dayNumber, stand.kept, stand.slips))
                Button {
                    result = MateText.verdict(pantry.absorb(stand))
                    done(true)
                } label: {
                    Text("inbox.stand.take").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(JarButtonStyle(tone: .mint))
            }
            if let result {
                Text(result).font(.footnote).foregroundStyle(JarInk.mint)
                if result == Phrase.lookup("inbox.needsPro") {
                    Button("buddy.pro") { proOpen = true }
                }
            }
            Spacer()
            Button("act.close") { dismiss() }.frame(maxWidth: .infinity)
        }
        .padding(24)
        .background(JarInk.aubergine.ignoresSafeArea())
        .foregroundStyle(JarInk.sugar)
        .presentationDetents([.medium, .large])
        .sheet(isPresented: $proOpen) { ProReceipt() }
    }
}
