# MultiSpace — Trình duyệt đa phân vùng cho iOS (Không cần Mac để build)

Ứng dụng iOS native (SwiftUI + WebKit) cho phép tạo và clone nhiều phân vùng trình duyệt độc lập để đăng nhập nhiều tài khoản khác nhau vào cùng một trang web.

## Tính năng chính
- **Tách biệt hoàn toàn dữ liệu (iOS 17+):** Mỗi phân vùng sử dụng một `WKWebsiteDataStore(forIdentifier: UUID)` riêng biệt. Toàn bộ Cookie, `localStorage`, `IndexedDB` và Cache được hệ điều hành lưu tách rời và **tự động nhớ lại** sau khi tắt/mở lại app.
- **Điều hướng Tiến / Lùi đầy đủ:** Hỗ trợ cả nút **Lùi (`<`) / Tiến (`>`)** gọn nhẹ ngay trên thanh dưới (nhấn giữ để xem danh sách lịch sử trang như Safari) lẫn vuốt cạnh trái/phải của iOS, kéo xuống để tải lại (pull-to-refresh), xử lý lỗi tải trang và tự phục hồi khi iOS thu hồi RAM.
- **Hỗ trợ OAuth Popup & Tải tệp:** Mở cửa sổ popup (`window.open`) dùng chung cookie của phân vùng hiện tại để đăng nhập Google/Facebook không bị lỗi; hỗ trợ tải tệp xuống lưu vào ứng dụng Tệp (Files).
- **Proxy riêng theo từng phân vùng (iOS 17+):** Hỗ trợ cấu hình Proxy **HTTP / SOCKS5** (kèm tài khoản/mật khẩu và dán nhanh `ip:port:user:pass`) độc lập cho từng phân vùng.
- **Quản lý nhiều tài khoản tiện lợi:** Tạo 1 phân vùng hoặc tạo nhanh hàng loạt (2–20 phân vùng), tìm kiếm, ghi chú tài khoản, chọn màu & biểu tượng riêng, đi tới URL nhanh / sao chép / chia sẻ / mở bằng Safari, và sao lưu/khôi phục danh sách phân vùng (JSON).
- **Tối ưu RAM, hiển thị & bảo mật:** Giới hạn & giải phóng RAM phân vùng nền, chỉnh độ phóng to trang (`75%–150%`), tự động tải lại theo chu kỳ, chế độ Máy tính/Di động, ẩn nhanh thanh dưới (toàn màn hình), và khóa ứng dụng bằng **Face ID / Touch ID**.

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

### Hoặc build nhanh bằng **Codemagic** (500 phút Mac M2 miễn phí/tháng)
1. Đăng nhập https://codemagic.io bằng tài khoản GitHub → bấm **Add application** → chọn repo `MultiSpaceBrowser` → chọn loại **iOS App** (sử dụng file `codemagic.yaml`).
2. Bấm **Check for configuration file** → chọn nhánh `main` → bấm **Start new build** (workflow **Build Unsigned iOS IPA**).
3. Đợi ~1–2 phút, sau đó tải trực tiếp file **`MultiSpaceBrowser.ipa`** ngay ở mục **Artifacts** bên trái màn hình build.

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
