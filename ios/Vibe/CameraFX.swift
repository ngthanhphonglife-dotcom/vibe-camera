import SwiftUI
import UIKit

// MARK: - Rung phản hồi

enum Haptics {
    static func tap(_ s: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: s).impactOccurred()
    }
}

/// Nút bấm có cảm giác cơ học: lún xuống + rung nhẹ.
struct TactileStyle: ButtonStyle {
    var scale: CGFloat = 0.94
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.55), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, p in if p { Haptics.tap(.soft) } }
    }
}

// MARK: - Lá khẩu (iris)

/// Phần che của lá khẩu: hình chữ nhật trừ đi lỗ đa giác xoay. open = 0 đóng kín, 1 mở hết.
struct IrisShape: Shape {
    var open: CGFloat
    var blades = 7
    var animatableData: CGFloat {
        get { open }
        set { open = newValue }
    }

    func vertices(in rect: CGRect) -> [CGPoint] {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let maxR = hypot(rect.width, rect.height) / 2 * 1.25
        let r = max(0, min(1, open)) * maxR
        let rot = (1 - open) * .pi * 0.6
        return (0..<blades).map { i in
            let a = rot + CGFloat(i) / CGFloat(blades) * .pi * 2
            return CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
        }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addRect(rect.insetBy(dx: -2, dy: -2))
        let v = vertices(in: rect)
        if open > 0.001 {
            p.addLines(v)
            p.closeSubpath()
        }
        return p
    }
}

/// Đường mép các lá khẩu (kéo dài từ mỗi đỉnh ra ngoài).
struct IrisBladeLines: Shape {
    var open: CGFloat
    var blades = 7
    var animatableData: CGFloat {
        get { open }
        set { open = newValue }
    }
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let iris = IrisShape(open: open, blades: blades)
        let v = iris.vertices(in: rect)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let far = hypot(rect.width, rect.height) * 2
        for i in 0..<v.count {
            let a = v[i]
            let prev = v[(i + v.count - 1) % v.count]
            var dx = a.x - prev.x, dy = a.y - prev.y
            if open < 0.001 {
                // Khi đóng hẳn: các đường xoáy từ tâm
                let ang = CGFloat(i) / CGFloat(v.count) * .pi * 2 + .pi * 0.6
                dx = cos(ang); dy = sin(ang)
                p.move(to: c)
                p.addLine(to: CGPoint(x: c.x + (dx - dy * 0.6) * far, y: c.y + (dy + dx * 0.6) * far))
                continue
            }
            let len = max(0.0001, hypot(dx, dy))
            dx /= len; dy /= len
            p.move(to: a)
            p.addLine(to: CGPoint(x: a.x + dx * far, y: a.y + dy * far))
        }
        return p
    }
}

/// Lớp lá khẩu phủ lên khung hình.
struct IrisOverlay: View {
    var open: CGFloat
    var color = Color(white: 0.09)
    var body: some View {
        ZStack {
            IrisShape(open: open)
                .fill(
                    LinearGradient(colors: [color, Color(white: 0.16), color], startPoint: .topLeading, endPoint: .bottomTrailing),
                    style: FillStyle(eoFill: true)
                )
            IrisBladeLines(open: open)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
                .mask(IrisShape(open: open).fill(style: FillStyle(eoFill: true)))
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Ống kính

/// Ống kính có vòng khía, mặt kính phản chiếu và lá khẩu bên trong.
struct LensView: View {
    var size: CGFloat
    var open: CGFloat
    var spin: Double = 0
    var body: some View {
        ZStack {
            Circle().fill(Color.ink)
            // Vòng khía
            Circle()
                .stroke(Color(white: 0.25), style: StrokeStyle(lineWidth: size * 0.05, dash: [size * 0.012, size * 0.012]))
                .padding(size * 0.03)
                .rotationEffect(.degrees(spin))
            Circle().stroke(Color.gold.opacity(0.8), lineWidth: 1.5).padding(size * 0.1)
            // Mặt kính
            ZStack {
                RadialGradient(colors: [Color(red: 0.32, green: 0.28, blue: 0.48), Color(red: 0.05, green: 0.06, blue: 0.12)],
                               center: UnitPoint(x: 0.4, y: 0.35), startRadius: 2, endRadius: size * 0.4)
                Circle().fill(Color.white.opacity(0.55)).frame(width: size * 0.09).offset(x: -size * 0.1, y: -size * 0.11).blur(radius: 2)
                Circle().fill(Color.white.opacity(0.25)).frame(width: size * 0.04).offset(x: size * 0.08, y: size * 0.09)
                IrisOverlay(open: open, color: Color(white: 0.07))
            }
            .clipShape(Circle())
            .padding(size * 0.14)
            Circle().stroke(Color.black, lineWidth: size * 0.02).padding(size * 0.14)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Màn mở app

/// Mở đầu giống hệt màn khởi động (LaunchLogo) và icon app: cùng thân máy, cùng ống kính, cùng độ mở lá khẩu.
/// Hình được vẽ bằng tools/draw_icon.py theo đúng các số đo dưới đây.
struct IntroView: View {
    static let restOpen: CGFloat = 0.42
    let onDone: () -> Void
    @State private var open: CGFloat = IntroView.restOpen
    @State private var spin = 0.0
    @State private var zoom: CGFloat = 1
    @State private var fade = 1.0
    @State private var title = false
    @State private var finished = false

    var body: some View {
        ZStack {
            Color.paper
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 54)
                    .fill(LinearGradient(colors: [.white, Color(white: 0.93)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 240, height: 240)
                    .shadow(color: .black.opacity(0.12), radius: 24, y: 12)
                RoundedRectangle(cornerRadius: 6).fill(Color.ink).frame(width: 34, height: 26).padding(24)
                LensView(size: 172, open: open, spin: spin)
                    .frame(width: 240, height: 240)
            }
            .scaleEffect(zoom)
            Text("(Vibe) Camera")
                .font(.system(size: 30, weight: .bold, design: .serif))
                .foregroundStyle(Color.ink)
                .opacity(title ? 1 : 0)
                .offset(y: title ? 175 : 185)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .opacity(fade)
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .onAppear(perform: run)
    }

    private func run() {
        // Bắt đầu đúng trạng thái màn khởi động, rồi: xoay vòng lấy nét → chụp 1 cái → phóng qua ống kính
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeInOut(duration: 0.55)) { spin = 50; title = true }
            withAnimation(.easeInOut(duration: 0.55)) { open = 0.6 }
            Haptics.tap(.light)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            Haptics.tap(.medium)
            withAnimation(.easeIn(duration: 0.1)) { open = 0 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.93) {
            withAnimation(.easeOut(duration: 0.18)) { open = 0.6 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { finish() }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        withAnimation(.easeIn(duration: 0.4)) { zoom = 7; open = 1; fade = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onDone() }
    }
}
