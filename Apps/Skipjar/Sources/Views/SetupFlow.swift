import JarCore
import SwiftUI

/// Einrichten in drei Schritten: was weglassen → wann → eigene Zahlen und Spitzname.
/// Mit einem Einladungs-Code springt man direkt zu Schritt 3 und tritt der Runde bei.
struct SetupFlow: View {
    @Environment(Pantry.self) private var pantry
    @Environment(Till.self) private var till

    @State private var step = 0
    @State private var vice = Vice.sugar
    @State private var stretch = Stretch.january
    @State private var habits = Habits()
    @State private var nickname = ""
    @State private var invite: Invitation?
    @State private var codeText = ""
    @State private var codeProblem = false

    var body: some View {
        VStack(spacing: 0) {
            progress
            BalancedScroll {
                VStack(alignment: .leading, spacing: 22) {
                    switch step {
                    case 0: viceStep
                    case 1: windowStep
                    default: numbersStep
                    }
                }
                .padding(24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            footer
        }
        .background(JarInk.aubergine.ignoresSafeArea())
        .foregroundStyle(JarInk.sugar)
    }

    // MARK: Schritte

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(index <= step ? JarInk.mint : JarInk.plum)
                    .frame(height: 5)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
    }

    private var viceStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("setup.vice.title").font(JarInk.display(32))
            Text("setup.vice.lead").foregroundStyle(JarInk.sugar.opacity(0.8))
            ForEach([Vice.sugar, .alcohol, .scrolling], id: \.self) { option in
                Button {
                    vice = option
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: ViceLook.symbol(option))
                            .font(.title2)
                            .frame(width: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Phrase.lookup("vice.\(option.rawValue).title")).font(.headline)
                            Text(Phrase.lookup("vice.\(option.rawValue).hint")).font(.subheadline).opacity(0.75)
                        }
                        Spacer()
                        Image(systemName: vice == option ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(vice == option ? JarInk.mint : JarInk.sugar.opacity(0.4))
                    }
                    .padding(16)
                    .background(JarInk.plum, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(vice == option ? JarInk.mint : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("setup.vice.\(option.rawValue)")
            }
            Slab {
                VStack(alignment: .leading, spacing: 10) {
                    Text("setup.invite.title").font(.headline)
                    HStack {
                        TextField("setup.invite.placeholder", text: $codeText)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(JarInk.figures(15))
                            .accessibilityIdentifier("setup.invite.field")
                        PasteButton(payloadType: String.self) { pasted in
                            if let first = pasted.first { Task { @MainActor in codeText = first; takeCode() } }
                        }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.capsule)
                    }
                    Button("setup.invite.use") { takeCode() }
                        .buttonStyle(JarButtonStyle(tone: .quiet))
                        .accessibilityIdentifier("setup.invite.use")
                    if codeProblem {
                        Text("code.problem").font(.footnote).foregroundStyle(JarInk.coral)
                    }
                }
            }
        }
    }

    private var windowStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("setup.window.title").font(JarInk.display(32))
            ForEach([Stretch.january, .lent, .thirty], id: \.self) { option in
                let window = Season.window(option, from: pantry.today)
                Button {
                    stretch = option
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(Phrase.lookup("stretch.\(option.rawValue).title")).font(.headline)
                            Spacer()
                            Image(systemName: stretch == option ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(stretch == option ? JarInk.mint : JarInk.sugar.opacity(0.4))
                        }
                        Text(DayText.span(window.start, length: window.length)).font(.subheadline).opacity(0.8)
                        Text(DayText.startsIn(window.start, today: pantry.today)).font(.footnote).foregroundStyle(JarInk.mint)
                    }
                    .padding(16)
                    .background(JarInk.plum, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(stretch == option ? JarInk.mint : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("setup.stretch.\(option.rawValue)")
            }
            Text("setup.window.jokers").font(.footnote).opacity(0.75)
        }
    }

    private var numbersStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("setup.numbers.title").font(JarInk.display(32))
            if let invite {
                Slab {
                    Text(Phrase.format("setup.invite.joining", invite.host, Phrase.lookup("vice.\(invite.vice.rawValue).title")))
                        .font(.subheadline)
                }
            }
            Slab {
                VStack(alignment: .leading, spacing: 8) {
                    Text("setup.nickname").font(.headline)
                    TextField("setup.nickname.placeholder", text: $nickname)
                        .textInputAutocapitalization(.words)
                        .padding(12)
                        .background(JarInk.aubergine, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityIdentifier("setup.nickname")
                    Text("setup.nickname.hint").font(.footnote).opacity(0.7)
                }
            }
            HabitSteppers(vice: invite?.vice ?? vice, habits: $habits)
            Text("setup.numbers.estimate").font(.footnote).opacity(0.7)
            if (invite?.vice ?? vice) == .alcohol {
                Slab {
                    Label { Text("safety.alcohol.note").font(.footnote) } icon: {
                        Image(systemName: "stethoscope").foregroundStyle(JarInk.coral)
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if step > 0 {
                Button {
                    step = invite != nil ? 0 : step - 1
                    if step == 0 { invite = nil }
                } label: {
                    Image(systemName: "chevron.left").frame(width: 50, height: 50)
                }
                .buttonStyle(JarButtonStyle(tone: .quiet))
                .accessibilityLabel(Text("setup.goBack"))
            }
            Button {
                stepForward()
            } label: {
                Text(LocalizedStringKey(step < 2 ? "setup.forward" : "setup.start"))
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(JarButtonStyle(tone: .mint))
            .disabled(step == 2 && nickname.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityIdentifier(step < 2 ? "setup.forward" : "setup.start")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(JarInk.aubergine)
    }

    // MARK: Aktionen

    private func takeCode() {
        guard case .invitation(let found)? = RoundCode.read(codeText) else {
            codeProblem = true
            return
        }
        codeProblem = false
        invite = found
        step = 2
    }

    private func stepForward() {
        if step < 2 {
            step += 1
            return
        }
        pantry.finishSetup(nickname: nickname, habits: habits)
        if let invite {
            _ = pantry.join(invite, pro: till.ownsPro)
        } else {
            pantry.openRound(vice: vice, stretch: stretch)
        }
    }
}

/// Eingabe der eigenen Gewohnheiten, je nach Verzicht nur die passenden Zeilen.
struct HabitSteppers: View {
    let vice: Vice
    @Binding var habits: Habits

    var body: some View {
        Slab {
            VStack(alignment: .leading, spacing: 12) {
                switch vice {
                case .sugar:
                    row("habit.sugar.grams", value: $habits.sugarGrams, step: 10, range: 0...300, text: Phrase.mass(habits.sugarGrams))
                    row("habit.sugar.spend", value: $habits.sugarSpend, step: 0.5, range: 0...30, text: Phrase.money(habits.sugarSpend))
                case .alcohol:
                    row("habit.drinks.week", value: $habits.drinksPerWeek, step: 1, range: 0...60, text: Int(habits.drinksPerWeek).formatted())
                    row("habit.drinks.price", value: $habits.drinkPrice, step: 0.5, range: 0...30, text: Phrase.money(habits.drinkPrice))
                case .scrolling:
                    row("habit.screen.hours", value: $habits.screenHours, step: 0.5, range: 0...14, text: habits.screenHours.formatted(.number.precision(.fractionLength(1))) + " h")
                case .custom:
                    row("habit.custom.spend", value: $habits.customSpend, step: 0.5, range: 0...50, text: Phrase.money(habits.customSpend))
                }
            }
        }
    }

    private func row(_ title: LocalizedStringKey, value: Binding<Double>, step: Double, range: ClosedRange<Double>, text: String) -> some View {
        Stepper(value: value, in: range, step: step) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline)
                Text(text).font(JarInk.figures(17)).foregroundStyle(JarInk.mint)
            }
        }
    }
}

/// Symbol je Verzicht.
enum ViceLook {
    static func symbol(_ vice: Vice) -> String {
        switch vice {
        case .sugar: return "cube"
        case .alcohol: return "wineglass"
        case .scrolling: return "iphone.slash"
        case .custom: return "star"
        }
    }
}

/// Datumstexte.
enum DayText {
    static func short(_ day: DayStamp) -> String {
        day.noon().formatted(.dateTime.day().month(.abbreviated))
    }

    static func span(_ start: DayStamp, length: Int) -> String {
        Phrase.format("window.span", short(start), short(start.adding(days: length - 1)), length)
    }

    static func startsIn(_ start: DayStamp, today: DayStamp) -> String {
        let gap = today.days(until: start)
        if gap > 1 { return Phrase.format("window.in.days", gap) }
        if gap == 1 { return Phrase.lookup("window.tomorrow") }
        if gap == 0 { return Phrase.lookup("window.today") }
        return Phrase.format("window.running", -gap + 1)
    }
}
