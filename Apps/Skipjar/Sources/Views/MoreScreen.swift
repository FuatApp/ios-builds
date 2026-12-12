import JarCore
import SwiftUI
import UIKit

/// Einstellungen: Spitzname, eigene Zahlen, Pro, Werbung/Tracking, Hilfe, Recht, Daten löschen.
struct MoreScreen: View {
    @Environment(Pantry.self) private var pantry
    @Environment(Till.self) private var till
    @Environment(Billboard.self) private var billboard
    @Environment(BuddyDesk.self) private var desk

    @State private var proOpen = false
    @State private var helpOpen = false
    @State private var habitsOpen = false
    @State private var wipeAsk = false
    @State private var nameDraft = ""

    var body: some View {
        NavigationStack {
            List {
                Section("more.you") {
                    TextField("setup.nickname.placeholder", text: $nameDraft)
                        .onSubmit { pantry.rename(nameDraft) }
                        .accessibilityIdentifier("more.nickname")
                    Button("more.habits") { habitsOpen = true }
                }
                Section("more.pro") {
                    Button {
                        proOpen = true
                    } label: {
                        HStack {
                            Text(LocalizedStringKey(till.ownsPro ? "more.pro.active" : "more.pro.get"))
                            Spacer()
                            if let price = till.priceText, !till.ownsPro { Text(price).foregroundStyle(JarInk.mint) }
                        }
                    }
                    .accessibilityIdentifier("more.pro")
                    Button("pro.restore") { Task { await till.pullBackPurchase() } }
                    if let notice = till.notice { Text(notice).font(.footnote) }
                }
                Section("more.buddy") {
                    Text(LocalizedStringKey(desk.onDevice ? "buddy.mode.model" : "buddy.mode.guide")).font(.footnote)
                }
                if billboard.showsSettingsRow {
                    Section("more.ads") {
                        Text(LocalizedStringKey("more.ads.answer." + billboard.answer.rawValue)).font(.footnote)
                        Button("more.ads.settings") {
                            if let target = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(target) }
                        }
                    }
                }
                Section("more.help") {
                    Button("help.open") { helpOpen = true }.accessibilityIdentifier("more.help")
                    Link("pro.privacy", destination: ProReceipt.privacyLink)
                    Link("pro.terms", destination: ProReceipt.eulaLink)
                    Link("more.contact", destination: URL(string: "mailto:info@saracai.de?subject=Skipjar")!)
                }
                Section {
                    Button("more.wipe", role: .destructive) { wipeAsk = true }
                } footer: {
                    Text(Phrase.format("more.footer", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"))
                }
            }
            .scrollContentBackground(.hidden)
            // iPad: Liste als lesbare Spalte statt über die ganze Breite; auf dem iPhone wirkungslos.
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .background(JarInk.aubergine.ignoresSafeArea())
            .navigationTitle(Text("tab.more"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(JarInk.aubergine, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) { BillboardStrip(spot: .more) }
            .onAppear { nameDraft = pantry.nickname }
            .sheet(isPresented: $proOpen) { ProReceipt() }
            .sheet(isPresented: $helpOpen) { HelpLines() }
            .sheet(isPresented: $habitsOpen) { HabitsSheet() }
            .confirmationDialog("more.wipe.ask", isPresented: $wipeAsk, titleVisibility: .visible) {
                Button("more.wipe.confirm", role: .destructive) {
                    pantry.wipe()
                    desk.clear()
                }
            }
        }
    }
}

/// Eigene Zahlen nachträglich ändern (wirkt auf alle Schätzungen).
struct HabitsSheet: View {
    @Environment(Pantry.self) private var pantry
    @Environment(\.dismiss) private var dismiss
    @State private var habits = Habits()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach([Vice.sugar, .alcohol, .scrolling, .custom], id: \.self) { vice in
                        Text(Phrase.lookup("vice.\(vice.rawValue).title")).font(.headline)
                        HabitSteppers(vice: vice, habits: $habits)
                    }
                    Text("setup.numbers.estimate").font(.footnote).opacity(0.7)
                }
                .padding(20)
            }
            .background(JarInk.aubergine.ignoresSafeArea())
            .foregroundStyle(JarInk.sugar)
            .navigationTitle(Text("more.habits"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("act.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("act.save") {
                        pantry.updateHabits(habits)
                        dismiss()
                    }
                }
            }
            .onAppear { habits = pantry.habits }
        }
    }
}
