import SwiftUI

/// Tab "Làm đẹp": da/mắt/răng, mặt, dáng, nền, xoá vật thể. Tất cả chạy trên máy, miễn phí.
struct RetouchPanel: View {
    @ObservedObject private var loc = Loc.shared
    @ObservedObject var model: EditorModel
    @State private var section = 0

    private let names = ["DA & MẶT", "MẶT", "DÁNG", "NỀN", "XÓA"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(names.enumerated()), id: \.offset) { i, n in
                        Chip(title: tr(n), on: section == i) {
                            section = i
                            model.eraseMode = (i == 4)
                        }
                    }
                }
            }
            statusLine
            switch section {
            case 0: skinSection
            case 1: faceSection
            case 2: bodySection
            case 3: bgSection
            default: eraseSection
            }
        }
        .onDisappear { model.eraseMode = false }
    }

    private var faceCount: Int { model.analysis?.faces.count ?? 0 }
    private var hasBody: Bool {
        guard let a = model.analysis else { return false }
        return a.hasPerson && !a.bodies.isEmpty
    }

    @ViewBuilder private var statusLine: some View {
        if model.analyzing || model.analysis == nil {
            HStack(spacing: 8) {
                ProgressView()
                Text(tr("Đang nhận diện ảnh…")).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        } else if section <= 1 && faceCount == 0 {
            Text(tr("Không thấy khuôn mặt rõ trong ảnh")).font(.system(size: 12)).foregroundStyle(.secondary)
        } else if section == 2 && !hasBody {
            Text(tr("Không thấy toàn thân. Dùng ảnh thấy rõ người từ vai đến chân")).font(.system(size: 12)).foregroundStyle(.secondary)
        } else if section == 3 && model.analysis?.hasPerson != true {
            Text(tr("Không thấy người trong ảnh")).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private func slider(_ title: String, _ kp: WritableKeyPath<RetouchParams, Double>) -> some View {
        ParamSlider(title: title,
                    value: Binding(get: { model.state.retouch[keyPath: kp] }, set: { model.state.retouch[keyPath: kp] = $0 }),
                    range: 0...100, onCommit: { model.commit() })
    }

    private var skinSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                model.state.retouch.smooth = 45
                model.state.retouch.eyes = 25
                model.state.retouch.teeth = 25
                model.commit()
                Haptics.tap(.light)
            } label: {
                Label(tr("Làm đẹp 1 chạm"), systemImage: "sparkles")
                    .font(.system(size: 15, weight: .bold))
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color.gold, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(Color.black)
            }
            .buttonStyle(TactileStyle(scale: 0.97))
            slider("Da mịn", \.smooth)
            slider("Sáng mắt", \.eyes)
            slider("Trắng răng", \.teeth)
        }
    }

    private var faceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            slider("Thon cằm", \.jaw)
            slider("Mặt nhỏ", \.faceSize)
            slider("Mắt to", \.eyeSize)
            Text(tr("Chỉnh nhẹ tay sẽ tự nhiên hơn. Giữ ngón tay lên ảnh để xem ảnh gốc"))
                .font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private var bodySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            slider("Thon eo", \.waist)
            slider("Chân dài", \.legs)
            slider("Thu nhỏ vai", \.shoulders)
            Text(tr("Chỉnh nhẹ tay sẽ tự nhiên hơn. Giữ ngón tay lên ảnh để xem ảnh gốc"))
                .font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private var bgSection: some View {
        let opts: [(String, Int)] = [("GIỮ", 0), ("MỜ", 1), ("TRẮNG", 2), ("ĐEN", 3), ("XÁM", 4), ("VÀNG", 5)]
        return VStack(alignment: .leading, spacing: 10) {
            Text(tr("Làm mờ hoặc đổi nền phía sau người")).font(.system(size: 12)).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(opts, id: \.1) { o in
                        Chip(title: tr(o.0), on: model.state.retouch.bg == o.1) {
                            model.state.retouch.bg = o.1
                            model.commit()
                        }
                    }
                }
            }
        }
    }

    private var eraseSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Tô lên vật cần xóa, thả tay là xóa. Hợp với vật nhỏ: bụi, dây điện, mụn, người nhỏ ở xa"))
                .font(.system(size: 12)).foregroundStyle(.secondary)
            ParamSlider(title: "Cỡ cọ",
                        value: Binding(get: { model.eraseR * 1000 }, set: { model.eraseR = $0 / 1000 }),
                        range: 10...90, onCommit: {})
            HStack {
                Chip(title: tr("HOÀN TÁC NÉT"), on: false) {
                    if !model.state.retouch.erase.isEmpty {
                        model.state.retouch.erase.removeLast()
                        model.commit()
                    }
                }
                Chip(title: tr("XÓA HẾT NÉT"), on: false) {
                    model.state.retouch.erase = []
                    model.commit()
                }
            }
        }
    }
}

/// Lớp tô vẽ trên ảnh để chọn vùng xóa.
struct EraseOverlay: View {
    @ObservedObject var model: EditorModel
    @State private var current: [CGPoint] = []

    var body: some View {
        GeometryReader { g in
            let W = g.size.width, H = g.size.height
            ZStack {
                Color.white.opacity(0.001)
                Path { p in
                    for (i, pt) in current.enumerated() {
                        let q = CGPoint(x: pt.x * W, y: pt.y * H)
                        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                    }
                    if current.count == 1 {
                        let q = CGPoint(x: current[0].x * W, y: current[0].y * H)
                        p.addLine(to: q)
                    }
                }
                .stroke(Color.goldLight.opacity(0.55),
                        style: StrokeStyle(lineWidth: max(4, model.eraseR * min(W, H) * 2), lineCap: .round, lineJoin: .round))
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let p = CGPoint(x: min(1, max(0, v.location.x / W)), y: min(1, max(0, v.location.y / H)))
                        if let last = current.last {
                            let dx = (p.x - last.x) * W, dy = (p.y - last.y) * H
                            if dx * dx + dy * dy < 9 { return }
                        }
                        current.append(p)
                    }
                    .onEnded { _ in
                        if !current.isEmpty {
                            model.state.retouch.erase.append(EraseStroke(pts: current, r: model.eraseR))
                            model.commit()
                        }
                        current = []
                    }
            )
        }
    }
}
