import SwiftUI
import LotCore

/// Vollbild der Lotung. Keine Werbung, keine Unterbrechung.
struct SoundingFlow: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var helm: Helm
    @StateObject private var run: SoundingRun

    init(launch: SoundingLaunch) {
        let shelf = WordShelf()
        let seed = LotSwitches.uiTest ? 0x5445_5354 : UInt64.random(in: 1...UInt64.max)
        _run = StateObject(wrappedValue: SoundingRun(world: launch.world, precise: launch.precise,
                                                     stock: shelf.stock(launch.world), seed: seed))
    }

    var body: some View {
        ChartPage {
            switch run.stage {
            case .briefing:
                briefing
            case .asking:
                SoundingDeck(run: run)
            case .finished(let record):
                SoundingResultScreen(record: record, freshFromSounding: true)
            case .missingData:
                missing
            }
        }
    }

    private var closeButton: some View {
        Button {
            helm.sounding = nil
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 17, weight: .medium))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(Lingo.t("common.close"))
        .accessibilityIdentifier("sounding.cancel")
    }

    private var briefing: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Spacer(); closeButton }
            ScrollView {
                ReadingColumn(width: 560) {
                    VStack(alignment: .leading, spacing: 18) {
                        LegendCaption(text: Lingo.t(run.precise ? "brief.caption.precise" : "brief.caption"))
                        Text(Lingo.t("brief.title"))
                            .font(Letter.display(36))
                        Text(Lingo.t("brief.fakes"))
                            .font(Letter.serif(19))
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(alignment: .top, spacing: 12) {
                            Text(verbatim: "✎").font(.system(size: 18)).foregroundStyle(ChartHue.pencil)
                            Text(Lingo.t("brief.rule"))
                                .font(Letter.serifItalic(17))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 12)
                        .overlay(alignment: .top) { Hairline() }
                        .overlay(alignment: .bottom) { Hairline() }
                        Text(Lingo.f("brief.length", run.minutesLeft))
                            .font(Letter.sounding(14))
                            .foregroundStyle(ChartHue.faint)
                        Button(Lingo.t("brief.go")) { run.begin() }
                            .buttonStyle(StampButton())
                            .accessibilityIdentifier("sounding.begin")
                            .padding(.top, 8)
                    }
                    .padding(24)
                }
            }
        }
    }

    private var missing: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Spacer(); closeButton }
            Text(Lingo.t("sounding.missing"))
                .font(Letter.serif(18))
                .padding(24)
            Spacer()
        }
    }
}

/// Die eigentliche Abfrage: ein Wort groß, zwei Knöpfe, Wischen, das Lot sinkt an der Leine.
struct SoundingDeck: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var helm: Helm
    @ObservedObject var run: SoundingRun
    @State private var drag: CGFloat = 0

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            PlumbLine(depth: run.depth)
                .frame(width: 58)
                .padding(.leading, 8)
            VStack(spacing: 0) {
                HStack {
                    Text(Lingo.f("sounding.left", run.minutesLeft))
                        .font(Letter.sounding(13))
                        .foregroundStyle(ChartHue.faint)
                        .accessibilityIdentifier("sounding.left")
                    Spacer()
                    Button {
                        helm.sounding = nil
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Lingo.t("common.close"))
                    .accessibilityIdentifier("sounding.cancel")
                }
                Spacer(minLength: 20)
                wordFace
                Spacer(minLength: 20)
                answerButtons
                if LotSwitches.uiTest {
                    Button { run.autopilot(logbook: logbook) } label: { Text(verbatim: "Autopilot") }
                        .font(Letter.sounding(12))
                        .accessibilityIdentifier("sounding.autopilot")
                        .padding(.top, 8)
                }
            }
            .padding(.trailing, 20)
            .padding(.bottom, 16)
        }
    }

    private var wordFace: some View {
        VStack(spacing: 10) {
            Text(run.current?.text ?? "")
                .font(Letter.display(52))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("sounding.word")
            Hairline().frame(width: 72)
            Text(Lingo.t("sounding.ask"))
                .font(Letter.serifItalic(16))
                .foregroundStyle(ChartHue.faint)
        }
        .offset(x: drag)
        .rotationEffect(.degrees(Double(drag) / 40))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 24)
                .onChanged { drag = $0.translation.width }
                .onEnded { value in
                    let swing = value.translation.width
                    withAnimation(.easeOut(duration: 0.18)) { drag = 0 }
                    if swing > 90 { run.answer(true, logbook: logbook) }
                    if swing < -90 { run.answer(false, logbook: logbook) }
                }
        )
        .animation(.easeOut(duration: 0.16), value: run.position)
    }

    private var answerButtons: some View {
        VStack(spacing: 10) {
            Button(Lingo.t("sounding.yes")) { run.answer(true, logbook: logbook) }
                .buttonStyle(StampButton())
                .accessibilityIdentifier("sounding.yes")
            Button(Lingo.t("sounding.no")) { run.answer(false, logbook: logbook) }
                .buttonStyle(StampButton(filled: false))
                .accessibilityIdentifier("sounding.no")
            Text(Lingo.t("sounding.swipe"))
                .font(Letter.serif(13))
                .foregroundStyle(ChartHue.faint)
        }
        .frame(maxWidth: 460)
    }
}

/// Senkrechte Leine mit Tiefenmarken; das Lotgewicht sinkt mit dem Fortschritt.
struct PlumbLine: View {
    let depth: Double
    private let marks = ["0", "2", "5", "10", "20", "50", "100"]

    var body: some View {
        GeometryReader { box in
            let top: CGFloat = 20
            let bottom = box.size.height - 30
            let travel = max(1, bottom - top)
            let weightY = top + travel * CGFloat(depth)
            ZStack(alignment: .topLeading) {
                ForEach(Array(marks.enumerated()), id: \.offset) { index, mark in
                    let y = top + travel * CGFloat(index) / CGFloat(marks.count - 1)
                    HStack(spacing: 4) {
                        Rectangle().fill(ChartHue.hairline).frame(width: 8, height: 0.75)
                        Text(verbatim: mark).font(Letter.sounding(9)).foregroundStyle(ChartHue.faint)
                    }
                    .position(x: 34, y: y)
                }
                Path { path in
                    path.move(to: CGPoint(x: 14, y: 0))
                    path.addLine(to: CGPoint(x: 14, y: weightY))
                }
                .stroke(ChartHue.ink, style: StrokeStyle(lineWidth: 1, dash: [6, 3]))
                RoundedRectangle(cornerRadius: 5)
                    .fill(ChartHue.pencil)
                    .frame(width: 11, height: 24)
                    .position(x: 14, y: weightY + 12)
            }
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: depth)
        }
        .accessibilityElement()
        .accessibilityLabel(Lingo.f("sounding.depth.a11y", Int(depth * 100)))
    }
}
