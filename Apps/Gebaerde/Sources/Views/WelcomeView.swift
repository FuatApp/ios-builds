import SwiftUI
import GebaerdeCore

/// Drei ruhige Schritte: was die App tut, was mit der Kamera passiert, welches Alphabet.
/// Keine Paywall, keine Kamera-Abfrage hier (die kommt erst beim ersten Üben).
struct WelcomeView: View {
    @EnvironmentObject private var model: FingraModel
    @State private var step = 0
    @State private var choice: Alphabet = .asl

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: "Fingra")
                    .font(Letterface.display(.title2))
                    .foregroundStyle(PetrolPaper.petrol)
                Spacer()
                Text(String(format: String(localized: "welcome.step"), step + 1, 3))
                    .font(Letterface.caps)
                    .foregroundStyle(PetrolPaper.graphiteSoft)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch step {
                    case 0: intro
                    case 1: privacy
                    default: alphabetChoice
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                if step < 2 {
                    step += 1
                } else {
                    model.alphabet = choice
                    model.onboarded = true
                }
            } label: {
                Text(step < 2 ? LocalizedStringKey("welcome.next") : LocalizedStringKey("welcome.start"))
            }
            .buttonStyle(InkPressStyle())
            .accessibilityIdentifier(step < 2 ? "welcome.next" : "welcome.start")
            .padding(24)
        }
        .background(PetrolPaper.paper.ignoresSafeArea())
        .onAppear { choice = model.alphabet }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("welcome.root")
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 20) {
            ReferenceHandView(frames: model.poses.reference(model.alphabet, "B"), mirrored: false, animate: false)
                .frame(height: 220)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            Text("welcome.intro.title")
                .font(Letterface.display())
                .fixedSize(horizontal: false, vertical: true)
            Text("welcome.intro.body")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 20) {
            Image(systemName: "iphone.gen3")
                .font(.system(size: 64, weight: .thin))
                .foregroundStyle(PetrolPaper.petrol)
                .accessibilityHidden(true)
            Text("welcome.privacy.title")
                .font(Letterface.display())
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 12) {
                bullet("welcome.privacy.point1")
                bullet("welcome.privacy.point2")
                bullet("welcome.privacy.point3")
            }
        }
    }

    private var alphabetChoice: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("welcome.alphabet.title")
                .font(Letterface.display())
                .fixedSize(horizontal: false, vertical: true)
            Text("welcome.alphabet.body")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Alphabet.allCases, id: \.self) { a in
                Button {
                    choice = a
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: choice == a ? "largecircle.fill.circle" : "circle")
                            .font(.title3)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: a.short).font(.headline)
                            Text(a.longName).font(.subheadline).foregroundStyle(PetrolPaper.graphiteSoft)
                        }
                        Spacer()
                    }
                    .foregroundStyle(PetrolPaper.graphite)
                    .paperCard(fill: choice == a ? PetrolPaper.paperDeep : PetrolPaper.paper)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("welcome.alphabet.\(a.rawValue)")
                .accessibilityAddTraits(choice == a ? .isSelected : [])
            }
            Text("welcome.alphabet.hint")
                .font(.footnote)
                .foregroundStyle(PetrolPaper.graphiteSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bullet(_ key: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: "—").foregroundStyle(PetrolPaper.copper).accessibilityHidden(true)
            Text(key).font(.body).fixedSize(horizontal: false, vertical: true)
        }
    }
}
