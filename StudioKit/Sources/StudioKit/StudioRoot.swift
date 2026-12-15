import SwiftUI

/// Wurzel-Container jeder App: injiziert `AppConfig` + `SubscriptionManager` (StoreKit 2),
/// zeigt einmalig das Onboarding und danach den App-Inhalt.
///
/// Verwendung in der `@main App`:
/// ```
/// var body: some Scene {
///     WindowGroup {
///         StudioRoot(config: .shelf) { ContentView() }
///     }
/// }
/// ```
public struct StudioRoot<Content: View>: View {
    @AppStorage("studio.onboarding.completed") private var onboardingDone = false
    @State private var subs: SubscriptionManager
    private let config: AppConfig
    private let content: Content

    public init(config: AppConfig, @ViewBuilder content: () -> Content) {
        self.config = config
        self.content = content()
        _subs = State(initialValue: SubscriptionManager(
            productIDs: config.subscriptionProductIDs
        ))
    }

    public var body: some View {
        Group {
            if onboardingDone {
                content
            } else {
                OnboardingView()
            }
        }
        .appConfig(config)
        .environment(subs)
        .tint(config.accent)
        .task {
            subs.listenForTransactions()
            await subs.refresh()
        }
    }
}
