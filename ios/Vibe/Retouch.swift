import SwiftUI
import CoreImage
import Vision
import UIKit

// MARK: - Tham số (nằm trong EditState nên hoàn tác / làm lại được)

struct EraseStroke: Equatable {
    var pts: [CGPoint]      // 0...1, gốc trên-trái, theo ảnh gốc (chưa xoay/cắt)
    var r: Double           // bán kính theo cạnh ngắn của ảnh
}

struct RetouchParams: Equatable {
    var smooth = 0.0        // da mịn
    var eyes = 0.0          // sáng mắt
    var teeth = 0.0         // trắng răng
    var jaw = 0.0           // thon cằm
    var faceSize = 0.0      // mặt nhỏ
    var eyeSize = 0.0       // mắt to
    var waist = 0.0         // thon eo
    var legs = 0.0          // chân dài
    var shoulders = 0.0     // thu nhỏ vai
    var bg = 0              // 0 giữ, 1 mờ, 2 trắng, 3 đen, 4 xám, 5 vàng
    var erase: [EraseStroke] = []

    var isIdentity: Bool { self == RetouchParams() }
    var usesFace: Bool { smooth > 0.5 || eyes > 0.5 || teeth > 0.5 || jaw > 0.5 || faceSize > 0.5 || eyeSize > 0.5 }
    var usesBody: Bool { waist > 0.5 || legs > 0.5 || shoulders > 0.5 }
}

// MARK: - Kết quả nhận diện (toạ độ chuẩn hoá 0...1, gốc trên-trái)

struct FaceInfo {
    var box: CGRect
    var contour: [CGPoint]
    var leftEye: [CGPoint]
    var rightEye: [CGPoint]
    var leftBrow: [CGPoint]
    var rightBrow: [CGPoint]
    var outerLips: [CGPoint]
    var innerLips: [CGPoint]
}

struct BodyInfo {
    var lShoulder: CGPoint?
    var rShoulder: CGPoint?
    var lHip: CGPoint?
    var rHip: CGPoint?
    var lAnkle: CGPoint?
    var rAnkle: CGPoint?
}

final class RetouchAnalysis {
    var faces: [FaceInfo] = []
    var bodies: [BodyInfo] = []
    var personMask: CIImage?
    var maskGray: [UInt8] = []
    var maskW = 0
    var maskH = 0
    var hasPerson = false

    /// Tìm mép trái / phải của người tại hàng yN (0...1), đi từ giữa thân ra.
    func edges(row yN: Double, centerX cxN: Double) -> (Double, Double)? {
        guard maskW > 4, maskH > 4, !maskGray.isEmpty else { return nil }
        guard yN.isFinite, cxN.isFinite else { return nil }
        let y = min(maskH - 1, max(0, Int(yN * Double(maskH))))
        let cx = min(maskW - 1, max(0, Int(cxN * Double(maskW))))
        if maskGray[y * maskW + cx] < 128 { return nil }
        var l = cx
        while l > 0 && maskGray[y * maskW + l - 1] >= 128 { l -= 1 }
        var r = cx
        while r < maskW - 1 && maskGray[y * maskW + r + 1] >= 128 { r += 1 }
        return (Double(l) / Double(maskW), Double(r) / Double(maskW))
    }
}

enum Analyzer {
    static func run(_ cg: CGImage) -> RetouchAnalysis {
        let a = RetouchAnalysis()
        let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])

        // Khuôn mặt
        let faceReq = VNDetectFaceLandmarksRequest()
        _ = try? handler.perform([faceReq])
        for obs in faceReq.results ?? [] {
            guard let lm = obs.landmarks else { continue }
            let bb = obs.boundingBox
            func conv(_ r: VNFaceLandmarkRegion2D?) -> [CGPoint] {
                guard let r = r else { return [] }
                return r.normalizedPoints.map { p in
                    CGPoint(x: bb.minX + p.x * bb.width, y: 1 - (bb.minY + p.y * bb.height))
                }
            }
            let f = FaceInfo(
                box: CGRect(x: bb.minX, y: 1 - bb.maxY, width: bb.width, height: bb.height),
                contour: conv(lm.faceContour),
                leftEye: conv(lm.leftEye), rightEye: conv(lm.rightEye),
                leftBrow: conv(lm.leftEyebrow), rightBrow: conv(lm.rightEyebrow),
                outerLips: conv(lm.outerLips), innerLips: conv(lm.innerLips))
            a.faces.append(f)
        }

        // Khung xương
        let poseReq = VNDetectHumanBodyPoseRequest()
        _ = try? handler.perform([poseReq])
        for obs in poseReq.results ?? [] {
            func pt(_ n: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
                guard let p = try? obs.recognizedPoint(n), p.confidence > 0.25 else { return nil }
                return CGPoint(x: p.location.x, y: 1 - p.location.y)
            }
            a.bodies.append(BodyInfo(
                lShoulder: pt(.leftShoulder), rShoulder: pt(.rightShoulder),
                lHip: pt(.leftHip), rHip: pt(.rightHip),
                lAnkle: pt(.leftAnkle), rAnkle: pt(.rightAnkle)))
        }

        // Tách người khỏi nền
        let segReq = VNGeneratePersonSegmentationRequest()
        segReq.qualityLevel = .accurate
        segReq.outputPixelFormat = kCVPixelFormatType_OneComponent8
        _ = try? handler.perform([segReq])
        if let pb = (segReq.results?.first as? VNPixelBufferObservation)?.pixelBuffer {
            let ci = CIImage(cvPixelBuffer: pb)
            a.personMask = ci
            if let bm = Pix.bitmap(ci) {
                var gray = [UInt8](repeating: 0, count: bm.w * bm.h)
                var count = 0
                for i in 0..<(bm.w * bm.h) {
                    let v = max(bm.data[i * 4], max(bm.data[i * 4 + 1], bm.data[i * 4 + 2]))
                    gray[i] = v
                    if v >= 128 { count += 1 }
                }
                a.maskGray = gray
                a.maskW = bm.w
                a.maskH = bm.h
                a.hasPerson = Double(count) > Double(bm.w * bm.h) * 0.02
            }
        }
        return a
    }
}

// MARK: - Tiện ích điểm ảnh

enum Pix {
    static func bitmap(_ ci: CIImage) -> (data: [UInt8], w: Int, h: Int)? {
        let n = FilterEngine.normalize(ci)
        let w = Int(n.extent.width.rounded()), h = Int(n.extent.height.rounded())
        guard w > 0, h > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        buf.withUnsafeMutableBytes { p in
            if let base = p.baseAddress {
                FilterEngine.context.render(n, toBitmap: base, rowBytes: w * 4,
                                            bounds: CGRect(x: 0, y: 0, width: w, height: h),
                                            format: .RGBA8, colorSpace: FilterEngine.srgb)
            }
        }
        return (buf, w, h)
    }

    static func image(_ data: [UInt8], w: Int, h: Int) -> CIImage {
        CIImage(bitmapData: Data(data), bytesPerRow: w * 4, size: CGSize(width: w, height: h),
                format: .RGBA8, colorSpace: FilterEngine.srgb)
    }

    static func grayImage(_ data: [UInt8], w: Int, h: Int) -> CIImage? {
        var d = data
        let cg: CGImage? = d.withUnsafeMutableBytes { p in
            guard let ctx = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
            return ctx.makeImage()
        }
        guard let c = cg else { return nil }
        return CIImage(cgImage: c)
    }
}

// MARK: - Mặt nạ vẽ từ đa giác

struct MaskShape {
    var pts: [CGPoint]      // chuẩn hoá 0...1, gốc trên-trái
    var white: Bool
    var grow: CGFloat = 0   // nở viền (tỉ lệ cạnh dài)
}

enum Mask {
    static func image(extent: CGRect, shapes: [MaskShape], blur: CGFloat) -> CIImage {
        let W = extent.width, H = extent.height
        let k = min(1, 768 / max(W, H))
        let mw = max(2, Int((W * k).rounded())), mh = max(2, Int((H * k).rounded()))
        var data = [UInt8](repeating: 0, count: mw * mh)
        let cg: CGImage? = data.withUnsafeMutableBytes { p in
            guard let ctx = CGContext(data: p.baseAddress, width: mw, height: mh, bitsPerComponent: 8, bytesPerRow: mw,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
            ctx.translateBy(x: 0, y: CGFloat(mh))
            ctx.scaleBy(x: 1, y: -1)
            ctx.setLineJoin(.round)
            for s in shapes where s.pts.count >= 3 {
                let col = CGColor(gray: s.white ? 1 : 0, alpha: 1)
                ctx.setFillColor(col)
                ctx.setStrokeColor(col)
                ctx.beginPath()
                for (i, p) in s.pts.enumerated() {
                    let pt = CGPoint(x: p.x * CGFloat(mw), y: p.y * CGFloat(mh))
                    if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
                }
                ctx.closePath()
                ctx.fillPath()
                if s.grow > 0 {
                    ctx.setLineWidth(max(1, s.grow * CGFloat(max(mw, mh)) * 2))
                    ctx.beginPath()
                    for (i, p) in s.pts.enumerated() {
                        let pt = CGPoint(x: p.x * CGFloat(mw), y: p.y * CGFloat(mh))
                        if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
                    }
                    ctx.closePath()
                    ctx.strokePath()
                }
            }
            return ctx.makeImage()
        }
        guard let g = cg else { return CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: W, height: H)) }
        var ci = CIImage(cgImage: g).transformed(by: CGAffineTransform(scaleX: W / CGFloat(mw), y: H / CGFloat(mh)))
        let box = CGRect(x: 0, y: 0, width: W, height: H)
        if blur > 0.1 {
            ci = ci.clampedToExtent().applyingGaussianBlur(sigma: Double(blur)).cropped(to: box)
        }
        return ci.cropped(to: box)
    }
}

// MARK: - Làm đẹp (da, mắt, răng) và nền

enum Beauty {
    static func scaleMask(_ m: CIImage, _ a: Double) -> CIImage {
        let v = CIVector(x: CGFloat(a), y: 0, z: 0, w: 0)
        let g = CIVector(x: 0, y: CGFloat(a), z: 0, w: 0)
        let b = CIVector(x: 0, y: 0, z: CGFloat(a), w: 0)
        return m.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": v, "inputGVector": g, "inputBVector": b,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
        ])
    }

    static func skinPolygon(_ f: FaceInfo) -> [CGPoint] {
        guard f.contour.count >= 5 else { return [] }
        var brows = f.leftBrow + f.rightBrow
        if brows.isEmpty { brows = [CGPoint(x: f.box.midX, y: f.box.minY + f.box.height * 0.3)] }
        let browTop = brows.map { $0.y }.min() ?? f.box.minY
        let lift = f.box.height * 0.30
        let first = f.contour.first!, last = f.contour.last!
        var poly = f.contour
        poly.append(CGPoint(x: last.x, y: min(last.y, browTop) - lift * 0.55))
        poly.append(CGPoint(x: f.box.midX, y: browTop - lift))
        poly.append(CGPoint(x: first.x, y: min(first.y, browTop) - lift * 0.55))
        return poly.map { CGPoint(x: min(1, max(0, $0.x)), y: min(1, max(0, $0.y))) }
    }

    static func apply(_ img: CIImage, _ p: RetouchParams, _ an: RetouchAnalysis) -> CIImage {
        let ext = img.extent
        let mx = Double(max(ext.width, ext.height))
        var out = img

        if p.smooth > 0.5 {
            let a = p.smooth / 100
            var shapes: [MaskShape] = []
            for f in an.faces {
                let poly = skinPolygon(f)
                if poly.isEmpty { continue }
                shapes.append(MaskShape(pts: poly, white: true))
                shapes.append(MaskShape(pts: f.leftEye, white: false, grow: 0.006))
                shapes.append(MaskShape(pts: f.rightEye, white: false, grow: 0.006))
                shapes.append(MaskShape(pts: f.leftBrow, white: false, grow: 0.004))
                shapes.append(MaskShape(pts: f.rightBrow, white: false, grow: 0.004))
                shapes.append(MaskShape(pts: f.outerLips, white: false, grow: 0.004))
            }
            if !shapes.isEmpty {
                let m = Mask.image(extent: ext, shapes: shapes, blur: CGFloat(mx * 0.004))
                let sigma = mx * (0.0035 + 0.006 * a)
                let blurred = img.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: ext)
                // giữ lại một phần chi tiết để da không bị "nhựa"
                let keep = blurred.applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: 1, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.72),
                    "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
                ]).composited(over: img)
                out = keep.applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: out,
                    kCIInputMaskImageKey: scaleMask(m, min(1, a * 1.1))
                ])
            }
        }

        if p.eyes > 0.5 {
            let a = p.eyes / 100
            var shapes: [MaskShape] = []
            for f in an.faces {
                shapes.append(MaskShape(pts: f.leftEye, white: true, grow: 0.003))
                shapes.append(MaskShape(pts: f.rightEye, white: true, grow: 0.003))
            }
            if !shapes.isEmpty {
                let m = Mask.image(extent: ext, shapes: shapes, blur: CGFloat(mx * 0.003))
                let bright = out.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.55 * a])
                    .applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: 0.7 * a])
                out = bright.applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: out,
                    kCIInputMaskImageKey: m
                ])
            }
        }

        if p.teeth > 0.5 {
            let a = p.teeth / 100
            var shapes: [MaskShape] = []
            for f in an.faces where f.innerLips.count >= 3 {
                shapes.append(MaskShape(pts: f.innerLips, white: true))
            }
            if !shapes.isEmpty {
                let mouth = Mask.image(extent: ext, shapes: shapes, blur: CGFloat(mx * 0.0015))
                // chỉ tác động vào vùng sáng (răng), không chạm lưỡi / bên trong miệng tối
                let gray = out.applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 0.299 * 5, y: 0.299 * 5, z: 0.299 * 5, w: 0),
                    "inputGVector": CIVector(x: 0.587 * 5, y: 0.587 * 5, z: 0.587 * 5, w: 0),
                    "inputBVector": CIVector(x: 0.114 * 5, y: 0.114 * 5, z: 0.114 * 5, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                    "inputBiasVector": CIVector(x: -2.0, y: -2.0, z: -2.0, w: 0)
                ]).applyingFilter("CIColorClamp", parameters: [
                    "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
                ])
                let tm = gray.applyingFilter("CIMultiplyBlendMode", parameters: [kCIInputBackgroundImageKey: mouth])
                let white = out.applyingFilter("CIColorControls", parameters: [
                    kCIInputSaturationKey: 1 - 0.75 * a,
                    kCIInputBrightnessKey: 0.10 * a,
                    kCIInputContrastKey: 1.0
                ])
                out = white.applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: out,
                    kCIInputMaskImageKey: tm
                ])
            }
        }
        return out.cropped(to: ext)
    }

    static func background(_ img: CIImage, mode: Int, _ an: RetouchAnalysis) -> CIImage {
        guard mode != 0, an.hasPerson, let mask0 = an.personMask else { return img }
        let ext = img.extent
        let me = mask0.extent
        var mask = mask0.transformed(by: CGAffineTransform(scaleX: ext.width / me.width, y: ext.height / me.height))
        mask = mask.clampedToExtent().applyingGaussianBlur(sigma: Double(max(ext.width, ext.height)) * 0.0015).cropped(to: ext)
        let bgImage: CIImage
        switch mode {
        case 1:
            let r = Double(max(ext.width, ext.height)) * 0.018
            bgImage = img.clampedToExtent().applyingGaussianBlur(sigma: r).cropped(to: ext)
        case 2: bgImage = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: ext)
        case 3: bgImage = CIImage(color: CIColor(red: 0.04, green: 0.04, blue: 0.045)).cropped(to: ext)
        case 4: bgImage = CIImage(color: CIColor(red: 0.62, green: 0.62, blue: 0.64)).cropped(to: ext)
        default: bgImage = CIImage(color: CIColor(red: 0.93, green: 0.80, blue: 0.45)).cropped(to: ext)
        }
        return img.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: bgImage,
            kCIInputMaskImageKey: mask
        ]).cropped(to: ext)
    }
}

// MARK: - Chỉnh mặt và dáng (kéo méo cục bộ trên CPU)

enum Warp {
    struct Push { var cx: Double; var cy: Double; var vx: Double; var vy: Double; var r: Double }
    struct Bulge { var cx: Double; var cy: Double; var r: Double; var k: Double }
    struct Leg { var y0: Double; var y1: Double; var k: Double }

    struct Plan {
        var pushes: [Push] = []
        var bulges: [Bulge] = []
        var leg: Leg?
        var isEmpty: Bool { pushes.isEmpty && bulges.isEmpty && leg == nil }
    }

    static func plan(width W: Double, height H: Double, _ p: RetouchParams, _ an: RetouchAnalysis) -> Plan {
        var plan = Plan()

        for f in an.faces where f.contour.count >= 5 {
            let fw = Double(f.box.width) * W, fh = Double(f.box.height) * H
            let cx = Double(f.box.midX) * W
            let cyFace = Double(f.box.minY + f.box.height * 0.55) * H
            let lowerY = Double(f.box.minY + f.box.height * 0.5) * H

            if p.jaw > 0.5 {
                let s = p.jaw / 100
                let lower = f.contour.filter { Double($0.y) * H > lowerY }
                let norm = 3.0 / Double(max(3, lower.count))
                for pt in lower {
                    let px = Double(pt.x) * W, py = Double(pt.y) * H
                    plan.pushes.append(Push(cx: px, cy: py, vx: (cx - px) * 0.16 * s * norm, vy: -fh * 0.012 * s * norm,
                                            r: fw * 0.26))
                }
            }
            if p.faceSize > 0.5 {
                let s = p.faceSize / 100
                let norm = 4.0 / Double(max(4, f.contour.count))
                for pt in f.contour {
                    let px = Double(pt.x) * W, py = Double(pt.y) * H
                    plan.pushes.append(Push(cx: px, cy: py, vx: (cx - px) * 0.10 * s * norm, vy: (cyFace - py) * 0.05 * s * norm,
                                            r: fw * 0.28))
                }
            }
            if p.eyeSize > 0.5 {
                let s = p.eyeSize / 100
                for eye in [f.leftEye, f.rightEye] where eye.count >= 3 {
                    let xs = eye.map { Double($0.x) * W }, ys = eye.map { Double($0.y) * H }
                    let ex = (xs.min()! + xs.max()!) / 2, ey = (ys.min()! + ys.max()!) / 2
                    let ew = xs.max()! - xs.min()!
                    plan.bulges.append(Bulge(cx: ex, cy: ey, r: max(8, ew * 1.1), k: 0.22 * s))
                }
            }
        }

        if p.usesBody, let b = an.bodies.first(where: { $0.lShoulder != nil && $0.rShoulder != nil && $0.lHip != nil && $0.rHip != nil }),
           let ls = b.lShoulder, let rs = b.rShoulder, let lh = b.lHip, let rh = b.rHip {
            let sy = Double(ls.y + rs.y) / 2, hy = Double(lh.y + rh.y) / 2
            let torso = hy - sy
            let cxN = Double(ls.x + rs.x + lh.x + rh.x) / 4
            if torso > 0.04 {
                if p.waist > 0.5, let (l, r) = an.edges(row: sy + torso * 0.68, centerX: cxN), r - l > 0.05 {
                    let s = p.waist / 100
                    let bw = (r - l) * W
                    let rad = torso * H * 0.6
                    let y = (sy + torso * 0.68) * H
                    plan.pushes.append(Push(cx: l * W, cy: y, vx: bw * 0.11 * s, vy: 0, r: rad))
                    plan.pushes.append(Push(cx: r * W, cy: y, vx: -bw * 0.11 * s, vy: 0, r: rad))
                }
                if p.shoulders > 0.5, let (l, r) = an.edges(row: sy + torso * 0.05, centerX: cxN), r - l > 0.05 {
                    let s = p.shoulders / 100
                    let bw = (r - l) * W
                    let rad = max(bw * 0.35, torso * H * 0.4)
                    let y = (sy + torso * 0.05) * H
                    plan.pushes.append(Push(cx: l * W, cy: y, vx: bw * 0.07 * s, vy: 0, r: rad))
                    plan.pushes.append(Push(cx: r * W, cy: y, vx: -bw * 0.07 * s, vy: 0, r: rad))
                }
                if p.legs > 0.5 {
                    let s = p.legs / 100
                    var ay: Double
                    let ankles = [b.lAnkle, b.rAnkle].compactMap { $0 }
                    if ankles.isEmpty { ay = min(1.0, hy + torso * 1.9) } else { ay = Double(ankles.map { $0.y }.reduce(0, +)) / Double(ankles.count) }
                    ay = min(1.0, ay)
                    if ay > hy + 0.05 {
                        plan.leg = Leg(y0: hy * H, y1: ay * H, k: 0.10 * s)
                    }
                }
            }
        }
        return plan
    }

    static func apply(_ img: CIImage, plan: Plan) -> CIImage {
        guard !plan.isEmpty, let bm = Pix.bitmap(img) else { return img }
        let w = bm.w, h = bm.h
        var x0 = Double(w), y0 = Double(h), x1 = 0.0, y1 = 0.0
        for p in plan.pushes {
            x0 = min(x0, p.cx - p.r); y0 = min(y0, p.cy - p.r)
            x1 = max(x1, p.cx + p.r); y1 = max(y1, p.cy + p.r)
        }
        for b in plan.bulges {
            x0 = min(x0, b.cx - b.r); y0 = min(y0, b.cy - b.r)
            x1 = max(x1, b.cx + b.r); y1 = max(y1, b.cy + b.r)
        }
        var srcRow: [Double] = []
        if let l = plan.leg {
            x0 = 0; x1 = Double(w)
            y0 = min(y0, l.y0 - Double(h) * 0.05)
            y1 = Double(h)
            srcRow = legTable(h: h, leg: l)
        }
        let ix0 = max(0, Int(x0)), iy0 = max(0, Int(y0))
        let ix1 = min(w, Int(x1) + 1), iy1 = min(h, Int(y1) + 1)
        if ix1 <= ix0 || iy1 <= iy0 { return img }

        let src = bm.data
        var out = bm.data
        let pushes = plan.pushes, bulges = plan.bulges
        let hasLeg = plan.leg != nil

        src.withUnsafeBufferPointer { sp in
            out.withUnsafeMutableBufferPointer { op in
                for y in iy0..<iy1 {
                    for x in ix0..<ix1 {
                        var qx = Double(x), qy = Double(y)
                        for pu in pushes {
                            let dx = qx - pu.cx, dy = qy - pu.cy
                            let d2 = dx * dx + dy * dy
                            let r2 = pu.r * pu.r
                            if d2 < r2 {
                                let t = 1 - d2 / r2
                                let wgt = t * t
                                qx -= pu.vx * wgt
                                qy -= pu.vy * wgt
                            }
                        }
                        for bu in bulges {
                            let dx = qx - bu.cx, dy = qy - bu.cy
                            let d2 = dx * dx + dy * dy
                            let r2 = bu.r * bu.r
                            if d2 < r2 {
                                let t = 1 - d2 / r2
                                let f = 1 - bu.k * t * t
                                qx = bu.cx + dx * f
                                qy = bu.cy + dy * f
                            }
                        }
                        if hasLeg {
                            let yy = min(Double(h - 2), max(0, qy))
                            let i = Int(yy)
                            let t = yy - Double(i)
                            qy = srcRow[i] * (1 - t) + srcRow[i + 1] * t
                        }
                        if !qx.isFinite || !qy.isFinite { qx = Double(x); qy = Double(y) }
                        // lấy mẫu song tuyến
                        let sx = min(Double(w - 1) - 0.001, max(0, qx))
                        let sy = min(Double(h - 1) - 0.001, max(0, qy))
                        let ix = Int(sx), iy = Int(sy)
                        let fx = sx - Double(ix), fy = sy - Double(iy)
                        let a = (iy * w + ix) * 4
                        let b = a + 4
                        let c = a + w * 4
                        let d = c + 4
                        let o = (y * w + x) * 4
                        for ch in 0..<4 {
                            let top = Double(sp[a + ch]) * (1 - fx) + Double(sp[b + ch]) * fx
                            let bot = Double(sp[c + ch]) * (1 - fx) + Double(sp[d + ch]) * fx
                            let val = top * (1 - fy) + bot * fy
                            op[o + ch] = val.isFinite ? UInt8(max(0, min(255, val))) : sp[a + ch]
                        }
                    }
                }
            }
        }
        return Pix.image(out, w: w, h: h)
    }

    /// Bảng: hàng ảnh ra (d) -> hàng ảnh nguồn, kéo giãn đoạn từ hông đến mắt cá.
    static func legTable(h: Int, leg: Leg) -> [Double] {
        func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
            let t = min(1, max(0, (x - a) / max(1e-6, b - a)))
            return t * t * (3 - 2 * t)
        }
        let m = Double(h) * 0.04
        var dest = [Double](repeating: 0, count: h + 2)
        for i in 0...h {
            let y = Double(i) + 0.5
            let sm = smooth(leg.y0 - m, leg.y0 + m, y) * (1 - smooth(leg.y1 - m, leg.y1 + m, y))
            dest[i + 1] = dest[i] + 1 + leg.k * sm
        }
        var srcRow = [Double](repeating: 0, count: h + 2)
        var i = 0
        for d in 0..<(h + 2) {
            let dd = Double(d)
            while i < h && dest[i + 1] <= dd { i += 1 }
            let span = max(1e-6, dest[i + 1] - dest[i])
            srcRow[d] = min(Double(h - 1), Double(i) + (dd - dest[i]) / span)
        }
        return srcRow
    }
}

// MARK: - Xóa vật thể (tô vẽ, tự điền theo vùng xung quanh)

enum Inpaint {
    struct RNG {
        var s: UInt64 = 0x9E3779B97F4A7C15
        mutating func next() -> Int {
            s ^= s << 13; s ^= s >> 7; s ^= s << 17
            return Int(truncatingIfNeeded: s >> 33)
        }
    }

    /// px: RGBA8. unknown: true = vùng cần điền.
    static func fill(_ px: inout [UInt8], w: Int, h: Int, unknown: [Bool]) {
        let n = w * h
        var known = unknown.map { !$0 }
        let known0 = known
        var remaining = 0
        for u in unknown where u { remaining += 1 }
        if remaining == 0 || remaining == n { return }

        // ảnh tích phân đếm ô chưa biết, để kiểm tra nhanh một khối 7x7 có sạch không
        let R = 3
        let iw = w + 1
        var integ = [Int32](repeating: 0, count: iw * (h + 1))
        for y in 0..<h {
            var row: Int32 = 0
            for x in 0..<w {
                row += known0[y * w + x] ? 0 : 1
                integ[(y + 1) * iw + x + 1] = integ[y * iw + x + 1] + row
            }
        }
        func clean(_ cx: Int, _ cy: Int) -> Bool {
            let xa = cx - R, ya = cy - R, xb = cx + R + 1, yb = cy + R + 1
            if xa < 0 || ya < 0 || xb > w || yb > h { return false }
            return integ[yb * iw + xb] - integ[ya * iw + xb] - integ[yb * iw + xa] + integ[ya * iw + xa] == 0
        }

        var minX = w, minY = h, maxX = 0, maxY = 0
        for y in 0..<h { for x in 0..<w where unknown[y * w + x] {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        } }
        let sr = max(36, max(maxX - minX, maxY - minY))
        var bestSrc = [Int32](repeating: -1, count: n)
        var rng = RNG()

        var tdx = [Int](repeating: 0, count: 49)
        var tdy = [Int](repeating: 0, count: 49)
        var tr = [Int](repeating: 0, count: 49)
        var tg = [Int](repeating: 0, count: 49)
        var tb = [Int](repeating: 0, count: 49)

        var guardLoops = 0
        while remaining > 0 && guardLoops < 400 {
            guardLoops += 1
            var frontier: [Int] = []
            let y0 = max(0, minY - 1), y1 = min(h - 1, maxY + 1)
            let x0 = max(0, minX - 1), x1 = min(w - 1, maxX + 1)
            for y in y0...y1 {
                for x in x0...x1 {
                    let i = y * w + x
                    if known[i] { continue }
                    if (x > 0 && known[i - 1]) || (x < w - 1 && known[i + 1]) || (y > 0 && known[i - w]) || (y < h - 1 && known[i + w]) {
                        frontier.append(i)
                    }
                }
            }
            if frontier.isEmpty { break }

            for t in frontier {
                let tx = t % w, ty = t / w
                // gom các điểm đã biết quanh t
                var cnt = 0
                for dy in -R...R {
                    let yy = ty + dy
                    if yy < 0 || yy >= h { continue }
                    for dx in -R...R {
                        let xx = tx + dx
                        if xx < 0 || xx >= w { continue }
                        let j = yy * w + xx
                        if known[j] {
                            tdx[cnt] = dx; tdy[cnt] = dy
                            tr[cnt] = Int(px[j * 4]); tg[cnt] = Int(px[j * 4 + 1]); tb[cnt] = Int(px[j * 4 + 2])
                            cnt += 1
                        }
                    }
                }
                var bestScore = Int.max
                var best = -1

                func score(_ cx: Int, _ cy: Int) {
                    if !clean(cx, cy) { return }
                    var s = 0
                    for k in 0..<cnt {
                        let j = ((cy + tdy[k]) * w + cx + tdx[k]) * 4
                        let dr = Int(px[j]) - tr[k], dg = Int(px[j + 1]) - tg[k], db = Int(px[j + 2]) - tb[k]
                        s += dr * dr + dg * dg + db * db
                        if s >= bestScore { return }
                    }
                    bestScore = s
                    best = cy * w + cx
                }

                // 1) kế thừa nguồn của các điểm lân cận đã điền
                let nbrs = [(-1, 0), (1, 0), (0, -1), (0, 1)]
                for (ox, oy) in nbrs {
                    let nx = tx + ox, ny = ty + oy
                    if nx < 0 || ny < 0 || nx >= w || ny >= h { continue }
                    let b = bestSrc[ny * w + nx]
                    if b >= 0 {
                        score(Int(b) % w - ox, Int(b) / w - oy)
                    }
                }
                // 2) thử ngẫu nhiên quanh vùng và toàn ảnh
                for _ in 0..<70 {
                    let cx = tx + rng.next() % (2 * sr + 1) - sr
                    let cy = ty + rng.next() % (2 * sr + 1) - sr
                    if cx >= R && cy >= R && cx < w - R && cy < h - R { score(cx, cy) }
                }
                for _ in 0..<20 {
                    score(R + rng.next() % max(1, w - 2 * R), R + rng.next() % max(1, h - 2 * R))
                }
                // 3) tinh chỉnh quanh kết quả tốt nhất
                if best >= 0 {
                    let bx = best % w, by = best / w
                    for _ in 0..<12 {
                        score(bx + rng.next() % 7 - 3, by + rng.next() % 7 - 3)
                    }
                }

                if best >= 0 {
                    px[t * 4] = px[best * 4]; px[t * 4 + 1] = px[best * 4 + 1]; px[t * 4 + 2] = px[best * 4 + 2]
                    bestSrc[t] = Int32(best)
                } else if cnt > 0 {
                    var sr0 = 0, sg0 = 0, sb0 = 0
                    for k in 0..<cnt { sr0 += tr[k]; sg0 += tg[k]; sb0 += tb[k] }
                    px[t * 4] = UInt8(sr0 / cnt); px[t * 4 + 1] = UInt8(sg0 / cnt); px[t * 4 + 2] = UInt8(sb0 / cnt)
                }
                px[t * 4 + 3] = 255
                known[t] = true
                remaining -= 1
            }
        }
    }
}

enum Eraser {
    private static let lock = NSLock()
    private static var cache: (key: String, filled: CIImage, mask: CIImage)?

    private static func key(_ s: [EraseStroke], _ w: Int, _ h: Int) -> String {
        var k = "\(w)x\(h)|"
        for st in s {
            k += String(format: "%.4f:", st.r)
            for p in st.pts { k += String(format: "%.3f,%.3f;", Double(p.x), Double(p.y)) }
            k += "|"
        }
        return k
    }

    static func workSize(_ ext: CGRect) -> (Int, Int, Double) {
        let W = Double(ext.width), H = Double(ext.height)
        let k = min(1.0, 1400.0 / max(W, H))
        return (max(8, Int((W * k).rounded())), max(8, Int((H * k).rounded())), k)
    }

    static func isCached(_ strokes: [EraseStroke], extent: CGRect) -> Bool {
        let (ww, wh, _) = workSize(extent)
        lock.lock(); defer { lock.unlock() }
        return cache?.key == key(strokes, ww, wh)
    }

    static func maskBytes(_ strokes: [EraseStroke], w: Int, h: Int) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: w * h)
        data.withUnsafeMutableBytes { p in
            guard let ctx = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            let ms = CGFloat(min(w, h))
            for s in strokes where !s.pts.isEmpty {
                ctx.setLineWidth(max(3, CGFloat(s.r) * ms * 2))
                ctx.beginPath()
                let first = CGPoint(x: s.pts[0].x * CGFloat(w), y: s.pts[0].y * CGFloat(h))
                ctx.move(to: first)
                if s.pts.count == 1 { ctx.addLine(to: first) }
                for p in s.pts.dropFirst() { ctx.addLine(to: CGPoint(x: p.x * CGFloat(w), y: p.y * CGFloat(h))) }
                ctx.strokePath()
            }
        }
        return data
    }

    static func apply(_ img: CIImage, strokes: [EraseStroke]) -> CIImage {
        let ext = img.extent
        let (ww, wh, k) = workSize(ext)
        let kkey = key(strokes, ww, wh)

        lock.lock()
        let hit = (cache?.key == kkey) ? cache : nil
        lock.unlock()

        var filled: CIImage
        var mask: CIImage
        if let h = hit {
            filled = h.filled; mask = h.mask
        } else {
            let small = k < 0.999 ? img.transformed(by: CGAffineTransform(scaleX: CGFloat(ww) / ext.width, y: CGFloat(wh) / ext.height)) : img
            guard var bm = Pix.bitmap(small) else { return img }
            let w = bm.w, h = bm.h
            let raw = maskBytes(strokes, w: w, h: h)
            // nở vùng tô thêm vài điểm ảnh để xoá sạch mép
            let rad = 3
            var unknown = [Bool](repeating: false, count: w * h)
            var grown = [UInt8](repeating: 0, count: w * h)
            for y in 0..<h {
                for x in 0..<w where raw[y * w + x] > 127 {
                    for dy in -rad...rad {
                        let yy = y + dy
                        if yy < 0 || yy >= h { continue }
                        for dx in -rad...rad {
                            let xx = x + dx
                            if xx < 0 || xx >= w { continue }
                            unknown[yy * w + xx] = true
                            grown[yy * w + xx] = 255
                        }
                    }
                }
            }
            Inpaint.fill(&bm.data, w: w, h: h, unknown: unknown)
            filled = Pix.image(bm.data, w: w, h: h)
            var m = Pix.grayImage(grown, w: w, h: h) ?? CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: w, height: h))
            m = m.clampedToExtent().applyingGaussianBlur(sigma: 1.6).cropped(to: CGRect(x: 0, y: 0, width: w, height: h))
            mask = m
            lock.lock(); cache = (kkey, filled, mask); lock.unlock()
        }

        let up = CGAffineTransform(scaleX: ext.width / CGFloat(ww), y: ext.height / CGFloat(wh))
        let box = CGRect(x: 0, y: 0, width: ext.width, height: ext.height)
        let f2 = filled.transformed(by: up).cropped(to: box)
        let m2 = mask.transformed(by: up).cropped(to: box)
        return f2.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: img,
            kCIInputMaskImageKey: m2
        ]).cropped(to: box)
    }
}

// MARK: - Điểm vào

enum Retouch {
    static func apply(_ src: CIImage, _ p: RetouchParams, analysis an: RetouchAnalysis?) -> CIImage {
        if p.isIdentity { return src }
        var img = FilterEngine.normalize(src)
        let ext = img.extent
        if !p.erase.isEmpty { img = Eraser.apply(img, strokes: p.erase) }
        guard let an = an else { return img.cropped(to: ext) }
        if p.bg != 0 { img = Beauty.background(img, mode: p.bg, an) }
        if p.usesFace && !an.faces.isEmpty { img = Beauty.apply(img, p, an) }
        if p.usesBody || p.jaw > 0.5 || p.faceSize > 0.5 || p.eyeSize > 0.5 {
            // Ảnh quá lớn: thu về tối đa 2400px để chỉnh dáng khỏi tốn bộ nhớ / treo máy
            let big = max(ext.width, ext.height)
            if big > 2400 {
                let k = 2400 / big
                img = img.transformed(by: CGAffineTransform(scaleX: k, y: k))
                img = FilterEngine.normalize(img)
            }
            let e2 = img.extent
            let plan = Warp.plan(width: Double(e2.width), height: Double(e2.height), p, an)
            if !plan.isEmpty { img = Warp.apply(img, plan: plan) }
            return img.cropped(to: img.extent)
        }
        return img.cropped(to: ext)
    }
}
