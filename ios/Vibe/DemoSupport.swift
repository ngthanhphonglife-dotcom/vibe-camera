import UIKit

enum DemoSupport {
    /// "-kit=body|lens|film" mở sẵn bảng chọn đồ nghề khi chụp màn hình kiểm thử.
    static var kitTab: KitTab? {
        guard CommandLine.arguments.contains("-demo"),
              let a = CommandLine.arguments.first(where: { $0.hasPrefix("-kit=") }) else { return nil }
        switch a.dropFirst(5) { case "body": return .body; case "lens": return .lens; default: return .film }
    }
    /// Ảnh mẫu vẽ bằng code (hoàng hôn + núi) để thử giao diện, không cần thư viện ảnh.
    static func sampleImage() -> UIImage {
        let size = CGSize(width: 1600, height: 1067)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            let c = ctx.cgContext
            let space = CGColorSpaceCreateDeviceRGB()
            let colors = [UIColor(red: 0.17, green: 0.18, blue: 0.47, alpha: 1).cgColor,
                          UIColor(red: 1, green: 0.48, blue: 0.54, alpha: 1).cgColor,
                          UIColor(red: 1, green: 0.82, blue: 0.54, alpha: 1).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.55, 1]) {
                c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 700), options: [.drawsAfterEndLocation])
            }
            UIColor(red: 1, green: 0.96, blue: 0.84, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: 1020, y: 410, width: 220, height: 220))
            let layers: [(UIColor, CGFloat, CGFloat, CGFloat)] = [
                (UIColor(red: 0.35, green: 0.25, blue: 0.48, alpha: 1), 720, 140, 1),
                (UIColor(red: 0.23, green: 0.16, blue: 0.36, alpha: 1), 820, 120, 2.3),
                (UIColor(red: 0.11, green: 0.09, blue: 0.22, alpha: 1), 930, 90, 4)
            ]
            for (col, base, amp, seed) in layers {
                col.setFill()
                let path = UIBezierPath()
                path.move(to: CGPoint(x: 0, y: size.height))
                var x: CGFloat = 0
                while x <= size.width {
                    let y = base - amp * abs(sin(x / 230 + seed)) - amp * 0.4 * sin(x / 70 + seed * 2)
                    path.addLine(to: CGPoint(x: x, y: y))
                    x += 20
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.fill()
            }
        }
    }
}
