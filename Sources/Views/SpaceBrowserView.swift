import SwiftUI
import UIKit

struct SpaceBrowserView: View {
    @EnvironmentObject private var spaceStore: SpaceStore
    @EnvironmentObject private var sessionManager: WebSessionManager

    @Binding var activeSpaceID: UUID?

    var body: some View {
        if let activeID = activeSpaceID, let space = spaceStore.space(with: activeID) {
            let session = sessionManager.session(for: space) { newURL in
                spaceStore.updateLastURL(for: space.id, url: newURL)
            }
            SpaceBrowserContentView(
                space: space,
                session: session,
                activeSpaceID: $activeSpaceID
            )
            .id(space.id)
        } else {
            VStack(spacing: 12) {
                Text("Không tìm thấy phân vùng")
                    .font(.headline)
                Button("Quay lại danh sách") {
                    activeSpaceID = nil
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

private struct SpaceBrowserContentView: View {
    @EnvironmentObject private var spaceStore: SpaceStore
    @EnvironmentObject private var sessionManager: WebSessionManager

    let space: WebSpace
    @ObservedObject var session: SpaceWebSession
    @Binding var activeSpaceID: UUID?

    @State private var addressText: String = ""
    @FocusState private var isAddressFocused: Bool
    @State private var showClearAlert = false
    @State private var showEditSheet = false
    @State private var toastMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            topBar

            if session.isLoading {
                GeometryReader { proxy in
                    Rectangle()
                        .fill(space.accentColor)
                        .frame(width: proxy.size.width * max(0.08, session.estimatedProgress), height: 2.5)
                        .animation(.easeInOut(duration: 0.2), value: session.estimatedProgress)
                }
                .frame(height: 2.5)
            } else {
                Divider()
            }

            ZStack(alignment: .bottom) {
                WebViewContainer(webView: session.webView)
                    .id(space.id)
                    .ignoresSafeArea(.keyboard, edges: .bottom)

                if let toastMessage {
                    Text(toastMessage)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(.black.opacity(0.78)))
                        .padding(.bottom, 14)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }

            Divider()
            bottomBar
        }
        .background(Color(.systemBackground))
        .onAppear {
            addressText = session.currentURLString
        }
        .onChange(of: session.currentURLString) { _, newValue in
            if !isAddressFocused {
                addressText = newValue
            }
        }
        .onChange(of: isAddressFocused) { _, focused in
            if !focused {
                addressText = session.currentURLString
            }
        }
        .alert("Xóa dữ liệu phân vùng?", isPresented: $showClearAlert) {
            Button("Hủy", role: .cancel) {}
            Button("Xóa & Đăng xuất", role: .destructive) {
                Task {
                    await sessionManager.clearData(for: space)
                    spaceStore.resetLastURL(for: space.id)
                    showToast("Đã xóa cookie của \(space.name)")
                }
            }
        } message: {
            Text("Toàn bộ cookie và phiên đăng nhập trong \"\(space.name)\" sẽ bị xóa. Các phân vùng khác không bị ảnh hưởng.")
        }
        .sheet(isPresented: $showEditSheet) {
            SpaceEditorSheet(existingSpace: space) { name, homeURL, colorKey, iconName, useDesktopMode in
                var updated = space
                updated.name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? space.name : name
                updated.homeURL = URLHelper.normalize(homeURL)
                updated.colorKey = colorKey
                updated.iconName = iconName
                updated.useDesktopMode = useDesktopMode
                spaceStore.updateSpace(updated)
                session.setDesktopMode(useDesktopMode, reload: true)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                isAddressFocused = false
                activeSpaceID = nil
            } label: {
                Image(systemName: "square.grid.2x2")
                    .font(.body.weight(.semibold))
                    .frame(width: 34, height: 34)
                    .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityLabel("Danh sách phân vùng")

            HStack(spacing: 6) {
                Image(systemName: addressText.lowercased().hasPrefix("https://") ? "lock.fill" : "globe")
                    .font(.caption)
                    .foregroundStyle(addressText.lowercased().hasPrefix("https://") ? .green : .secondary)

                TextField("Nhập địa chỉ web hoặc tìm kiếm", text: $addressText)
                    .font(.subheadline)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused($isAddressFocused)
                    .onSubmit {
                        session.load(urlString: addressText)
                        isAddressFocused = false
                    }

                if isAddressFocused && !addressText.isEmpty {
                    Button {
                        addressText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Button {
                        if session.isLoading {
                            session.webView.stopLoading()
                        } else {
                            session.webView.reload()
                        }
                    } label: {
                        Image(systemName: session.isLoading ? "xmark" : "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
    }

    private var bottomBar: some View {
        HStack {
            Button {
                session.webView.goBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.title3)
                    .frame(width: 40, height: 36)
            }
            .disabled(!session.canGoBack)

            Button {
                session.webView.goForward()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.title3)
                    .frame(width: 40, height: 36)
            }
            .disabled(!session.canGoForward)

            Spacer()

            Menu {
                Section("Chuyển nhanh phân vùng") {
                    ForEach(spaceStore.spaces) { item in
                        Button {
                            isAddressFocused = false
                            activeSpaceID = item.id
                        } label: {
                            Label(
                                item.name,
                                systemImage: item.id == space.id ? "checkmark.circle.fill" : item.iconName
                            )
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: space.iconName)
                        .font(.caption.bold())
                    Text(space.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(space.accentColor))
            }

            Spacer()

            Button {
                session.load(urlString: space.homeURL)
            } label: {
                Image(systemName: "house")
                    .font(.body)
                    .frame(width: 38, height: 36)
            }

            Menu {
                Button {
                    var updated = space
                    updated.useDesktopMode.toggle()
                    spaceStore.updateSpace(updated)
                    session.setDesktopMode(updated.useDesktopMode, reload: true)
                    showToast(updated.useDesktopMode ? "Đã bật chế độ Máy tính" : "Đã chuyển chế độ Di động")
                } label: {
                    Label(
                        space.useDesktopMode ? "Chuyển sang giao diện Di động" : "Xem trang cho Máy tính",
                        systemImage: space.useDesktopMode ? "iphone" : "desktopcomputer"
                    )
                }

                Button {
                    var source = space
                    if !session.currentURLString.isEmpty {
                        source.homeURL = session.currentURLString
                    }
                    let cloned = spaceStore.cloneSpace(source)
                    activeSpaceID = cloned.id
                } label: {
                    Label("Clone sang phân vùng mới", systemImage: "plus.square.on.square")
                }

                Button {
                    UIPasteboard.general.string = session.currentURLString
                    showToast("Đã sao chép liên kết")
                } label: {
                    Label("Sao chép liên kết", systemImage: "doc.on.doc")
                }

                Button {
                    showEditSheet = true
                } label: {
                    Label("Chỉnh sửa phân vùng", systemImage: "pencil")
                }

                Divider()

                Button(role: .destructive) {
                    showClearAlert = true
                } label: {
                    Label("Xóa cookie / Đăng xuất", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .frame(width: 38, height: 36)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color(.systemBackground))
    }

    private func showToast(_ message: String) {
        withAnimation {
            toastMessage = message
        }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation {
                if toastMessage == message {
                    toastMessage = nil
                }
            }
        }
    }
}
