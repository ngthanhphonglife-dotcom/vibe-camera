# Hướng dẫn đưa Vibe lên App Store (từng bước)

Bạn **không cần Mac**. GitHub sẽ build trên máy macOS đám mây rồi tự đẩy bản build lên TestFlight. Giao diện của Apple đôi khi đổi tên nút nhỏ, nếu thấy khác một chút thì tìm mục có nghĩa tương tự.

Thời gian ước tính: chuẩn bị 30–45 phút, build 10–20 phút, Apple duyệt thường 1–2 ngày.

---

## Giai đoạn 1. Chuẩn bị tài khoản Apple

### Bước 1. Kiểm tra gói Apple Developer Program
- Vào https://developer.apple.com/account, đăng nhập. Mục **Membership details** phải hiện trạng thái **Active**.
- Ghi lại **Team ID** (10 ký tự, ví dụ `AB12CD34EF`). Đây là giá trị `APPLE_TEAM_ID`.

### Bước 2. Chốt Bundle ID
- Mặc định của dự án: `com.ngthanhphonglife.vibe`.
- Bundle ID là định danh vĩnh viễn của app, sau khi phát hành không đổi được. Nếu muốn dùng tên khác, vào GitHub repo: **Settings → Secrets and variables → Actions → tab Variables → New repository variable**, tên `BUNDLE_ID`, giá trị là bundle ID bạn chọn.
- (Tùy chọn) Đăng ký sẵn tại https://developer.apple.com/account/resources/identifiers/list → nút **+** → **App IDs** → **App** → nhập Description và Bundle ID (Explicit). Nếu bỏ qua bước này, Xcode có thể tự đăng ký khi build.

### Bước 3. Tạo app trong App Store Connect
- Vào https://appstoreconnect.apple.com → **Apps** → nút **+** → **New App**.
- Platforms: **iOS**. Name: `(Vibe) Camera` (tên trên App Store phải **chưa ai dùng**, nếu bị trùng hãy thêm hậu tố, ví dụ `(Vibe) Camera: Photo Editor`). Primary Language: **Vietnamese**. Bundle ID: chọn đúng bundle ID ở bước 2. SKU: một mã tùy ý, ví dụ `vibe-001`. User Access: Full Access.
- Bấm **Create**. Việc tạo app trước là bắt buộc, nếu không bản build tải lên sẽ bị từ chối.

### Bước 4. Tạo khóa API App Store Connect (để GitHub tự ký và tải lên)
- App Store Connect → **Users and Access** → tab **Integrations** → **App Store Connect API** → **Team Keys** → nút **+**.
- Name: `GitHub Vibe`. Access: chọn **Admin** (quyền thấp hơn có thể không đủ để tạo chứng chỉ ký tự động).
- Bấm **Generate**. Ghi lại:
  - **Key ID** (cột Key ID) → `ASC_KEY_ID`
  - **Issuer ID** (hiện ở đầu trang) → `ASC_ISSUER_ID`
- Bấm **Download API Key** để tải file `AuthKey_XXXX.p8`. **Chỉ tải được một lần**, hãy cất kỹ. Không gửi file này qua email hay chat.

---

## Giai đoạn 2. Cấu hình GitHub

### Bước 5. Đưa mã nguồn lên repo
Repo private `vibe-camera` trên GitHub chứa toàn bộ dự án này (thư mục `src/`, `.github/workflows/ios.yml`, …).

### Bước 6. Thêm Secrets
Trong repo: **Settings → Secrets and variables → Actions → tab Secrets → New repository secret**. Tạo 4 secret:

| Tên | Giá trị |
|---|---|
| `ASC_KEY_ID` | Key ID ở bước 4 |
| `ASC_ISSUER_ID` | Issuer ID ở bước 4 |
| `ASC_KEY_P8` | Mở file `.p8` bằng Notepad, copy **toàn bộ nội dung** (gồm dòng `-----BEGIN PRIVATE KEY-----` và `-----END PRIVATE KEY-----`) rồi dán vào |
| `APPLE_TEAM_ID` | Team ID ở bước 1 |

---

## Giai đoạn 3. Build và thử trên iPhone

### Bước 7. Chạy build
- Repo → tab **Actions** → chọn workflow **iOS TestFlight** → **Run workflow** → **Run workflow**.
- Chờ 10–20 phút. Dấu tích xanh là thành công. Nếu đỏ, mở bước bị lỗi, copy 30 dòng cuối gửi cho mình để sửa (lỗi hay gặp ở lần chạy đầu: sai Team ID, thiếu app trong App Store Connect, khóa API không đủ quyền).

### Bước 8. Cài thử bằng TestFlight
- Sau khi tải lên, Apple xử lý bản build thêm 5–30 phút. Bạn sẽ nhận email "build has completed processing".
- App Store Connect → app Vibe → tab **TestFlight**. Khi bản build hiện, nếu có hỏi **Export Compliance**, chọn **No** (dự án đã khai báo không dùng mã hóa riêng).
- Mục **Internal Testing** → **+** tạo nhóm, thêm Apple ID của bạn.
- Trên iPhone cài app **TestFlight** từ App Store, đăng nhập đúng Apple ID, bấm **Cài đặt** Vibe.
- Thử kỹ: mở ảnh từ thư viện, chụp bằng camera, đổi camera trước/sau, chỉnh màu, thêm chữ, vẽ, **xuất ảnh và lưu vào Ảnh**.

---

## Giai đoạn 4. Làm trang giới thiệu và gửi duyệt

### Bước 9. Chuẩn bị tư liệu
- **Ảnh chụp màn hình** iPhone (tối thiểu 3, tối đa 10). Kích thước hiện Apple nhận: 6,9 inch (1320 × 2868) hoặc 6,5 inch (1284 × 2778). Bạn có thể chụp ngay trên iPhone khi dùng bản TestFlight.
- **Mô tả**, **từ khóa** (tối đa 100 ký tự, cách nhau bằng dấu phẩy), **Văn bản quảng bá** (tùy chọn).
- **URL hỗ trợ** (bắt buộc) và **URL chính sách quyền riêng tư** (bắt buộc). Có thể là một trang đơn giản host miễn phí trên GitHub Pages, Cloudflare Pages hoặc Notion công khai. Nội dung gợi ý: app xử lý ảnh ngay trên thiết bị, không thu thập hay gửi ảnh đi đâu, camera chỉ dùng để chụp ảnh. Nhờ mình soạn giúp là được.
- **Icon 1024 × 1024**: đã có sẵn ở `assets/icon-only.png`.

### Bước 10. Điền thông tin trong App Store Connect
App → **iOS App** → phiên bản **1.0 Prepare for Submission**:
1. Chọn bản build từ TestFlight ở mục **Build** (bấm **+**).
2. Điền mô tả, từ khóa, URL, ảnh chụp màn hình.
3. **Category**: Primary là **Photo & Video**.
4. **Age Rating**: trả lời bảng câu hỏi (app này không có nội dung nhạy cảm, thường ra 4+).
5. **App Privacy**: nếu app không thu thập dữ liệu, chọn **Data Not Collected**.
6. **Pricing and Availability**: bản đầu chọn **Free**, quốc gia chọn Việt Nam (và các nước muốn bán).
7. **App Review Information**: điền email, số điện thoại liên hệ. Ô ghi chú cho người duyệt nên viết: "Ứng dụng chạy hoàn toàn offline. Dùng camera để chụp ảnh áp bộ lọc trực tiếp, chỉnh sửa và lưu ảnh vào thư viện."

### Bước 11. Gửi duyệt
- Bấm **Add for Review** → **Submit to App Review**. Thường 24–48 giờ có kết quả qua email.
- Khi được duyệt, chọn phát hành tự động hoặc thủ công.

### Rủi ro bị từ chối cần biết trước
- **Guideline 4.2 (chức năng tối thiểu):** Apple có thể từ chối app chỉ là "website bọc vỏ". Vibe có camera, chỉnh ảnh phức tạp, chạy offline, nên có cơ sở, nhưng để chắc hơn ở bản 1.1 nên thêm plugin gốc (lưu thẳng vào thư viện Ảnh, chia sẻ, haptic).
- **Lưu ảnh:** bản 1.0 lưu ảnh bằng cách nhấn giữ ảnh kết quả hoặc nút Chia sẻ. Bản 1.1 nên dùng plugin Capacitor Filesystem/Media để lưu thẳng vào Ảnh cho mượt.
- **Tên app trùng:** nếu App Store Connect báo tên đã dùng, đổi Name (không cần đổi Bundle ID).

---

## Giai đoạn 5. Gói trả phí (làm sau khi bản 1.0 lên store)

Bạn muốn 3 gói: 1 tháng, 1 năm, vĩnh viễn.
1. App Store Connect → **Business**: ký **Paid Apps Agreement**, điền thông tin ngân hàng và thuế (cần tài khoản ngân hàng nhận USD/VND và mã số thuế).
2. App → **Monetization → Subscriptions**: tạo nhóm đăng ký có 2 gói (1 tháng, 1 năm). **Monetization → In-App Purchases**: tạo 1 sản phẩm **Non-Consumable** cho gói vĩnh viễn.
3. Dùng **RevenueCat** (SDK cho Capacitor) để quản lý quyền Pro. Trong code đã có sẵn lớp `Plan` (free / month / year / lifetime) để gắn vào.
4. Mua trong app trên iOS **bắt buộc** dùng hệ thống của Apple (phí 15% nếu thuộc Small Business Program, nếu không là 30%). Xem lại điều kiện trên trang Apple trước khi đăng ký.
5. Phải có nút **Khôi phục giao dịch (Restore Purchases)** và mô tả rõ giá, thời hạn, cách hủy đăng ký.

Về thuế khi có doanh thu: xem lại phần mình đã tổng hợp trước đó (ngưỡng miễn thuế cá nhân kinh doanh hiện là 1 tỷ đồng/năm, nhưng hãy xác nhận với cơ quan thuế khi gần chạm ngưỡng).

---

## Cập nhật phiên bản sau này
1. Sửa `src/index.html`, tăng `version` trong `package.json`.
2. Push lên GitHub, chạy lại workflow **iOS TestFlight** (số build tự tăng).
3. App Store Connect → tạo phiên bản mới → chọn build mới → gửi duyệt.
