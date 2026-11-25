import SwiftUI

// Bộ điều khiển cơ học của thân máy Vibe (tông trắng – bạc – vàng kim, đồng bộ với icon).

enum Metal {
    static let light = Color(white: 0.97)
    static let mid = Color(white: 0.86)
    static let dark = Color(white: 0.62)
    static var face: LinearGradient {
        LinearGradient(colors: [light, mid], startPoint: .top, endPoint: .bottom)
    }
    static var plate: LinearGradient {
        LinearGradient(colors: [Color(white: 0.90), Color(white: 0.80)], startPoint: .top, endPoint: .bottom)
    }
}

/// Hốc lõm chứa bộ điều khiển.
struct Cavity: View {
    var radius: CGFloat = 14
    var body: some View {
        RoundedRectangle(cornerRadius: radius)
            .fill(LinearGradient(colors: [Color(white: 0.74), Color(white: 0.86)], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Color.black.opacity(0.12), lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Color.white.opacity(0.8), lineWidth: 1).offset(y: 1).mask(RoundedRectangle(cornerRadius: radius)))
    }
}

/// Nút tròn kim loại.
struct MetalButton: View {
    let icon: String
    var active = false
    var size: CGFloat = 42
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(active ? AnyShapeStyle(LinearGradient(colors: [Color.goldLight, Color.gold], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Metal.face))
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
                Circle().stroke(Color.black.opacity(0.1), lineWidth: 1)
                Image(systemName: icon).font(.system(size: size * 0.38, weight: .semibold))
                    .foregroundStyle(active ? Color.black : Color.ink)
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(TactileStyle(scale: 0.9))
    }
}

/// Công tắc trượt (đèn flash).
struct SlideToggle: View {
    @Binding var on: Bool
    var icon = "bolt.fill"
    var body: some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.62)) { on.toggle() }
            Haptics.tap(.rigid)
        } label: {
            ZStack(alignment: on ? .trailing : .leading) {
                Capsule().fill(on ? AnyShapeStyle(LinearGradient(colors: [Color.goldLight, Color.gold], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(LinearGradient(colors: [Color(white: 0.74), Color(white: 0.86)], startPoint: .top, endPoint: .bottom)))
                    .overlay(Capsule().stroke(Color.black.opacity(0.12), lineWidth: 1))
                Image(systemName: icon).font(.system(size: 12, weight: .bold))
                    .foregroundStyle(on ? Color.black.opacity(0.7) : Color.ink.opacity(0.55))
                    .frame(maxWidth: .infinity, alignment: on ? .leading : .trailing)
                    .padding(.horizontal, 10)
                Circle().fill(Metal.face)
                    .overlay(Circle().stroke(Color.black.opacity(0.12), lineWidth: 1))
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1.5)
                    .padding(3)
            }
            .frame(width: 70, height: 38)
        }
        .buttonStyle(.plain)
    }
}

/// Cần gạt chế độ A / M (lật như đồng xu).
struct ModeCoin: View {
    @Binding var manual: Bool
    var body: some View {
        Button {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.65)) { manual.toggle() }
            Haptics.tap(.medium)
        } label: {
            ZStack {
                Circle().fill(Metal.face).shadow(color: .black.opacity(0.18), radius: 3, y: 2)
                Circle().stroke(Color.gold, lineWidth: 1.5).padding(3)
                Text(manual ? "M" : "A")
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.ink)
                    .rotation3DEffect(.degrees(manual ? 180 : 0), axis: (x: 0, y: 1, z: 0))
            }
            .frame(width: 42, height: 42)
            .rotation3DEffect(.degrees(manual ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        }
        .buttonStyle(TactileStyle(scale: 0.9))
    }
}

/// Nút chụp lớn: vành bạc, mặt vàng kim lún xuống khi bấm.
struct ShutterStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let p = configuration.isPressed
        return ZStack {
            Circle().fill(LinearGradient(colors: [Color(white: 0.98), Color(white: 0.66)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.25), radius: 8, y: 5)
            Circle().stroke(Color.black.opacity(0.1), lineWidth: 1)
            Circle().fill(Color(white: 0.55)).padding(9)
            Circle()
                .fill(RadialGradient(colors: [Color.goldLight, Color.gold, Color(red: 0.55, green: 0.40, blue: 0.06)], center: UnitPoint(x: 0.38, y: 0.3), startRadius: 2, endRadius: 46))
                .padding(11)
                .scaleEffect(p ? 0.93 : 1)
                .shadow(color: .black.opacity(p ? 0.1 : 0.3), radius: p ? 1 : 3, y: p ? 0.5 : 2)
            configuration.label
        }
        .frame(width: 96, height: 96)
        .animation(.spring(response: 0.18, dampingFraction: 0.5), value: p)
        .onChange(of: p) { _, v in if v { Haptics.tap(.soft) } }
    }
}

/// Bánh xe hình trụ có khía. Kéo để xoay từng nấc (dọc hoặc ngang).
struct KnurlWheel: View {
    let count: Int
    @Binding var index: Int
    var vertical = true
    var step: CGFloat = 14
    @State private var start: Int? = nil
    @State private var phase: CGFloat = 0

    var body: some View {
        Canvas { ctx, size in
            let L = vertical ? size.height : size.width
            let T = vertical ? size.width : size.height
            let R = L / 2
            // thân trụ
            let body = Path(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3), cornerRadius: 8)
            let g = Gradient(stops: [
                .init(color: Color(white: 0.55), location: 0),
                .init(color: Color(white: 0.97), location: 0.45),
                .init(color: Color(white: 0.88), location: 0.6),
                .init(color: Color(white: 0.5), location: 1)
            ])
            ctx.fill(body, with: .linearGradient(g, startPoint: vertical ? CGPoint(x: 0, y: 0) : CGPoint(x: 0, y: 0),
                                                endPoint: vertical ? CGPoint(x: 0, y: size.height) : CGPoint(x: size.width, y: 0)))
            // khía
            let ribs = 26
            let d = Double.pi * 2 / Double(ribs)
            for k in 0..<ribs {
                let th = Double(k) * d + Double(phase) * d
                let a = th.truncatingRemainder(dividingBy: .pi * 2) - .pi
                guard abs(a) < .pi / 2 else { continue }
                let c = cos(a)
                let pos = R + CGFloat(sin(a)) * (R - 6)
                var p = Path()
                if vertical {
                    p.move(to: CGPoint(x: 7, y: pos)); p.addLine(to: CGPoint(x: T - 7, y: pos))
                } else {
                    p.move(to: CGPoint(x: pos, y: 7)); p.addLine(to: CGPoint(x: pos, y: T - 7))
                }
                ctx.stroke(p, with: .color(Color.black.opacity(0.15 + 0.35 * c)), lineWidth: CGFloat(1 + 1.6 * c))
                var h = Path()
                if vertical {
                    h.move(to: CGPoint(x: 7, y: pos + 1.6)); h.addLine(to: CGPoint(x: T - 7, y: pos + 1.6))
                } else {
                    h.move(to: CGPoint(x: pos + 1.6, y: 7)); h.addLine(to: CGPoint(x: pos + 1.6, y: T - 7))
                }
                ctx.stroke(h, with: .color(Color.white.opacity(0.5 * c)), lineWidth: 1)
            }
        }
        .background(Cavity(radius: 12))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if start == nil { start = index }
                    let t = vertical ? -v.translation.height : v.translation.width
                    let raw = t / step
                    phase = raw
                    let ni = max(0, min(count - 1, (start ?? index) + Int(raw.rounded())))
                    if ni != index {
                        index = ni
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                }
                .onEnded { _ in
                    start = nil
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { phase = phase.rounded() }
                }
        )
    }
}

/// Trống xoay có chữ (ống kính, bộ lọc). Kéo để xoay.
struct LabelDrum: View {
    let labels: [String]
    @Binding var index: Int
    var vertical = true
    var spacing: Double = 0.62      // góc giữa 2 chữ (radian)
    var step: CGFloat = 26
    var fontSize: CGFloat = 18
    @State private var start: Int? = nil
    @State private var drag: CGFloat = 0

    var body: some View {
        Canvas { ctx, size in
            let L = vertical ? size.height : size.width
            let R = L / 2
            let g = Gradient(stops: [
                .init(color: Color(white: 0.6), location: 0),
                .init(color: Color(white: 0.98), location: 0.5),
                .init(color: Color(white: 0.6), location: 1)
            ])
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
            ctx.fill(Path(roundedRect: rect, cornerRadius: 8), with: .linearGradient(g, startPoint: .zero,
                     endPoint: vertical ? CGPoint(x: 0, y: size.height) : CGPoint(x: size.width, y: 0)))
            let cur = Double(index) - Double(drag / step)
            for (i, s) in labels.enumerated() {
                let a = (Double(i) - cur) * spacing
                guard abs(a) < .pi / 2 - 0.05 else { continue }
                let c = CGFloat(cos(a))
                let pos = R + CGFloat(sin(a)) * (R - 4)
                let on = i == index
                ctx.drawLayer { l in
                    if vertical {
                        l.translateBy(x: size.width / 2, y: pos)
                        l.scaleBy(x: 1, y: max(0.05, c))
                    } else {
                        l.translateBy(x: pos, y: size.height / 2)
                        l.scaleBy(x: max(0.05, c), y: 1)
                    }
                    l.opacity = Double(c)
                    l.draw(Text(s).font(.system(size: fontSize, weight: .heavy, design: .monospaced))
                        .foregroundColor(on ? Color.ink : Color.ink.opacity(0.45)), at: .zero)
                }
            }
            // vạch chỉ vàng
            var m = Path()
            if vertical {
                m.move(to: CGPoint(x: 4, y: R)); m.addLine(to: CGPoint(x: 9, y: R))
            } else {
                m.move(to: CGPoint(x: R, y: 4)); m.addLine(to: CGPoint(x: R, y: 9))
            }
            ctx.stroke(m, with: .color(Color.gold), lineWidth: 3)
        }
        .background(Cavity(radius: 12))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if start == nil { start = index }
                    let t = vertical ? v.translation.height : v.translation.width
                    let base = start ?? index
                    let ni = max(0, min(labels.count - 1, base - Int((t / step).rounded())))
                    drag = max(-step * 0.5, min(step * 0.5, t + CGFloat(ni - base) * step))
                    if ni != index {
                        index = ni
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                }
                .onEnded { _ in
                    start = nil
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { drag = 0 }
                }
        )
    }
}
