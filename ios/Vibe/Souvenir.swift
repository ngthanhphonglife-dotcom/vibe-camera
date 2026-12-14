import SwiftUI
import CoreImage

// MARK: - Đồ lưu niệm: biến ảnh thành tem thư, vé kỷ niệm, tờ sticker, thẻ polaroid (nét vẽ tay)

enum SouvenirKind: String, CaseIterable, Identifiable {
    case stamp, ticket, sticker, polaroid, tet, postcard
    var id: String { rawValue }
    var title: String {
        switch self {
        case .stamp: return L("Tem thư", "Stamp")
        case .ticket: return L("Vé kỷ niệm", "Ticket")
        case .sticker: return L("Tờ sticker", "Stickers")
        case .polaroid: return L("Thẻ Polaroid", "Instant card")
        case .tet: return L("Thiệp Tết", "Lunar card")
        case .postcard: return L("Bưu thiếp", "Postcard")
        }
    }
    var icon: String {
        switch self {
        case .stamp: return "envelope"
        case .ticket: return "ticket"
        case .sticker: return "seal"
        case .polaroid: return "photo"
        case .tet: return "gift"
        case .postcard: return "square.and.pencil"
        }
    }
}

enum SouvenirFormat: String, CaseIterable, Identifiable {
    case post, story
    var id: String { rawValue }
    var size: CGSize { self == .post ? CGSize(width: 1080, height: 1350) : CGSize(width: 1080, height: 1920) }
    var title: String { self == .post ? L("Bài đăng 4:5", "Post 4:5") : L("Story 9:16", "Story 9:16") }
}

struct SouvenirOptions: Equatable {
    var kind: SouvenirKind = .stamp
    var format: SouvenirFormat = .post
    var bg = 0
    var drawn = true
    var caption = ""
    var watermark = true
    var seed: UInt64 = 7
    // Tùy chỉnh
    var font = 0            // 0 mặc định theo mẫu, 1 vẽ tay, 2 serif, 3 mono, 4 sans
    var capScale: Double = 1
    var zoom: Double = 1
    var panX: Double = 0
    var panY: Double = 0
    var showDate = true
    var dateText = ""
    var mono = false
    var accent = 0          // màu nhấn: 0 vàng, 1 đỏ, 2 xanh dương, 3 xanh lá, 4 hồng
    var decor = true        // sao, lấp lánh
    var place = ""          // dòng phụ (địa điểm...)
    var dateFmt = 0
    var tilt = 0            // 0 theo mẫu, -1 nghiêng trái, 1 nghiêng phải, 2 thẳng
}

final class SouvenirStyle {
    var font = 0, capScale: CGFloat = 1, zoom: CGFloat = 1, panX: CGFloat = 0, panY: CGFloat = 0
    var showDate = true, dateText = "", tilt = 0, accent = 0, decor = true, dateFmt = 0
}

private struct RNG {
    var s: UInt64
    mutating func next() -> CGFloat {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat(Double(s >> 11) / Double(UInt64(1) << 53))
    }
    mutating func range(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * next() }
}

enum Souvenir {
    static let backgrounds: [UIColor] = [
        UIColor(red: 0.95, green: 0.92, blue: 0.86, alpha: 1),  // giấy kem
        UIColor(white: 0.98, alpha: 1),                          // trắng
        UIColor(white: 0.86, alpha: 1),                          // xám
        UIColor(red: 0.80, green: 0.66, blue: 0.36, alpha: 1),   // vàng kim
        UIColor(white: 0.08, alpha: 1),                          // đen
    ]
    static let ink = UIColor(red: 0.10, green: 0.10, blue: 0.11, alpha: 1)
    static let accents: [(UIColor, UIColor)] = [
        (UIColor(red: 0.74, green: 0.56, blue: 0.10, alpha: 1), UIColor(red: 0.96, green: 0.85, blue: 0.50, alpha: 1)),  // vàng
        (UIColor(red: 0.78, green: 0.16, blue: 0.20, alpha: 1), UIColor(red: 0.98, green: 0.72, blue: 0.70, alpha: 1)),  // đỏ
        (UIColor(red: 0.16, green: 0.38, blue: 0.70, alpha: 1), UIColor(red: 0.70, green: 0.82, blue: 0.96, alpha: 1)),  // xanh dương
        (UIColor(red: 0.18, green: 0.50, blue: 0.34, alpha: 1), UIColor(red: 0.72, green: 0.90, blue: 0.78, alpha: 1)),  // xanh lá
        (UIColor(red: 0.85, green: 0.35, blue: 0.55, alpha: 1), UIColor(red: 0.98, green: 0.76, blue: 0.84, alpha: 1)),  // hồng
    ]
    static var gold: UIColor { accents[max(0, min(accents.count - 1, style.accent))].0 }
    static var goldLight: UIColor { accents[max(0, min(accents.count - 1, style.accent))].1 }

    static func defaultCaption() -> String { L("Một ngày đáng nhớ", "A day to remember") }
    /// Kiểu đang dùng cho lần vẽ hiện tại (theo từng luồng, vì vẽ chạy nền).
    static var style: SouvenirStyle {
        (Thread.current.threadDictionary["svStyle"] as? SouvenirStyle) ?? SouvenirStyle()
    }
    static func dateString() -> String {
        let st = style
        if !st.showDate { return "" }
        let t = st.dateText.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { return t }
        let f = DateFormatter()
        f.dateFormat = ["dd.MM.yyyy", "dd/MM/yyyy", "d MMM yyyy", "yyyy"][max(0, min(3, st.dateFmt))]
        return f.string(from: Date())
    }
    /// Góc nghiêng của tấm chính: theo mẫu, thẳng, hoặc nghiêng trái/phải.
    private static func tiltAngle(_ def: CGFloat) -> CGFloat {
        switch style.tilt { case 2: return 0; case -1: return -0.08; case 1: return 0.08; default: return def }
    }
    private static func gray(_ img: UIImage) -> UIImage {
        guard let cg = img.cgImage else { return img }
        let ci = CIImage(cgImage: cg).applyingFilter("CIPhotoEffectNoir")
        guard let o = ctx.createCGImage(ci, from: ci.extent) else { return img }
        return UIImage(cgImage: o)
    }

    // MARK: Ảnh nét vẽ tay

    private static let ctx = CIContext(options: [.cacheIntermediates: false])

    /// Biến ảnh thành tranh vẽ: màu phẳng + nét chì.
    static func sketch(_ img: UIImage) -> UIImage {
        let small = img.prepared(maxSide: 1100)
        guard let cg = small.cgImage else { return img }
        let ci = CIImage(cgImage: cg)
        let ext = ci.extent
        let base = ci
            .applyingFilter("CIMedianFilter")
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.9, kCIInputContrastKey: 1.06, kCIInputBrightnessKey: 0.03])
            .applyingFilter("CIColorPosterize", parameters: ["inputLevels": 8])
        let lines = ci.applyingFilter("CILineOverlay", parameters: [
            "inputNRNoiseLevel": 0.06, "inputNRSharpness": 0.7,
            "inputEdgeIntensity": 0.9, "inputThreshold": 0.2, "inputContrast": 30
        ])
        let out = lines.composited(over: base).cropped(to: ext)
        guard let res = ctx.createCGImage(out, from: ext) else { return img }
        return UIImage(cgImage: res)
    }

    // MARK: Vẽ

    static func render(photo srcPhoto: UIImage, opts o: SouvenirOptions, scale: CGFloat = 1) -> UIImage {
        let st = SouvenirStyle()
        st.font = o.font; st.capScale = CGFloat(o.capScale); st.zoom = CGFloat(o.zoom)
        st.panX = CGFloat(o.panX); st.panY = CGFloat(o.panY); st.showDate = o.showDate; st.dateText = o.dateText; st.tilt = o.tilt; st.accent = o.accent; st.decor = o.decor; st.dateFmt = o.dateFmt
        Thread.current.threadDictionary["svStyle"] = st
        defer { Thread.current.threadDictionary.removeObject(forKey: "svStyle") }
        let photo = o.mono ? gray(srcPhoto) : srcPhoto
        let size = o.format.size
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let out = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        return UIGraphicsImageRenderer(size: out, format: fmt).image { r in
            let c = r.cgContext
            c.scaleBy(x: scale, y: scale)
            var rng = RNG(s: o.seed &* 2654435761 &+ 99)
            let W = size.width, H = size.height
            let bg = backgrounds[max(0, min(backgrounds.count - 1, o.bg))]
            let dark = o.bg == 4
            bg.setFill(); c.fill(CGRect(origin: .zero, size: size))
            paper(c, size, dark: dark, rng: &rng)
            let caption = o.caption.trimmingCharacters(in: .whitespaces).isEmpty
                ? (o.kind == .tet ? L("Chúc mừng năm mới", "Happy New Year") : defaultCaption()) : o.caption
            let center = CGPoint(x: W / 2, y: H * 0.47)
            switch o.kind {
            case .stamp: stamp(c, photo, center: center, W: W, bg: bg, dark: dark, caption: caption, rng: &rng)
            case .ticket: ticket(c, photo, center: center, W: W, H: H, bg: bg, caption: caption, rng: &rng)
            case .sticker: stickers(c, photo, center: center, W: W, H: H, caption: caption, rng: &rng)
            case .polaroid: polaroid(c, photo, center: center, W: W, dark: dark, caption: caption, rng: &rng)
            case .tet: tetCard(c, photo, center: center, W: W, caption: caption, rng: &rng)
            case .postcard: postcard(c, photo, center: center, W: W, dark: dark, caption: caption, rng: &rng)
            }
            let place = o.place.trimmingCharacters(in: .whitespaces)
            if !place.isEmpty {
                text(place, font: capFont(38, 1), color: (dark ? UIColor.white : ink).withAlphaComponent(0.75),
                     center: CGPoint(x: W / 2, y: H - 118), maxWidth: W * 0.84)
            }
            if o.watermark {
                text("VIBE CAMERA", font: .monospacedSystemFont(ofSize: 22, weight: .semibold),
                     color: (dark ? UIColor.white : ink).withAlphaComponent(0.4), center: CGPoint(x: W / 2, y: H - 52), kern: 6)
            }
        }
    }

    /// Vân giấy: hạt li ti.
    private static func paper(_ c: CGContext, _ s: CGSize, dark: Bool, rng: inout RNG) {
        let col = dark ? UIColor.white : UIColor.black
        for _ in 0..<2600 {
            let a = rng.range(0.015, 0.06)
            col.withAlphaComponent(a).setFill()
            let d = rng.range(1, 3.2)
            c.fillEllipse(in: CGRect(x: rng.next() * s.width, y: rng.next() * s.height, width: d, height: d))
        }
    }

    // MARK: Nét vẽ tay

    private static func wobble(_ pts: [CGPoint], closed: Bool, amp: CGFloat, step: CGFloat = 28, rng: inout RNG) -> UIBezierPath {
        var dense: [CGPoint] = []
        let n = closed ? pts.count : pts.count - 1
        for i in 0..<n {
            let a = pts[i], b = pts[(i + 1) % pts.count]
            let len = hypot(b.x - a.x, b.y - a.y)
            let k = max(1, Int(len / step))
            let nx = -(b.y - a.y) / max(len, 1), ny = (b.x - a.x) / max(len, 1)
            for j in 0..<k {
                let t = CGFloat(j) / CGFloat(k)
                let o = rng.range(-amp, amp)
                dense.append(CGPoint(x: a.x + (b.x - a.x) * t + nx * o, y: a.y + (b.y - a.y) * t + ny * o))
            }
        }
        if !closed, let l = pts.last { dense.append(l) }
        let p = UIBezierPath()
        guard dense.count > 1 else { return p }
        p.move(to: dense[0])
        for i in 1..<dense.count {
            let mid = CGPoint(x: (dense[i - 1].x + dense[i].x) / 2, y: (dense[i - 1].y + dense[i].y) / 2)
            p.addQuadCurve(to: mid, controlPoint: dense[i - 1])
        }
        if closed { p.addQuadCurve(to: dense[0], controlPoint: dense[dense.count - 1]); p.close() }
        else { p.addLine(to: dense[dense.count - 1]) }
        return p
    }

    private static func rectPts(_ r: CGRect) -> [CGPoint] {
        [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
    }

    /// Hai nét chồng lệch nhẹ như vẽ bằng bút.
    private static func sketchStroke(_ pts: [CGPoint], closed: Bool = true, color: UIColor, width: CGFloat, amp: CGFloat = 2.6, rng: inout RNG) {
        color.setStroke()
        for k in 0..<2 {
            let p = wobble(pts, closed: closed, amp: amp, rng: &rng)
            p.lineWidth = k == 0 ? width : width * 0.55
            p.lineCapStyle = .round; p.lineJoinStyle = .round
            p.stroke()
        }
    }

    private static func circlePts(_ c: CGPoint, _ r: CGFloat, n: Int = 40) -> [CGPoint] {
        (0..<n).map { i in
            let a = CGFloat(i) / CGFloat(n) * .pi * 2
            return CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
        }
    }

    private static func starPts(_ c: CGPoint, _ r: CGFloat, rot: CGFloat = -.pi / 2) -> [CGPoint] {
        (0..<10).map { i in
            let rr = i % 2 == 0 ? r : r * 0.45
            let a = rot + CGFloat(i) * .pi / 5
            return CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
        }
    }

    private static func heartPath(_ r: CGRect) -> UIBezierPath {
        let p = UIBezierPath()
        let w = r.width, h = r.height, x = r.minX, y = r.minY
        p.move(to: CGPoint(x: x + w / 2, y: y + h))
        p.addCurve(to: CGPoint(x: x, y: y + h * 0.3), controlPoint1: CGPoint(x: x + w * 0.38, y: y + h * 0.85), controlPoint2: CGPoint(x: x, y: y + h * 0.6))
        p.addArc(withCenter: CGPoint(x: x + w * 0.25, y: y + h * 0.27), radius: w * 0.25, startAngle: .pi * 1.05, endAngle: 0, clockwise: true)
        p.addArc(withCenter: CGPoint(x: x + w * 0.75, y: y + h * 0.27), radius: w * 0.25, startAngle: .pi, endAngle: -0.05 * .pi, clockwise: true)
        p.addCurve(to: CGPoint(x: x + w / 2, y: y + h), controlPoint1: CGPoint(x: x + w, y: y + h * 0.6), controlPoint2: CGPoint(x: x + w * 0.62, y: y + h * 0.85))
        p.close()
        return p
    }

    private static func sparkle(_ c: CGPoint, _ r: CGFloat, color: UIColor, rng: inout RNG) {
        if !style.decor { return }
        for i in 0..<8 {
            let a = CGFloat(i) * .pi / 4
            let len = i % 2 == 0 ? r : r * 0.55
            sketchStroke([CGPoint(x: c.x + cos(a) * len * 0.35, y: c.y + sin(a) * len * 0.35),
                          CGPoint(x: c.x + cos(a) * len, y: c.y + sin(a) * len)],
                         closed: false, color: color, width: 4, amp: 1, rng: &rng)
        }
    }

    // MARK: Chữ + ảnh

    private static func serif(_ s: CGFloat, _ w: UIFont.Weight = .bold) -> UIFont {
        let f = UIFont.systemFont(ofSize: s, weight: w)
        return f.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: s) } ?? f
    }
    /// Phông chữ cho lời nhắn: theo lựa chọn của người dùng, mặc định theo mẫu.
    private static func capFont(_ s: CGFloat, _ def: Int) -> UIFont {
        let st = style
        let k = s * st.capScale
        switch st.font == 0 ? def : st.font {
        case 2: return serif(k)
        case 3: return .monospacedSystemFont(ofSize: k, weight: .bold)
        case 4: return .systemFont(ofSize: k, weight: .heavy)
        default: return hand(k)
        }
    }
    private static func hand(_ s: CGFloat) -> UIFont { UIFont(name: "Noteworthy-Bold", size: s) ?? serif(s) }

    @discardableResult
    private static func text(_ s: String, font: UIFont, color: UIColor, center: CGPoint, kern: CGFloat = 0, maxWidth: CGFloat = 1000) -> CGSize {
        let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineBreakMode = .byTruncatingTail
        let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .kern: kern, .paragraphStyle: para])
        let b = a.boundingRect(with: CGSize(width: maxWidth, height: 400), options: [.usesLineFragmentOrigin], context: nil)
        let r = CGRect(x: center.x - maxWidth / 2, y: center.y - b.height / 2, width: maxWidth, height: b.height + 2)
        a.draw(with: r, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
        return b.size
    }

    private static func fill(_ img: UIImage, in r: CGRect, clip: UIBezierPath? = nil) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        c.saveGState()
        (clip ?? UIBezierPath(rect: r)).addClip()
        let s = img.size
        let st = style
        let k = max(r.width / max(s.width, 1), r.height / max(s.height, 1)) * max(1, st.zoom)
        let d = CGSize(width: s.width * k, height: s.height * k)
        let ox = st.panX * max(0, (d.width - r.width) / 2)
        let oy = st.panY * max(0, (d.height - r.height) / 2)
        img.draw(in: CGRect(x: r.midX - d.width / 2 - ox, y: r.midY - d.height / 2 - oy, width: d.width, height: d.height))
        c.restoreGState()
    }

    private static func shadow(_ c: CGContext, on: Bool, blur: CGFloat = 30, y: CGFloat = 14) {
        if on { c.setShadow(offset: CGSize(width: 0, height: y), blur: blur, color: UIColor.black.withAlphaComponent(0.25).cgColor) }
        else { c.setShadow(offset: .zero, blur: 0, color: nil) }
    }

    // MARK: Tem thư

    private static func stamp(_ c: CGContext, _ photo: UIImage, center: CGPoint, W: CGFloat, bg: UIColor, dark: Bool, caption: String, rng: inout RNG) {
        let sw = W * 0.66, sh = sw * 1.24
        let r = CGRect(x: center.x - sw / 2, y: center.y - sh / 2, width: sw, height: sh)
        c.saveGState()
        c.translateBy(x: center.x, y: center.y); c.rotate(by: tiltAngle(-0.03)); c.translateBy(x: -center.x, y: -center.y)
        shadow(c, on: true, blur: 24, y: 10)
        UIColor(white: 0.99, alpha: 1).setFill(); c.fill(r)
        shadow(c, on: false)
        // răng cưa tem
        let br = sw * 0.024, gap = br * 2.7
        bg.setFill()
        var x = r.minX + gap / 2
        while x < r.maxX { c.fillEllipse(in: CGRect(x: x - br, y: r.minY - br, width: 2 * br, height: 2 * br))
            c.fillEllipse(in: CGRect(x: x - br, y: r.maxY - br, width: 2 * br, height: 2 * br)); x += gap }
        var y = r.minY + gap / 2
        while y < r.maxY { c.fillEllipse(in: CGRect(x: r.minX - br, y: y - br, width: 2 * br, height: 2 * br))
            c.fillEllipse(in: CGRect(x: r.maxX - br, y: y - br, width: 2 * br, height: 2 * br)); y += gap }
        let m = sw * 0.08
        let pr = CGRect(x: r.minX + m, y: r.minY + m, width: sw - 2 * m, height: sh * 0.7)
        fill(photo, in: pr)
        sketchStroke(rectPts(pr.insetBy(dx: -6, dy: -6)), color: ink, width: 3.5, rng: &rng)
        text(caption.uppercased(), font: capFont(sw * 0.07, 2), color: ink,
             center: CGPoint(x: r.midX, y: pr.maxY + (r.maxY - pr.maxY) * 0.42), kern: 2, maxWidth: sw - 2 * m)
        text(String(Souvenir.dateString().suffix(4)) + "  ·  VIBE POST", font: .monospacedSystemFont(ofSize: sw * 0.034, weight: .semibold),
             color: gold, center: CGPoint(x: r.midX, y: pr.maxY + (r.maxY - pr.maxY) * 0.74), kern: 3, maxWidth: sw)
        c.restoreGState()
        // dấu bưu điện
        let pc = CGPoint(x: r.maxX - sw * 0.16, y: r.minY + sh * 0.1)
        let pm = (dark ? goldLight : ink).withAlphaComponent(0.78)
        c.saveGState()
        c.translateBy(x: pc.x, y: pc.y); c.rotate(by: -0.22); c.translateBy(x: -pc.x, y: -pc.y)
        sketchStroke(circlePts(pc, sw * 0.2), color: pm, width: 4, rng: &rng)
        sketchStroke(circlePts(pc, sw * 0.155), color: pm, width: 2.5, rng: &rng)
        text(Souvenir.dateString(), font: .monospacedSystemFont(ofSize: sw * 0.048, weight: .bold), color: pm, center: pc, kern: 1, maxWidth: sw * 0.3)
        text("★ VIBE ★", font: .monospacedSystemFont(ofSize: sw * 0.03, weight: .bold), color: pm,
             center: CGPoint(x: pc.x, y: pc.y - sw * 0.085), kern: 2, maxWidth: sw * 0.3)
        for i in 0..<4 {
            let yy = pc.y - sw * 0.09 + CGFloat(i) * sw * 0.06
            var pts: [CGPoint] = []
            for k in 0...12 {
                let xx = pc.x + sw * 0.2 + CGFloat(k) * sw * 0.014
                pts.append(CGPoint(x: xx, y: yy + sin(CGFloat(k) * 0.9) * sw * 0.014))
            }
            sketchStroke(pts, closed: false, color: pm, width: 3, amp: 1, rng: &rng)
        }
        c.restoreGState()
        let doodle = dark ? goldLight : gold
        sparkle(CGPoint(x: r.minX - sw * 0.06, y: r.maxY - sh * 0.1), sw * 0.07, color: doodle, rng: &rng)
        sketchStroke(starPts(CGPoint(x: r.minX - sw * 0.02, y: r.minY + sh * 0.2), sw * 0.05), color: doodle, width: 3.5, rng: &rng)
    }

    // MARK: Vé kỷ niệm

    private static func ticket(_ c: CGContext, _ photo: UIImage, center: CGPoint, W: CGFloat, H: CGFloat, bg: UIColor, caption: String, rng: inout RNG) {
        let tw = W * 0.7, th = min(H * 0.8, tw * 1.42)
        let r = CGRect(x: center.x - tw / 2, y: center.y - th / 2, width: tw, height: th)
        let paperCol = UIColor(red: 0.98, green: 0.94, blue: 0.84, alpha: 1)
        shadow(c, on: true, blur: 26, y: 12)
        paperCol.setFill(); UIBezierPath(roundedRect: r, cornerRadius: 22).fill()
        shadow(c, on: false)
        let tear = r.minY + th * 0.79
        bg.setFill()
        let nr = tw * 0.06
        c.fillEllipse(in: CGRect(x: r.minX - nr, y: tear - nr, width: 2 * nr, height: 2 * nr))
        c.fillEllipse(in: CGRect(x: r.maxX - nr, y: tear - nr, width: 2 * nr, height: 2 * nr))
        let m = tw * 0.07
        text("★  " + L("VÉ KỶ NIỆM", "SOUVENIR TICKET") + "  ★", font: .monospacedSystemFont(ofSize: tw * 0.036, weight: .bold),
             color: gold, center: CGPoint(x: r.midX, y: r.minY + th * 0.05), kern: 4, maxWidth: tw)
        let pr = CGRect(x: r.minX + m, y: r.minY + th * 0.09, width: tw - 2 * m, height: th * 0.5)
        fill(photo, in: pr, clip: UIBezierPath(roundedRect: pr, cornerRadius: 10))
        sketchStroke(rectPts(pr.insetBy(dx: -5, dy: -5)), color: ink, width: 3, rng: &rng)
        text(caption, font: capFont(tw * 0.075, 2), color: ink, center: CGPoint(x: r.midX, y: pr.maxY + th * 0.06), maxWidth: tw - 2 * m)
        let info = [(L("NGÀY", "DATE"), dateString()), (L("SỐ", "NO."), String(format: "%06d", Int(rng.next() * 999_999))), (L("GHẾ", "SEAT"), "A\(Int(rng.range(1, 30)))")]
        for (i, it) in info.enumerated() {
            let cx = r.minX + m + (tw - 2 * m) * (CGFloat(i) + 0.5) / 3
            text(it.0, font: .monospacedSystemFont(ofSize: tw * 0.026, weight: .medium), color: ink.withAlphaComponent(0.55),
                 center: CGPoint(x: cx, y: pr.maxY + th * 0.12), kern: 2, maxWidth: tw / 3)
            text(it.1, font: .monospacedSystemFont(ofSize: tw * 0.036, weight: .bold), color: ink,
                 center: CGPoint(x: cx, y: pr.maxY + th * 0.155), maxWidth: tw / 3)
        }
        // đường xé
        let dash = UIBezierPath()
        dash.move(to: CGPoint(x: r.minX + nr * 1.3, y: tear)); dash.addLine(to: CGPoint(x: r.maxX - nr * 1.3, y: tear))
        dash.setLineDash([14, 10], count: 2, phase: 0); dash.lineWidth = 3
        ink.withAlphaComponent(0.5).setStroke(); dash.stroke()
        text(L("VÀO CỬA · MỘT NGƯỜI", "ADMIT ONE"), font: .monospacedSystemFont(ofSize: tw * 0.04, weight: .bold), color: ink,
             center: CGPoint(x: r.midX, y: tear + th * 0.06), kern: 5, maxWidth: tw)
        // mã vạch
        var x = r.minX + m * 1.6
        let by = tear + th * 0.11, bh = th * 0.06
        ink.setFill()
        while x < r.maxX - m * 1.6 {
            let w = rng.range(2, 8)
            c.fill(CGRect(x: x, y: by, width: w, height: bh))
            x += w + rng.range(3, 9)
        }
        sketchStroke(rectPts(r.insetBy(dx: 14, dy: 14)), color: gold.withAlphaComponent(0.7), width: 2.5, amp: 2, rng: &rng)
    }

    // MARK: Tờ sticker

    private static func sticker(_ c: CGContext, path p: UIBezierPath, photo: UIImage?, fillColor: UIColor = .white, border: CGFloat = 16) {
        c.saveGState()
        shadow(c, on: true, blur: 14, y: 6)
        p.lineWidth = border * 2 + 3
        UIColor(white: 0.82, alpha: 1).setStroke(); p.stroke()
        shadow(c, on: false)
        p.lineWidth = border * 2
        UIColor.white.setStroke(); p.stroke()
        fillColor.setFill(); p.fill()
        if let ph = photo { fill(ph, in: p.bounds, clip: p) }
        c.restoreGState()
    }

    private static func stickers(_ c: CGContext, _ photo: UIImage, center: CGPoint, W: CGFloat, H: CGFloat, caption: String, rng: inout RNG) {
        let sw = W * 0.88, sh = min(H * 0.84, sw * 1.3)
        let r = CGRect(x: center.x - sw / 2, y: center.y - sh / 2, width: sw, height: sh)
        shadow(c, on: true, blur: 30, y: 12)
        UIColor(white: 0.985, alpha: 1).setFill(); UIBezierPath(roundedRect: r, cornerRadius: 40).fill()
        shadow(c, on: false)
        text("STICKERS", font: .monospacedSystemFont(ofSize: sw * 0.03, weight: .bold), color: gold,
             center: CGPoint(x: r.minX + sw * 0.14, y: r.minY + sh * 0.045), kern: 5, maxWidth: sw * 0.3)
        text(dateString(), font: .monospacedSystemFont(ofSize: sw * 0.026, weight: .medium), color: ink.withAlphaComponent(0.5),
             center: CGPoint(x: r.maxX - sw * 0.14, y: r.minY + sh * 0.045), maxWidth: sw * 0.3)
        // 1. tròn lớn
        let d1 = sw * 0.5
        sticker(c, path: UIBezierPath(ovalIn: CGRect(x: r.minX + sw * 0.07, y: r.minY + sh * 0.1, width: d1, height: d1)), photo: photo)
        // 2. trái tim
        let hw = sw * 0.32
        sticker(c, path: heartPath(CGRect(x: r.maxX - sw * 0.07 - hw, y: r.minY + sh * 0.14, width: hw, height: hw * 0.92)), photo: photo)
        // 3. vuông bo góc, nghiêng
        let qw = sw * 0.36
        let qc = CGPoint(x: r.minX + sw * 0.28, y: r.minY + sh * 0.7)
        c.saveGState()
        c.translateBy(x: qc.x, y: qc.y); c.rotate(by: -0.12); c.translateBy(x: -qc.x, y: -qc.y)
        sticker(c, path: UIBezierPath(roundedRect: CGRect(x: qc.x - qw / 2, y: qc.y - qw / 2, width: qw, height: qw), cornerRadius: 28), photo: photo)
        c.restoreGState()
        // 4. ngôi sao vàng
        let starP = wobble(starPts(CGPoint(x: r.maxX - sw * 0.22, y: r.minY + sh * 0.53), sw * 0.11), closed: true, amp: 1.5, rng: &rng)
        sticker(c, path: starP, photo: nil, fillColor: goldLight, border: 12)
        // 5. nhãn chữ
        var font = capFont(sw * 0.06, 1)
        var tsz = (caption as NSString).size(withAttributes: [.font: font])
        if tsz.width > sw * 0.42 {   // chữ dài thì thu nhỏ cho vừa nhãn
            font = capFont(max(sw * 0.03, sw * 0.06 * sw * 0.42 / tsz.width), 1)
            tsz = (caption as NSString).size(withAttributes: [.font: font])
        }
        let tw = min(sw * 0.5, tsz.width + sw * 0.08), th = tsz.height + sw * 0.04
        let tc = CGPoint(x: r.maxX - sw * 0.27, y: r.minY + sh * 0.75)
        c.saveGState()
        c.translateBy(x: tc.x, y: tc.y); c.rotate(by: 0.08); c.translateBy(x: -tc.x, y: -tc.y)
        sticker(c, path: UIBezierPath(roundedRect: CGRect(x: tc.x - tw / 2, y: tc.y - th / 2, width: tw, height: th), cornerRadius: th / 2),
                photo: nil, fillColor: ink, border: 12)
        text(caption, font: font, color: goldLight, center: tc, maxWidth: tw - 20)
        c.restoreGState()
        // 6. huy hiệu năm
        let bc = CGPoint(x: r.maxX - sw * 0.2, y: r.minY + sh * 0.9)
        sticker(c, path: UIBezierPath(ovalIn: CGRect(x: bc.x - sw * 0.07, y: bc.y - sw * 0.07, width: sw * 0.14, height: sw * 0.14)),
                photo: nil, fillColor: gold, border: 10)
        text(String(dateString().suffix(4)), font: .monospacedSystemFont(ofSize: sw * 0.034, weight: .heavy), color: .white, center: bc, maxWidth: sw * 0.14)
        sparkle(CGPoint(x: r.minX + sw * 0.62, y: r.minY + sh * 0.5), sw * 0.05, color: gold, rng: &rng)
        sketchStroke(rectPts(r.insetBy(dx: 16, dy: 16)), color: ink.withAlphaComponent(0.15), width: 2, amp: 2, rng: &rng)
    }

    // MARK: Thẻ Polaroid

    private static func polaroid(_ c: CGContext, _ photo: UIImage, center: CGPoint, W: CGFloat, dark: Bool, caption: String, rng: inout RNG) {
        let cw = W * 0.72, m = cw * 0.06
        let ph = cw - 2 * m
        let ch = m + ph + cw * 0.3
        let r = CGRect(x: center.x - cw / 2, y: center.y - ch / 2, width: cw, height: ch)
        c.saveGState()
        c.translateBy(x: center.x, y: center.y); c.rotate(by: tiltAngle(-0.05)); c.translateBy(x: -center.x, y: -center.y)
        shadow(c, on: true, blur: 30, y: 16)
        UIColor(white: 0.985, alpha: 1).setFill(); c.fill(r)
        shadow(c, on: false)
        let pr = CGRect(x: r.minX + m, y: r.minY + m, width: ph, height: ph)
        fill(photo, in: pr)
        text(caption, font: capFont(cw * 0.075, 1), color: ink, center: CGPoint(x: r.midX, y: pr.maxY + (r.maxY - pr.maxY) * 0.45), maxWidth: cw - 2 * m)
        text(dateString(), font: hand(cw * 0.04), color: ink.withAlphaComponent(0.55),
             center: CGPoint(x: r.maxX - cw * 0.18, y: r.maxY - cw * 0.05), maxWidth: cw * 0.34)
        c.restoreGState()
        // băng dính
        for (dx, rot) in [(-cw * 0.3, -0.5), (cw * 0.3, 0.45)] as [(CGFloat, CGFloat)] {
            let tc = CGPoint(x: center.x + dx, y: r.minY + 6)
            c.saveGState()
            c.translateBy(x: tc.x, y: tc.y); c.rotate(by: rot)
            let tw = cw * 0.28, th = cw * 0.08
            var pts: [CGPoint] = [CGPoint(x: -tw / 2, y: -th / 2), CGPoint(x: tw / 2, y: -th / 2)]
            for k in 0...6 { pts.append(CGPoint(x: tw / 2 + (k % 2 == 0 ? 0 : -6), y: -th / 2 + th * CGFloat(k) / 6)) }
            pts.append(CGPoint(x: -tw / 2, y: th / 2))
            for k in 0...6 { pts.append(CGPoint(x: -tw / 2 + (k % 2 == 0 ? 0 : 6), y: th / 2 - th * CGFloat(k) / 6)) }
            let p = UIBezierPath(); p.move(to: pts[0]); pts.dropFirst().forEach { p.addLine(to: $0) }; p.close()
            goldLight.withAlphaComponent(0.7).setFill(); p.fill()
            c.restoreGState()
        }
        let doodle = dark ? goldLight : gold
        sketchStroke(starPts(CGPoint(x: r.maxX + cw * 0.04, y: r.minY + ch * 0.18), cw * 0.05), color: doodle, width: 3.5, rng: &rng)
        sparkle(CGPoint(x: r.minX - cw * 0.03, y: r.maxY - ch * 0.12), cw * 0.06, color: doodle, rng: &rng)
        let hp = heartPath(CGRect(x: r.maxX - cw * 0.02, y: r.maxY - ch * 0.08, width: cw * 0.08, height: cw * 0.075))
        doodle.setStroke(); hp.lineWidth = 3.5; hp.stroke()
    }

    // MARK: Thiệp Tết

    /// Hoa mai/đào năm cánh vẽ tay.
    private static func blossom(_ c: CGContext, at p: CGPoint, r: CGFloat, petal: UIColor, line: UIColor, rng: inout RNG) {
        for i in 0..<5 {
            let a = CGFloat(i) / 5 * .pi * 2 - .pi / 2
            let pc = CGPoint(x: p.x + cos(a) * r * 0.62, y: p.y + sin(a) * r * 0.62)
            let path = UIBezierPath(ovalIn: CGRect(x: pc.x - r * 0.45, y: pc.y - r * 0.45, width: r * 0.9, height: r * 0.9))
            petal.setFill(); path.fill()
            sketchStroke(circlePts(pc, r * 0.45, n: 18), color: line, width: 2.6, amp: 0.9, rng: &rng)
        }
        UIColor(red: 0.85, green: 0.35, blue: 0.1, alpha: 1).setFill()
        UIBezierPath(ovalIn: CGRect(x: p.x - r * 0.16, y: p.y - r * 0.16, width: r * 0.32, height: r * 0.32)).fill()
    }

    private static func tetCard(_ c: CGContext, _ photo: UIImage, center: CGPoint, W: CGFloat, caption: String, rng: inout RNG) {
        let cw = W * 0.74, ch = cw * 1.3
        let r = CGRect(x: center.x - cw / 2, y: center.y - ch / 2, width: cw, height: ch)
        let red = UIColor(red: 0.78, green: 0.09, blue: 0.12, alpha: 1)
        let cream = UIColor(red: 1, green: 0.93, blue: 0.72, alpha: 1)
        c.saveGState()
        c.translateBy(x: center.x, y: center.y); c.rotate(by: tiltAngle(-0.02)); c.translateBy(x: -center.x, y: -center.y)
        shadow(c, on: true, blur: 28, y: 14)
        red.setFill(); UIBezierPath(roundedRect: r, cornerRadius: 22).fill()
        shadow(c, on: false)
        sketchStroke(rectPts(r.insetBy(dx: cw * 0.035, dy: cw * 0.035)), color: goldLight, width: 5, amp: 1.6, rng: &rng)
        sketchStroke(rectPts(r.insetBy(dx: cw * 0.055, dy: cw * 0.055)), color: goldLight.withAlphaComponent(0.7), width: 2.5, amp: 1.2, rng: &rng)
        text(L("CHÚC MỪNG NĂM MỚI", "HAPPY LUNAR NEW YEAR"), font: serif(cw * 0.042, .bold), color: goldLight,
             center: CGPoint(x: r.midX, y: r.minY + cw * 0.12), kern: 3, maxWidth: cw * 0.82)
        let pr = CGRect(x: r.minX + cw * 0.11, y: r.minY + cw * 0.2, width: cw * 0.78, height: cw * 0.78)
        let clip = UIBezierPath(roundedRect: pr, cornerRadius: 26)
        fill(photo, in: pr, clip: clip)
        sketchStroke(rectPts(pr), color: goldLight, width: 5, amp: 1.4, rng: &rng)
        let petal = UIColor(red: 1, green: 0.86, blue: 0.38, alpha: 1)
        for (x, y, k) in [(pr.minX, pr.minY, 1.0), (pr.maxX, pr.minY, 0.8), (pr.minX, pr.maxY, 0.8), (pr.maxX, pr.maxY, 1.0)] as [(CGFloat, CGFloat, CGFloat)] {
            blossom(c, at: CGPoint(x: x, y: y), r: cw * 0.06 * k, petal: petal, line: gold, rng: &rng)
        }
        blossom(c, at: CGPoint(x: pr.maxX + cw * 0.0, y: pr.midY - cw * 0.2), r: cw * 0.035, petal: petal, line: gold, rng: &rng)
        text(caption, font: capFont(cw * 0.075, 1), color: cream, center: CGPoint(x: r.midX, y: pr.maxY + (r.maxY - pr.maxY) * 0.42), maxWidth: cw * 0.8)
        text(dateString(), font: hand(cw * 0.036), color: goldLight.withAlphaComponent(0.85),
             center: CGPoint(x: r.midX, y: r.maxY - cw * 0.065), maxWidth: cw * 0.5)
        c.restoreGState()
    }

    // MARK: Bưu thiếp

    private static func postcard(_ c: CGContext, _ photo: UIImage, center: CGPoint, W: CGFloat, dark: Bool, caption: String, rng: inout RNG) {
        let cw = W * 0.84, ch = cw * 0.72
        let r = CGRect(x: center.x - cw / 2, y: center.y - ch / 2, width: cw, height: ch)
        c.saveGState()
        c.translateBy(x: center.x, y: center.y); c.rotate(by: tiltAngle(0.03)); c.translateBy(x: -center.x, y: -center.y)
        shadow(c, on: true, blur: 26, y: 12)
        UIColor(white: 0.985, alpha: 1).setFill(); c.fill(r)
        shadow(c, on: false)
        let m = cw * 0.04
        let pr = CGRect(x: r.minX + m, y: r.minY + m, width: cw * 0.52, height: ch - 2 * m)
        fill(photo, in: pr)
        sketchStroke(rectPts(pr), color: ink, width: 3.5, amp: 1.2, rng: &rng)
        let dx = pr.maxX + m
        sketchStroke([CGPoint(x: dx, y: r.minY + m * 1.5), CGPoint(x: dx, y: r.maxY - m * 1.5)], closed: false, color: ink.withAlphaComponent(0.4), width: 3, amp: 1, rng: &rng)
        let rx = dx + m, rw = r.maxX - m - rx
        // tem nhỏ + dấu bưu điện
        let sw = rw * 0.3
        let sr = CGRect(x: r.maxX - m - sw, y: r.minY + m, width: sw, height: sw * 1.15)
        goldLight.withAlphaComponent(0.55).setFill(); c.fill(sr)
        sketchStroke(rectPts(sr), color: gold, width: 3.5, amp: 1.2, rng: &rng)
        sketchStroke(starPts(CGPoint(x: sr.midX, y: sr.midY), sw * 0.3), color: gold, width: 3, amp: 0.8, rng: &rng)
        let pm = CGPoint(x: sr.minX - sw * 0.1, y: sr.midY + sw * 0.15)
        sketchStroke(circlePts(pm, sw * 0.42, n: 32), color: ink.withAlphaComponent(0.55), width: 3, amp: 1.2, rng: &rng)
        for k in 0..<3 {
            let yy = pm.y - sw * 0.15 + CGFloat(k) * sw * 0.15
            sketchStroke([CGPoint(x: pm.x - sw * 0.9, y: yy), CGPoint(x: pm.x + sw * 0.35, y: yy)], closed: false, color: ink.withAlphaComponent(0.45), width: 2.6, amp: 1.6, rng: &rng)
        }
        text("POST CARD", font: serif(cw * 0.026, .bold), color: ink.withAlphaComponent(0.55),
             center: CGPoint(x: rx + rw * 0.3, y: r.minY + m * 1.3), kern: 3, maxWidth: rw * 0.6)
        // lời nhắn + dòng kẻ
        var fs = cw * 0.05
        while fs > cw * 0.026, (caption as NSString).size(withAttributes: [.font: capFont(fs, 1)]).width > rw { fs -= 1 }
        text(caption, font: capFont(fs, 1), color: ink, center: CGPoint(x: rx + rw / 2, y: r.minY + ch * 0.52), maxWidth: rw)
        for k in 0..<3 {
            let yy = r.minY + ch * 0.66 + CGFloat(k) * ch * 0.085
            sketchStroke([CGPoint(x: rx, y: yy), CGPoint(x: rx + rw, y: yy)], closed: false, color: ink.withAlphaComponent(0.55), width: 3, amp: 1.4, rng: &rng)
        }
        text(dateString(), font: hand(cw * 0.032), color: ink.withAlphaComponent(0.55), center: CGPoint(x: rx + rw / 2, y: r.maxY - m * 1.0), maxWidth: rw)
        c.restoreGState()
        let doodle = dark ? goldLight : gold
        sparkle(CGPoint(x: r.minX - cw * 0.02, y: r.minY + ch * 0.08), cw * 0.05, color: doodle, rng: &rng)
        let hp = heartPath(CGRect(x: r.maxX - cw * 0.03, y: r.maxY - ch * 0.1, width: cw * 0.07, height: cw * 0.065))
        doodle.setStroke(); hp.lineWidth = 3.5; hp.stroke()
    }
}

// MARK: - Màn hình Đồ lưu niệm

struct SouvenirView: View {
    @ObservedObject private var loc = Loc.shared
    let photo: UIImage
    let onClose: () -> Void

    @State private var opts = SouvenirOptions(seed: UInt64.random(in: 1...9999))
    @State private var drawnPhoto: UIImage?
    @State private var preview: UIImage?
    @State private var exported: ExportItem?
    @State private var working = false
    @State private var tune = false
    @State private var token = 0
    @FocusState private var typing: Bool

    init(photo: UIImage, kind: SouvenirKind = .stamp, onClose: @escaping () -> Void) {
        self.photo = photo.prepared(maxSide: 2000)
        self.onClose = onClose
        _opts = State(initialValue: SouvenirOptions(kind: kind, seed: UInt64.random(in: 1...9999)))
    }

    private var source: UIImage { opts.drawn ? (drawnPhoto ?? photo) : photo }

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            VStack(spacing: 10) {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                            .frame(width: 38, height: 38).background(Color.white, in: Circle())
                    }
                    Spacer()
                    VStack(spacing: 1) {
                        Text(L("ĐỒ LƯU NIỆM", "SOUVENIRS")).font(.system(size: 11, weight: .semibold, design: .monospaced)).tracking(2).foregroundStyle(.secondary)
                        Text(opts.kind.title).font(.system(size: 20, weight: .bold, design: .serif))
                    }
                    Spacer()
                    Button { opts.seed = UInt64.random(in: 1...9999) } label: {
                        Image(systemName: "dice").font(.system(size: 15, weight: .bold))
                            .frame(width: 38, height: 38).background(Color.white, in: Circle())
                    }
                }
                .foregroundStyle(Color.ink)
                .padding(.horizontal, 16).padding(.top, 10)

                ZStack {
                    if let p = preview {
                        Image(uiImage: p).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
                    } else { ProgressView() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
                .onTapGesture { typing = false }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SouvenirKind.allCases) { k in
                            chip(k.title, icon: k.icon, on: opts.kind == k) { opts.kind = k }
                        }
                    }.padding(.horizontal, 16)
                }
                HStack(spacing: 6) {
                    chip(L("Vẽ tay", "Hand-drawn"), icon: "pencil.and.scribble", on: opts.drawn) { opts.drawn.toggle() }
                    chip(opts.format == .post ? "4:5" : "9:16", icon: opts.format == .post ? "rectangle.portrait" : "iphone", on: false) {
                        opts.format = opts.format == .post ? .story : .post
                    }
                    Spacer(minLength: 0)
                    ForEach(Souvenir.backgrounds.indices, id: \.self) { i in
                        Circle().fill(Color(uiColor: Souvenir.backgrounds[i])).frame(width: 22, height: 22)
                            .overlay(Circle().stroke(opts.bg == i ? Color.gold : Color.black.opacity(0.15), lineWidth: opts.bg == i ? 2.5 : 1))
                            .onTapGesture { opts.bg = i; Haptics.tap(.light) }
                    }
                }
                .padding(.horizontal, 16)
                HStack(spacing: 8) {
                    TextField(Souvenir.defaultCaption(), text: $opts.caption)
                        .focused($typing)
                        .submitLabel(.done)
                        .font(.system(size: 15))
                        .padding(.horizontal, 12).frame(height: 40)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                    Toggle(isOn: $opts.watermark) {
                        Text("Logo").font(.system(size: 12, weight: .semibold, design: .monospaced))
                    }
                    .toggleStyle(.button).tint(Color.gold)
                    Button { typing = false; tune = true } label: {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 16, weight: .bold))
                            .frame(width: 40, height: 40)
                            .background(Color.ink, in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(Color.goldLight)
                    }
                    .accessibilityLabel(L("Tùy chỉnh", "Customize"))
                }
                .padding(.horizontal, 16)
                Button(action: share) {
                    Label(L("Lưu & chia sẻ", "Save & share"), systemImage: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(Color.gold, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(Color.black)
                }
                .padding(.horizontal, 16).padding(.bottom, 14)
            }
            .windowSafeArea()
            if working {
                Color.black.opacity(0.2).ignoresSafeArea()
                ProgressView().scaleEffect(1.4)
            }
        }
        .preferredColorScheme(.light)
        .sheet(item: $exported) { ExportSheet(item: $0, allowSouvenir: false) }
        .sheet(isPresented: $tune) {
            SouvenirTuneView(opts: $opts, hasPhotoPan: true)
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        .onAppear { prepareSketch(); refresh() }
        .onChange(of: opts) { _, _ in refresh() }
    }

    private func chip(_ t: String, icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(.light); action() } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(t).font(.system(size: 13, weight: .semibold)).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 12).frame(height: 36)
            .background(on ? Color.ink : Color.white, in: Capsule())
            .foregroundStyle(on ? Color.goldLight : Color.ink)
        }
        .buttonStyle(TactileStyle())
    }

    private func prepareSketch() {
        let p = photo
        DispatchQueue.global(qos: .userInitiated).async {
            let s = Souvenir.sketch(p)
            DispatchQueue.main.async { drawnPhoto = s; refresh() }
        }
    }

    private func refresh() {
        token += 1
        let tok = token, o = opts, src = source
        DispatchQueue.global(qos: .userInitiated).async {
            let img = Souvenir.render(photo: src, opts: o, scale: 0.5)
            DispatchQueue.main.async { if tok == token { preview = img } }
        }
    }

    private func share() {
        typing = false
        working = true
        let o = opts, src = source
        DispatchQueue.global(qos: .userInitiated).async {
            let img = Souvenir.render(photo: src, opts: o, scale: 1)
            DispatchQueue.main.async {
                working = false
                exported = ExportItem(image: img)
            }
        }
    }
}


/// Bảng tùy chỉnh đồ lưu niệm: chữ, ảnh, ngày, màu.
struct SouvenirTuneView: View {
    @Binding var opts: SouvenirOptions
    let hasPhotoPan: Bool
    @Environment(\.dismiss) private var dismiss

    private var fonts: [(Int, String)] {
        [(0, L("Theo mẫu", "Default")), (1, L("Vẽ tay", "Hand")), (2, L("Serif", "Serif")), (3, L("Máy chữ", "Mono")), (4, L("Đậm", "Bold"))]
    }
    private var tilts: [(Int, String)] {
        [(0, L("Theo mẫu", "Default")), (-1, L("Trái", "Left")), (2, L("Thẳng", "Flat")), (1, L("Phải", "Right"))]
    }

    private func row<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
            content()
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    row(L("Phông chữ lời nhắn", "Caption font")) {
                        Picker("", selection: $opts.font) { ForEach(fonts, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.segmented)
                    }
                    row(L("Cỡ chữ", "Text size") + "  \(Int(opts.capScale * 100))%") {
                        Slider(value: $opts.capScale, in: 0.6...1.5, step: 0.05).tint(Color.gold)
                    }
                    row(L("Màu nhấn", "Accent color")) {
                        HStack(spacing: 14) {
                            ForEach(Souvenir.accents.indices, id: \.self) { i in
                                Circle().fill(Color(uiColor: Souvenir.accents[i].0)).frame(width: 30, height: 30)
                                    .overlay(Circle().stroke(opts.accent == i ? Color.ink : Color.clear, lineWidth: 3).padding(-4))
                                    .onTapGesture { opts.accent = i; Haptics.tap(.light) }
                            }
                        }
                    }
                    Toggle(L("Hiện ngày", "Show date"), isOn: $opts.showDate).tint(Color.gold)
                    DisclosureGroup(L("Nâng cao", "Advanced")) {
                        VStack(alignment: .leading, spacing: 16) {
                            row(L("Dòng phụ (địa điểm, lời chú)", "Extra line (place, note)")) {
                                TextField(L("VD: Ngã Bảy, Hậu Giang", "e.g. Paris, France"), text: $opts.place)
                                    .padding(.horizontal, 12).frame(height: 40)
                                    .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                            }
                            row(L("Thu phóng ảnh", "Photo zoom") + "  \(String(format: "%.1f", opts.zoom))×") {
                                Slider(value: $opts.zoom, in: 1...3, step: 0.1).tint(Color.gold)
                            }
                            row(L("Dịch ảnh ngang", "Move photo sideways")) {
                                Slider(value: $opts.panX, in: -1...1).tint(Color.gold)
                            }
                            row(L("Dịch ảnh dọc", "Move photo up/down")) {
                                Slider(value: $opts.panY, in: -1...1).tint(Color.gold)
                            }
                            row(L("Độ nghiêng tấm chính", "Tilt")) {
                                Picker("", selection: $opts.tilt) { ForEach(tilts, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.segmented)
                            }
                            Toggle(L("Sao & lấp lánh", "Stars & sparkles"), isOn: $opts.decor).tint(Color.gold)
                            Toggle(L("Ảnh đen trắng", "Black & white photo"), isOn: $opts.mono).tint(Color.gold)
                            if opts.showDate {
                                row(L("Kiểu ngày", "Date format")) {
                                    Picker("", selection: $opts.dateFmt) {
                                        Text("14.12.2026").tag(0); Text("14/12/2026").tag(1); Text("14 Dec 2026").tag(2); Text("2026").tag(3)
                                    }.pickerStyle(.segmented)
                                }
                                TextField(L("Ngày tự nhập (để trống = hôm nay)", "Custom date (empty = today)"), text: $opts.dateText)
                                    .padding(.horizontal, 12).frame(height: 40)
                                    .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                        .padding(.top, 12)
                    }
                    .tint(Color.ink).font(.system(size: 15, weight: .semibold))
                    Button(role: .destructive) {
                        let k = opts.kind, f = opts.format, b = opts.bg, d = opts.drawn, c = opts.caption, w = opts.watermark, sd = opts.seed
                        opts = SouvenirOptions(kind: k, format: f, bg: b, drawn: d, caption: c, watermark: w, seed: sd)
                    } label: {
                        Text(L("Đặt lại tùy chỉnh", "Reset customization")).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .padding(18)
            }
            .background(Color.paper)
            .navigationTitle(L("Tùy chỉnh", "Customize"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Xong", "Done")) { dismiss() } } }
        }
        .preferredColorScheme(.light)
    }
}
