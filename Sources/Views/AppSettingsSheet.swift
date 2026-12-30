import SwiftUI
import UniformTypeIdentifiers

struct AppSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var spaceStore: SpaceStore
    @EnvironmentObject private var sessionManager: WebSessionManager
    @EnvironmentObject private var securityManager: AppSecurityManager
    @EnvironmentObject private var downloadManager: DownloadManager

    @Binding var activeSpaceID: UUID?

    @State private var showDownloads = false
    @State private var showExporter = false
    @State private var exportDocument: SpaceBackupDocument?
    @State private var showImporter = false
    @State private var pendingImportData: Data?
    @State private var showImportModeDialog = false
    @State private var statusAlertTitle = ""
    @State private var statusAlertMessage = ""
    @State private var showStatusAlert = false
    @State private var isUpdatingLock = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(
                        isOn: Binding(
                            get: { securityManager.isLockEnabled },
                            set: { newValue in
                                guard !isUpdatingLock else { return }
                                isUpdatingLock = true
                                Task {
                                    let ok = await securityManager.setLockEnabled(newValue)
                                    isUpdatingLock = false
                                    if !ok, let err = securityManager.lastAuthError {
                                        showAlert(title: "Bảo mật", message: err)
                                    }
                                }
                            }
                        )
                    ) {
                        Label(
                            "Khóa bằng \(securityManager.biometryDisplayName)",
                            systemImage: securityManager.biometrySystemImage
                        )
                    }
                    .disabled(isUpdatingLock || !securityManager.canUseDeviceAuthentication)
                } header: {
                    Text("Bảo mật")
                } footer: {
                    if securityManager.canUseDeviceAuthentication {
                        Text("Yêu cầu xác thực mỗi khi mở lại ứng dụng và tự làm mờ màn hình khi chuyển sang ứng dụng khác.")
                    } else {
                        Text("Thiết bị chưa thiết lập Face ID, Touch ID hoặc Mật mã trong Cài đặt iOS.")
                    }
                }

                Section {
                    Picker("Giới hạn phân vùng nền", selection: $sessionManager.maxConcurrentSessions) {
                        ForEach(WebSessionManager.memoryLimitOptions, id: \.limit) { option in
                            Text(option.label).tag(option.limit)
                        }
                    }
                    .onChange(of: sessionManager.maxConcurrentSessions) { _, _ in
                        sessionManager.enforceLimit(keeping: activeSpaceID)
                    }

                    HStack {
                        Label("Đang chạy trong RAM", systemImage: "memorychip")
                        Spacer()
                        Text("\(sessionManager.loadedSpaceIDs.count) / \(spaceStore.spaces.count)")
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        let freed = sessionManager.unloadInactiveSessions(except: activeSpaceID)
                        let msg = freed > 0
                            ? "Đã giải phóng RAM cho \(freed) phân vùng nền. Cookie và phiên đăng nhập vẫn được giữ nguyên."
                            : "Hiện không có phân vùng nền nào đang mở."
                        showAlert(title: "Giải phóng RAM", message: msg)
                    } label: {
                        Label("Giải phóng RAM phân vùng nền ngay", systemImage: "sparkles")
                    }
                    .disabled(sessionManager.backgroundLoadedCount(excluding: activeSpaceID) == 0)
                } header: {
                    Text("Hiệu năng & Bộ nhớ")
                } footer: {
                    Text("Khi vượt quá giới hạn, ứng dụng tự đóng WebView ít dùng nhất để tránh nặng máy. Dữ liệu đăng nhập (Cookie) vẫn được lưu an toàn trên bộ nhớ máy.")
                }

                Section("Tệp đã tải xuống") {
                    Button {
                        showDownloads = true
                    } label: {
                        HStack {
                            Label("Quản lý tệp đã tải", systemImage: "arrow.down.circle")
                            Spacer()
                            Text("\(downloadManager.items.count)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    Button {
                        prepareExport()
                    } label: {
                        Label("Xuất danh sách phân vùng (JSON)", systemImage: "square.and.arrow.up")
                    }
                    .disabled(spaceStore.spaces.isEmpty)

                    Button {
                        showImporter = true
                    } label: {
                        Label("Nhập danh sách từ tệp JSON", systemImage: "square.and.arrow.down")
                    }
                } header: {
                    Text("Sao lưu & Khôi phục")
                } footer: {
                    Text("Tệp sao lưu lưu tên, URL, ghi chú, màu, icon, độ phóng to và cấu hình Proxy. Cookie đăng nhập không thể xuất ra ngoài do cơ chế bảo mật của iOS.")
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Xong") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showDownloads) {
                DownloadsSheet()
            }
            .fileExporter(
                isPresented: $showExporter,
                document: exportDocument,
                contentType: .json,
                defaultFilename: backupFilename()
            ) { result in
                switch result {
                case .success:
                    showAlert(title: "Đã xuất sao lưu", message: "Danh sách \(spaceStore.spaces.count) phân vùng đã được lưu thành công.")
                case .failure(let error):
                    showAlert(title: "Xuất thất bại", message: error.localizedDescription)
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.json]
            ) { result in
                switch result {
                case .success(let url):
                    let needsAccess = url.startAccessingSecurityScopedResource()
                    defer {
                        if needsAccess {
                            url.stopAccessingSecurityScopedResource()
                        }
                    }
                    do {
                        let data = try Data(contentsOf: url)
                        pendingImportData = data
                        if spaceStore.spaces.isEmpty {
                            performImport(replaceExisting: false)
                        } else {
                            showImportModeDialog = true
                        }
                    } catch {
                        showAlert(title: "Không đọc được tệp", message: error.localizedDescription)
                    }
                case .failure(let error):
                    showAlert(title: "Nhập thất bại", message: error.localizedDescription)
                }
            }
            .confirmationDialog(
                "Chọn cách nhập phân vùng",
                isPresented: $showImportModeDialog,
                titleVisibility: .visible
            ) {
                Button("Thêm vào danh sách hiện có") {
                    performImport(replaceExisting: false)
                }
                Button("Thay thế toàn bộ phân vùng hiện có", role: .destructive) {
                    performImport(replaceExisting: true)
                }
                Button("Hủy", role: .cancel) {
                    pendingImportData = nil
                }
            } message: {
                Text("Thay thế sẽ xóa các phân vùng cũ cùng cookie đăng nhập của chúng.")
            }
            .alert(statusAlertTitle, isPresented: $showStatusAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(statusAlertMessage)
            }
        }
    }

    private func prepareExport() {
        do {
            let data = try spaceStore.exportBackupData()
            exportDocument = SpaceBackupDocument(data: data)
            showExporter = true
        } catch {
            showAlert(title: "Lỗi xuất dữ liệu", message: error.localizedDescription)
        }
    }

    private func performImport(replaceExisting: Bool) {
        guard let data = pendingImportData else { return }
        pendingImportData = nil
        do {
            let count = try spaceStore.importBackupData(
                data,
                replaceExisting: replaceExisting,
                sessionManager: sessionManager
            )
            if activeSpaceID == nil || replaceExisting {
                activeSpaceID = spaceStore.spaces.first?.id
                spaceStore.lastActiveSpaceID = activeSpaceID
            }
            showAlert(
                title: "Nhập thành công",
                message: "Đã khôi phục \(count) phân vùng từ tệp sao lưu."
            )
        } catch {
            showAlert(title: "Nhập thất bại", message: error.localizedDescription)
        }
    }

    private func backupFilename() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return "MultiSpace-Backup-\(formatter.string(from: Date()))"
    }

    private func showAlert(title: String, message: String) {
        statusAlertTitle = title
        statusAlertMessage = message
        showStatusAlert = true
    }
}
