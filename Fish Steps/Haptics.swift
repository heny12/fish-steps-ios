import UIKit

/// Centralized haptic feedback for Fish Steps.
/// Each method maps to a specific in-app event so that haptic patterns
/// are consistent and easy to tune from a single file.
enum Haptics {

    // MARK: - Aquarium Interactions

    /// Tapping the glass — a sharp knock.
    static func glassTap() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.7)
    }

    /// Fish scattering away from a tap — quick double-pulse.
    static func fishScare() {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.impactOccurred(intensity: 0.5)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            gen.impactOccurred(intensity: 0.35)
        }
    }

    /// A fish eats a food pellet — soft, satisfying nibble.
    static func fishEat() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.4)
    }

    /// Food pellet hits the water surface — gentle plop.
    static func foodDrop() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.3)
    }

    // MARK: - Achievements & Rewards

    /// Achievement unlocked — triumphant success notification.
    static func achievementUnlocked() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// Ad refill or rescue tank — water rushing back in.
    static func tankRefill() {
        let gen = UIImpactFeedbackGenerator(style: .medium)
        gen.impactOccurred(intensity: 0.6)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            gen.impactOccurred(intensity: 0.4)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            gen.impactOccurred(intensity: 0.2)
        }
    }

    // MARK: - Game State

    /// Game over — ominous heavy thud.
    static func gameOver() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    /// Daily step goal reached — celebratory burst.
    static func goalReached() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    // MARK: - UI Navigation

    /// Opening/closing the settings overlay.
    static func menuToggle() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.35)
    }

    /// Selecting an item in the customize or shop view.
    static func itemSelect() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// Confirming a purchase or equipping an item.
    static func confirmAction() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.5)
    }
}
