import SwiftUI

// MARK: - Bộ đồ nghề: Thân máy + Ống kính + Phim

enum BodyShape { case range, half, compact, slr, tlr, instant, box, snap }

struct CamBody: Identifiable, Equatable {
    let id: String
    let name: String
    let note: (String, String)
    let shape: BodyShape
    var d = Adjustments()
    var frame: FrameStyle = .none
    var square = false
    var leakStyle = 0
    var forceStamp = false
    var plus = false
    static func == (a: CamBody, b: CamBody) -> Bool { a.id == b.id }
}

struct LensKit: Identifiable, Equatable {
    let id: String
    let name: String
    let note: (String, String)
    let length: CGFloat   // độ dài ống kính khi vẽ (0.4 ... 1.2)
    let girth: CGFloat    // độ to (0.7 ... 1.1)
    var d = Adjustments()
    var plus = false
    static func == (a: LensKit, b: LensKit) -> Bool { a.id == b.id }
}

enum FilmGroup: CaseIterable {
    case color, slide, mono, cine, special, mine
    var title: String {
        switch self {
        case .color: return L("Phim màu", "Color")
        case .slide: return L("Phim dương", "Slide")
        case .mono: return L("Đen trắng", "Black & white")
        case .cine: return L("Điện ảnh", "Cinema")
        case .special: return L("Đặc biệt", "Special")
        case .mine: return L("Của bạn (LUT)", "Your LUTs")
        }
    }
}

struct FilmStock: Identifiable, Equatable {
    let preset: Preset
    let iso: Int
    let group: FilmGroup
    let band: Color
    var plus = true
    var id: String { preset.id }
    var name: String { preset.name }
    static func == (a: FilmStock, b: FilmStock) -> Bool { a.id == b.id }
}

private func iso(_ v: Int) -> Double {
    switch v {
    case ..<100: return 4
    case ..<200: return 8
    case ..<400: return 12
    case ..<800: return 18
    case ..<1600: return 26
    case ..<3200: return 34
    default: return 44
    }
}

private func F(_ id: String, _ name: String, _ isoV: Int, _ g: FilmGroup, _ band: Color, _ d: [String: Double],
               mono: Bool = false, sepia: Bool = false, s: [Double] = [0, 0, 0], h: [Double] = [0, 0, 0], free: Bool = false) -> FilmStock {
    var dd = d
    dd["grain"] = (dd["grain"] ?? 0) + iso(isoV)
    return FilmStock(preset: Preset(id: "fs:" + id, name: name, d: A(dd), mono: mono, sepia: sepia, shadowTone: s, highlightTone: h),
                     iso: isoV, group: g, band: band, plus: !free)
}

private func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }

enum Kit {
    // 8 thân máy (tên chung, không mô phỏng thương hiệu nào)
    static let bodies: [CamBody] = [
        CamBody(id: "range", name: "Classic R", note: ("Máy ngắm trực tiếp, trong trẻo", "Rangefinder, clean"), shape: .range,
                d: A(["vignette": 6, "contrast": 3])),
        CamBody(id: "half", name: "Half 35", note: ("Nửa khung, hạt mịn", "Half frame, fine grain"), shape: .half,
                d: A(["grain": 6, "vignette": 10, "fade": 4])),
        CamBody(id: "compact", name: "Pocket", note: ("Máy du lịch, đèn flash gắt", "Point & shoot, hard flash"), shape: .compact,
                d: A(["contrast": 8, "vignette": 14, "saturation": 4]), forceStamp: false),
        CamBody(id: "slr", name: "SLR One", note: ("Máy cơ, sắc nét", "Manual SLR, crisp"), shape: .slr,
                d: A(["clarity": 10, "sharpness": 10]), plus: true),
        CamBody(id: "tlr", name: "Twin 6x6", note: ("Hai ống kính, khung vuông", "Twin lens, square"), shape: .tlr,
                d: A(["vignette": 16, "clarity": -6, "fade": 6]), square: true, plus: true),
        CamBody(id: "instant", name: "Instant", note: ("Ảnh lấy liền, viền trắng", "Instant print, white border"), shape: .instant,
                d: A(["fade": 14, "warmth": 6, "contrast": -6, "glow": 8]), frame: .polaroid, plus: true),
        CamBody(id: "box", name: "Box 120", note: ("Hộp gỗ cổ, mềm và tối góc", "Old box camera, soft corners"), shape: .box,
                d: A(["vignette": 34, "clarity": -16, "fade": 8]), square: true, plus: true),
        CamBody(id: "snap", name: "Snap 27", note: ("Máy dùng một lần, rò sáng", "Disposable, light leaks"), shape: .snap,
                d: A(["leak": 32, "vignette": 22, "glow": 10, "grain": 10]), leakStyle: 2, forceStamp: true, plus: true),
    ]

    // 10 ống kính
    static let lenses: [LensKit] = [
        LensKit(id: "35", name: "35mm f2", note: ("Tiêu chuẩn, tự nhiên", "Everyday, natural"), length: 0.62, girth: 0.86),
        LensKit(id: "28", name: "28mm f2.8", note: ("Góc rộng, tối góc nhẹ", "Wide, light vignette"), length: 0.5, girth: 0.82,
                d: A(["vignette": 10, "clarity": 4])),
        LensKit(id: "50", name: "50mm f1.4", note: ("Mềm, có quầng sáng", "Soft with glow"), length: 0.7, girth: 0.96,
                d: A(["glow": 12, "clarity": -6])),
        LensKit(id: "40", name: "40mm Pancake", note: ("Mỏng, tương phản cao", "Slim, punchy"), length: 0.32, girth: 0.86,
                d: A(["contrast": 6, "sharpness": 8])),
        LensKit(id: "24", name: "24mm f2.8", note: ("Rất rộng, tối góc", "Very wide, vignette"), length: 0.55, girth: 0.92,
                d: A(["vignette": 18, "sharpness": 10]), plus: true),
        LensKit(id: "85", name: "85mm f1.8", note: ("Chân dung, da mịn", "Portrait, smooth skin"), length: 0.9, girth: 0.98,
                d: A(["clarity": -12, "glow": 8, "warmth": 3]), plus: true),
        LensKit(id: "135", name: "135mm f2.8", note: ("Tele, phẳng và êm", "Tele, flat and calm"), length: 1.15, girth: 0.9,
                d: A(["contrast": -4, "fade": 6, "clarity": -4]), plus: true),
        LensKit(id: "fish", name: "Fisheye 8mm", note: ("Mắt cá, tối góc mạnh", "Fisheye, heavy vignette"), length: 0.42, girth: 1.1,
                d: A(["vignette": 46, "saturation": 6]), plus: true),
        LensKit(id: "soft", name: "Soft 100mm", note: ("Mơ màng, nhòe sáng", "Dreamy, blooming"), length: 0.95, girth: 1.0,
                d: A(["glow": 36, "clarity": -26, "contrast": -6]), plus: true),
        LensKit(id: "58", name: "Vintage 58mm", note: ("Ống kính cũ, ấm và mềm", "Old glass, warm and soft"), length: 0.66, girth: 0.88,
                d: A(["vignette": 22, "glow": 14, "contrast": -6, "fade": 8, "warmth": 5]), plus: true),
    ]

    // 40 loại phim (tên chung)
    static let films: [FilmStock] = [
        // Phim màu
        F("day100", "Daylight 100", 100, .color, rgb(232, 178, 40), ["contrast": 8, "saturation": 12, "warmth": 8], s: [4, 2, -6], h: [8, 6, -4], free: true),
        F("day200", "Daylight 200", 200, .color, rgb(230, 140, 40), ["contrast": 10, "saturation": 14, "warmth": 16, "fade": 8, "highlights": -8], s: [6, 4, -8], h: [14, 8, -6], free: true),
        F("day400", "Daylight 400", 400, .color, rgb(214, 70, 50), ["contrast": 12, "saturation": 10, "warmth": 10, "fade": 6], s: [2, 4, -2], h: [10, 6, -4], free: true),
        F("honey", "Honey 200", 200, .color, rgb(220, 160, 60), ["warmth": 30, "saturation": 16, "highlights": -10, "glow": 10], s: [8, 2, -10], h: [18, 10, -8], free: true),
        F("peach", "Peach 160", 160, .color, rgb(240, 160, 140), ["warmth": 12, "tint": 6, "fade": 18, "saturation": -6, "brightness": 6], h: [10, 4, 2], free: true),
        F("port", "Portrait 400", 400, .color, rgb(200, 120, 90), ["contrast": -6, "saturation": -4, "warmth": 10, "fade": 10, "brightness": 4], s: [4, 2, 0], h: [8, 4, 0], free: true),
        F("street", "Street 400", 400, .color, rgb(60, 110, 170), ["contrast": 16, "saturation": -6, "warmth": -4, "clarity": 8], s: [-6, 4, 10], h: [8, 4, -4]),
        F("str800", "Street 800", 800, .color, rgb(40, 70, 130), ["contrast": 18, "saturation": 4, "warmth": -8, "fade": 6], s: [-8, 6, 14], h: [10, 4, -4]),
        F("night8", "Night 800", 800, .color, rgb(70, 50, 140), ["contrast": 18, "exposure": 6, "glow": 22, "saturation": 10], s: [-12, 2, 20], h: [22, -4, 12]),
        F("night16", "Night 1600", 1600, .color, rgb(30, 30, 90), ["contrast": 22, "exposure": 10, "glow": 28, "fade": 6], s: [-14, 4, 24], h: [26, -6, 16]),
        F("pastel", "Pastel 200", 200, .color, rgb(170, 200, 220), ["fade": 30, "saturation": -14, "brightness": 10, "contrast": -12], s: [0, 6, 10], h: [8, 6, 8]),
        F("sunset", "Sunset 400", 400, .color, rgb(240, 110, 60), ["warmth": 34, "saturation": 20, "contrast": 10, "vignette": 10], s: [10, 0, -12], h: [24, 8, -10]),
        F("green", "Green 400", 400, .color, rgb(80, 150, 90), ["contrast": 10, "saturation": 6, "tint": -14, "fade": 10], s: [-4, 10, 4], h: [4, 8, -2]),
        F("cream", "Cream 100", 100, .color, rgb(236, 220, 180), ["warmth": 14, "fade": 24, "saturation": -10, "brightness": 8, "contrast": -8], h: [8, 6, 0]),
        // Phim dương
        F("chr50", "Chrome 50", 50, .slide, rgb(200, 40, 40), ["contrast": 26, "saturation": 44, "brightness": 2, "vignette": 10], free: true),
        F("chr100", "Chrome 100", 100, .slide, rgb(40, 120, 200), ["contrast": 22, "saturation": 30, "warmth": -6], s: [-4, 0, 8], h: [4, 2, -2], free: true),
        F("velvet", "Velvet 50", 50, .slide, rgb(150, 30, 60), ["contrast": 30, "saturation": 56, "shadows": -10]),
        F("sky", "Sky 64", 64, .slide, rgb(90, 170, 230), ["contrast": 18, "saturation": 24, "warmth": -14, "highlights": -10], s: [-6, 2, 12]),
        F("reef", "Reef 100", 100, .slide, rgb(0, 150, 160), ["contrast": 20, "saturation": 30, "tint": -8], s: [-8, 8, 10], h: [2, 6, 2]),
        F("crisp", "Crisp 200", 200, .slide, rgb(250, 200, 0), ["contrast": 24, "saturation": 18, "clarity": 14, "sharpness": 10]),
        // Đen trắng
        F("mono100", "Mono 100", 100, .mono, rgb(40, 40, 40), ["contrast": 14], mono: true, free: true),
        F("mono400", "Mono 400", 400, .mono, rgb(20, 20, 20), ["contrast": 22, "clarity": 8], mono: true, free: true),
        F("grit", "Grit 1600", 1600, .mono, rgb(70, 70, 70), ["contrast": 34, "clarity": 16, "vignette": 18], mono: true),
        F("silverbw", "Silver 50", 50, .mono, rgb(170, 170, 175), ["contrast": 10, "fade": 10, "brightness": 4], mono: true),
        F("ink", "Ink 3200", 3200, .mono, rgb(0, 0, 0), ["contrast": 44, "brightness": -6, "vignette": 30, "clarity": 20], mono: true),
        F("pan", "Pan 125", 125, .mono, rgb(110, 110, 110), ["contrast": 18, "highlights": -10, "shadows": 6], mono: true),
        F("softbw", "Soft BW 400", 400, .mono, rgb(140, 140, 140), ["contrast": -4, "fade": 20, "glow": 14], mono: true),
        F("sep", "Sepia 100", 100, .mono, rgb(150, 100, 60), ["contrast": 8, "fade": 12], mono: true, sepia: true),
        // Điện ảnh
        F("c50d", "Cine 50D", 50, .cine, rgb(210, 170, 90), ["contrast": 14, "saturation": -4, "vignette": 14], s: [-6, 6, 12], h: [16, 8, -8], free: true),
        F("c250d", "Cine 250D", 250, .cine, rgb(190, 140, 70), ["contrast": 18, "saturation": -8, "vignette": 18, "fade": 6], s: [-8, 10, 16], h: [20, 8, -12]),
        F("c500t", "Cine 500T", 500, .cine, rgb(60, 90, 160), ["contrast": 16, "warmth": -16, "glow": 16, "vignette": 16], s: [-10, 4, 22], h: [18, 2, 6]),
        F("teal", "Teal 500", 500, .cine, rgb(0, 128, 128), ["contrast": 22, "saturation": -6, "vignette": 20], s: [-12, 14, 22], h: [26, 10, -16]),
        F("noir8", "Noir 800T", 800, .cine, rgb(90, 20, 30), ["contrast": 30, "saturation": -30, "vignette": 30, "shadows": -14], s: [-6, 0, 10], h: [12, 4, -6]),
        F("bleach", "Bleach 200", 200, .cine, rgb(160, 160, 150), ["contrast": 36, "saturation": -40, "clarity": 18]),
        // Đặc biệt
        F("cross", "Cross 200", 200, .special, rgb(230, 220, 40), ["contrast": 24, "saturation": 12], s: [-6, 16, 22], h: [30, 14, -22], free: true),
        F("expired", "Expired 400", 400, .special, rgb(170, 120, 150), ["fade": 30, "saturation": -16, "tint": 10, "warmth": 10, "contrast": -6], s: [8, -2, 10], h: [10, 8, -10]),
        F("redscale", "Redscale 100", 100, .special, rgb(200, 40, 0), ["warmth": 60, "saturation": 10, "contrast": 14, "tint": 8], s: [20, 0, -20], h: [30, 10, -24]),
        F("infra", "Infra 400", 400, .special, rgb(230, 80, 140), ["tint": 30, "saturation": 18, "contrast": 12], s: [10, -10, 14], h: [20, -6, 10]),
        F("lomo", "Lomo 100", 100, .special, rgb(250, 120, 0), ["contrast": 28, "saturation": 34, "vignette": 40]),
        F("duo", "Duo 200", 200, .special, rgb(120, 210, 180), ["fade": 18, "saturation": -10, "contrast": 6], s: [-10, 12, 10], h: [22, 10, 4]),
    ]

    /// Phim có sẵn + LUT người dùng (mỗi LUT là một "cuộn phim").
    static var allFilms: [FilmStock] {
        films + LUTStore.shared.names.map {
            FilmStock(preset: Preset(id: "lut:" + $0, name: $0), iso: 100, group: .mine, band: Color.gold, plus: false)
        }
    }

    static func preset(_ id: String) -> Preset? { films.first(where: { $0.id == id })?.preset }
    static func body(_ id: String) -> CamBody { bodies.first(where: { $0.id == id }) ?? bodies[0] }
    static func lens(_ id: String) -> LensKit { lenses.first(where: { $0.id == id }) ?? lenses[0] }
    static func film(_ id: String) -> FilmStock { allFilms.first(where: { $0.id == id }) ?? films[1] }

    static func code(_ b: CamBody, _ l: LensKit, _ f: FilmStock) -> String { "kit:\(b.id)|\(l.id)|\(f.id)" }

    static func decode(_ code: String) -> (CamBody, LensKit, FilmStock)? {
        guard code.hasPrefix("kit:") else { return nil }
        let p = code.dropFirst(4).split(separator: "|", maxSplits: 2).map(String.init)
        guard p.count == 3 else { return nil }
        return (body(p[0]), lens(p[1]), film(p[2]))
    }

    static func isLocked(_ b: CamBody, _ l: LensKit, _ f: FilmStock) -> Bool {
        !PlusStore.isPlusCached && (b.plus || l.plus || f.plus)
    }

    static func title(_ code: String) -> String {
        guard let (b, l, f) = decode(code) else { return "" }
        return "\(b.name) · \(l.name) · \(f.name)"
    }

    /// Dựng trạng thái chỉnh ảnh từ bộ đồ nghề.
    static func apply(_ b: CamBody, _ l: LensKit, _ f: FilmStock, to s: inout EditState, userStamp: Bool) {
        s.presetID = f.id
        s.presetAmount = 1
        s.adj = b.d.adding(l.d, scale: 1)
        s.frame = b.frame
        s.leakStyle = b.leakStyle
        s.stampOn = b.forceStamp || userStamp
    }

    static func state(_ b: CamBody, _ l: LensKit, _ f: FilmStock) -> EditState {
        var s = EditState()
        apply(b, l, f, to: &s, userStamp: false)
        return s
    }
}

extension EditState {
    /// Nếu mã preset là một bộ đồ nghề ("kit:..."), dựng trạng thái tương ứng.
    @discardableResult
    mutating func applyKit(_ code: String, userStamp: Bool) -> Bool {
        guard let (b, l, f) = Kit.decode(code) else { return false }
        Kit.apply(b, l, f, to: &self, userStamp: userStamp)
        return true
    }
}

/// Lựa chọn hiện tại + bộ đếm cuộn phim (36 kiểu mỗi cuộn).
final class KitStore: ObservableObject {
    static let shared = KitStore()
    private let d = UserDefaults.standard
    static let rollSize = 36

    @Published var bodyID: String { didSet { d.set(bodyID, forKey: "kit.body") } }
    @Published var lensID: String { didSet { d.set(lensID, forKey: "kit.lens") } }
    @Published var filmID: String { didSet { d.set(filmID, forKey: "kit.film") } }
    @Published var left: Int = KitStore.rollSize
    @Published var rolls: Int = 0

    private init() {
        bodyID = d.string(forKey: "kit.body") ?? "range"
        lensID = d.string(forKey: "kit.lens") ?? "35"
        filmID = d.string(forKey: "kit.film") ?? "fs:day200"
        left = d.object(forKey: "kit.left") as? Int ?? KitStore.rollSize
        rolls = d.integer(forKey: "kit.rolls")
    }

    var body: CamBody { Kit.body(bodyID) }
    var lens: LensKit { Kit.lens(lensID) }
    var film: FilmStock { Kit.film(filmID) }
    var code: String { Kit.code(body, lens, film) }
    var locked: Bool { Kit.isLocked(body, lens, film) }
    var state: EditState { Kit.state(body, lens, film) }

    /// Trừ một kiểu; hết cuộn thì tự lắp cuộn mới. Trả về true nếu vừa lắp cuộn mới.
    @discardableResult
    func shot() -> Bool {
        left -= 1
        var fresh = false
        if left <= 0 { left = KitStore.rollSize; rolls += 1; fresh = true }
        d.set(left, forKey: "kit.left")
        d.set(rolls, forKey: "kit.rolls")
        return fresh
    }

    /// Đổi phim = lắp cuộn mới.
    func loadFilm(_ id: String) {
        guard id != filmID else { return }
        filmID = id
        left = KitStore.rollSize
        d.set(left, forKey: "kit.left")
    }
}

// MARK: - Hình vẽ đồ nghề (tự vẽ, phong cách Vibe)

struct BodyIcon: View {
    let shape: BodyShape
    var on = false
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let ink = GraphicsContext.Shading.color(Color(white: 0.12))
            let silver = GraphicsContext.Shading.linearGradient(Gradient(colors: [Color(white: 0.96), Color(white: 0.74)]),
                                                                startPoint: .zero, endPoint: CGPoint(x: 0, y: h))
            let gold = GraphicsContext.Shading.color(on ? Color.gold : Color(white: 0.55))
            func rr(_ r: CGRect, _ c: CGFloat) -> Path { Path(roundedRect: r, cornerRadius: c) }
            func lens(_ c: CGPoint, _ r: CGFloat) {
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: ink)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r * 0.82, y: c.y - r * 0.82, width: r * 1.64, height: r * 1.64)), with: gold, lineWidth: max(1, r * 0.1))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.45, y: c.y - r * 0.45, width: r * 0.9, height: r * 0.9)), with: .color(Color(red: 0.16, green: 0.2, blue: 0.3)))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.3, y: c.y - r * 0.35, width: r * 0.22, height: r * 0.22)), with: .color(.white.opacity(0.7)))
            }
            switch shape {
            case .range, .half:
                let bw = shape == .half ? w * 0.72 : w * 0.9
                let b = CGRect(x: (w - bw) / 2, y: h * 0.28, width: bw, height: h * 0.5)
                ctx.fill(rr(b, h * 0.06), with: silver)
                ctx.fill(Path(CGRect(x: b.minX, y: b.minY + b.height * 0.34, width: b.width, height: b.height * 0.5)), with: ink)
                ctx.fill(rr(CGRect(x: b.minX + b.width * 0.1, y: b.minY + b.height * 0.08, width: b.width * 0.2, height: b.height * 0.18), 2), with: ink)
                ctx.fill(rr(CGRect(x: b.maxX - b.width * 0.26, y: h * 0.2, width: b.width * 0.14, height: h * 0.08), 2), with: gold)
                lens(CGPoint(x: b.midX, y: b.midY + b.height * 0.08), b.height * 0.36)
            case .compact:
                let b = CGRect(x: w * 0.08, y: h * 0.28, width: w * 0.84, height: h * 0.48)
                ctx.fill(rr(b, h * 0.16), with: .color(Color(white: 0.18)))
                ctx.fill(rr(CGRect(x: b.minX + b.width * 0.08, y: b.minY + b.height * 0.14, width: b.width * 0.26, height: b.height * 0.2), 3), with: .color(.white.opacity(0.85)))
                ctx.fill(Path(CGRect(x: b.maxX - b.width * 0.3, y: b.minY - h * 0.05, width: b.width * 0.18, height: h * 0.06)), with: gold)
                lens(CGPoint(x: b.midX + b.width * 0.12, y: b.midY + b.height * 0.06), b.height * 0.32)
            case .slr:
                let b = CGRect(x: w * 0.08, y: h * 0.34, width: w * 0.84, height: h * 0.44)
                var p = Path()
                p.move(to: CGPoint(x: w * 0.36, y: b.minY)); p.addLine(to: CGPoint(x: w * 0.42, y: h * 0.16))
                p.addLine(to: CGPoint(x: w * 0.58, y: h * 0.16)); p.addLine(to: CGPoint(x: w * 0.64, y: b.minY)); p.closeSubpath()
                ctx.fill(p, with: silver)
                ctx.fill(rr(b, h * 0.06), with: silver)
                ctx.fill(Path(CGRect(x: b.minX, y: b.minY + b.height * 0.28, width: b.width, height: b.height * 0.56)), with: ink)
                ctx.fill(rr(CGRect(x: b.minX + 4, y: h * 0.27, width: b.width * 0.14, height: h * 0.07), 2), with: gold)
                lens(CGPoint(x: b.midX, y: b.midY + b.height * 0.06), b.height * 0.42)
            case .tlr:
                let b = CGRect(x: w * 0.26, y: h * 0.08, width: w * 0.48, height: h * 0.84)
                ctx.fill(rr(b, 5), with: ink)
                ctx.fill(rr(CGRect(x: b.minX - 2, y: b.minY, width: b.width + 4, height: b.height * 0.12), 3), with: silver)
                lens(CGPoint(x: b.midX, y: b.minY + b.height * 0.36), b.width * 0.28)
                lens(CGPoint(x: b.midX, y: b.minY + b.height * 0.7), b.width * 0.3)
            case .instant:
                let b = CGRect(x: w * 0.14, y: h * 0.14, width: w * 0.72, height: h * 0.72)
                ctx.fill(rr(b, h * 0.1), with: .color(Color(white: 0.95)))
                ctx.stroke(rr(b, h * 0.1), with: .color(.black.opacity(0.15)), lineWidth: 1)
                ctx.fill(Path(CGRect(x: b.minX, y: b.minY + b.height * 0.58, width: b.width, height: b.height * 0.1)), with: gold)
                ctx.fill(rr(CGRect(x: b.minX + b.width * 0.1, y: b.minY + b.height * 0.1, width: b.width * 0.22, height: b.height * 0.14), 2), with: ink)
                lens(CGPoint(x: b.midX, y: b.minY + b.height * 0.38), b.height * 0.22)
                ctx.fill(Path(CGRect(x: b.minX + b.width * 0.2, y: b.maxY - b.height * 0.14, width: b.width * 0.6, height: 2)), with: ink)
            case .box:
                let b = CGRect(x: w * 0.18, y: h * 0.16, width: w * 0.64, height: h * 0.68)
                ctx.fill(rr(b, 3), with: .color(Color(red: 0.42, green: 0.3, blue: 0.2)))
                for i in 1..<5 {
                    let y = b.minY + b.height * CGFloat(i) / 5
                    ctx.stroke(Path { $0.move(to: CGPoint(x: b.minX, y: y)); $0.addLine(to: CGPoint(x: b.maxX, y: y)) },
                               with: .color(.black.opacity(0.18)), lineWidth: 1)
                }
                ctx.fill(Path(CGRect(x: b.midX - 6, y: b.minY - 4, width: 12, height: 5)), with: gold)
                lens(CGPoint(x: b.midX, y: b.midY + 2), b.width * 0.2)
            case .snap:
                let b = CGRect(x: w * 0.1, y: h * 0.26, width: w * 0.8, height: h * 0.5)
                ctx.fill(rr(b, 4), with: .color(Color(white: 0.16)))
                ctx.fill(Path(CGRect(x: b.minX, y: b.minY + b.height * 0.55, width: b.width, height: b.height * 0.28)), with: gold)
                ctx.fill(rr(CGRect(x: b.minX + b.width * 0.08, y: b.minY + b.height * 0.12, width: b.width * 0.24, height: b.height * 0.22), 2), with: .color(.white.opacity(0.9)))
                ctx.fill(rr(CGRect(x: b.maxX - b.width * 0.28, y: b.minY + b.height * 0.12, width: b.width * 0.18, height: b.height * 0.18), 2), with: .color(Color(white: 0.5)))
                lens(CGPoint(x: b.midX, y: b.midY - b.height * 0.04), b.height * 0.26)
            }
        }
    }
}

struct LensIcon: View {
    let lens: LensKit
    var on = false
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let len = w * 0.25 + w * 0.6 * min(1.2, lens.length) / 1.2
            let dia = h * 0.62 * lens.girth
            let x0 = (w - len) / 2, y0 = (h - dia) / 2
            let body = CGRect(x: x0 + dia * 0.12, y: y0, width: len - dia * 0.12, height: dia)
            ctx.fill(Path(roundedRect: body, cornerRadius: 3), with: .linearGradient(
                Gradient(colors: [Color(white: 0.3), Color(white: 0.08), Color(white: 0.22)]),
                startPoint: CGPoint(x: 0, y: body.minY), endPoint: CGPoint(x: 0, y: body.maxY)))
            // vòng xoay lấy nét
            let n = max(4, Int(len / 5))
            for i in 0..<n {
                let x = body.minX + body.width * (0.3 + 0.4 * CGFloat(i) / CGFloat(n))
                ctx.stroke(Path { $0.move(to: CGPoint(x: x, y: body.minY + 2)); $0.addLine(to: CGPoint(x: x, y: body.maxY - 2)) },
                           with: .color(.white.opacity(0.16)), lineWidth: 1)
            }
            ctx.fill(Path(CGRect(x: body.maxX - body.width * 0.12, y: body.minY, width: 2.5, height: body.height)),
                     with: .color(on ? Color.gold : Color(white: 0.6)))
            // mặt kính
            let glass = CGRect(x: body.maxX - dia * 0.18, y: y0 - dia * 0.02, width: dia * 0.36, height: dia * 1.04)
            ctx.fill(Path(ellipseIn: glass), with: .color(Color(white: 0.1)))
            ctx.fill(Path(ellipseIn: glass.insetBy(dx: glass.width * 0.2, dy: glass.height * 0.16)),
                     with: .linearGradient(Gradient(colors: [Color(red: 0.35, green: 0.42, blue: 0.6), Color(red: 0.1, green: 0.1, blue: 0.18)]),
                                           startPoint: CGPoint(x: glass.minX, y: glass.minY), endPoint: CGPoint(x: glass.maxX, y: glass.maxY)))
            // ngàm
            ctx.fill(Path(roundedRect: CGRect(x: x0, y: y0 + dia * 0.1, width: dia * 0.16, height: dia * 0.8), cornerRadius: 2),
                     with: .color(Color(white: 0.75)))
        }
    }
}

struct FilmIcon: View {
    let film: FilmStock
    var on = false
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let cw = min(w * 0.5, h * 0.5), ch = h * 0.74
            let x0 = (w - cw) / 2 - w * 0.06, y0 = (h - ch) / 2
            // dải phim thò ra
            ctx.fill(Path(roundedRect: CGRect(x: x0 + cw - 2, y: y0 + ch * 0.3, width: w * 0.22, height: ch * 0.42), cornerRadius: 2),
                     with: .color(Color(red: 0.36, green: 0.22, blue: 0.12)))
            let body = CGRect(x: x0, y: y0 + ch * 0.1, width: cw, height: ch * 0.8)
            ctx.fill(Path(roundedRect: body, cornerRadius: 3), with: .linearGradient(
                Gradient(colors: [Color(white: 0.55), Color(white: 0.95), Color(white: 0.6)]),
                startPoint: CGPoint(x: body.minX, y: 0), endPoint: CGPoint(x: body.maxX, y: 0)))
            let band = CGRect(x: body.minX, y: body.minY + body.height * 0.22, width: body.width, height: body.height * 0.5)
            ctx.fill(Path(band), with: .color(film.band))
            ctx.fill(Path(CGRect(x: band.minX, y: band.midY - 1, width: band.width, height: 2)), with: .color(.white.opacity(0.55)))
            for (y, hh) in [(y0, ch * 0.12), (y0 + ch * 0.88, ch * 0.12)] {
                ctx.fill(Path(roundedRect: CGRect(x: body.minX - 2, y: y, width: body.width + 4, height: hh), cornerRadius: 2),
                         with: .color(Color(white: 0.14)))
            }
            ctx.fill(Path(CGRect(x: body.midX - 3, y: y0 - ch * 0.05, width: 6, height: ch * 0.06)), with: .color(Color(white: 0.2)))
            if on {
                ctx.stroke(Path(roundedRect: body.insetBy(dx: -3, dy: -3), cornerRadius: 4), with: .color(Color.gold), lineWidth: 1.5)
            }
        }
    }
}

// MARK: - Thanh đồ nghề trên màn chụp + bảng chọn

enum KitTab: Identifiable { case body, lens, film; var id: Self { self } }

struct KitBar: View {
    @ObservedObject var kit = KitStore.shared
    let open: (KitTab) -> Void
    var body: some View {
        HStack(spacing: 6) {
            slot("CAMERA", kit.body.name, locked: kit.body.plus) { BodyIcon(shape: kit.body.shape, on: true) } action: { open(.body) }
            slot("LENS", kit.lens.name, locked: kit.lens.plus) { LensIcon(lens: kit.lens, on: true) } action: { open(.lens) }
            slot("FILM", kit.film.name, locked: kit.film.plus) { FilmIcon(film: kit.film, on: true) } action: { open(.film) }
        }
        .padding(.horizontal, 14)
    }

    private func slot<I: View>(_ cap: String, _ value: String, locked: Bool, @ViewBuilder icon: () -> I, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(.light); action() } label: {
            VStack(spacing: 2) {
                Text(cap).font(.system(size: 8, weight: .semibold, design: .monospaced)).tracking(1.4).foregroundStyle(.secondary)
                HStack(spacing: 2) {
                    if locked && !PlusStore.isPlusCached { Text("✦").font(.system(size: 9, weight: .bold)) }
                    Text(value).font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
                }
                .foregroundStyle(Color.gold)
                icon().frame(height: 30)
            }
            .padding(.vertical, 5).frame(maxWidth: .infinity)
            .background(Metal.face, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(TactileStyle(scale: 0.95))
    }
}

struct KitPicker: View {
    @ObservedObject private var loc = Loc.shared
    @ObservedObject var kit = KitStore.shared
    @State var tab: KitTab
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            Capsule().fill(Color.white.opacity(0.25)).frame(width: 40, height: 5).padding(.top, 8)
            // Phiếu ghi bộ đang lắp
            HStack(spacing: 0) {
                cell("CAMERA", kit.body.name, .body)
                cell("LENS", kit.lens.name, .lens)
                cell("FILM", kit.film.name, .film)
            }
            .background(Color.white.opacity(0.05))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .padding(.horizontal, 16)

            ScrollView {
                switch tab {
                case .body: grid(Kit.bodies.map { b in
                    item(b.id, b.name, L(b.note.0, b.note.1), on: b.id == kit.bodyID, plus: b.plus) { BodyIcon(shape: b.shape, on: b.id == kit.bodyID) }
                        action: { kit.bodyID = b.id }
                })
                case .lens: grid(Kit.lenses.map { l in
                    item(l.id, l.name, L(l.note.0, l.note.1), on: l.id == kit.lensID, plus: l.plus) { LensIcon(lens: l, on: l.id == kit.lensID) }
                        action: { kit.lensID = l.id }
                })
                case .film:
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(FilmGroup.allCases, id: \.self) { g in
                            let list = Kit.allFilms.filter { $0.group == g }
                            if !list.isEmpty {
                                Text(g.title.uppercased())
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced)).tracking(1.6)
                                    .foregroundStyle(.white.opacity(0.5)).padding(.horizontal, 16)
                                grid(list.map { f in
                                    item(f.id, f.name, f.group == .mine ? "LUT" : "ISO \(f.iso)", on: f.id == kit.filmID, plus: f.plus) { FilmIcon(film: f, on: f.id == kit.filmID) }
                                        action: { kit.loadFilm(f.id) }
                                }, columns: 4)
                            }
                        }
                    }
                }
            }
            Text(L("Khung ngắm đổi màu ngay khi bạn chọn · ✦ = Vibe PLUS", "The viewfinder updates as you pick · ✦ = Vibe PLUS"))
                .font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.45))
                .padding(.bottom, 8)
        }
        .background(Color(white: 0.07).ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func cell(_ cap: String, _ v: String, _ t: KitTab) -> some View {
        Button { withAnimation(.easeOut(duration: 0.2)) { tab = t } } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(cap).font(.system(size: 9, weight: .medium, design: .monospaced)).tracking(2).foregroundStyle(.white.opacity(0.5))
                Text(v).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(tab == t ? Color.goldLight : .white)
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(tab == t ? Color.white.opacity(0.08) : .clear)
        }
        .buttonStyle(.plain)
    }

    private func grid(_ views: [AnyView], columns: Int = 3) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 12) {
            ForEach(views.indices, id: \.self) { views[$0] }
        }
        .padding(.horizontal, 16)
    }

    private func item<I: View>(_ id: String, _ name: String, _ sub: String, on: Bool, plus: Bool,
                               @ViewBuilder icon: () -> I, action: @escaping () -> Void) -> AnyView {
        AnyView(Button {
            Haptics.tap(.rigid)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { action() }
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    icon().frame(height: 50).frame(maxWidth: .infinity)
                        .opacity(on ? 1 : 0.55)
                    if plus && !PlusStore.isPlusCached {
                        Image(systemName: "lock.fill").font(.system(size: 8, weight: .bold))
                            .frame(width: 16, height: 16).background(Color.gold, in: Circle()).foregroundStyle(.black)
                    }
                }
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 10).fill(on ? Color.white.opacity(0.08) : .clear))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Color.gold : .clear, lineWidth: 1.5))
                Text(name).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(on ? Color.goldLight : .white)
                Text(sub).font(.system(size: 9)).lineLimit(2).multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .buttonStyle(.plain))
    }
}
