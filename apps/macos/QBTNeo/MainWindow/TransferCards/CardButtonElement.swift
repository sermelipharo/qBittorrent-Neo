import AppKit

/// VoiceOver's stand-in for a button that a card draws itself.
final class CardButtonElement: NSAccessibilityElement {
    private let action: @MainActor @Sendable () -> Void

    init(action: @escaping @MainActor @Sendable () -> Void) {
        self.action = action
    }

    override func accessibilityPerformPress() -> Bool {
        let action = action
        MainActor.assumeIsolated { action() }
        return true
    }
}
