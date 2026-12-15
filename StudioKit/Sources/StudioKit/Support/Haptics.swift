import UIKit

/// Dünne Haptik-Hülle für konsistentes Feedback studioweit.
public enum Haptics {
    public static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    public static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    public static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
    public static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
