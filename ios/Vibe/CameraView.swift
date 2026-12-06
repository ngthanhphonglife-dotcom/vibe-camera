import SwiftUI
import PhotosUI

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
    @State private var grid = AppSettings.shared.defaultGrid
    @State private var settingsOpen = false
    @State private var showPlus = false
    @ObservedObject private var plus = PlusStore.shared
    @State private var timer = 0
    @State private var stamp = false
    @State private var countdown = 0
    @State private var shooting = false
    @State private var iris: CGFloat = 0
    @State private var proTab: ProTab? = nil
    @State private var ratio: CamRatio = .r34
    @State private var showHist = AppSettings.shared.defaultHist
    @State private var focusPoint: CGPoint? = nil
    @State private var focusTick = 0

    @State private var pickItem: PhotosPickerItem?
    @State private var zebra = false
    @State private var peaking = false
    @ObservedObject private var kit = KitStore.shared
    @State private var kitTab: KitTab? = nil
    @State private var newRoll = false

    enum ProTab { case ev, focus, wb, shutter, iso }

    static var lastShot: UIImage?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.96), Color(white: 0.88)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 10) {
                topPlate
                viewfinder
                KitBar { kitTab = $0 }
                proBar
                bottomDeck
            }
            .windowSafeArea()
        }
        .preferredColorScheme(.light)
        .onAppear {
            cam.start()
            syncKit()
            if let t = DemoSupport.kitTab { kitTab = t }
            cam.histogramOn = showHist
            Haptics.tap(.light)
            withAnimation(.easeOut(duration: 0.6).delay(0.25)) { iris = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Haptics.tap(.rigid) }
        }
        .onDisappear { cam.stop() }
        .sheet(isPresented: $settingsOpen, onDismiss: {
            grid = AppSettings.shared.defaultGrid
            showHist = AppSettings.shared.defaultHist
            cam.histogramOn = showHist
        }) { SettingsView() }
        .sheet(isPresented: $showPlus) { PlusView() }
        .onChange(of: presetID) { _, v in cam.livePreset = v }
        .onChange(of: kit.code) { _, _ in syncKit() }
        .sheet(item: $kitTab) { t in
            KitPicker(tab: t)
                .presentationDetents([.fraction(0.55), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.55)))
        }
        .onChange(of: pickItem) { _, item in
            guard let item = item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    onCapture(img.prepared(maxSide: 4096), kit.code, stamp)
                }
                pickItem = nil
            }
        }
    }

    // MARK: Thân máy

    private var topPlate: some View {
        HStack(spacing: 6) {
            MetalButton(icon: "xmark", size: 36) { onClose() }
            MetalButton(icon: "slider.horizontal.3", size: 36) { settingsOpen = true }
            MetalButton(icon: timer == 0 ? "timer" : (timer == 3 ? "3.circle" : "10.circle"), active: timer > 0, size: 36) {
                timer = timer == 0 ? 3 : (timer == 3 ? 10 : 0)
            }
            MetalButton(icon: "calendar", active: stamp, size: 36) { stamp.toggle() }
            Spacer(minLength: 4)
            MetalButton(icon: "arrow.triangle.2.circlepath", size: 36) { cam.flip() }
            SlideToggle(on: Binding(get: { cam.flashOn }, set: { cam.flashOn = $0 }))
            ModeCoin(manual: Binding(get: { cam.manual }, set: { v in
                cam.setManual(v)
                proTab = v ? .iso : nil
            }))
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Metal.plate, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.black.opacity(0.08), lineWidth: 1))
        .padding(.horizontal, 10).padding(.top, 6)
    }

    private var viewfinder: some View {
        preview
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.black.opacity(0.35), lineWidth: 3))
            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
            .padding(.horizontal, 14)
    }

    /// Dải chọn máy ảnh (mỗi máy một màu phim) – chọn trước khi chụp.
    private var styleRibbon: some View {
        let list = VirtualCamera.available
        return VStack(spacing: 3) {
            LabelDrum(labels: list.map { ($0.locked ? "✦" : "") + tr($0.name).uppercased() },
                      index: Binding(get: { list.firstIndex(where: { $0.presetID == presetID }) ?? 0 },
                                     set: { presetID = list[max(0, min(list.count - 1, $0))].presetID }),
                      vertical: false, spacing: 0.58, step: 42, fontSize: 12)
                .frame(height: 40)
            if let c = list.first(where: { $0.presetID == presetID }) {
                Text(c.locked ? c.code + " · PLUS" : c.code)
                    .font(.system(size: 9, weight: .semibold, design: .monospaced)).tracking(1.5)
                    .foregroundStyle(c.locked ? Color.gold : .secondary)
            }
        }
        .padding(.horizontal, 14)
    }

    private var bottomDeck: some View {
        HStack(alignment: .center, spacing: 0) {
            VStack(spacing: 10) {
                if cam.lensOptions.count > 1 {
                    LabelDrum(labels: cam.lensOptions.map { lensLabel($0, on: false) },
                              index: Binding(get: { cam.lensOptions.firstIndex(where: { abs($0 - cam.zoom) < 0.01 }) ?? 0 },
                                             set: { cam.setZoom(cam.lensOptions[max(0, min(cam.lensOptions.count - 1, $0))]) }),
                              vertical: true, spacing: 0.62, step: 26, fontSize: 20)
                        .frame(width: 62, height: 70)
                } else {
                    Cavity(radius: 12).frame(width: 62, height: 70)
                        .overlay(Text("1").font(.system(size: 20, weight: .heavy, design: .monospaced)).foregroundStyle(Color.ink))
                }
                PhotosPicker(selection: $pickItem, matching: .images) {
                    ZStack {
                        Circle().fill(Metal.face).shadow(color: .black.opacity(0.18), radius: 3, y: 2)
                        if let last = CameraView.lastShot {
                            Image(uiImage: last).resizable().scaledToFill()
                                .frame(width: 48, height: 48).clipShape(Circle())
                        } else {
                            Image(systemName: "photo.on.rectangle").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.ink)
                        }
                    }
                    .frame(width: 54, height: 54)
                }
                .buttonStyle(TactileStyle(scale: 0.9))
            }
            .frame(maxWidth: .infinity)

            Button { shoot() } label: { Color.clear.frame(width: 1, height: 1) }
                .buttonStyle(ShutterStyle())
                .disabled(shooting)
                .frame(maxWidth: .infinity)

            VStack(spacing: 6) {
                Text(cam.manual ? shutterLabel(cam.shutter) : String(format: "%+.1f", cam.ev))
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.gold)
                let t: ProTab = cam.manual ? .shutter : .ev
                KnurlWheel(count: values(t).count, index: dialBinding(t), vertical: true, step: 14)
                    .frame(width: 58, height: 120)
                Text(cam.manual ? tr("Màn trập") : "EV")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 10).padding(.top, 2).padding(.bottom, 20)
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
                    rollCounter.padding(10)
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

    // MARK: Điều khiển tay (vòng xoay)

    private var evValues: [Double] {
        stride(from: -3.0, through: 3.0001, by: 1.0 / 3).map { ($0 * 3).rounded() / 3 }
            .filter { Float($0) >= cam.evRange.lowerBound - 0.01 && Float($0) <= cam.evRange.upperBound + 0.01 }
    }
    private var shutterValues: [Double] {
        let all: [Double] = [1.0/8000, 1.0/4000, 1.0/2000, 1.0/1000, 1.0/500, 1.0/250, 1.0/125, 1.0/60, 1.0/30, 1.0/15, 1.0/8, 1.0/4, 1.0/2, 1]
        let r = cam.shutterRange
        let f = all.filter { $0 >= r.lowerBound * 0.99 && $0 <= r.upperBound * 1.01 }
        return f.isEmpty ? [1.0/60] : f
    }
    private var isoValues: [Double] {
        let all: [Double] = [25, 32, 40, 50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200, 4000, 5000, 6400, 8000, 10000, 12800]
        let r = cam.isoRange
        let f = all.filter { Float($0) >= r.lowerBound * 0.99 && Float($0) <= r.upperBound * 1.01 }
        return f.isEmpty ? [100] : f
    }
    private let kelvinValues: [Double] = stride(from: 2600.0, through: 9000.0, by: 100).map { $0 }
    private let focusValues: [Double] = (0...50).map { Double($0) / 50 }

    private func closest(_ v: Double, in list: [Double]) -> Int {
        var best = 0
        for i in list.indices where abs(list[i] - v) < abs(list[best] - v) { best = i }
        return best
    }

    private func shutterLabel(_ s: Double) -> String {
        s >= 0.99 ? "\(Int(s.rounded()))\"" : "1/\(Int((1 / s).rounded()))"
    }

    private func values(_ t: ProTab) -> [Double] {
        switch t {
        case .ev: return evValues
        case .shutter: return shutterValues
        case .iso: return isoValues
        case .wb: return kelvinValues
        case .focus: return focusValues
        }
    }

    private func dialBinding(_ t: ProTab) -> Binding<Int> {
        let list = values(t)
        return Binding(get: {
            switch t {
            case .ev: return closest(Double(cam.ev), in: list)
            case .shutter: return closest(cam.shutter, in: list)
            case .iso: return closest(Double(cam.iso), in: list)
            case .wb: return closest(Double(cam.kelvin ?? 5500), in: list)
            case .focus: return closest(Double(cam.manualFocus ?? 0.5), in: list)
            }
        }, set: { i in
            let v = list[max(0, min(list.count - 1, i))]
            switch t {
            case .ev: cam.setEV(Float(v))
            case .shutter: cam.setExposure(shutter: v)
            case .iso: cam.setExposure(iso: Float(v))
            case .wb: cam.setKelvin(Float(v))
            case .focus: cam.setFocus(Float(v))
            }
        })
    }

    private func readout(_ t: ProTab) -> String {
        switch t {
        case .ev: return String(format: "%+.1f EV", cam.ev)
        case .shutter: return shutterLabel(cam.shutter)
        case .iso: return "ISO \(Int(cam.iso.rounded()))"
        case .wb: return cam.kelvin.map { "\(Int($0))K" } ?? tr("Tự động").uppercased()
        case .focus: return cam.manualFocus.map { String(format: "%.0f%%", $0 * 100) } ?? tr("Tự động").uppercased()
        }
    }

    private func resetTab(_ t: ProTab) {
        switch t {
        case .ev: cam.setEV(0)
        case .shutter, .iso: cam.setManual(false); proTab = nil
        case .wb: cam.setKelvin(nil)
        case .focus: cam.setFocus(nil)
        }
        Haptics.tap(.rigid)
    }

    private var proBar: some View {
        VStack(spacing: 8) {
            if let t = proTab {
                HStack(spacing: 10) {
                    Text(readout(t))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.gold)
                        .frame(width: 78, alignment: .leading)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Dial(count: values(t).count, index: dialBinding(t), major: t == .wb ? 10 : (t == .focus ? 10 : 3))
                    Button { resetTab(t) } label: {
                        Text("A").font(.system(size: 13, weight: .heavy, design: .rounded))
                            .frame(width: 30, height: 30)
                            .background(Metal.face, in: Circle())
                            .foregroundStyle(Color.ink)
                    }
                    .buttonStyle(TactileStyle())
                }
                .frame(height: 36)
                .padding(.horizontal, 14)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if cam.manual {
                        camChip("ISO \(Int(cam.iso.rounded()))", on: proTab == .iso) { toggle(.iso) }
                    }
                    camChip(cam.kelvin.map { "\(Int($0))K" } ?? "WB", icon: "thermometer.medium", on: proTab == .wb) { toggle(.wb) }
                    camChip(tr("Lấy nét"), icon: "scope", on: proTab == .focus) { toggle(.focus) }
                    camChip(ratio.title, icon: "aspectratio", on: ratio != .r34) { ratio = ratio.next }
                    camChip(tr("Biểu đồ"), icon: "chart.bar", on: showHist) {
                        showHist.toggle(); cam.histogramOn = showHist
                    }
                    camChip(tr("Sọc vằn"), icon: "line.diagonal", on: zebra) {
                        zebra.toggle(); cam.zebraOn = zebra
                    }
                    camChip(tr("Viền nét"), icon: "viewfinder", on: peaking) {
                        peaking.toggle(); cam.peakingOn = peaking
                    }
                }
                .padding(.horizontal, 12)
            }
        }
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
            .background(on ? AnyShapeStyle(Color.gold) : AnyShapeStyle(Metal.face), in: Capsule())
            .overlay(Capsule().stroke(Color.black.opacity(0.08), lineWidth: 1))
            .foregroundStyle(on ? Color.black : Color.ink)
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

    /// Bộ đếm cuộn phim (còn bao nhiêu kiểu).
    private var rollCounter: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(String(format: "%02d", kit.left))
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(Color(white: 0.15))
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(LinearGradient(colors: [Color(white: 0.92), Color(white: 0.72)], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 4))
            if newRoll {
                Text(L("Đã lắp cuộn mới", "New roll loaded"))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.goldLight)
                    .transition(.opacity)
            }
        }
    }

    /// Đưa bộ đồ nghề vào khung ngắm (máy khung vuông thì tự chuyển 1:1).
    private func syncKit() {
        cam.liveState = kit.state
        if kit.body.square { ratio = .r11 } else if ratio == .r11 { ratio = .r34 }
    }

    private func shoot() {
        if kit.locked { showPlus = true; return }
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
                let out = ratio.crop(img)
                CameraView.lastShot = out
                AppStats.shared.recordShot(preset: kit.filmID)
                if kit.shot() {
                    withAnimation { newRoll = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { withAnimation { newRoll = false } }
                }
                onCapture(out, kit.code, stamp)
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

/// Vòng xoay chia vạch: kéo ngang để đổi giá trị, rung nhẹ mỗi nấc.
struct Dial: View {
    let count: Int
    @Binding var index: Int
    var major: Int = 3
    @State private var dragStart: Int? = nil
    private let spacing: CGFloat = 11

    var body: some View {
        Canvas { ctx, size in
            let mid = size.width / 2
            for i in 0..<count {
                let x = mid + CGFloat(i - index) * spacing
                if x < -4 || x > size.width + 4 { continue }
                let isMajor = i % max(1, major) == 0
                let h: CGFloat = isMajor ? size.height * 0.62 : size.height * 0.34
                let fade = 1 - min(1, abs(x - mid) / max(mid, 1)) * 0.85
                var p = Path()
                p.move(to: CGPoint(x: x, y: (size.height - h) / 2))
                p.addLine(to: CGPoint(x: x, y: (size.height + h) / 2))
                ctx.stroke(p, with: .color(Color.ink.opacity(Double(fade))), lineWidth: isMajor ? 1.8 : 1)
            }
            var c = Path()
            c.move(to: CGPoint(x: mid, y: 2))
            c.addLine(to: CGPoint(x: mid, y: size.height - 2))
            ctx.stroke(c, with: .color(Color.gold), lineWidth: 2.5)
        }
        .frame(height: 34)
        .background(Cavity(radius: 8))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if dragStart == nil { dragStart = index }
                    let base = dragStart ?? index
                    let ni = max(0, min(count - 1, base - Int((v.translation.width / spacing).rounded())))
                    if ni != index {
                        index = ni
                        Haptics.tick()
                    }
                }
                .onEnded { _ in dragStart = nil }
        )
    }
}
