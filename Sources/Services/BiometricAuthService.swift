import Foundation
import LocalAuthentication

/// Swift 6 concurrency-safe wrapper around `LocalAuthentication` (`LAContext`)
/// for Face ID / Touch ID / Optic ID app unlock and sensitive router actions.
struct BiometricAuthService: Sendable {

    enum BiometryKind: String, Sendable, CaseIterable {
        case faceID
        case touchID
        case opticID
        case none

        var displayName: String {
            switch self {
            case .faceID: return "Face ID"
            case .touchID: return "Touch ID"
            case .opticID: return "Optic ID"
            case .none: return "Passcode"
            }
        }

        var systemImage: String {
            switch self {
            case .faceID: return "faceid"
            case .touchID: return "touchid"
            case .opticID: return "opticid"
            case .none: return "lock.shield"
            }
        }
    }

    enum BiometricError: LocalizedError, Sendable {
        case unavailable(String)
        case userCancelled
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .unavailable(let reason):
                return reason
            case .userCancelled:
                return "Authentication was cancelled."
            case .failed(let reason):
                return reason
            }
        }
    }

    /// Inspects the device's currently enrolled biometric hardware.
    func availableBiometry() -> BiometryKind {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        switch context.biometryType {
        case .faceID:
            return .faceID
        case .touchID:
            return .touchID
        case .opticID:
            return .opticID
        case .none:
            return .none
        @unknown default:
            return .none
        }
    }

    /// Returns `true` if biometrics (or device passcode when `allowPasscodeFallback` is true) can be evaluated.
    func canAuthenticate(allowPasscodeFallback: Bool = true) -> Bool {
        let context = LAContext()
        var error: NSError?
        let policy: LAPolicy = allowPasscodeFallback
            ? .deviceOwnerAuthentication
            : .deviceOwnerAuthenticationWithBiometrics
        return context.canEvaluatePolicy(policy, error: &error)
    }

    /// Prompts the user with Face ID / Touch ID (and optionally device passcode fallback).
    /// Instantiates a fresh `LAContext` per invocation to remain Swift 6 data-race safe.
    func authenticate(
        reason: String = "Unlock CalixControl to manage your Calix gateway",
        allowPasscodeFallback: Bool = true
    ) async throws -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"

        let policy: LAPolicy = allowPasscodeFallback
            ? .deviceOwnerAuthentication
            : .deviceOwnerAuthenticationWithBiometrics

        var authError: NSError?
        guard context.canEvaluatePolicy(policy, error: &authError) else {
            throw BiometricError.unavailable(
                authError?.localizedDescription ?? "Biometric authentication is not available on this device."
            )
        }

        do {
            return try await context.evaluatePolicy(policy, localizedReason: reason)
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .appCancel, .systemCancel:
                throw BiometricError.userCancelled
            case .biometryNotAvailable, .biometryNotEnrolled, .passcodeNotSet:
                throw BiometricError.unavailable(error.localizedDescription)
            default:
                throw BiometricError.failed(error.localizedDescription)
            }
        } catch {
            throw BiometricError.failed(error.localizedDescription)
        }
    }
}
