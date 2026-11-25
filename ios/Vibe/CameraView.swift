import SwiftUI

struct GridLines: View {
    var body: some View {
        GeometryReader { g in
            Path { p in
                for i in 1..<3 {
                    let x = g.size.width * CGFloat(i) / 3
                    let y = g.size.height * CGFloat(i) / 3
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: g.size.height))
                    p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: g.size.width, y: y))
                }
            }
            .stroke(Color.white.opacity(0.5), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

struct CameraView: View {
    @ObservedObject private var loc = Loc.shared
    @StateObject private var cam = CameraService()
    let onCapture: (UIImage, String, Bool) -> Void
    let onClose: () -> Void

    @State private var presetID = "none"
    @State private var grid = false
    @State private var timer = 0
    @State private var stamp = false
    @State private var countdown = 0
    @State private var shooting = false
    @State private var iris: CGFloat = 0
    @State private var proTab: ProTab? = nil
    @State private var ratio: CamRatio = .r34
    @State private var showHist = false
    @State private var focusPoint: CGPoint? = nil
    @State private var focusTick = 0

    enum ProTab { case ev, focus, wb }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                preview
                proBar
                filterRow
                shutter
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            cam.start()
            Haptics.tap(.light)
            withAnimation(.easeOut(duration: 0.6).delay(0.25)) { iris = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Haptics.tap(.rigid) }
        }
        .onDisappear { cam.stop() }
        .onChange(of: presetID) { _, v in cam.livePreset = v }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            roundButton("xmark") { onClose() }
            Spacer()
            roundButton(cam.flashOn ? "bolt.fill" : "bolt.slash", active: cam.flashOn) { cam.flashOn.toggle() }
            roundButton("grid", active: grid) { grid.toggle() }
            Button {
                timer = timer == 0 ? 3 : (timer == 3 ? 10 : 0)
            } label: {
                Text(timer == 0 ? "Hẹn giờ" : "\(timer)s")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 12).frame(height: 38)
                    .background(timer > 0 ? Color.gold : Color.white.opacity(0.15), in: Capsule())
                    .foregroundStyle(timer > 0 ? Color.black : Color.white)
            }
            Button {
                stamp.toggle()
            } label: {
                Text(tr("Tem ngày"))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 12).frame(height: 38)
                    .background(stamp ? Color.gold : Color.white.opacity(0.15), in: Capsule())
                    .foregroundStyle(stamp ? Color.black : Color.white)
            }
            roundButton("arrow.triangle.2.circlepath.camera") { cam.flip() }
        }
        .padding(.horizontal, 12)
        .padding(.top, 14).padding(.bottom, 8)
    }

    private func roundButton(_ icon: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 38, height: 38)
                .background(active ? Color.gold : Color.white.opacity(0.15), in: Circle())
                .foregroundStyle(active ? Color.black : Color.white)
        }
    }

    private var preview: some View {
        ZStack {
            if !cam.authorized {
                Text(tr("Hãy cho phép Camera trong Cài đặt → Vibe"))
                    .foregroundStyle(.white).multilineTextAlignment(.center).padding()
            } else if let f = cam.frame {
                Image(uiImage: f).resizable().scaledToFit()
                    .overlay(GeometryReader { g in
                        ZStack {
                            if grid { GridLines() }
                            RatioMask(target: ratio.value, size: g.size)
                            if let p = focusPoint {
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(Color.goldLight, lineWidth: 1.5)
                                    .frame(width: 70, height: 70)
                                    .position(p)
                                    .transition(.scale(scale: 1.5).combined(with: .opacity))
                                    .id(focusTick)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local) { loc in
                            tapFocus(loc, size: g.size)
                        }
                    })
            } else {
                ProgressView().tint(.white)
            }
            VStack {
                HStack {
                    if showHist && !cam.histogram.isEmpty {
                        HistogramView(values: cam.histogram).padding(10)
                    }
                    Spacer()
                }
                Spacer()
                if cam.lensOptions.count > 1 { lensRow.padding(.bottom, 10) }
            }
            IrisOverlay(open: iris)
            if countdown > 0 {
                Text("\(countdown)")
                    .font(.system(size: 120, weight: .bold, design: .serif))
                    .foregroundStyle(.white).shadow(radius: 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private func tapFocus(_ loc: CGPoint, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let x = loc.x / size.width, y = loc.y / size.height
        let dev = cam.position == .front ? CGPoint(x: y, y: x) : CGPoint(x: y, y: 1 - x)
        cam.focus(at: dev)
        Haptics.tap(.light)
        focusTick += 1
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { focusPoint = loc }
        let t = focusTick
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            if t == focusTick { withAnimation(.easeOut(duration: 0.3)) { focusPoint = nil } }
        }
    }

    private var lensRow: some View {
        HStack(spacing: 8) {
            ForEach(cam.lensOptions, id: \.self) { z in
                let on = abs(cam.zoom - z) < 0.01
                Button {
                    cam.setZoom(z)
                } label: {
                    Text(lensLabel(z, on: on))
                        .font(.system(size: on ? 13 : 11, weight: .bold, design: .monospaced))
                        .frame(width: on ? 42 : 34, height: on ? 42 : 34)
                        .background(Color.black.opacity(0.55), in: Circle())
                        .foregroundStyle(on ? Color.goldLight : Color.white)
                }
                .buttonStyle(TactileStyle(scale: 0.88))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: cam.zoom)
    }

    private func lensLabel(_ z: Double, on: Bool) -> String {
        let n = z == z.rounded() ? String(Int(z)) : String(format: "%.1f", z).replacingOccurrences(of: "0.", with: ".")
        return on ? n + "×" : n
    }

    private var proBar: some View {
        VStack(spacing: 8) {
            if let t = proTab {
                Group {
                    switch t {
                    case .ev:
                        HStack(spacing: 10) {
                            Text(String(format: "%+.1f EV", cam.ev))
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color.goldLight).frame(width: 70, alignment: .leading)
                            Slider(value: Binding(get: { Double(cam.ev) }, set: { cam.setEV(Float(($0 * 10).rounded() / 10)) }),
                                   in: Double(cam.evRange.lowerBound)...Double(cam.evRange.upperBound))
                                .tint(Color.gold)
                            Button("0") { cam.setEV(0) }
                                .font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                        }
                    case .focus:
                        HStack(spacing: 10) {
                            camChip(tr("Tự động"), on: cam.manualFocus == nil) { cam.setFocus(nil) }
                            Text(tr("Gần")).font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.7))
                            Slider(value: Binding(get: { Double(cam.manualFocus ?? 0.5) }, set: { cam.setFocus(Float($0)) }), in: 0...1)
                                .tint(Color.gold)
                            Text(tr("Xa")).font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.7))
                        }
                    case .wb:
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(WBMode.allCases) { m in
                                    camChip(tr(m.title), icon: m.icon, on: cam.wb == m) { cam.setWB(m) }
                                }
                            }
                        }
                    }
                }
                .frame(height: 34)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            HStack(spacing: 8) {
                camChip(cam.ev == 0 ? "EV" : String(format: "%+.1f", cam.ev), icon: "plusminus", on: proTab == .ev) { toggle(.ev) }
                camChip(tr("Lấy nét"), icon: "scope", on: proTab == .focus) { toggle(.focus) }
                camChip("WB", icon: cam.wb.icon, on: proTab == .wb) { toggle(.wb) }
                camChip(ratio.title, icon: "aspectratio", on: ratio != .r34) {
                    ratio = ratio.next
                }
                camChip(tr("Biểu đồ"), icon: "chart.bar", on: showHist) {
                    showHist.toggle()
                    cam.histogramOn = showHist
                }
            }
        }
        .padding(.horizontal, 12).padding(.top, 8)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: proTab)
    }

    private func toggle(_ t: ProTab) {
        proTab = proTab == t ? nil : t
    }

    private func camChip(_ title: String, icon: String? = nil, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let i = icon { Image(systemName: i).font(.system(size: 10, weight: .semibold)) }
                Text(title.uppercased()).lineLimit(1)
            }
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 9).frame(height: 30)
            .background(on ? Color.gold : Color.white.opacity(0.13), in: Capsule())
            .foregroundStyle(on ? Color.black : Color.white)
            .fixedSize()
        }
        .buttonStyle(TactileStyle())
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Presets.available) { p in
                    Button { presetID = p.id } label: {
                        Text(tr(p.name).uppercased())
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 12).frame(height: 32)
                            .background(presetID == p.id ? Color.gold : Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 9))
                            .foregroundStyle(presetID == p.id ? Color.black : Color.white)
                    }
                }
            }
            .padding(.horizontal, 12)
        }
        .frame(height: 44)
    }

    private var shutter: some View {
        Button { shoot() } label: {
            ZStack {
                Circle().stroke(Color.white, lineWidth: 4).frame(width: 78, height: 78)
                Circle().stroke(Color.gold, lineWidth: 2).frame(width: 68, height: 68)
                Circle().fill(Color.white).frame(width: 58, height: 58)
            }
        }
        .buttonStyle(TactileStyle(scale: 0.9))
        .disabled(shooting)
        .padding(.top, 14).padding(.bottom, 28)
    }

    private func shoot() {
        shooting = true
        Task {
            if timer > 0 {
                for i in stride(from: timer, to: 0, by: -1) {
                    countdown = i
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
                countdown = 0
            }
            // Lá khẩu đóng-mở như màn trập
            Haptics.tap(.heavy)
            withAnimation(.easeIn(duration: 0.08)) { iris = 0 }
            try? await Task.sleep(nanoseconds: 110_000_000)
            withAnimation(.easeOut(duration: 0.25)) { iris = 1 }
            cam.capture { img in
                shooting = false
                onCapture(ratio.crop(img), presetID, stamp)
            }
        }
    }
}

/// Tỉ lệ khung chụp (ảnh dọc).
enum CamRatio: CaseIterable {
    case r34, r11, r916
    var value: CGFloat {
        switch self { case .r34: return 3.0 / 4; case .r11: return 1; case .r916: return 9.0 / 16 }
    }
    var title: String {
        switch self { case .r34: return "3:4"; case .r11: return "1:1"; case .r916: return "9:16" }
    }
    var next: CamRatio {
        switch self { case .r34: return .r11; case .r11: return .r916; case .r916: return .r34 }
    }
    func crop(_ img: UIImage) -> UIImage {
        guard self != .r34, let cg = img.cgImage else { return img }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        var r = CGRect(x: 0, y: 0, width: w, height: h)
        if value > w / h { r.size.height = (w / value).rounded(); r.origin.y = ((h - r.height) / 2).rounded() }
        else { r.size.width = (h * value).rounded(); r.origin.x = ((w - r.width) / 2).rounded() }
        guard let c = cg.cropping(to: r) else { return img }
        return UIImage(cgImage: c, scale: img.scale, orientation: img.imageOrientation)
    }
}

/// Che phần nằm ngoài tỉ lệ đã chọn.
struct RatioMask: View {
    let target: CGFloat
    let size: CGSize
    var body: some View {
        let w = size.width, h = size.height
        let cur = w / max(h, 1)
        ZStack {
            if abs(cur - target) > 0.01 {
                if target > cur {
                    let vh = w / target, band = (h - vh) / 2
                    VStack(spacing: 0) {
                        Color.black.opacity(0.6).frame(height: band)
                        Spacer()
                        Color.black.opacity(0.6).frame(height: band)
                    }
                } else {
                    let vw = h * target, band = (w - vw) / 2
                    HStack(spacing: 0) {
                        Color.black.opacity(0.6).frame(width: band)
                        Spacer()
                        Color.black.opacity(0.6).frame(width: band)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.25), value: target)
    }
}

/// Biểu đồ sáng trực tiếp.
struct HistogramView: View {
    let values: [Float]
    var body: some View {
        GeometryReader { g in
            Path { p in
                let n = values.count
                guard n > 1 else { return }
                let bw = g.size.width / CGFloat(n)
                p.move(to: CGPoint(x: 0, y: g.size.height))
                for (i, v) in values.enumerated() {
                    p.addLine(to: CGPoint(x: CGFloat(i) * bw + bw / 2, y: g.size.height * (1 - CGFloat(v))))
                }
                p.addLine(to: CGPoint(x: g.size.width, y: g.size.height))
                p.closeSubpath()
            }
            .fill(Color.white.opacity(0.75))
        }
        .frame(width: 110, height: 44)
        .padding(6)
        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
        .allowsHitTesting(false)
    }
}
