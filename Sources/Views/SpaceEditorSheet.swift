import SwiftUI

struct SpaceEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let onSave: (String, String, String, String, Bool) -> Void

    @State private var name: String
    @State private var homeURL: String
    @State private var colorKey: String
    @State private var iconName: String
    @State private var useDesktopMode: Bool

    init(
        existingSpace: WebSpace? = nil,
        defaultIndex: Int = 1,
        onSave: @escaping (String, String, String, String, Bool) -> Void
    ) {
        self.title = existingSpace == nil ? "Thêm phân vùng mới" : "Chỉnh sửa phân vùng"
        self.onSave = onSave
        _name = State(initialValue: existingSpace?.name ?? "Tài khoản \(defaultIndex)")
        _homeURL = State(initialValue: existingSpace?.homeURL ?? "https://")
        _colorKey = State(initialValue: existingSpace?.colorKey ?? WebSpace.availableColors[(defaultIndex - 1) % WebSpace.availableColors.count].key)
        _iconName = State(initialValue: existingSpace?.iconName ?? "person.crop.circle.fill")
        _useDesktopMode = State(initialValue: existingSpace?.useDesktopMode ?? false)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin phân vùng") {
                    TextField("Tên phân vùng (VD: Tài khoản 1)", text: $name)

                    TextField("Địa chỉ trang web (VD: facebook.com)", text: $homeURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Toggle("Dùng giao diện Máy tính (Desktop)", isOn: $useDesktopMode)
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
                                        .frame(width: 38, height: 38)
                                    if colorKey == item.key {
                                        Image(systemName: "checkmark")
                                            .font(.footnote.bold())
                                            .foregroundStyle(.white)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(item.label)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("Biểu tượng") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(WebSpace.availableIcons, id: \.self) { symbol in
                            Button {
                                iconName = symbol
                            } label: {
                                Image(systemName: symbol)
                                    .font(.title3)
                                    .frame(width: 42, height: 42)
                                    .foregroundStyle(iconName == symbol ? .white : WebSpace.color(for: colorKey))
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(iconName == symbol ? WebSpace.color(for: colorKey) : Color(.secondarySystemFill))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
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
                        let cleanedURL = homeURL.trimmingCharacters(in: .whitespacesAndNewlines) == "https://" ? "https://www.google.com" : homeURL
                        onSave(name, cleanedURL, colorKey, iconName, useDesktopMode)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
