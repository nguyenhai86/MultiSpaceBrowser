import SwiftUI

struct BatchCreateSheet: View {
    @Environment(\.dismiss) private var dismiss

    let onCreate: (String, String, Int, String, Bool) -> Void

    @State private var baseName: String = "Tài khoản"
    @State private var homeURL: String = "https://"
    @State private var count: Int = 5
    @State private var iconName: String = "person.crop.circle.fill"
    @State private var useDesktopMode: Bool = false

    private var previewPrefix: String {
        let trimmed = baseName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Tài khoản" : trimmed
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tạo nhanh nhiều phân vùng tách biệt") {
                    TextField("Tên nhóm (VD: Shopee, Facebook...)", text: $baseName)

                    TextField("Trang web cần mở (VD: shopee.vn)", text: $homeURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Stepper("Số phân vùng: \(count)", value: $count, in: 2...20)

                    Toggle("Dùng giao diện Máy tính (Desktop)", isOn: $useDesktopMode)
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
                                    .foregroundStyle(iconName == symbol ? .white : .accentColor)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(iconName == symbol ? Color.accentColor : Color(.secondarySystemFill))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("Xem trước") {
                    Text("Sẽ tạo \(count) phân vùng độc lập: \(previewPrefix) 1, \(previewPrefix) 2 ... \(previewPrefix) \(count). Mỗi phân vùng có bộ nhớ cookie và phiên đăng nhập riêng biệt.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Clone hàng loạt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tạo \(count)") {
                        let cleanedURL = homeURL.trimmingCharacters(in: .whitespacesAndNewlines) == "https://" ? "https://www.google.com" : homeURL
                        onCreate(baseName, cleanedURL, count, iconName, useDesktopMode)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
