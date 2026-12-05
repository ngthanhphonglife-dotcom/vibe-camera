import CoreImage
import UIKit

/// Bộ xử lý ảnh: phần "điểm ảnh" dùng bảng màu 3D (giống công thức bản web), phần không gian dùng Core Image.
enum FilterEngine {
    static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    static let context = CIContext(options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
    ])

    // MARK: Tham số điểm ảnh
    struct Effective {
        var a: Adjustments
        var mono: Double
        var sepia: Double
        var sT: [Double]
        var hT: [Double]
    }

    static func effective(_ s: EditState) -> Effective {
        let p = Presets.find(s.presetID)
        let t = s.presetAmount
        var a = s.adj
        var mono = 0.0, sepia = 0.0
        var sT = [0.0, 0.0, 0.0], hT = [0.0, 0.0, 0.0]
        if p.id != "none" {
            a = a.adding(p.d, scale: t)
            mono = p.mono ? t : 0
            sepia = p.sepia ? t : 0
            sT = p.shadowTone.map { $0 * t }
            hT = p.highlightTone.map { $0 * t }
        }
        return Effective(a: a, mono: mono, sepia: sepia, sT: sT, hT: hT)
    }

    struct Params: Hashable {
        var v: [Double]
    }

    static func params(_ e: Effective, _ c: CurveAdj) -> Params {
        Params(v: [e.a.exposure, e.a.brightness, e.a.contrast, e.a.highlights, e.a.shadows,
                   e.a.saturation, e.a.warmth, e.a.tint, e.a.fade, e.mono, e.sepia,
                   e.sT[0], e.sT[1], e.sT[2], e.hT[0], e.hT[1], e.hT[2],
                   c.shadows, c.mids, c.lights, c.r, c.g, c.b])
    }

    // MARK: Đường cong
    static func monotone(_ xs: [Double], _ ys: [Double]) -> [Double] {
        let n = xs.count
        var dx = [Double](repeating: 0, count: n - 1)
        var m = [Double](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) {
            dx[i] = xs[i + 1] - xs[i]
            m[i] = (ys[i + 1] - ys[i]) / dx[i]
        }
        var t = [Double](repeating: 0, count: n)
        t[0] = m[0]
        t[n - 1] = m[n - 2]
        if n > 2 {
            for i in 1..<(n - 1) {
                t[i] = (m[i - 1] * m[i] <= 0) ? 0 : (m[i - 1] + m[i]) / 2
            }
        }
        for i in 0..<(n - 1) {
            if m[i] == 0 {
                t[i] = 0
                t[i + 1] = 0
            } else {
                let a = t[i] / m[i]
                let b = t[i + 1] / m[i]
                let h = a * a + b * b
                if h > 9 {
                    let k = 3 / h.squareRoot()
                    t[i] = k * a * m[i]
                    t[i + 1] = k * b * m[i]
                }
            }
        }
        var out = [Double](repeating: 0, count: 256)
        var seg = 0
        for v in 0..<256 {
            let x = Double(v) / 255
            while seg < n - 2 && x > xs[seg + 1] { seg += 1 }
            let h = dx[seg]
            let u = min(1, max(0, (x - xs[seg]) / h))
            let u2 = u * u
            let u3 = u2 * u
            let y = (2 * u3 - 3 * u2 + 1) * ys[seg] + (u3 - 2 * u2 + u) * h * t[seg]
                + (-2 * u3 + 3 * u2) * ys[seg + 1] + (u3 - u2) * h * t[seg + 1]
            out[v] = min(1, max(0, y)) * 255
        }
        return out
    }

    static func curveLUT(_ c: CurveAdj, channelOffset: Double) -> [Double] {
        let s = c.shadows / 100 * 0.5
        let m = c.mids / 100 * 0.5
        let l = c.lights / 100 * 0.5
        func cl(_ v: Double) -> Double { min(1, max(0, v)) }
        let ys = [0, cl(0.25 + s + channelOffset * 0.5), cl(0.5 + m + channelOffset), cl(0.75 + l + channelOffset * 0.5), 1]
        return monotone([0, 0.25, 0.5, 0.75, 1], ys)
    }

    // MARK: Bảng màu 3D
    static var cubeCache: [Params: Data] = [:]
    static let lock = NSLock()

    static func cubeData(_ p: Params, _ c: CurveAdj) -> Data {
        lock.lock()
        if let d = cubeCache[p] { lock.unlock(); return d }
        lock.unlock()

        let v = p.v
        let expM = pow(2, v[0] / 100 * 1.5)
        let bri = v[1] * 0.9
        let con = max(0.05, 1 + v[2] / 100 * 0.9)
        let hi = v[3] / 100 * 60
        let sh = v[4] / 100 * 60
        let sat = max(0, 1 + v[5] / 100)
        let wr = v[6] * 0.25
        let tint = v[7] * 0.2
        let fade = v[8] / 100
        let mono = v[9], sepia = v[10]
        let s0 = v[11], s1 = v[12], s2 = v[13], h0 = v[14], h1 = v[15], h2 = v[16]
        let doHS = hi != 0 || sh != 0
        let doTone = [s0, s1, s2, h0, h1, h2].contains(where: { $0 != 0 })
        let lutR = curveLUT(c, channelOffset: c.r / 100 * 0.4)
        let lutG = curveLUT(c, channelOffset: c.g / 100 * 0.4)
        let lutB = curveLUT(c, channelOffset: c.b / 100 * 0.4)

        func idx(_ x: Double) -> Int { Int(min(255, max(0, x))) }

        let n = 33
        var data = [Float](repeating: 0, count: n * n * n * 4)
        var o = 0
        for bi in 0..<n {
            for gi in 0..<n {
                for ri in 0..<n {
                    var r = Double(ri) / Double(n - 1) * 255 * expM + bri
                    var g = Double(gi) / Double(n - 1) * 255 * expM + bri
                    var b = Double(bi) / Double(n - 1) * 255 * expM + bri
                    r = (r - 128) * con + 128
                    g = (g - 128) * con + 128
                    b = (b - 128) * con + 128
                    r += wr + tint * 0.3
                    b += -wr + tint * 0.3
                    g -= tint
                    var l = 0.299 * r + 0.587 * g + 0.114 * b
                    if doHS || doTone {
                        let ln = l < 0 ? 0 : (l > 255 ? 1 : l / 255)
                        if doHS {
                            let ad = hi * ln * ln + sh * (1 - ln) * (1 - ln)
                            r += ad; g += ad; b += ad
                        }
                        if doTone {
                            r += s0 * (1 - ln) + h0 * ln
                            g += s1 * (1 - ln) + h1 * ln
                            b += s2 * (1 - ln) + h2 * ln
                        }
                        l = 0.299 * r + 0.587 * g + 0.114 * b
                    }
                    r = l + (r - l) * sat
                    g = l + (g - l) * sat
                    b = l + (b - l) * sat
                    if mono > 0 {
                        r += (l - r) * mono
                        g += (l - g) * mono
                        b += (l - b) * mono
                    }
                    if sepia > 0 {
                        r += 38 * sepia
                        g += 14 * sepia
                        b -= 28 * sepia
                    }
                    r = lutR[idx(r)]
                    g = lutG[idx(g)]
                    b = lutB[idx(b)]
                    if fade > 0 {
                        let k = 1 - fade * 0.25
                        let off = fade * 42
                        r = r * k + off
                        g = g * k + off
                        b = b * k + off
                    }
                    data[o] = Float(min(1, max(0, r / 255)))
                    data[o + 1] = Float(min(1, max(0, g / 255)))
                    data[o + 2] = Float(min(1, max(0, b / 255)))
                    data[o + 3] = 1
                    o += 4
                }
            }
        }
        let d = data.withUnsafeBufferPointer { Data(buffer: $0) }
        lock.lock()
        if cubeCache.count > 12 { cubeCache.removeAll() }
        cubeCache[p] = d
        lock.unlock()
        return d
    }

    static func applyCube(_ img: CIImage, _ p: Params, _ c: CurveAdj) -> CIImage {
        let f = CIFilter(name: "CIColorCube")!
        f.setValue(img, forKey: kCIInputImageKey)
        f.setValue(33, forKey: "inputCubeDimension")
        f.setValue(cubeData(p, c), forKey: "inputCubeData")
        return f.outputImage ?? img
    }

    // MARK: Hình học
    static func normalize(_ i: CIImage) -> CIImage {
        i.transformed(by: CGAffineTransform(translationX: -i.extent.minX, y: -i.extent.minY))
    }

    static func geometry(_ src: CIImage, _ s: EditState) -> CIImage {
        var img = normalize(src)
        var q = s.rotation % 4
        while q > 0 {
            img = normalize(img.transformed(by: CGAffineTransform(rotationAngle: -.pi / 2)))
            q -= 1
        }
        if s.flipH {
            img = normalize(img.transformed(by: CGAffineTransform(scaleX: -1, y: 1)))
        }
        let zoom = max(1, min(6, s.cropZoom))
        if let ratio = s.aspect.ratio ?? (zoom > 1.001 ? Double(img.extent.width / img.extent.height) : nil) {
            let w = img.extent.width, h = img.extent.height
            var cw = w, ch = h
            if w / h > ratio { cw = h * ratio } else { ch = w / ratio }
            cw /= CGFloat(zoom); ch /= CGFloat(zoom)
            let cx = min(1, max(0, s.cropX)), cy = min(1, max(0, s.cropY))
            let rect = CGRect(x: ((w - cw) * cx).rounded(), y: ((h - ch) * (1 - cy)).rounded(), width: cw.rounded(), height: ch.rounded())
            img = normalize(img.cropped(to: rect))
        }
        return img
    }

    // MARK: Hiệu ứng
    static let leaks: [[(Double, Double, Double, Double, Double)]] = [
        [(0, 0.35, 255, 120, 40)],
        [(1, 0, 255, 60, 90)],
        [(0.7, 1.1, 255, 200, 60)],
        [(0, 0.8, 255, 90, 30), (1, 0.2, 255, 60, 140)]
    ]

    static func radialMask(_ ext: CGRect, cx: Double, cy: Double, radius: Double, feather: Double, invert: Bool) -> CIImage {
        let inner = CIColor(red: 1, green: 1, blue: 1, alpha: 1)
        let outer = CIColor(red: 0, green: 0, blue: 0, alpha: 1)
        let f = CIFilter(name: "CIRadialGradient")!
        f.setValue(CIVector(x: cx, y: cy), forKey: "inputCenter")
        f.setValue(max(0, radius * (1 - feather)), forKey: "inputRadius0")
        f.setValue(max(1, radius), forKey: "inputRadius1")
        f.setValue(invert ? outer : inner, forKey: "inputColor0")
        f.setValue(invert ? inner : outer, forKey: "inputColor1")
        return (f.outputImage ?? CIImage(color: outer)).cropped(to: ext)
    }

    /// Dựng ảnh hoàn chỉnh từ ảnh nguồn đã có hình học.
    static func render(_ input: CIImage, state s: EditState) -> CIImage {
        let ext = input.extent
        let w = Double(ext.width), h = Double(ext.height), mx = max(w, h)
        var img = input
        if s.auto {
            for f in img.autoAdjustmentFilters(options: [.redEye: false]) {
                f.setValue(img, forKey: kCIInputImageKey)
                img = f.outputImage ?? img
            }
        }
        let e = effective(s)
        img = applyCube(img, params(e, s.curve), s.curve)
        if s.presetID.hasPrefix("lut:"), let (n, data) = LUTStore.shared.cube(String(s.presetID.dropFirst(4))) {
            let lut = img.applyingFilter("CIColorCubeWithColorSpace", parameters: [
                "inputCubeDimension": n, "inputCubeData": data, "inputColorSpace": srgb
            ])
            img = s.presetAmount >= 0.999 ? lut : img.applyingFilter("CIDissolveTransition", parameters: [
                kCIInputTargetImageKey: lut, kCIInputTimeKey: s.presetAmount
            ])
        }

        if s.radial.on {
            var local = img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: s.radial.exposure / 100 * 1.5])
            local = local.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: max(0, 1 + s.radial.saturation / 100)])
            let mask = radialMask(ext, cx: s.radial.x * w, cy: (1 - s.radial.y) * h, radius: s.radial.size * mx, feather: s.radial.feather, invert: s.radial.invert)
            img = local.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: img, kCIInputMaskImageKey: mask])
        }
        if e.a.sharpness > 0.5 {
            img = img.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: e.a.sharpness / 100 * 1.2, kCIInputRadiusKey: 1.6])
        }
        if e.a.clarity > 0.5 {
            img = img.applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: min(150, mx / 40), kCIInputIntensityKey: e.a.clarity / 100 * 1.2])
        } else if e.a.clarity < -0.5 {
            let blurred = img.clampedToExtent().applyingGaussianBlur(sigma: mx / 140).cropped(to: ext)
            let a = min(1, -e.a.clarity / 100 * 0.7)
            let faded = blurred.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: a)])
            img = faded.composited(over: img)
        }
        if e.a.glow > 0.5 {
            let bloom = img.applyingFilter("CIBloom", parameters: [kCIInputRadiusKey: min(100, mx / 50), kCIInputIntensityKey: e.a.glow / 100])
            img = bloom.cropped(to: ext)
        }
        if abs(e.a.vignette) > 0.5 {
            img = img.applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: max(-1, min(1, e.a.vignette / 100 * 1.3)), kCIInputRadiusKey: 1.4])
        }
        if e.a.leak > 0.5 {
            let amt = e.a.leak / 100
            for L in leaks[max(0, min(leaks.count - 1, s.leakStyle))] {
                let f = CIFilter(name: "CIRadialGradient")!
                f.setValue(CIVector(x: L.0 * w, y: (1 - L.1) * h), forKey: "inputCenter")
                f.setValue(0, forKey: "inputRadius0")
                f.setValue(0.85 * w, forKey: "inputRadius1")
                f.setValue(CIColor(red: L.2 / 255 * amt, green: L.3 / 255 * amt, blue: L.4 / 255 * amt, alpha: 1), forKey: "inputColor0")
                f.setValue(CIColor(red: 0, green: 0, blue: 0, alpha: 1), forKey: "inputColor1")
                if let g = f.outputImage?.cropped(to: ext) {
                    img = g.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: img])
                }
            }
        }
        if e.a.grain > 0.5 {
            let k = min(1, e.a.grain / 100 * 0.28)
            if let noise = CIFilter(name: "CIRandomGenerator")?.outputImage?.cropped(to: ext) {
                let gray = noise.applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: k, y: 0, z: 0, w: 0),
                    "inputBVector": CIVector(x: k, y: 0, z: 0, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputBiasVector": CIVector(x: 0.5 - 0.5 * k, y: 0.5 - 0.5 * k, z: 0.5 - 0.5 * k, w: 1)
                ])
                img = gray.applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: img])
            }
        }
        return img.cropped(to: ext)
    }

    static func uiImage(_ ci: CIImage) -> UIImage? {
        guard let cg = context.createCGImage(ci, from: ci.extent, format: .RGBA8, colorSpace: srgb) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// Ảnh cuối (có chữ, tem ngày, khung).
    static func final(source: CIImage, state: EditState) -> UIImage? {
        let g = geometry(source, state)
        let r = render(g, state: state)
        guard let ui = uiImage(r) else { return nil }
        return Decorator.apply(ui, state: state)
    }
}

enum Decorator {
    static func apply(_ img: UIImage, state s: EditState) -> UIImage {
        let hasText = !s.text.text.isEmpty
        if s.frame == .none && !s.stampOn && !hasText { return img }
        let size = img.size
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let u = min(size.width, size.height)
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            img.draw(at: .zero)
            if hasText { drawText(s.text, size: size, u: u) }
            if s.stampOn { drawStamp(s, size: size, u: u) }
            drawFrame(s.frame, ctx: ctx.cgContext, size: size, u: u)
        }
    }

    static let textColors: [UIColor] = [.white, .black, UIColor(red: 0.95, green: 0.78, blue: 0.3, alpha: 1)]

    static func drawText(_ t: TextOverlay, size: CGSize, u: CGFloat) {
        let font = TextFonts.font(t.fontIndex, size: CGFloat(t.size) * u, bold: t.bold)
        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(0.5)
        shadow.shadowBlurRadius = u * 0.008
        shadow.shadowOffset = CGSize(width: 0, height: u * 0.003)
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: textColors[max(0, min(textColors.count - 1, t.colorIndex))],
            .shadow: shadow, .paragraphStyle: para
        ]
        let str = NSString(string: t.text)
        let bounds = str.boundingRect(with: CGSize(width: size.width * 0.9, height: size.height), options: [.usesLineFragmentOrigin], attributes: attrs, context: nil)
        let rect = CGRect(x: CGFloat(t.x) * size.width - bounds.width / 2, y: CGFloat(t.y) * size.height - bounds.height / 2, width: bounds.width, height: bounds.height)
        str.draw(with: rect, options: [.usesLineFragmentOrigin], attributes: attrs, context: nil)
    }

    static func drawStamp(_ s: EditState, size: CGSize, u: CGFloat) {
        var text = s.stampText
        if text.isEmpty {
            let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
            text = String(format: "'%02d %02d %02d", (c.year ?? 2026) % 100, c.month ?? 1, c.day ?? 1)
        }
        let colors: [UIColor] = [UIColor(red: 1, green: 0.54, blue: 0.12, alpha: 1), .white, UIColor(red: 0.49, green: 1, blue: 0.42, alpha: 1)]
        let col = colors[max(0, min(2, s.stampColor))]
        let font = UIFont.monospacedSystemFont(ofSize: u * 0.04, weight: .bold)
        let shadow = NSShadow()
        shadow.shadowColor = col
        shadow.shadowBlurRadius = u * 0.02
        shadow.shadowOffset = .zero
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: col, .shadow: shadow]
        let str = NSString(string: text)
        let ts = str.size(withAttributes: attrs)
        let mg = u * 0.04
        let x = (s.stampPos == 0 || s.stampPos == 2) ? mg : size.width - mg - ts.width
        let y = s.stampPos < 2 ? mg : size.height - mg - ts.height
        str.draw(at: CGPoint(x: x, y: y), withAttributes: attrs)
    }

    static func drawFrame(_ f: FrameStyle, ctx: CGContext, size: CGSize, u: CGFloat) {
        let w = size.width, h = size.height
        switch f {
        case .none:
            break
        case .white, .black:
            let b = u * 0.045
            ctx.setFillColor((f == .white ? UIColor(white: 0.98, alpha: 1) : UIColor(white: 0.04, alpha: 1)).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: b))
            ctx.fill(CGRect(x: 0, y: h - b, width: w, height: b))
            ctx.fill(CGRect(x: 0, y: b, width: b, height: h - 2 * b))
            ctx.fill(CGRect(x: w - b, y: b, width: b, height: h - 2 * b))
        case .polaroid:
            let b = u * 0.05, bb = u * 0.17
            ctx.setFillColor(UIColor(red: 0.957, green: 0.945, blue: 0.91, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: b))
            ctx.fill(CGRect(x: 0, y: h - bb, width: w, height: bb))
            ctx.fill(CGRect(x: 0, y: b, width: b, height: h - b - bb))
            ctx.fill(CGRect(x: w - b, y: b, width: b, height: h - b - bb))
        case .film:
            let bh = u * 0.1
            ctx.setFillColor(UIColor(white: 0.04, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: bh))
            ctx.fill(CGRect(x: 0, y: h - bh, width: w, height: bh))
            ctx.setFillColor(UIColor(white: 0.92, alpha: 1).cgColor)
            let hw = bh * 0.42, hh = bh * 0.3, gap = hw * 1.9
            var x = gap / 2
            while x < w {
                for y in [bh * 0.5 - hh / 2, h - bh * 0.5 - hh / 2] {
                    let p = UIBezierPath(roundedRect: CGRect(x: x, y: y, width: hw, height: hh), cornerRadius: hh * 0.25)
                    ctx.addPath(p.cgPath)
                    ctx.fillPath()
                }
                x += gap
            }
        }
    }
}
