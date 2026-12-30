import SwiftUI

struct SpaceListView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var spaceStore: SpaceStore
    @EnvironmentObject private var sessionManager: WebSessionManager

    @Binding var activeSpaceID: UUID?
    let isSheet: Bool

    @State private var searchText = ""
    @State private var showCreateSingle = false
    @State private var showBatchCreate = false
    @State private var showSettings = false
    @State private var editingSpace: WebSpace?
    @State private var clearingSpace: WebSpace?
    @State private var deletingSpace: WebSpace?

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var filteredSpaces: [WebSpace] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return spaceStore.spaces }
        return spaceStore.spaces.filter { space in
            space.name.lowercased().contains(query)
                || space.displayHost.lowercased().contains(query)
                || space.homeURL.lowercased().contains(query)
                || space.note.lowercased().contains(query)
                || (space.proxy.displaySummary?.lowercased().contains(query) ?? false)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if spaceStore.spaces.isEmpty {
                    emptyStateView
                } else if filteredSpaces.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    List {
                        Section {
                            ForEach(filteredSpaces) { space in
                                spaceRow(space)
                            }
                            .onMove(perform: isSearching ? nil : { source, destination in
                                spaceStore.moveSpaces(from: source, to: destination)
                            })
                        } header: {
                            HStack {
                                Text(isSearching ? "Kết quả (\(filteredSpaces.count))" : "Phân vùng (\(spaceStore.spaces.count))")
                                Spacer()
                                if sessionManager.loadedSpaceIDs.count > 0 {
                                    Text("RAM: \(sessionManager.loadedSpaceIDs.count)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        } footer: {
                            Text("Mỗi phân vùng có cookie, phiên đăng nhập và tùy chọn Proxy tách biệt, tự lưu lại cho lần sau.")
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Phân vùng")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Tìm tên, trang web, ghi chú, proxy...")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 12) {
                        if isSheet && !spaceStore.spaces.isEmpty {
                            Button("Đóng") { dismiss() }
                        }

                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Cài đặt")
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        if !spaceStore.spaces.isEmpty && !isSearching {
                            EditButton()
                        }

                        Menu {
                            Button {
                                showBatchCreate = true
                            } label: {
                                Label("Tạo nhanh nhiều phân vùng (VD: 5)", systemImage: "square.stack.3d.up.fill")
                            }

                            Button {
                                showCreateSingle = true
                            } label: {
                                Label("Thêm 1 phân vùng", systemImage: "plus.circle")
                            }
                        } label: {
                            Image(systemName: "plus")
                                .fontWeight(.semibold)
                        }
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                AppSettingsSheet(activeSpaceID: $activeSpaceID)
            }
            .sheet(isPresented: $showCreateSingle) {
                SpaceEditorSheet(defaultIndex: spaceStore.spaces.count + 1) { draft in
                    let created = spaceStore.addSpace(
                        name: draft.name,
                        homeURL: draft.homeURL,
                        colorKey: draft.colorKey,
                        iconName: draft.iconName,
                        useDesktopMode: draft.useDesktopMode,
                        note: draft.note,
                        pageZoom: draft.pageZoom,
                        autoRefreshInterval: draft.autoRefreshInterval,
                        proxy: draft.proxy
                    )
                    selectSpace(created.id)
                }
            }
            .sheet(isPresented: $showBatchCreate) {
                BatchCreateSheet { baseName, homeURL, count, iconName, useDesktopMode in
                    let created = spaceStore.batchAddSpaces(
                        baseName: baseName,
                        homeURL: homeURL,
                        count: count,
                        iconName: iconName,
                        useDesktopMode: useDesktopMode
                    )
                    if let first = created.first {
                        selectSpace(first.id)
                    }
                }
            }
            .sheet(item: $editingSpace) { space in
                SpaceEditorSheet(existingSpace: space) { draft in
                    let normalizedURL = URLHelper.normalize(draft.homeURL)
                    let urlChanged = normalizedURL != space.homeURL
                    let proxyChanged = draft.proxy != space.proxy
                    var updated = space
                    let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.name = trimmedName.isEmpty ? space.name : trimmedName
                    updated.homeURL = normalizedURL
                    if urlChanged {
                        updated.lastURL = nil
                    }
                    updated.colorKey = draft.colorKey
                    updated.iconName = draft.iconName
                    updated.useDesktopMode = draft.useDesktopMode
                    updated.note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.pageZoom = WebSpace.clampedZoom(draft.pageZoom)
                    updated.autoRefreshInterval = max(0, draft.autoRefreshInterval)
                    updated.proxy = draft.proxy
                    spaceStore.updateSpace(updated)
                    sessionManager.syncUpdatedSpace(
                        updated,
                        homeURLChanged: urlChanged,
                        proxyChanged: proxyChanged
                    )
                }
            }
            .alert(
                "Xóa dữ liệu đăng nhập?",
                isPresented: Binding(
                    get: { clearingSpace != nil },
                    set: { if !$0 { clearingSpace = nil } }
                ),
                presenting: clearingSpace
            ) { space in
                Button("Hủy", role: .cancel) {}
                Button("Xóa cookie", role: .destructive) {
                    Task {
                        await sessionManager.clearData(for: space)
                        spaceStore.resetLastURL(for: space.id)
                    }
                }
            } message: { space in
                Text("Đăng xuất và xóa toàn bộ cookie của \"\(space.name)\".")
            }
            .alert(
                "Xóa phân vùng?",
                isPresented: Binding(
                    get: { deletingSpace != nil },
                    set: { if !$0 { deletingSpace = nil } }
                ),
                presenting: deletingSpace
            ) { space in
                Button("Hủy", role: .cancel) {}
                Button("Xóa", role: .destructive) {
                    let wasActive = activeSpaceID == space.id
                    spaceStore.deleteSpace(id: space.id, sessionManager: sessionManager)
                    if wasActive {
                        activeSpaceID = spaceStore.spaces.first?.id
                    }
                }
            } message: { space in
                Text("Xóa vĩnh viễn \"\(space.name)\" và toàn bộ dữ liệu đăng nhập trong đó.")
            }
        }
    }

    private func selectSpace(_ id: UUID) {
        activeSpaceID = id
        spaceStore.lastActiveSpaceID = id
        if isSheet {
            dismiss()
        }
    }

    private func spaceRow(_ space: WebSpace) -> some View {
        let isCurrent = space.id == activeSpaceID
        let isLoaded = sessionManager.isLoaded(space.id)

        return HStack(spacing: 12) {
            Button {
                selectSpace(space.id)
            } label: {
                HStack(spacing: 12) {
                    ZStack(alignment: .bottomTrailing) {
                        Image(systemName: space.iconName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(space.accentColor)
                            )

                        if isLoaded {
                            Circle()
                                .fill(.green)
                                .frame(width: 9, height: 9)
                                .overlay(
                                    Circle().stroke(Color(.secondarySystemGroupedBackground), lineWidth: 1.5)
                                )
                                .offset(x: 2, y: 2)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(space.name)
                                .font(.body.weight(isCurrent ? .semibold : .regular))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            if isCurrent {
                                Text("Đang mở")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(space.accentColor)
                            }

                            if space.proxy.isEnabled {
                                Text("Proxy")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(.teal))
                            }

                            if space.useDesktopMode {
                                Text("PC")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color(.tertiarySystemFill)))
                            }
                        }

                        Text(space.displayHost)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        if !space.note.isEmpty {
                            Text(space.note)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    _ = spaceStore.cloneSpace(space)
                } label: {
                    Label("Clone phân vùng mới", systemImage: "plus.square.on.square")
                }

                Button {
                    editingSpace = space
                } label: {
                    Label("Sửa tên / Proxy / URL", systemImage: "pencil")
                }

                Button {
                    clearingSpace = space
                } label: {
                    Label("Xóa cookie / Đăng xuất", systemImage: "eraser")
                }

                Divider()

                Button(role: .destructive) {
                    deletingSpace = space
                } label: {
                    Label("Xóa phân vùng", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                _ = spaceStore.cloneSpace(space)
            } label: {
                Label("Clone", systemImage: "plus.square.on.square")
            }
            .tint(.indigo)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                deletingSpace = space
            } label: {
                Label("Xóa", systemImage: "trash")
            }

            Button {
                editingSpace = space
            } label: {
                Label("Sửa", systemImage: "pencil")
            }
            .tint(.orange)
        }
    }

    private var emptyStateView: some View {
        ContentUnavailableView {
            Label("MultiSpace", systemImage: "square.stack.3d.up")
        } description: {
            Text("Nhập địa chỉ trang web để tạo nhiều phân vùng đăng nhập tách biệt.")
        } actions: {
            Button {
                showBatchCreate = true
            } label: {
                Text("Tạo nhanh 5 phân vùng")
            }
            .buttonStyle(.borderedProminent)

            Button {
                showCreateSingle = true
            } label: {
                Text("Thêm 1 phân vùng")
            }
            .buttonStyle(.bordered)
        }
    }
}
