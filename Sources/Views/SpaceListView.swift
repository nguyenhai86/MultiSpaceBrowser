import SwiftUI

struct SpaceListView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var spaceStore: SpaceStore
    @EnvironmentObject private var sessionManager: WebSessionManager

    @Binding var activeSpaceID: UUID?
    let isSheet: Bool

    @State private var showCreateSingle = false
    @State private var showBatchCreate = false
    @State private var editingSpace: WebSpace?
    @State private var clearingSpace: WebSpace?
    @State private var deletingSpace: WebSpace?

    var body: some View {
        NavigationStack {
            Group {
                if spaceStore.spaces.isEmpty {
                    emptyStateView
                } else {
                    List {
                        Section {
                            ForEach(spaceStore.spaces) { space in
                                spaceRow(space)
                            }
                            .onMove { source, destination in
                                spaceStore.moveSpaces(from: source, to: destination)
                            }
                        } header: {
                            Text("Phân vùng (\(spaceStore.spaces.count))")
                        } footer: {
                            Text("Mỗi phân vùng có cookie và phiên đăng nhập tách biệt, tự lưu lại cho lần sau.")
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Phân vùng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isSheet && !spaceStore.spaces.isEmpty {
                        Button("Đóng") { dismiss() }
                    } else if !spaceStore.spaces.isEmpty {
                        EditButton()
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        if isSheet && !spaceStore.spaces.isEmpty {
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
            .sheet(isPresented: $showCreateSingle) {
                SpaceEditorSheet(defaultIndex: spaceStore.spaces.count + 1) { name, homeURL, colorKey, useDesktopMode in
                    let created = spaceStore.addSpace(
                        name: name,
                        homeURL: homeURL,
                        colorKey: colorKey,
                        useDesktopMode: useDesktopMode
                    )
                    selectSpace(created.id)
                }
            }
            .sheet(isPresented: $showBatchCreate) {
                BatchCreateSheet { baseName, homeURL, count, useDesktopMode in
                    let created = spaceStore.batchAddSpaces(
                        baseName: baseName,
                        homeURL: homeURL,
                        count: count,
                        useDesktopMode: useDesktopMode
                    )
                    if let first = created.first {
                        selectSpace(first.id)
                    }
                }
            }
            .sheet(item: $editingSpace) { space in
                SpaceEditorSheet(existingSpace: space) { name, homeURL, colorKey, useDesktopMode in
                    let normalizedURL = URLHelper.normalize(homeURL)
                    let urlChanged = normalizedURL != space.homeURL
                    var updated = space
                    updated.name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? space.name : name
                    updated.homeURL = normalizedURL
                    if urlChanged {
                        updated.lastURL = nil
                    }
                    updated.colorKey = colorKey
                    updated.useDesktopMode = useDesktopMode
                    spaceStore.updateSpace(updated)
                    sessionManager.syncUpdatedSpace(updated, homeURLChanged: urlChanged)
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

        return HStack(spacing: 12) {
            Button {
                selectSpace(space.id)
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(space.accentColor)
                        .frame(width: 14, height: 14)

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
                        }

                        Text(space.displayHost)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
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
                    Label("Sửa tên / URL", systemImage: "pencil")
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
