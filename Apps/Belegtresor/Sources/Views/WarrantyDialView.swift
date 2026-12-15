import SwiftUI
import StudioKit

/// „Garantie-Dial": Restlaufzeit als Kombinationsschloss-Ring in der Detail-Ansicht
/// (Meisterwerk-Audit S2, ersetzt den nackten ProgressView). Rein visuell, keine Logik —
/// die Farb-Skala entspricht exakt dem ExpiryBadge (rot 0–7 · orange 8–30 · gelb 31–90 ·
/// grün > 90 · grau abgelaufen).
struct WarrantyDialView: View {
    let daysRemaining: Int
    let remainingFraction: Double   // 0...1, Anteil der noch laufenden Garantiezeit
    let status: WarrantyStatus

    private static let tickCount = 60
    private static let size: CGFloat = 168

    var body: some View {
        ZStack {
            // Skalenring: 60 Kerben wie am Zahlenschloss; die „verbrauchten" bleiben blass.
            ForEach(0..<Self.tickCount, id: \.self) { index in
                tick(at: index)
            }
            // Dezente Grundlinie + farbiger Rest-Bogen mit runden Kappen.
            Circle()
                .stroke(Color.primary.opacity(0.08), lineWidth: 7)
                .padding(16)
            Circle()
                .trim(from: 0, to: clampedFraction)
                .stroke(ringColor, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(16)
            centerContent
        }
        .frame(width: Self.size, height: Self.size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("detail.warrantyDial")
    }

    // MARK: - Bausteine

    private func tick(at index: Int) -> some View {
        let fractionAtTick = Double(index) / Double(Self.tickCount)
        let isRemaining = status != .expired && fractionAtTick < clampedFraction
        return RoundedRectangle(cornerRadius: 1)
            .fill(isRemaining ? ringColor : Color.primary.opacity(0.15))
            .frame(width: 2, height: index % 5 == 0 ? 10 : 6)
            .offset(y: -Self.size / 2 + 6)
            .rotationEffect(.degrees(Double(index) / Double(Self.tickCount) * 360))
    }

    @ViewBuilder
    private var centerContent: some View {
        if status == .expired {
            VStack(spacing: 4) {
                Image(systemName: "lock.open")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                Text("badge.expired")
                    .font(.studioCaption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        } else if daysRemaining == 0 {
            Text("badge.today")
                .font(.studioHeadline)
                .foregroundStyle(ringColor)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
                .minimumScaleFactor(0.6)
        } else {
            VStack(spacing: 0) {
                Text(verbatim: "\(daysRemaining)")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, 32)
                    .contentTransition(.numericText())
                // Erst als LocalizedStringKey typisieren — ein Ternary aus Literalen könnte
                // sonst als String (verbatim, unlokalisiert) aufgelöst werden.
                let captionKey: LocalizedStringKey = daysRemaining == 1
                    ? "dial.caption.day" : "dial.caption.days"
                Text(captionKey)
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Ableitungen

    private var clampedFraction: Double {
        status == .expired ? 0 : min(max(remainingFraction, 0), 1)
    }

    private var ringColor: Color {
        switch status {
        case .expired:     return .gray
        case .receiptOnly: return .teal
        case .active, .expiringSoon:
            switch daysRemaining {
            case ...7:    return .red
            case 8...30:  return .orange
            case 31...90: return .yellow
            default:      return .green
            }
        }
    }

    private var accessibilityText: Text {
        if status == .expired {
            return Text("badge.expired")
        }
        return Text("detail.remaining \(max(daysRemaining, 0))")
    }
}
