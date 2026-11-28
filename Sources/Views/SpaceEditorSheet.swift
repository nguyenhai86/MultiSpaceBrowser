import SwiftUI

struct SpaceEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let onSave: (String, String, String, Bool) -> Void

    @State private var name: String
    @State private var homeURL: String
    @State private var colorKey: String
    @State private var useDesktopMode: Bool

    init(
        existingSpace: WebSpace? = nil,
        defaultIndex: Int = 1,
        onSave: @escaping (String, String, String, Bool) -> Void
    ) {
        self.title = existingSpace == nil ? "Thêm phân vùng" : "Sửa phân vùng"
        self.onSave = onSave
        _name = State(initialValue: existingSpace?.name ?? "TK \(defaultIndex)")
        _homeURL = State(initialValue: existingSpace?.homeURL ?? "")
        _colorKey = State(initialValue: existingSpace?.colorKey ?? WebSpace.availableColors[(defaultIndex - 1) % WebSpace.availableColors.count].key)
        _useDesktopMode = State(initialValue: existingSpace?.useDesktopMode ?? false)
    }

    private var canSave: Bool {
        !homeURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Trang web & tên") {
                    TextField("Địa chỉ trang web (VD: facebook.com)", text: $homeURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Tên phân vùng (VD: TK 1)", text: $name)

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
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        onSave(name, homeURL, colorKey, useDesktopMode)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
        }
    }
}
