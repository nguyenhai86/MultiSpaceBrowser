import SwiftUI
import UIKit

struct SpaceEditorDraft {
    var name: String
    var homeURL: String
    var colorKey: String
    var iconName: String
    var useDesktopMode: Bool
    var note: String
    var pageZoom: Double
    var autoRefreshInterval: Int
    var proxy: SpaceProxyConfig
}

struct SpaceEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let onSave: (SpaceEditorDraft) -> Void

    @State private var name: String
    @State private var homeURL: String
    @State private var colorKey: String
    @State private var iconName: String
    @State private var useDesktopMode: Bool
    @State private var note: String
    @State private var pageZoom: Double
    @State private var autoRefreshInterval: Int

    @State private var proxyScheme: ProxyScheme
    @State private var proxyHost: String
    @State private var proxyPortText: String
    @State private var proxyUsername: String
    @State private var proxyPassword: String
    @State private var proxyFeedback: String?

    init(
        existingSpace: WebSpace? = nil,
        defaultIndex: Int = 1,
        onSave: @escaping (SpaceEditorDraft) -> Void
    ) {
        self.title = existingSpace == nil ? "Thêm phân vùng" : "Sửa phân vùng"
        self.onSave = onSave
        _name = State(initialValue: existingSpace?.name ?? "TK \(defaultIndex)")
        _homeURL = State(initialValue: existingSpace?.homeURL ?? "")
        _colorKey = State(initialValue: existingSpace?.colorKey ?? WebSpace.availableColors[(defaultIndex - 1) % WebSpace.availableColors.count].key)
        _iconName = State(initialValue: existingSpace?.iconName ?? "person.crop.circle.fill")
        _useDesktopMode = State(initialValue: existingSpace?.useDesktopMode ?? false)
        _note = State(initialValue: existingSpace?.note ?? "")
        _pageZoom = State(initialValue: existingSpace?.pageZoom ?? 1.0)
        _autoRefreshInterval = State(initialValue: existingSpace?.autoRefreshInterval ?? 0)

        let existingProxy = existingSpace?.proxy ?? SpaceProxyConfig()
        _proxyScheme = State(initialValue: existingProxy.scheme)
        _proxyHost = State(initialValue: existingProxy.host)
        _proxyPortText = State(initialValue: existingProxy.scheme == .none && existingProxy.host.isEmpty ? "" : "\(existingProxy.port)")
        _proxyUsername = State(initialValue: existingProxy.username)
        _proxyPassword = State(initialValue: existingProxy.password)
    }

    private var parsedProxyPort: Int? {
        guard let value = Int(proxyPortText.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...65535).contains(value) else {
            return nil
        }
        return value
    }

    private var isProxyValid: Bool {
        if proxyScheme == .none {
            return true
        }
        return !proxyHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && parsedProxyPort != nil
    }

    private var canSave: Bool {
        !homeURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && isProxyValid
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Trang web & thông tin") {
                    TextField("Địa chỉ trang web (VD: facebook.com)", text: $homeURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Tên phân vùng (VD: TK 1)", text: $name)

                    TextField("Ghi chú tài khoản (VD: email, SĐT gợi nhớ)", text: $note)

                    Toggle("Giao diện Máy tính (Desktop)", isOn: $useDesktopMode)
                }

                Section("Màu nhận diện") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                        ForEach(WebSpace.availableColors, id: \.key) { item in
                            Button {
                                colorKey = item.key
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(item.color)
                                        .frame(width: 34, height: 34)
                                    if colorKey == item.key {
                                        Image(systemName: "checkmark")
                                            .font(.caption.bold())
                                            .foregroundStyle(.white)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(item.label)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Biểu tượng") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(WebSpace.availableIcons, id: \.self) { icon in
                            let isSelected = iconName == icon
                            Button {
                                iconName = icon
                            } label: {
                                Image(systemName: icon)
                                    .font(.body)
                                    .foregroundStyle(isSelected ? .white : .primary)
                                    .frame(width: 38, height: 38)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(isSelected ? WebSpace.color(for: colorKey) : Color(.secondarySystemFill))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    Picker("Loại Proxy", selection: $proxyScheme) {
                        ForEach(ProxyScheme.allCases, id: \.self) { scheme in
                            Text(scheme.displayName).tag(scheme)
                        }
                    }
                    .pickerStyle(.segmented)

                    if proxyScheme != .none {
                        TextField("Host / IP (VD: 123.45.67.89)", text: $proxyHost)
                            .keyboardType(.asciiCapable)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        TextField("Port (VD: 8080)", text: $proxyPortText)
                            .keyboardType(.numberPad)

                        TextField("Tài khoản Proxy (tùy chọn)", text: $proxyUsername)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        SecureField("Mật khẩu Proxy (tùy chọn)", text: $proxyPassword)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    Button {
                        pasteProxyFromClipboard()
                    } label: {
                        Label("Dán nhanh Proxy (ip:port hoặc ip:port:user:pass)", systemImage: "doc.on.clipboard")
                            .font(.subheadline)
                    }

                    if let proxyFeedback {
                        Text(proxyFeedback)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Proxy riêng cho phân vùng (iOS 17+)")
                } footer: {
                    if proxyScheme != .none && !isProxyValid {
                        Text("Vui lòng nhập đầy đủ Host và Port hợp lệ (1–65535).")
                            .foregroundStyle(.red)
                    } else {
                        Text("Mỗi phân vùng có thể dùng một IP Proxy HTTP hoặc SOCKS5 độc lập mà không ảnh hưởng các phân vùng khác.")
                    }
                }

                Section("Hiển thị & tự động") {
                    Picker("Độ phóng to trang", selection: $pageZoom) {
                        ForEach(WebSpace.zoomOptions, id: \.self) { zoom in
                            Text("\(Int((zoom * 100).rounded()))%").tag(zoom)
                        }
                    }

                    Picker("Tự động tải lại", selection: $autoRefreshInterval) {
                        ForEach(WebSpace.autoRefreshOptions, id: \.seconds) { option in
                            Text(option.label).tag(option.seconds)
                        }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        let builtProxy: SpaceProxyConfig
                        if proxyScheme == .none {
                            builtProxy = SpaceProxyConfig()
                        } else {
                            builtProxy = SpaceProxyConfig(
                                scheme: proxyScheme,
                                host: proxyHost.trimmingCharacters(in: .whitespacesAndNewlines),
                                port: parsedProxyPort ?? 8080,
                                username: proxyUsername.trimmingCharacters(in: .whitespacesAndNewlines),
                                password: proxyPassword
                            )
                        }
                        let draft = SpaceEditorDraft(
                            name: name,
                            homeURL: homeURL,
                            colorKey: colorKey,
                            iconName: iconName,
                            useDesktopMode: useDesktopMode,
                            note: note,
                            pageZoom: pageZoom,
                            autoRefreshInterval: autoRefreshInterval,
                            proxy: builtProxy
                        )
                        onSave(draft)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
        }
    }

    private func pasteProxyFromClipboard() {
        guard let raw = UIPasteboard.general.string, !raw.isEmpty else {
            proxyFeedback = "Clipboard đang trống."
            return
        }
        if let parsed = SpaceProxyConfig.parseQuickString(raw, defaultScheme: proxyScheme == .none ? .http : proxyScheme) {
            proxyScheme = parsed.scheme
            proxyHost = parsed.host
            proxyPortText = "\(parsed.port)"
            proxyUsername = parsed.username
            proxyPassword = parsed.password
            proxyFeedback = "Đã nhận diện \(parsed.scheme.displayName) \(parsed.host):\(parsed.port)."
        } else {
            proxyFeedback = "Không nhận diện được định dạng Proxy. Hãy dùng ip:port hoặc ip:port:user:pass."
        }
    }
}
