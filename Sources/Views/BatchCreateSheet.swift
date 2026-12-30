import SwiftUI

struct BatchCreateSheet: View {
    @Environment(\.dismiss) private var dismiss

    let onCreate: (String, String, Int, String, Bool) -> Void

    @State private var homeURL: String = ""
    @State private var baseName: String = "TK"
    @State private var count: Int = 5
    @State private var iconName: String = "person.crop.circle.fill"
    @State private var useDesktopMode: Bool = false

    private var previewPrefix: String {
        let trimmed = baseName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "TK" : trimmed
    }

    private var canCreate: Bool {
        !homeURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thiết lập trang web") {
                    TextField("Địa chỉ trang web (VD: shopee.vn)", text: $homeURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Tên nhóm (VD: TK, Acc, Shopee)", text: $baseName)

                    Stepper("Số phân vùng: \(count)", value: $count, in: 2...20)

                    Toggle("Giao diện Máy tính (Desktop)", isOn: $useDesktopMode)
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
                                            .fill(isSelected ? Color.accentColor : Color(.secondarySystemFill))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    Text("Tạo \(count) phân vùng độc lập (\(previewPrefix) 1 → \(previewPrefix) \(count)) mở sẵn trang web trên với cookie và phiên đăng nhập hoàn toàn riêng biệt.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Tạo nhanh phân vùng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tạo \(count)") {
                        onCreate(baseName, homeURL, count, iconName, useDesktopMode)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canCreate)
                }
            }
        }
    }
}
