import SwiftUI

/// "Máy ảnh ảo": mỗi máy là một tổ hợp bộ lọc + khung + rò sáng + tem ngày.
struct VirtualCamera: Identifiable, Equatable {
    let id: String
    let name: String
    let code: String
    let presetID: String
    var frame: FrameStyle = .none
    var leak: Double? = nil
    var leakStyle = 0
    var forceStamp = false

    func apply(to s: inout EditState, userStamp: Bool) {
        if s.applyKit(presetID, userStamp: userStamp) { return }
        s.presetID = presetID
        s.presetAmount = 1
        s.frame = frame
        s.adj = Adjustments()
        if let l = leak { s.adj.leak = l }
        s.leakStyle = leakStyle
        s.stampOn = forceStamp || userStamp
    }

    /// Mỗi máy ảnh là một "màu phim" riêng (chọn trước khi chụp, giống máy ảnh phim thật).
    static let all: [VirtualCamera] = [
        VirtualCamera(id: "clean", name: "Gốc", code: "DIGITAL", presetID: "none"),
        VirtualCamera(id: "c200", name: "Vibe 200", code: "ISO 200", presetID: "f200"),
        VirtualCamera(id: "roll", name: "Cuộn phim", code: "35MM", presetID: "film", frame: .film),
        VirtualCamera(id: "instant", name: "Lấy ngay", code: "INSTANT", presetID: "polar", frame: .polaroid),
        VirtualCamera(id: "vivid", name: "Rực rỡ", code: "VIVID", presetID: "vivid"),
        VirtualCamera(id: "sunny", name: "Tươi sáng", code: "SUNNY", presetID: "bright"),
        VirtualCamera(id: "leak", name: "Rò sáng", code: "LEAK", presetID: "warm", leak: 70, leakStyle: 3),
        VirtualCamera(id: "cool", name: "Lạnh", code: "COOL 160", presetID: "cool"),
        VirtualCamera(id: "y78", name: "Cổ điển", code: "1978", presetID: "vintage", forceStamp: true),
        VirtualCamera(id: "mono", name: "Đen trắng", code: "MONO 100", presetID: "bw"),
        VirtualCamera(id: "faded", name: "Phai nhẹ", code: "FADED", presetID: "fade"),
        VirtualCamera(id: "c800", name: "Vibe 800", code: "ISO 800", presetID: "f800"),
        VirtualCamera(id: "dispo", name: "Dùng 1 lần", code: "FLASH · 27", presetID: "dispo", forceStamp: true),
        VirtualCamera(id: "slide", name: "Phim dương", code: "E-6", presetID: "slide"),
        VirtualCamera(id: "cine", name: "Điện ảnh", code: "24 FPS", presetID: "cine"),
        VirtualCamera(id: "noir", name: "Noir", code: "ISO 3200", presetID: "noir"),
        VirtualCamera(id: "sepia", name: "Nâu cổ", code: "SEPIA", presetID: "sepia"),
        VirtualCamera(id: "drama", name: "Kịch tính", code: "DRAMA", presetID: "drama"),
        VirtualCamera(id: "neon", name: "Đèn đêm", code: "NEON", presetID: "neon"),
        VirtualCamera(id: "xpro", name: "Xử lý chéo", code: "X-PRO", presetID: "cross"),
        VirtualCamera(id: "dream", name: "Mơ màng", code: "SOFT", presetID: "dream"),
        VirtualCamera(id: "hdr", name: "HDR", code: "HDR", presetID: "hdr"),
        VirtualCamera(id: "golden", name: "Giờ vàng", code: "GOLDEN", presetID: "golden"),
        VirtualCamera(id: "cream", name: "Kem", code: "CREAM", presetID: "cream"),
        VirtualCamera(id: "mint", name: "Bạc hà", code: "MINT", presetID: "mint"),
        VirtualCamera(id: "rain", name: "Mưa", code: "RAIN", presetID: "rain"),
        VirtualCamera(id: "silver", name: "Bạc", code: "SILVER", presetID: "silver"),
    ]

    /// Bỏ các máy có bộ lọc đã ẩn trong Cài đặt; thêm LUT người dùng như một máy riêng.
    static var available: [VirtualCamera] {
        let hidden = AppSettings.shared.hiddenPresets
        return all.filter { $0.presetID == "none" || !hidden.contains($0.presetID) }
            + LUTStore.shared.names.filter { !hidden.contains("lut:" + $0) }
                .map { VirtualCamera(id: "lut:" + $0, name: $0, code: "LUT", presetID: "lut:" + $0) }
    }

    var locked: Bool { Presets.isLocked(presetID) }
}

struct CameraPickView: View {
    @ObservedObject private var loc = Loc.shared
    @StateObject private var model: EditorModel
    let image: UIImage
    let userStamp: Bool
    let cameras: [VirtualCamera]
    let onRetake: () -> Void
    let onEdit: (EditorModel) -> Void

    @State private var selected: String
    @State private var thumbs: [String: UIImage] = [:]
    @State private var exported: ExportItem?
    @State private var exporting = false
    @State private var developed = false
    @State private var showPlus = false
    @ObservedObject private var plus = PlusStore.shared

    init(image: UIImage, presetID: String, stamp: Bool, onRetake: @escaping () -> Void, onEdit: @escaping (EditorModel) -> Void) {
        self.image = image
        self.userStamp = stamp
        self.onRetake = onRetake
        self.onEdit = onEdit
        var list = VirtualCamera.available
        var first = list[0].id
        if presetID.hasPrefix("kit:"), let (b, l, f) = Kit.decode(presetID) {
            list.insert(VirtualCamera(id: "live", name: f.name, code: "\(b.name) · \(l.name)", presetID: presetID), at: 0)
            first = "live"
        } else if let match = list.first(where: { $0.presetID == presetID }) {
            first = match.id
        } else if presetID != "none" {
            let p = Presets.find(presetID)
            list.insert(VirtualCamera(id: "live", name: p.name, code: "LIVE", presetID: presetID), at: 0)
            first = "live"
        }
        cameras = list
        _selected = State(initialValue: first)
        let m = EditorModel(image: image, presetID: presetID, stamp: stamp)
        var s = m.state
        list.first(where: { $0.id == first })?.apply(to: &s, userStamp: stamp)
        m.state = s
        m.resetHistory()
        _model = StateObject(wrappedValue: m)
    }

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Button(action: onRetake) {
                        Label(tr("Chụp lại"), systemImage: "arrow.counterclockwise")
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 14).frame(height: 38)
                            .background(Color.white, in: Capsule())
                    }
                    Spacer()
                    FlagToggle()
                }
                .foregroundStyle(Color.ink)
                .padding(.horizontal, 14).padding(.top, 14)

                VStack(spacing: 4) {
                    Text(tr("CHỌN MÁY ẢNH"))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced)).tracking(2)
                        .foregroundStyle(.secondary)
                    Text(currentName)
                        .font(.system(size: 26, weight: .bold, design: .serif))
                        .foregroundStyle(Color.ink)
                }
                .padding(.top, 10)

                ZStack {
                    if let img = model.preview {
                        Image(uiImage: img).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            // Hiệu ứng "tráng phim": ảnh hiện dần từ trắng mờ
                            .saturation(developed ? 1 : 0)
                            .brightness(developed ? 0 : 0.45)
                            .blur(radius: developed ? 0 : 8)
                            .scaleEffect(developed ? 1 : 0.94)
                            .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 20).padding(.vertical, 12)

                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(cameras) { c in
                                cameraCard(c).id(c.id)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .onAppear { proxy.scrollTo(selected, anchor: .center) }
                }
                .frame(height: 150)

                HStack(spacing: 12) {
                    Button(action: save) {
                        Label(tr("Lưu"), systemImage: "square.and.arrow.down")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity).frame(height: 52)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(Color.ink)
                    }
                    Button { onEdit(model) } label: {
                        Label(tr("Chỉnh sửa"), systemImage: "slider.horizontal.3")
                            .font(.system(size: 16, weight: .bold))
                            .frame(maxWidth: .infinity).frame(height: 52)
                            .background(Color.gold, in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(Color.black)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 26)
            }
            .windowSafeArea()
            if exporting {
                Color.black.opacity(0.25).ignoresSafeArea()
                ProgressView().scaleEffect(1.4)
            }
        }
        .sheet(item: $exported) { ExportSheet(item: $0) }
        .sheet(isPresented: $showPlus) { PlusView() }
        .onAppear {
            buildThumbs()
            withAnimation(.easeOut(duration: 1.1).delay(0.1)) { developed = true }
        }
    }

    private var currentName: String {
        tr(cameras.first(where: { $0.id == selected })?.name ?? "")
    }

    private func cameraCard(_ c: VirtualCamera) -> some View {
        let on = c.id == selected
        return Button {
            if c.locked { showPlus = true; return }
            selected = c.id
            var s = model.state
            c.apply(to: &s, userStamp: userStamp)
            model.state = s
            model.resetHistory()
            Haptics.tap(.rigid)
        } label: {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    // Thân máy ảnh: khung trắng + ống kính tròn chứa ảnh xem trước
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.white)
                        .frame(width: 96, height: 84)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(on ? Color.gold : Color.black.opacity(0.08), lineWidth: on ? 2.5 : 1))
                        .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
                    RoundedRectangle(cornerRadius: 3).fill(Color.ink).frame(width: 14, height: 10).padding(10)
                    if c.locked {
                        Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold))
                            .frame(width: 20, height: 20).background(Color.gold, in: Circle())
                            .foregroundStyle(Color.black).offset(x: 6, y: -6)
                    }
                    ZStack {
                        Circle().fill(Color.ink).frame(width: 62, height: 62)
                        Circle().stroke(Color(white: 0.3), style: StrokeStyle(lineWidth: 3, dash: [2, 2]))
                            .frame(width: 58, height: 58)
                            .rotationEffect(.degrees(on ? 120 : 0))
                        if let t = thumbs[c.id] {
                            Image(uiImage: t).resizable().scaledToFill()
                                .frame(width: 50, height: 50).clipShape(Circle())
                        }
                        Circle().stroke(Color.white.opacity(0.25), lineWidth: 1).frame(width: 50, height: 50)
                    }
                    .frame(width: 96, height: 84)
                }
                Text(tr(c.name).uppercased())
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(on ? Color.gold : Color.ink).lineLimit(1)
                Text(c.code)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(width: 104)
            .scaleEffect(on ? 1.06 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.6), value: on)
        }
        .buttonStyle(TactileStyle())
    }

    private func buildThumbs() {
        let small = image.prepared(maxSide: 240)
        guard let cg = small.cgImage else { return }
        let ci = CIImage(cgImage: cg)
        let list = cameras
        let stamp = userStamp
        DispatchQueue.global(qos: .userInitiated).async {
            for c in list {
                var s = EditState()
                c.apply(to: &s, userStamp: stamp)
                s.stampOn = false
                s.frame = .none
                if let out = FilterEngine.final(source: ci, state: s) {
                    DispatchQueue.main.async { thumbs[c.id] = out }
                }
            }
        }
    }

    private func save() {
        exporting = true
        model.renderFull { img in
            exporting = false
            if let img = img { exported = ExportItem(image: img) }
        }
    }
}
