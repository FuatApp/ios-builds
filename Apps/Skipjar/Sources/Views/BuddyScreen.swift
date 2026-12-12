import JarCore
import SwiftUI

/// Gespräch mit dem Begleiter. Keine Werbung auf dieser Seite.
struct BuddyScreen: View {
    @Environment(Pantry.self) private var pantry
    @Environment(Till.self) private var till
    @Environment(Billboard.self) private var billboard
    @Environment(BuddyDesk.self) private var desk

    @State private var draft = ""
    @State private var waveOpen = false
    @State private var helpOpen = false
    @State private var proOpen = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { scroller in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            intro
                            ForEach(desk.lines) { line in
                                bubble(line).id(line.id)
                            }
                            if desk.thinking {
                                ProgressView().tint(JarInk.mint).padding(.leading, 8)
                            }
                        }
                        .padding(16)
                        // iPad: Gespräch als lesbare Spalte; auf dem iPhone wirkungslos.
                        .frame(maxWidth: 760)
                        .frame(maxWidth: .infinity)
                    }
                    .onChange(of: desk.lines.count) { _, _ in
                        if let last = desk.lines.last { withAnimation { scroller.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                composer
            }
            .background(JarInk.aubergine.ignoresSafeArea())
            .foregroundStyle(JarInk.sugar)
            .navigationTitle(Text("tab.buddy"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(JarInk.aubergine, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        waveOpen = true
                    } label: {
                        Label("buddy.wave", systemImage: "water.waves")
                    }
                    .accessibilityIdentifier("buddy.wave")
                }
            }
            .sheet(isPresented: $waveOpen) { WaveExercise() }
            .sheet(isPresented: $helpOpen) { HelpLines() }
            .sheet(isPresented: $proOpen) { ProReceipt() }
            .onChange(of: desk.helpRequested) { _, wanted in
                if wanted {
                    helpOpen = true
                    desk.helpRequested = false
                }
            }
            .onAppear { billboard.refreshVideoOffer() }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(LocalizedStringKey(desk.onDevice ? "buddy.mode.model" : "buddy.mode.guide")).font(.footnote)
            } icon: {
                Image(systemName: "lock.iphone")
            }
            .foregroundStyle(JarInk.mint)
            .accessibilityIdentifier("buddy.mode")
            Text("buddy.intro").font(.subheadline).opacity(0.85)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(["buddy.starter.urge", "buddy.starter.party", "buddy.starter.slip", "buddy.starter.proud"], id: \.self) { key in
                        Button {
                            Task { await send(Phrase.lookup(key)) }
                        } label: {
                            Text(LocalizedStringKey(key)).font(.footnote).padding(.horizontal, 12).padding(.vertical, 8)
                        }
                        .buttonStyle(JarButtonStyle(tone: .quiet))
                        .accessibilityIdentifier(key)
                    }
                }
            }
        }
        .padding(.bottom, 6)
    }

    private func bubble(_ line: ChatLine) -> some View {
        HStack {
            if line.speaker == .me { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 8) {
                Text(line.text)
                    .font(.body)
                    .foregroundStyle(line.speaker == .me ? JarInk.aubergine : JarInk.sugar)
                if line.speaker == .safety {
                    Button("help.open") { helpOpen = true }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(JarInk.coral)
                }
            }
            .padding(12)
            .background(color(for: line.speaker), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityIdentifier(line.speaker == .me ? "buddy.line.me" : "buddy.line.reply")
            if line.speaker != .me { Spacer(minLength: 40) }
        }
    }

    private func color(for speaker: ChatLine.Speaker) -> Color {
        switch speaker {
        case .me: return JarInk.mint
        case .buddy: return JarInk.plum
        case .safety: return JarInk.plum.opacity(0.9)
        }
    }

    private var composer: some View {
        VStack(spacing: 6) {
            if let left = pantry.buddyLeft(pro: till.ownsPro) {
                HStack {
                    Text(Phrase.format("buddy.left", left)).font(.caption).opacity(0.7)
                    Spacer()
                    if left == 0 {
                        if billboard.videoOffered {
                            Button("buddy.video") {
                                billboard.playVideo { earned in if earned { pantry.grantBuddyBonus() } }
                            }
                            .font(.caption.weight(.semibold))
                        }
                        Button("buddy.pro") { proOpen = true }.font(.caption.weight(.semibold))
                    }
                }
            }
            HStack(spacing: 8) {
                TextField("buddy.placeholder", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($typing)
                    .padding(10)
                    .background(JarInk.plum, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityIdentifier("buddy.input")
                Button {
                    let text = draft
                    draft = ""
                    Task { await send(text) }
                } label: {
                    Image(systemName: "arrow.up").font(.headline).frame(width: 44, height: 44)
                }
                .buttonStyle(JarButtonStyle(tone: .mint))
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || desk.thinking)
                .accessibilityLabel(Text("buddy.send"))
                .accessibilityIdentifier("buddy.send")
            }
            Text("buddy.disclaimer").font(.caption2).opacity(0.6).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(JarInk.aubergine)
    }

    private func send(_ text: String) async {
        let context: BuddyContext
        if let pledge = pantry.focus {
            let me = pantry.myStanding(for: pledge)
            context = BuddyContext(vice: pledge.vice, dayNumber: max(1, me.dayNumber), length: pledge.length,
                                   kept: pledge.keptDays, slips: pledge.slips, german: Phrase.german)
        } else {
            context = BuddyContext(vice: .sugar, dayNumber: 1, length: 31, kept: 0, slips: 0, german: Phrase.german)
        }
        _ = await desk.send(text, context: context, left: pantry.buddyLeft(pro: till.ownsPro)) {
            pantry.noteBuddyMessage()
        }
    }
}

/// Hilfe-Seite: Hinweise und Telefonnummern, ohne Werbung, immer erreichbar.
struct HelpLines: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("help.lead")
                    Text("safety.alcohol.note")
                }
                Section("help.germany") {
                    call("help.de.addiction", number: "01806313031", shown: "01806 313031")
                    call("help.de.crisis", number: "08001110111", shown: "0800 111 0 111")
                    call("help.emergency.eu", number: "112", shown: "112")
                }
                Section("help.us") {
                    call("help.us.samhsa", number: "18006624357", shown: "1-800-662-4357")
                    call("help.us.crisis", number: "988", shown: "988")
                    call("help.emergency.us", number: "911", shown: "911")
                }
                Section {
                    Text("help.footer").font(.footnote)
                }
            }
            .scrollContentBackground(.hidden)
            .background(JarInk.aubergine.ignoresSafeArea())
            .navigationTitle(Text("help.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("act.close") { dismiss() } }
            }
            .accessibilityIdentifier("help.root")
        }
    }

    private func call(_ title: LocalizedStringKey, number: String, shown: String) -> some View {
        Link(destination: URL(string: "tel:\(number)")!) {
            HStack {
                Text(title)
                Spacer()
                Text(shown).font(JarInk.figures(15)).foregroundStyle(JarInk.mint)
            }
        }
    }
}
