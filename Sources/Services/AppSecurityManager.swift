import Foundation
import LocalAuthentication

@MainActor
final class AppSecurityManager: ObservableObject {
    private let enabledKey = "MultiSpaceBrowser.biometricLockEnabled"

    @Published var isLockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isLockEnabled, forKey: enabledKey)
            if !isLockEnabled {
                isLocked = false
                lastAuthError = nil
            }
        }
    }

    @Published var isLocked: Bool = false
    @Published var isAuthenticating: Bool = false
    @Published var lastAuthError: String?

    init() {
        let saved = UserDefaults.standard.bool(forKey: enabledKey)
        self.isLockEnabled = saved
        self.isLocked = saved
    }

    var canUseDeviceAuthentication: Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    var biometryDisplayName: String {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        switch context.biometryType {
        case .faceID:
            return "Face ID"
        case .touchID:
            return "Touch ID"
        case .opticID:
            return "Optic ID"
        default:
            return "Mật mã thiết bị"
        }
    }

    var biometrySystemImage: String {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        switch context.biometryType {
        case .faceID:
            return "faceid"
        case .touchID:
            return "touchid"
        case .opticID:
            return "opticid"
        default:
            return "lock.shield"
        }
    }

    func lockIfNeeded() {
        if isLockEnabled {
            isLocked = true
            lastAuthError = nil
        }
    }

    func authenticateToUnlock() async {
        guard isLockEnabled, !isAuthenticating else { return }
        isAuthenticating = true
        lastAuthError = nil
        defer { isAuthenticating = false }

        let context = LAContext()
        context.localizedCancelTitle = "Hủy"
        var canEvalError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &canEvalError) else {
            // If device has no passcode/biometrics configured, don't trap the user.
            isLocked = false
            return
        }

        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Mở khóa MultiSpace để truy cập các phân vùng trình duyệt."
            )
            if success {
                isLocked = false
                lastAuthError = nil
            }
        } catch {
            lastAuthError = "Xác thực chưa thành công. Vui lòng thử lại."
        }
    }

    func setLockEnabled(_ enable: Bool) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Hủy"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            lastAuthError = "Thiết bị chưa bật Face ID, Touch ID hoặc Mật mã."
            return false
        }

        let reason = enable
            ? "Xác thực để bật khóa ứng dụng MultiSpace."
            : "Xác thực để tắt khóa ứng dụng MultiSpace."

        do {
            let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            if success {
                isLockEnabled = enable
                isLocked = false
                lastAuthError = nil
                return true
            }
        } catch {
            lastAuthError = "Đã hủy xác thực."
        }
        return false
    }
}
