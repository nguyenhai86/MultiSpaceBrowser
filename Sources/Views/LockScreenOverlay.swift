import SwiftUI

struct LockScreenOverlay: View {
    @EnvironmentObject private var securityManager: AppSecurityManager

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: securityManager.biometrySystemImage)
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(.tint)

                VStack(spacing: 6) {
                    Text("MultiSpace đã khóa")
                        .font(.title3.weight(.semibold))

                    Text("Xác thực để tiếp tục truy cập các phân vùng.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                if let error = securityManager.lastAuthError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                Button {
                    Task {
                        await securityManager.authenticateToUnlock()
                    }
                } label: {
                    Label("Mở khóa bằng \(securityManager.biometryDisplayName)", systemImage: securityManager.biometrySystemImage)
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .disabled(securityManager.isAuthenticating)
            }
            .padding(32)
        }
        .task {
            await securityManager.authenticateToUnlock()
        }
    }
}
