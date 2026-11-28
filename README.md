# MultiSpace — Trình duyệt đa phân vùng cho iOS (Không cần Mac để build)

Ứng dụng iOS native (SwiftUI + WebKit) cho phép tạo và clone nhiều phân vùng trình duyệt độc lập để đăng nhập nhiều tài khoản khác nhau vào cùng một trang web.

## Tính năng chính
- **Tách biệt hoàn toàn dữ liệu (iOS 17+):** Mỗi phân vùng sử dụng một `WKWebsiteDataStore(forIdentifier: UUID)` riêng biệt. Toàn bộ Cookie, `localStorage`, `IndexedDB` và Cache được hệ điều hành lưu tách rời và **tự động nhớ lại** sau khi tắt/mở lại app.
- **Sẵn 5 phân vùng khởi tạo:** Mở app lần đầu đã có sẵn 5 phân vùng (`Tài khoản 1` → `Tài khoản 5`), có thể đổi tên, màu sắc, biểu tượng, URL mặc định hoặc xóa/thêm không giới hạn.
- **Clone hàng loạt:** Tạo nhanh 2–20 phân vùng độc lập cho cùng một trang web chỉ trong 1 lần bấm.
- **Chuyển đổi tức thì trong trình duyệt:** Giữ nguyên các phiên đang mở trong bộ nhớ RAM và chuyển giữa các tài khoản bằng 1 chạm ở thanh công cụ phía dưới mà không cần tải lại trang.
- **Tùy chọn nâng cao:** Chế độ trang web cho Máy tính (Desktop Mode) riêng từng phân vùng, chặn tự động nhảy ra app native (giữ luồng đăng nhập trong phân vùng), xóa cookie/đăng xuất riêng từng phân vùng.

## Yêu cầu
- iPhone/iPad chạy **iOS 17.0 trở lên**.
- Tài khoản GitHub miễn phí (để build file `.ipa` trên máy chủ macOS của GitHub — **không cần máy Mac**).

---

## Bước 1: Build file `.ipa` miễn phí bằng GitHub Actions (Không cần Mac)

1. Tạo một repository mới trên [GitHub](https://github.com/new) (chọn **Public** để không giới hạn phút build miễn phí, hoặc **Private** nếu muốn dùng quota miễn phí hàng tháng).
2. Tải toàn bộ thư mục dự án này lên repository (qua `git push` hoặc upload trực tiếp trên web GitHub — nhớ giữ nguyên thư mục `.github/workflows/build-ipa.yml`).
3. Trên trang repository GitHub, mở tab **Actions** → chọn workflow **Build iOS IPA** → bấm **Run workflow** (hoặc workflow sẽ tự chạy khi bạn push lên nhánh `main`).
4. Đợi khoảng 2–4 phút cho đến khi hiện dấu tick xanh.
5. Bấm vào lượt chạy vừa xong → kéo xuống mục **Artifacts** → tải về **`MultiSpaceBrowser-IPA`** và giải nén để lấy file `MultiSpaceBrowser.ipa`.

---

## Bước 2: Cài `MultiSpaceBrowser.ipa` lên iPhone (Không cần Mac)

Chọn 1 trong các cách sau:

### Cách A: Dùng **SideStore** (Miễn phí, khuyên dùng)
- Chỉ cần PC Windows/Linux **1 lần duy nhất** để cài SideStore lên iPhone (xem hướng dẫn chính thức tại https://sidestore.io).
- Sau khi có SideStore trên iPhone:
  1. Tải file `MultiSpaceBrowser.ipa` về ứng dụng **Tệp (Files)** trên iPhone.
  2. Bật VPN của SideStore (StosVPN / WireGuard theo hướng dẫn SideStore).
  3. Mở **SideStore** → tab **My Apps** → bấm dấu **`+`** → chọn `MultiSpaceBrowser.ipa`.
  4. Bật **Chế độ nhà phát triển (Developer Mode)** và tin cậy chứng chỉ Apple ID trong *Cài đặt → Cài đặt chung → Quản lý VPN & Thiết bị*.
- Hàng tuần chỉ cần mở SideStore và bấm **Refresh All** ngay trên iPhone qua Wi-Fi (không cần máy tính).

### Cách B: Dùng **Sideloadly** (trên Windows)
- Tải Sideloadly trên Windows, cắm cáp iPhone, kéo file `MultiSpaceBrowser.ipa` vào và nhập Apple ID để cài.

### Cách C: Dùng chứng chỉ ký cá nhân / LiveContainer / TrollStore
- Vì `MultiSpaceBrowser.ipa` là bản build **unsigned** sạch, bạn có thể ký bằng bất kỳ công cụ ký chứng chỉ nào (Feather, ESign, AltStore, LiveContainer...) mà không bị xung đột chữ ký cũ.

---

## Cấu trúc mã nguồn
- `project.yml` — Cấu hình dự án cho XcodeGen (tự sinh `.xcodeproj` khi build).
- `.github/workflows/build-ipa.yml` — Pipeline tự động build `MultiSpaceBrowser.ipa` trên `macos-latest`.
- `Sources/Models/WebSpace.swift` — Model phân vùng và chuẩn hóa URL.
- `Sources/Services/SpaceStore.swift` — Lưu trữ danh sách phân vùng & URL cuối cùng.
- `Sources/Services/WebSessionManager.swift` — Quản lý `WKWebView` và `WKWebsiteDataStore(forIdentifier:)` tách biệt theo từng UUID.
- `Sources/Views/` — Giao diện SwiftUI (danh sách phân vùng, trình duyệt, chuyển nhanh tài khoản, clone hàng loạt).
