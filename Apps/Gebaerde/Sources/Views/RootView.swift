import SwiftUI
import GebaerdeCore

struct FingraShell: View {
    @EnvironmentObject private var model: FingraModel

    var body: some View {
        Group {
            if model.library == nil {
                // Sollte nie passieren (Vorlagen liegen im Paket); lieber klar sagen als abstürzen.
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .accessibilityHidden(true)
                    Text("error.templates")
                        .font(.body)
                        .multilineTextAlignment(.center)
                }
                .padding(32)
            } else if model.onboarded {
                TrailView()
            } else {
                WelcomeView()
            }
        }
        .foregroundStyle(PetrolPaper.graphite)
        .tint(PetrolPaper.petrol)
        .preferredColorScheme(.light)
    }
}

/// Anfrage für eine Übungsrunde (Station, Wiederholung, Verwechslungen, Wort).
struct PracticeRequest: Identifiable {
    let id = UUID()
    let letters: [LetterTemplate]
    let title: String
    var spelled: [String] = []
}
