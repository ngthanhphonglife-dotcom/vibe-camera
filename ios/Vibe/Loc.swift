import SwiftUI

/// Ngôn ngữ giao diện: Tiếng Việt / English, đổi bằng lá cờ.
final class Loc: ObservableObject {
    static let shared = Loc()
    @Published var lang: String {
        didSet { UserDefaults.standard.set(lang, forKey: "vibe.lang") }
    }
    init() { lang = UserDefaults.standard.string(forKey: "vibe.lang") ?? "en" }
}

func tr(_ s: String) -> String {
    guard Loc.shared.lang == "en" else { return s }
    return en[s.lowercased()] ?? s
}

private let en: [String: String] = [
    "lọc": "Filters",
    "chỉnh": "Adjust",
    "nâng cao": "Advanced",
    "phim": "Film",
    "phim 200": "Film 200",
    "phim 800": "Film 800",
    "polaroid": "Polaroid",
    "cắt": "Crop",
    "chữ": "Text",
    "lưu": "Save",
    "chụp ảnh": "Take photo",
    "xem trước bộ lọc phim trực tiếp": "Live film filter preview",
    "chọn từ thư viện": "Choose from library",
    "chỉnh sửa ảnh có sẵn": "Edit an existing photo",
    "chụp · chỉnh · phim": "SHOOT · EDIT · FILM",
    "hẹn giờ": "Timer",
    "tem ngày": "Date stamp",
    "bật tem ngày": "Date stamp on",
    "hãy cho phép camera trong cài đặt → vibe": "Please allow Camera in Settings → Vibe",
    "cường độ": "Intensity",
    "phơi sáng": "Exposure",
    "độ sáng": "Brightness",
    "tương phản": "Contrast",
    "vùng sáng": "Highlights",
    "vùng tối": "Shadows",
    "bão hòa": "Saturation",
    "nhiệt độ màu": "Warmth",
    "sắc thái": "Tint",
    "độ nét": "Sharpness",
    "chi tiết vùng giữa": "Clarity",
    "tỏa sáng": "Glow",
    "phai màu": "Fade",
    "viền tối": "Vignette",
    "hạt phim": "Grain",
    "tự động": "Auto",
    "đặt lại": "Reset",
    "đường cong màu": "COLOR CURVES",
    "vùng giữa": "Midtones",
    "kênh đỏ": "Red channel",
    "kênh lục": "Green channel",
    "kênh lam": "Blue channel",
    "đảo vùng": "Invert area",
    "vị trí ngang": "Horizontal position",
    "vị trí dọc": "Vertical position",
    "kích thước": "Size",
    "độ mờ viền": "Edge softness",
    "phơi sáng trong vùng": "Area exposure",
    "bão hòa trong vùng": "Area saturation",
    "bật vùng tròn": "Radial area on",
    "vùng tròn": "RADIAL AREA",
    "rò sáng": "LIGHT LEAK",
    "cam trái": "Orange left",
    "đỏ phải": "Red right",
    "vàng dưới": "Gold bottom",
    "hai bên": "Both sides",
    "độ mạnh rò sáng": "Leak strength",
    "cam": "Orange",
    "trắng": "White",
    "xanh": "Blue",
    "đen": "Black",
    "vàng": "Gold",
    "trên trái": "Top left",
    "trên phải": "Top right",
    "dưới trái": "Bottom left",
    "dưới phải": "Bottom right",
    "để trống = ngày hôm nay": "Empty = today's date",
    "khung ảnh": "FRAME",
    "không": "None",
    "dải phim": "Film strip",
    "gốc": "Original",
    "trái 90°": "Left 90°",
    "phải 90°": "Right 90°",
    "lật ngang": "Flip",
    "nhập chữ lên ảnh": "Type text on photo",
    "đậm": "BOLD",
    "cỡ chữ": "Text size",
    "ảnh đã sẵn sàng": "Photo ready",
    "đã lưu vào ảnh ✓": "Saved to Photos ✓",
    "lưu vào ảnh": "Save to Photos",
    "chia sẻ": "Share",
    "chưa lưu được. hãy cho phép vibe thêm ảnh trong cài đặt → vibe → ảnh.": "Couldn't save. Allow Vibe to add photos in Settings → Vibe → Photos.",
    "rực rỡ": "Vivid",
    "tươi sáng": "Bright",
    "ấm": "Warm",
    "lạnh": "Cool",
    "cổ điển": "Vintage",
    "đen trắng": "B&W",
    "nâu cổ": "Sepia",
    "phai nhẹ": "Faded",
    "điện ảnh": "Cinema",
    "kịch tính": "Dramatic",
    "đèn đêm": "Neon night",
    "dùng 1 lần": "Disposable",
    "mơ màng": "Dreamy",
    "thu phóng": "Zoom",
    "kéo khung để chọn vùng cắt, chụm hai ngón hoặc dùng thanh thu phóng để zoom": "Drag the frame to choose the crop; pinch or use the Zoom slider",
    "tỉ lệ khung": "ASPECT RATIO",
    "xoay & lật": "ROTATE & FLIP",
    "kiểu chữ": "FONT",
    "hệ thống": "System",
    "có chân": "Serif",
    "bo tròn": "Rounded",
    "máy chữ": "Mono",
    "hẹp": "Narrow",
    "rộng": "Wide",
    "viết tay": "Handwriting",
    "thư pháp": "Script",
    "kéo khung trên ảnh để chọn vùng cắt": "Drag the frame on the photo to choose the crop",
    "giờ vàng": "Golden hour",
    "kem": "Cream",
    "bạc hà": "Mint",
    "mưa": "Rain",
    "bạc": "Silver",
    "tương phản mạnh": "Punchy",
    "lấp lánh": "Sparkle",
    "ròng": "Pure",
    "ảnh dương": "Slide",
    "xử lý chéo": "Cross",
    "ảnh lấy ngay": "Instant",
    "nhẹ nhàng": "Soft",
    "chụp lại": "Retake",
    "chọn máy ảnh": "CHOOSE CAMERA",
    "chỉnh sửa": "Edit",
    "lấy ngay": "Instant",
    "cuộn phim": "Film roll",
    "phim dương": "Slide film",
    "hdr": "HDR",
    "xóa lut": "Delete LUT", "thêm lut": "Add LUT", "file không phải lut .cube hợp lệ": "Not a valid .cube LUT file",
    "lấy nét": "Focus", "tỉ lệ": "Ratio", "biểu đồ": "Histo", "nắng": "Sunny", "nhiều mây": "Cloudy",
    "đèn vàng": "Tungsten", "đèn trắng": "Fluorescent", "sọc vằn": "Zebra", "màn trập": "Shutter", "viền nét": "Peaking", "gần": "Near", "xa": "Far", "cân bằng trắng": "WB",
    "nhạt": "Muted",
    "đêm": "Night",
    "sepia": "Sepia",
    "slide": "Slide",
    "cross": "Cross",
    "noir": "Noir",
]

/// Hai lá cờ ở góc phải trên: chọn ngôn ngữ.
struct FlagToggle: View {
    @ObservedObject var loc = Loc.shared
    var body: some View {
        HStack(spacing: 6) {
            flag("🇻🇳", "vi")
            flag("🇬🇧", "en")
        }
    }
    private func flag(_ e: String, _ code: String) -> some View {
        Button { loc.lang = code } label: {
            Text(e).font(.system(size: 20))
                .frame(width: 38, height: 38)
                .background(loc.lang == code ? Color.gold.opacity(0.25) : Color.black.opacity(0.05), in: Circle())
                .overlay(Circle().stroke(loc.lang == code ? Color.gold : Color.clear, lineWidth: 2))
                .opacity(loc.lang == code ? 1 : 0.55)
        }
    }
}
