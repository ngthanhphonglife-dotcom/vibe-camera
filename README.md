# (Vibe) Camera

App iOS gốc (SwiftUI) chụp và chỉnh sửa ảnh, xử lý hoàn toàn trên máy (Core Image), giao diện sáng.

## Tính năng v2.0.0
- Camera trực tiếp có bộ lọc xem trước, lưới, hẹn giờ 3/10 giây, tem ngày, flash, đổi camera
- 22 bộ lọc (mã phim F200, F800, Dispo...) chỉnh cường độ
- Chỉnh màu, đường cong, vùng tròn chọn lọc, rò sáng, hạt phim, khung (trắng/đen/Polaroid/dải phim)
- Cắt, xoay, lật, thêm chữ, hoàn tác/làm lại, giữ để xem ảnh gốc
- Lưu vào thư viện Ảnh hoặc chia sẻ

## Cấu trúc
- `ios/project.yml`: cấu hình XcodeGen (tạo dự án Xcode trên máy build)
- `ios/Vibe/`: mã nguồn Swift
- `.github/workflows/ios-check.yml`: kiểm tra build + chụp màn hình simulator
- `.github/workflows/ios.yml`: tự build và tải lên TestFlight khi đẩy code vào `ios/` (cần 4 secret Apple)
- `docs/HUONG-DAN-APPSTORE.md`: hướng dẫn đưa lên App Store

Phiên bản lấy từ file `VERSION`; số build = số lần chạy workflow.
