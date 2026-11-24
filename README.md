# (Vibe) Camera

App chụp và chỉnh sửa ảnh chạy hoàn toàn trên thiết bị (không gửi ảnh lên server). Một mã nguồn dùng cho PC, điện thoại (PWA) và iOS (Capacitor).

## Tính năng v1.0.0
- Mở ảnh từ máy, kéo thả, dán, hoặc chụp bằng camera trực tiếp (có bộ lọc xem trước, đổi camera trước/sau)
- Cắt theo tỉ lệ, xoay, lật
- Chỉnh màu: phơi sáng, độ sáng, tương phản, vùng sáng/tối, bão hòa, nhiệt độ màu, sắc thái, độ nét, phai màu, viền tối, hạt phim, tự động cải thiện
- 12 bộ lọc có chỉnh cường độ
- Thêm chữ (font, màu, nền, đổ bóng), vẽ bằng cọ, tẩy nét
- Hoàn tác / làm lại, lịch sử chỉnh sửa, ghi chú, giữ nút mắt để xem ảnh gốc
- Xuất PNG / JPG / WebP, chọn kích thước và chất lượng
- Lớp `Plan` (free / tháng / năm / vĩnh viễn) đã chuẩn bị cho bản thu phí

## Cấu trúc
- `src/index.html`: toàn bộ app trong **một file HTML**, mở trực tiếp bằng trình duyệt, chạy offline
- `build.mjs`: tạo `www/` (đóng gói iOS) và `dist-web/` (host online, cài như app từ trình duyệt)
- `.github/workflows/ios.yml`: build iOS trên macOS đám mây và tải lên TestFlight
- `docs/HUONG-DAN-APPSTORE.md`: hướng dẫn từng bước đưa lên App Store

## Chạy thử
Mở `src/index.html` bằng Chrome/Safari. Muốn thử bản web/PWA: `node build.mjs` rồi host thư mục `dist-web/` (Cloudflare Pages, Netlify...).

## Đưa lên App Store
Xem `docs/HUONG-DAN-APPSTORE.md`.

## Bản 1.1.0
- Chỉnh sâu: đường cong màu (sáng/đỏ/lục/lam), chỉnh theo vùng tròn, chi tiết vùng giữa, tỏa sáng.
- Cảm giác máy phim: 10 bộ lọc phim mới, rò sáng, tem ngày, khung (trắng, đen, Polaroid, dải phim).
- Camera: lưới, hẹn giờ 3s/10s, tem ngày.
- Logo mới (máy ảnh, trắng đen xám, điểm nhấn vàng kim).
