import SwiftUI

/// Ein Video wird zu einem Langzeitbild gerechnet; das Bild wächst sichtbar mit.
struct ProcessingScreen: View {
    @Environment(Workbench.self) private var bench

    var body: some View {
        ZStack {
            Look.night.ignoresSafeArea()
            VStack(spacing: 18) {
                HStack {
                    Button { bench.cancelProcessing() } label: { Text("processing.cancel") }
                        .foregroundStyle(Look.paper)
                        .accessibilityIdentifier("processing.cancel")
                    Spacer()
                }
                Spacer(minLength: 0)
                if let progress = bench.progress {
                    ZStack {
                        Color.black
                        if let preview = progress.preview {
                            Image(uiImage: preview).resizable().scaledToFit()
                        } else {
                            ProgressView().tint(Look.ash)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .frame(maxHeight: 520)
                    if progress.failed {
                        Text("processing.failed")
                            .font(.callout).foregroundStyle(Look.alarm)
                            .accessibilityIdentifier("processing.failed")
                    } else {
                        ProgressView(value: progress.fraction)
                            .tint(Look.ember)
                        HStack {
                            Text(LocalizedStringKey(progress.mode.titleKey))
                            Spacer()
                            Text(ClockText.span(progress.seconds)).font(Look.readout())
                        }
                        .font(.subheadline)
                        .foregroundStyle(Look.ash)
                        Text("processing.note").font(Look.caption).foregroundStyle(Look.ash)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxWidth: Look.columnWidth)
        }
        // Lange Videos rechnen Minuten; mit gesperrtem Bildschirm dürfte die GPU nicht weiterrechnen.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}
