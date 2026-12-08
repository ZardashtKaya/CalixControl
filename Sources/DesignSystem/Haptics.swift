import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Lightweight `@MainActor`-isolated haptic feedback wrapper for tactile router controls.
/// Safe under Swift 6 strict concurrency with zero data-race warnings.
@MainActor
enum Haptics {
    #if canImport(UIKit)
    private static let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private static let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private static let heavyGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private static let softGenerator = UIImpactFeedbackGenerator(style: .soft)
    private static let rigidGenerator = UIImpactFeedbackGenerator(style: .rigid)
    private static let notificationGenerator = UINotificationFeedbackGenerator()
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    #endif

    /// Warms up the Taptic Engine ahead of a responsive gesture or control action.
    static func prepare() {
        #if canImport(UIKit)
        lightGenerator.prepare()
        mediumGenerator.prepare()
        selectionGenerator.prepare()
        notificationGenerator.prepare()
        #endif
    }

    #if canImport(UIKit)
    /// Triggers an impact haptic with the specified UIKit feedback style.
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        switch style {
        case .light:
            lightGenerator.impactOccurred()
        case .medium:
            mediumGenerator.impactOccurred()
        case .heavy:
            heavyGenerator.impactOccurred()
        case .soft:
            softGenerator.impactOccurred()
        case .rigid:
            rigidGenerator.impactOccurred()
        @unknown default:
            mediumGenerator.impactOccurred()
        }
    }

    /// Triggers a notification haptic (`.success`, `.warning`, or `.error`).
    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        notificationGenerator.notificationOccurred(type)
    }
    #endif

    /// Crisp subtle tap for toggles, pills, and navigation tiles.
    static func light() {
        #if canImport(UIKit)
        lightGenerator.impactOccurred()
        #endif
    }

    /// Balanced tactile tap for primary action buttons and quick controls.
    static func medium() {
        #if canImport(UIKit)
        mediumGenerator.impactOccurred()
        #endif
    }

    /// Firm impact for destructive confirmations such as gateway reboot.
    static func heavy() {
        #if canImport(UIKit)
        heavyGenerator.impactOccurred()
        #endif
    }

    /// Gentle cushioned impact for subtle transitions and sheet detents.
    static func soft() {
        #if canImport(UIKit)
        softGenerator.impactOccurred()
        #endif
    }

    /// Precision mechanical click for sliders, steppers, and chart scrubbers.
    static func rigid() {
        #if canImport(UIKit)
        rigidGenerator.impactOccurred()
        #endif
    }

    /// Fine selection detent for pickers, segmented controls, and band switches.
    static func selection() {
        #if canImport(UIKit)
        selectionGenerator.selectionChanged()
        #endif
    }

    /// Confirms a successful configuration write or optimization action.
    static func success() {
        #if canImport(UIKit)
        notificationGenerator.notificationOccurred(.success)
        #endif
    }

    /// Signals a cautionary state (e.g. degraded WAN or suboptimal Wi-Fi setting).
    static func warning() {
        #if canImport(UIKit)
        notificationGenerator.notificationOccurred(.warning)
        #endif
    }

    /// Signals a failed network command or validation error.
    static func error() {
        #if canImport(UIKit)
        notificationGenerator.notificationOccurred(.error)
        #endif
    }
}
