import SwiftUI

/// Präsentiert die Paywall als Sheet, wenn `isActive` true wird und der Nutzer nicht Pro ist.
/// Beispiel: `.paywall(isPresented: $showPaywall)`.
public extension View {
    func paywall(isPresented: Binding<Bool>, onComplete: (() -> Void)? = nil) -> some View {
        modifier(PaywallSheetModifier(isPresented: isPresented, onComplete: onComplete))
    }

    /// Gated Pro-Aktion: führt `action` aus, wenn Pro — sonst öffnet die Paywall.
    /// Zentrale Stelle, um „kostenloser Kern-Mehrwert, dann Paywall" (3.1.1) konsistent umzusetzen.
    func proGate(_ isPresented: Binding<Bool>) -> some View {
        modifier(PaywallSheetModifier(isPresented: isPresented, onComplete: nil))
    }
}

private struct PaywallSheetModifier: ViewModifier {
    @Environment(SubscriptionManager.self) private var subs
    @Binding var isPresented: Bool
    let onComplete: (() -> Void)?

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented) {
            if subs.isPro {
                // Bereits Pro → keine Paywall zeigen, sofort als „fertig" behandeln.
                Color.clear.onAppear { onComplete?(); isPresented = false }
            } else {
                PaywallView(onComplete: onComplete)
            }
        }
    }
}

/// Kleines ViewModel-freies Helper-Objekt, um Pro-Aktionen aus Views auszulösen.
@MainActor
public struct ProActionGate {
    public let subs: SubscriptionManager
    public init(_ subs: SubscriptionManager) { self.subs = subs }

    /// Führt `proAction` aus, wenn Pro; sonst setzt `showPaywall` auf true.
    public func run(_ showPaywall: Binding<Bool>, proAction: () -> Void) {
        if subs.isPro {
            proAction()
        } else {
            showPaywall.wrappedValue = true
        }
    }
}
