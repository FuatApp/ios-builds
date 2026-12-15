import SwiftUI

/// Daten-getriebenes Onboarding (Seiten aus `AppConfig`). Setzt am Ende ein `@AppStorage`-Flag,
/// damit es nur einmal erscheint. Zeigt KEINEN harten Paywall direkt (3.1.1).
public struct OnboardingView: View {
    @Environment(\.appConfig) private var config
    @AppStorage("studio.onboarding.completed") private var completed = false
    @State private var index = 0
    private let onFinish: (() -> Void)?

    public init(onFinish: (() -> Void)? = nil) {
        self.onFinish = onFinish
    }

    public var body: some View {
        VStack {
            TabView(selection: $index) {
                ForEach(Array(config.onboardingPages.enumerated()), id: \.offset) { i, page in
                    pageView(page).tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button(isLast ? "onboarding.start" : "onboarding.next") {
                Haptics.light()
                if isLast {
                    completed = true
                    onFinish?()
                } else {
                    withAnimation { index += 1 }
                }
            }
            .buttonStyle(.studio)
            // Stabiler Anker für UI-Smoke-Tests aller Apps (sprachunabhängig).
            .accessibilityIdentifier(isLast ? "onboarding.start" : "onboarding.next")
            .padding(.horizontal, StudioSpacing.lg)
            .padding(.bottom, StudioSpacing.lg)
        }
        .background(Color.studioBackground.ignoresSafeArea())
    }

    private var isLast: Bool { index == config.onboardingPages.count - 1 }

    private func pageView(_ page: OnboardingPage) -> some View {
        VStack(spacing: StudioSpacing.lg) {
            Spacer()
            Image(systemName: page.systemImage)
                .font(.system(size: 72))
                .foregroundStyle(config.accent)
                .symbolRenderingMode(.hierarchical)
            VStack(spacing: StudioSpacing.sm) {
                Text(page.title).font(.studioLargeTitle).multilineTextAlignment(.center)
                Text(page.subtitle)
                    .font(.studioBody)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, StudioSpacing.xl)
            Spacer()
            Spacer()
        }
    }
}
