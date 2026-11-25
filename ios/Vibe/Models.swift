import SwiftUI
import UIKit

struct Adjustments: Equatable {
    var exposure = 0.0, brightness = 0.0, contrast = 0.0
    var highlights = 0.0, shadows = 0.0
    var saturation = 0.0, warmth = 0.0, tint = 0.0
    var sharpness = 0.0, clarity = 0.0, glow = 0.0
    var fade = 0.0, vignette = 0.0, grain = 0.0, leak = 0.0

    static let byName: [String: WritableKeyPath<Adjustments, Double>] = [
        "exposure": \.exposure, "brightness": \.brightness, "contrast": \.contrast,
        "highlights": \.highlights, "shadows": \.shadows, "saturation": \.saturation,
        "warmth": \.warmth, "tint": \.tint, "sharpness": \.sharpness, "clarity": \.clarity,
        "glow": \.glow, "fade": \.fade, "vignette": \.vignette, "grain": \.grain, "leak": \.leak
    ]

    static func make(_ d: [String: Double]) -> Adjustments {
        var a = Adjustments()
        for (k, v) in d { if let kp = byName[k] { a[keyPath: kp] = v } }
        return a
    }

    func adding(_ o: Adjustments, scale: Double) -> Adjustments {
        var r = self
        for (_, kp) in Adjustments.byName { r[keyPath: kp] += o[keyPath: kp] * scale }
        return r
    }
}

struct Preset: Identifiable, Equatable {
    let id: String
    let name: String
    var d = Adjustments()
    var mono = false
    var sepia = false
    var shadowTone: [Double] = [0, 0, 0]
    var highlightTone: [Double] = [0, 0, 0]
}

func A(_ d: [String: Double]) -> Adjustments { Adjustments.make(d) }

enum Presets {
    static let all: [Preset] = [
        Preset(id: "none", name: "Gốc"),
        Preset(id: "vivid", name: "Rực rỡ", d: A(["contrast": 16, "saturation": 35, "brightness": 3])),
        Preset(id: "bright", name: "Tươi sáng", d: A(["brightness": 10, "exposure": 12, "saturation": 20, "highlights": -12])),
        Preset(id: "warm", name: "Ấm", d: A(["warmth": 38, "saturation": 10, "brightness": 4])),
        Preset(id: "cool", name: "Lạnh", d: A(["warmth": -38, "saturation": 6, "tint": -4])),
        Preset(id: "vintage", name: "Cổ điển", d: A(["contrast": -10, "saturation": -25, "warmth": 26, "fade": 35, "vignette": 28, "grain": 10])),
        Preset(id: "bw", name: "Đen trắng", d: A(["contrast": 16]), mono: true),
        Preset(id: "sepia", name: "Sepia", d: A(["contrast": 8, "fade": 10]), mono: true, sepia: true),
        Preset(id: "fade", name: "Phai nhẹ", d: A(["fade": 45, "contrast": -14, "saturation": -18, "brightness": 5])),
        Preset(id: "cine", name: "Điện ảnh", d: A(["contrast": 20, "saturation": -8, "vignette": 22]), shadowTone: [-10, 12, 20], highlightTone: [24, 8, -14]),
        Preset(id: "film", name: "Phim", d: A(["contrast": 12, "saturation": -8, "warmth": 12, "grain": 16, "fade": 12])),
        Preset(id: "drama", name: "Kịch tính", d: A(["contrast": 42, "saturation": -14, "shadows": -22, "highlights": -10, "vignette": 32])),
        Preset(id: "f200", name: "Phim 200", d: A(["contrast": 10, "saturation": 14, "warmth": 18, "fade": 10, "grain": 13, "highlights": -8]), shadowTone: [6, 4, -8], highlightTone: [14, 8, -6]),
        Preset(id: "f800", name: "Phim 800", d: A(["contrast": 16, "saturation": 6, "warmth": -6, "grain": 26, "fade": 8, "vignette": 14]), shadowTone: [-8, 6, 14], highlightTone: [10, 4, -4]),
        Preset(id: "slide", name: "Slide", d: A(["contrast": 26, "saturation": 48, "brightness": 2, "vignette": 10, "grain": 5])),
        Preset(id: "neon", name: "Đèn đêm", d: A(["contrast": 22, "saturation": 16, "exposure": 8, "glow": 35, "grain": 12, "vignette": 20]), shadowTone: [-14, 4, 24], highlightTone: [26, -6, 16]),
        Preset(id: "polar", name: "Polaroid", d: A(["contrast": -6, "saturation": -10, "warmth": 20, "fade": 34, "vignette": 20, "grain": 8, "glow": 12, "leak": 20])),
        Preset(id: "cross", name: "Cross", d: A(["contrast": 24, "saturation": 10, "grain": 10]), shadowTone: [-6, 16, 22], highlightTone: [30, 14, -22]),
        Preset(id: "noir", name: "Noir", d: A(["contrast": 40, "brightness": -4, "grain": 24, "vignette": 34, "clarity": 25]), mono: true),
        Preset(id: "dispo", name: "Dùng 1 lần", d: A(["contrast": 14, "saturation": 22, "warmth": 14, "grain": 18, "vignette": 30, "leak": 38, "glow": 16])),
        Preset(id: "dream", name: "Mơ màng", d: A(["brightness": 8, "exposure": 8, "fade": 22, "saturation": -6, "glow": 60, "contrast": -8])),
        Preset(id: "hdr", name: "HDR", d: A(["clarity": 60, "saturation": 18, "contrast": 14, "shadows": 30, "highlights": -24])),
        Preset(id: "golden", name: "Giờ vàng", d: A(["warmth": 30, "saturation": 18, "brightness": 4, "highlights": -10, "glow": 18, "vignette": 12]), shadowTone: [6, 2, -10], highlightTone: [18, 10, -8]),
        Preset(id: "cream", name: "Kem", d: A(["warmth": 14, "fade": 26, "saturation": -12, "brightness": 8, "contrast": -10, "glow": 10]), highlightTone: [8, 6, 0]),
        Preset(id: "mint", name: "Bạc hà", d: A(["fade": 22, "saturation": -8, "warmth": -10, "tint": -10, "brightness": 4, "grain": 7]), shadowTone: [-6, 10, 8], highlightTone: [-4, 8, 6]),
        Preset(id: "rain", name: "Mưa", d: A(["saturation": -30, "warmth": -22, "contrast": 12, "fade": 12, "grain": 12, "vignette": 24]), shadowTone: [-8, 2, 14]),
        Preset(id: "silver", name: "Bạc", d: A(["contrast": 22, "saturation": -55, "fade": 14, "clarity": 18, "grain": 11, "vignette": 16]))
    ]
    /// Bộ lọc dành cho Vibe PLUS (bản miễn phí giữ 11 bộ lọc còn lại).
    static let plusIDs: Set<String> = ["sepia", "cine", "drama", "f800", "slide", "neon", "cross", "noir", "dispo", "dream", "hdr", "mint", "rain", "silver"]
    static func isLocked(_ id: String) -> Bool { plusIDs.contains(id) && !PlusStore.isPlusCached }

    /// Bộ lọc có sẵn + bộ màu LUT người dùng nhập.
    static var available: [Preset] {
        let hidden = AppSettings.shared.hiddenPresets
        return (all + LUTStore.shared.names.map { Preset(id: "lut:" + $0, name: $0) })
            .filter { $0.id == "none" || !hidden.contains($0.id) }
    }

    static func find(_ id: String) -> Preset { all.first(where: { $0.id == id }) ?? all[0] }
}

enum FrameStyle: String, CaseIterable, Identifiable {
    case none, white, black, polaroid, film
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Không"
        case .white: return "Trắng"
        case .black: return "Đen"
        case .polaroid: return "Polaroid"
        case .film: return "Dải phim"
        }
    }
}

enum CropAspect: String, CaseIterable, Identifiable {
    case original, square, r45, r34, r169, r916
    var id: String { rawValue }
    var title: String {
        switch self {
        case .original: return "Gốc"
        case .square: return "1:1"
        case .r45: return "4:5"
        case .r34: return "3:4"
        case .r169: return "16:9"
        case .r916: return "9:16"
        }
    }
    var ratio: Double? {
        switch self {
        case .original: return nil
        case .square: return 1
        case .r45: return 4.0 / 5.0
        case .r34: return 3.0 / 4.0
        case .r169: return 16.0 / 9.0
        case .r916: return 9.0 / 16.0
        }
    }
}

struct CurveAdj: Equatable {
    var shadows = 0.0, mids = 0.0, lights = 0.0
    var r = 0.0, g = 0.0, b = 0.0
}

struct RadialAdj: Equatable {
    var on = false
    var x = 0.5, y = 0.5, size = 0.35, feather = 0.6
    var exposure = 0.0, saturation = 0.0
    var invert = false
}

struct TextOverlay: Equatable {
    var text = ""
    var size = 0.07
    var x = 0.5, y = 0.5
    var colorIndex = 0
    var bold = true
    var fontIndex = 0
}

/// Kiểu chữ có sẵn trên iOS (ký tự tiếng Việt thiếu sẽ tự lấy từ font hệ thống).
enum TextFonts {
    static let names = ["Hệ thống", "Có chân", "Bo tròn", "Máy chữ", "Hẹp", "Rộng", "Futura", "Didot", "Viết tay", "Thư pháp", "Typewriter", "Georgia"]
    static func font(_ i: Int, size: CGFloat, bold: Bool) -> UIFont {
        let w: UIFont.Weight = bold ? .bold : .regular
        func design(_ d: UIFontDescriptor.SystemDesign) -> UIFont {
            let base = UIFont.systemFont(ofSize: size, weight: w)
            return base.fontDescriptor.withDesign(d).map { UIFont(descriptor: $0, size: size) } ?? base
        }
        func named(_ reg: String, _ b: String) -> UIFont {
            UIFont(name: bold ? b : reg, size: size) ?? UIFont(name: reg, size: size) ?? UIFont.systemFont(ofSize: size, weight: w)
        }
        switch i {
        case 1: return design(.serif)
        case 2: return design(.rounded)
        case 3: return design(.monospaced)
        case 4: return UIFont.systemFont(ofSize: size, weight: w, width: .condensed)
        case 5: return UIFont.systemFont(ofSize: size, weight: w, width: .expanded)
        case 6: return named("Futura-Medium", "Futura-Bold")
        case 7: return named("Didot", "Didot-Bold")
        case 8: return named("Noteworthy-Light", "Noteworthy-Bold")
        case 9: return named("SnellRoundhand", "SnellRoundhand-Bold")
        case 10: return named("AmericanTypewriter", "AmericanTypewriter-Bold")
        case 11: return named("Georgia", "Georgia-Bold")
        default: return UIFont.systemFont(ofSize: size, weight: w)
        }
    }
}

struct EditState: Equatable {
    var presetID = "none"
    var presetAmount = 1.0
    var adj = Adjustments()
    var curve = CurveAdj()
    var radial = RadialAdj()
    var leakStyle = 0
    var stampOn = false
    var stampPos = 3
    var stampColor = 0
    var stampText = ""
    var frame: FrameStyle = .none
    var rotation = 0
    var flipH = false
    var aspect: CropAspect = .original
    var cropX = 0.5
    var cropY = 0.5
    var auto = false
    var text = TextOverlay()
}

extension Color {
    static let gold = Color(red: 0.74, green: 0.56, blue: 0.10)
    static let goldLight = Color(red: 0.96, green: 0.85, blue: 0.50)
    static let ink = Color(red: 0.08, green: 0.08, blue: 0.09)
    static let paper = Color(red: 0.95, green: 0.95, blue: 0.97)
}

extension UIImage {
    func prepared(maxSide: CGFloat, mirrored: Bool = false) -> UIImage {
        let s = size
        let k = min(1, maxSide / max(s.width, s.height))
        let target = CGSize(width: (s.width * k).rounded(), height: (s.height * k).rounded())
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: target, format: fmt).image { ctx in
            if mirrored {
                ctx.cgContext.translateBy(x: target.width, y: 0)
                ctx.cgContext.scaleBy(x: -1, y: 1)
            }
            self.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
