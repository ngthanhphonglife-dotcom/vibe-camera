import UniformTypeIdentifiers
import SwiftUI

enum Tool: String, CaseIterable, Identifiable {
    case filter, retouch, adjust, advanced, film, crop, text
    var id: String { rawValue }
    var title: String {
        switch self {
        case .filter: return "Lọc"
        case .retouch: return "Làm đẹp"
        case .adjust: return "Chỉnh"
        case .advanced: return "Nâng cao"
        case .film: return "Phim"
        case .crop: return "Cắt"
        case .text: return "Chữ"
        }
    }
    var icon: String {
        switch self {
        case .filter: return "camera.filters"
        case .retouch: return "wand.and.stars"
        case .adjust: return "slider.horizontal.3"
        case .advanced: return "chart.line.uptrend.xyaxis"
        case .film: return "film"
        case .crop: return "crop.rotate"
        case .text: return "textformat"
        }
    }
}

struct ExportItem: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct ParamSlider: View {
    @ObservedObject private var loc = Loc.shared
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var onCommit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr(title)).font(.system(size: 13))
                Spacer()
                Text("\(Int(value.rounded()))")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.gold)
            }
            Slider(value: $value, in: range, onEditingChanged: { editing in
                if !editing { onCommit() }
            })
            .tint(Color.gold)
        }
    }
}

struct Chip: View {
    @ObservedObject private var loc = Loc.shared
    let title: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(tr(title).uppercased())
                .font(.system(size: 11, weight: .semibold, design: .monospaced)).lineLimit(1).fixedSize()
                .padding(.horizontal, 10).frame(height: 32)
                .background(on ? Color.gold : Color(white: 0.93), in: RoundedRectangle(cornerRadius: 9))
                .foregroundStyle(on ? Color.black : Color.ink)
        }
        .buttonStyle(TactileStyle())
    }
}

struct EditorView: View {
    @ObservedObject private var loc = Loc.shared
    @StateObject private var model: EditorModel
    let onClose: () -> Void
    @State private var tool: Tool = {
        if let a = CommandLine.arguments.first(where: { $0.hasPrefix("-tool=") }), let t = Tool(rawValue: String(a.dropFirst(6))) { return t }
        return .filter
    }()
    @State private var exported: ExportItem?
    @State private var exporting = false

    init(image: UIImage, presetID: String, stamp: Bool, onClose: @escaping () -> Void) {
        _model = StateObject(wrappedValue: EditorModel(image: image, presetID: presetID, stamp: stamp))
        self.onClose = onClose
    }

    init(model: EditorModel, onClose: @escaping () -> Void) {
        _model = StateObject(wrappedValue: model)
        self.onClose = onClose
    }

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                imageArea
                panel
                toolBar
            }
            .windowSafeArea()
            if exporting {
                Color.black.opacity(0.25).ignoresSafeArea()
                ProgressView().scaleEffect(1.4)
            }
        }
        .onChange(of: tool) { _, t in
            model.cropEditing = (t == .crop)
            model.retouchEditing = (t == .retouch)
            if t == .retouch { model.ensureAnalysis() } else { model.eraseMode = false }
        }
        .onAppear {
            model.cropEditing = (tool == .crop)
            model.retouchEditing = (tool == .retouch)
            if tool == .retouch { model.ensureAnalysis() }
            let args = CommandLine.arguments
            if args.contains("-demo") {
                if let rt = args.first(where: { $0.hasPrefix("-rt=") }) {
                    var r = RetouchParams()
                    switch String(rt.dropFirst(4)) {
                    case "face": r.smooth = 60; r.eyes = 50; r.teeth = 50
                    case "reshape": r.jaw = 70; r.faceSize = 50; r.eyeSize = 60
                    case "body": r.waist = 70; r.legs = 60; r.shoulders = 50
                    case "bg": r.bg = 1
                    case "erase": r.erase = [EraseStroke(pts: [CGPoint(x: 0.42, y: 0.40), CGPoint(x: 0.5, y: 0.46)], r: 0.05)]
                    default: break
                    }
                    model.state.retouch = r
                    model.ensureAnalysis()
                }
                if args.contains("-square") { model.state.aspect = .square; model.state.cropX = 0.2 }
                if let t = args.first(where: { $0.hasPrefix("-text=") }) { model.state.text.text = String(t.dropFirst(6)); model.state.text.fontIndex = 9 }
            }
        }
        .sheet(item: $exported) { item in
            ExportSheet(item: item)
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button { onClose() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
                    .frame(width: 38, height: 38).background(Color.white, in: Circle())
            }
            Button { model.undo() } label: {
                Image(systemName: "arrow.uturn.backward").frame(width: 38, height: 38)
            }.disabled(!model.canUndo)
            Button { model.redo() } label: {
                Image(systemName: "arrow.uturn.forward").frame(width: 38, height: 38)
            }.disabled(!model.canRedo)
            Spacer()
            FlagToggle()
            Button {
                exporting = true
                model.renderFull { img in
                    exporting = false
                    if let img = img { exported = ExportItem(image: img) }
                }
            } label: {
                Text(tr("Lưu"))
                    .font(.system(size: 15, weight: .bold))
                    .padding(.horizontal, 20).frame(height: 38)
                    .background(Color.gold, in: Capsule())
                    .foregroundStyle(Color.black)
            }
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 14)
        .padding(.top, 14).padding(.bottom, 6)
    }

    private var imageArea: some View {
        ZStack {
            if let img = model.showOriginal ? model.originalPreview : model.preview {
                Image(uiImage: img)
                    .resizable().scaledToFit()
                    .overlay {
                        if model.eraseMode, tool == .retouch { EraseOverlay(model: model) }
                    }
                    .overlay {
                        if model.working {
                            ZStack {
                                Color.black.opacity(0.25)
                                ProgressView().tint(.white).scaleEffect(1.3)
                            }
                        }
                    }
                    .overlay {
                        if model.cropEditing, !model.showOriginal, (model.state.aspect.ratio != nil || model.state.cropZoom > 1.001) {
                            CropOverlay(model: model, ratio: model.state.aspect.ratio)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                    .padding(14)
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.15, maximumDistance: 40, pressing: { p in
            if !model.eraseMode && !model.cropEditing { model.showOriginal = p }
        }, perform: {})
    }

    private var panel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                switch tool {
                case .filter: FilterPanel(model: model)
                case .retouch: RetouchPanel(model: model)
                case .adjust: AdjustPanel(model: model)
                case .advanced: AdvancedPanel(model: model)
                case .film: FilmPanel(model: model)
                case .crop: CropPanel(model: model)
                case .text: TextPanel(model: model)
                }
            }
            .padding(16)
        }
        .frame(height: 300)
        .background(Color.white, in: UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22))
        .shadow(color: .black.opacity(0.06), radius: 10, y: -3)
    }

    private var toolBar: some View {
        HStack {
            ForEach(Tool.allCases.filter { $0 != .advanced }) { t in
                Button { tool = t } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 18)).frame(height: 24)
                        Text(tr(t.title).uppercased())
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(tool == t ? Color.gold : Color.secondary)
                }
            }
        }
        .padding(.top, 10).padding(.bottom, 26)
        .background(Color.white)
    }
}

// MARK: - Các bảng công cụ

struct FilterPanel: View {
    @ObservedObject private var loc = Loc.shared
    @ObservedObject private var luts = LUTStore.shared
    @ObservedObject var model: EditorModel
    @State private var importing = false
    @State private var importError = false
    @State private var showPlus = false
    @ObservedObject private var plus = PlusStore.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(Presets.available.enumerated()), id: \.element.id) { idx, p in
                        Button {
                            if Presets.isLocked(p.id) { showPlus = true; return }
                            model.state.presetID = p.id
                            model.commit()
                        } label: {
                            VStack(spacing: 4) {
                                ZStack(alignment: .topLeading) {
                                    if let t = model.thumbs[p.id] {
                                        Image(uiImage: t).resizable().scaledToFill()
                                            .frame(width: 74, height: 74).clipped()
                                    } else {
                                        Color(white: 0.9).frame(width: 74, height: 74)
                                    }
                                    if Presets.isLocked(p.id) {
                                        Image(systemName: "lock.fill").font(.system(size: 9, weight: .bold))
                                            .frame(width: 18, height: 18).background(Color.gold, in: Circle())
                                            .foregroundStyle(Color.black)
                                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                                            .padding(4)
                                    }
                                    Text(String(format: "%02d", idx))
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 4).padding(.vertical, 1)
                                        .background(Color.goldLight, in: RoundedRectangle(cornerRadius: 3))
                                        .foregroundStyle(Color.black).padding(4)
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(model.state.presetID == p.id ? Color.gold : Color.clear, lineWidth: 2.5))
                                Text(tr(p.name).uppercased())
                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.ink)
                                    .lineLimit(1)
                            }
                            .frame(width: 78)
                        }
                        .contextMenu {
                            if p.id.hasPrefix("lut:") {
                                Button(role: .destructive) {
                                    if model.state.presetID == p.id { model.state.presetID = "none"; model.commit() }
                                    luts.delete(String(p.id.dropFirst(4)))
                                } label: { Label(tr("Xóa LUT"), systemImage: "trash") }
                            }
                        }
                    }
                    Button { importing = true } label: {
                        VStack(spacing: 4) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10).strokeBorder(Color.gold, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                                Image(systemName: "plus").font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.gold)
                            }
                            .frame(width: 74, height: 74)
                            Text(tr("Thêm LUT").uppercased())
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color.ink)
                        }
                        .frame(width: 78)
                    }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data, .plainText], allowsMultipleSelection: false) { result in
                guard case .success(let urls) = result, let u = urls.first else { return }
                do {
                    let name = try luts.importFile(u)
                    model.buildThumbs()
                    model.state.presetID = "lut:" + name
                    model.commit()
                } catch {
                    importError = true
                }
            }
            .alert(tr("File không phải LUT .cube hợp lệ"), isPresented: $importError) { Button("OK") {} }
            .sheet(isPresented: $showPlus) { PlusView() }
            ParamSlider(title: "Cường độ", value: Binding(get: { model.state.presetAmount * 100 }, set: { model.state.presetAmount = $0 / 100 }), range: 0...100, onCommit: { model.commit() })
        }
    }
}

struct AdjustPanel: View {
    @ObservedObject private var loc = Loc.shared
    @ObservedObject var model: EditorModel
    // Rút gọn: chỉ giữ những thông số người dùng phổ thông cần.
    static let items: [(String, String, ClosedRange<Double>)] = [
        ("Độ sáng", "brightness", -100...100), ("Tương phản", "contrast", -100...100),
        ("Bão hòa", "saturation", -100...100), ("Nhiệt độ màu", "warmth", -100...100),
        ("Vùng sáng", "highlights", -100...100), ("Vùng tối", "shadows", -100...100),
        ("Độ nét", "sharpness", 0...100)
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Chip(title: "TỰ ĐỘNG", on: model.state.auto) { model.state.auto.toggle(); model.commit() }
                Chip(title: "ĐẶT LẠI", on: false) { model.state.adj = Adjustments(); model.state.auto = false; model.commit() }
            }
            ForEach(AdjustPanel.items, id: \.1) { item in
                if let kp = Adjustments.byName[item.1] {
                    ParamSlider(title: item.0, value: Binding(get: { model.state.adj[keyPath: kp] }, set: { model.state.adj[keyPath: kp] = $0 }), range: item.2, onCommit: { model.commit() })
                }
            }
        }
    }
}

struct AdvancedPanel: View {
    @ObservedObject private var loc = Loc.shared
    @ObservedObject var model: EditorModel
    private func b(_ kp: WritableKeyPath<CurveAdj, Double>) -> Binding<Double> {
        Binding(get: { model.state.curve[keyPath: kp] }, set: { model.state.curve[keyPath: kp] = $0 })
    }
    private func r(_ kp: WritableKeyPath<RadialAdj, Double>, scale: Double = 1) -> Binding<Double> {
        Binding(get: { model.state.radial[keyPath: kp] * scale }, set: { model.state.radial[keyPath: kp] = $0 / scale })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("ĐƯỜNG CONG MÀU")).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
            ParamSlider(title: "Vùng tối", value: b(\.shadows), range: -50...50, onCommit: { model.commit() })
            ParamSlider(title: "Vùng giữa", value: b(\.mids), range: -50...50, onCommit: { model.commit() })
            ParamSlider(title: "Vùng sáng", value: b(\.lights), range: -50...50, onCommit: { model.commit() })
            ParamSlider(title: "Kênh đỏ", value: b(\.r), range: -50...50, onCommit: { model.commit() })
            ParamSlider(title: "Kênh lục", value: b(\.g), range: -50...50, onCommit: { model.commit() })
            ParamSlider(title: "Kênh lam", value: b(\.b), range: -50...50, onCommit: { model.commit() })
            Divider()
            Text(tr("CHỈNH THEO VÙNG TRÒN")).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
            HStack {
                Chip(title: "BẬT VÙNG TRÒN", on: model.state.radial.on) { model.state.radial.on.toggle(); model.commit() }
                Chip(title: "ĐẢO VÙNG", on: model.state.radial.invert) { model.state.radial.invert.toggle(); model.commit() }
            }
            ParamSlider(title: "Vị trí ngang", value: r(\.x, scale: 100), range: 0...100, onCommit: { model.commit() })
            ParamSlider(title: "Vị trí dọc", value: r(\.y, scale: 100), range: 0...100, onCommit: { model.commit() })
            ParamSlider(title: "Kích thước", value: r(\.size, scale: 100), range: 5...100, onCommit: { model.commit() })
            ParamSlider(title: "Độ mờ viền", value: r(\.feather, scale: 100), range: 0...100, onCommit: { model.commit() })
            ParamSlider(title: "Phơi sáng trong vùng", value: r(\.exposure), range: -100...100, onCommit: { model.commit() })
            ParamSlider(title: "Bão hòa trong vùng", value: r(\.saturation), range: -100...100, onCommit: { model.commit() })
        }
    }
}

struct FilmPanel: View {
    @ObservedObject private var loc = Loc.shared
    @ObservedObject var model: EditorModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("RÒ SÁNG")).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) { HStack {
                ForEach(Array(["Cam trái", "Đỏ phải", "Vàng dưới", "Hai bên"].enumerated()), id: \.offset) { i, n in
                    Chip(title: n.uppercased(), on: model.state.leakStyle == i) { model.state.leakStyle = i; model.commit() }
                }
            } }
            ParamSlider(title: "Độ mạnh rò sáng", value: Binding(get: { model.state.adj.leak }, set: { model.state.adj.leak = $0 }), range: 0...100, onCommit: { model.commit() })
            Divider()
            Text(tr("TEM NGÀY")).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) { HStack {
                Chip(title: "BẬT TEM NGÀY", on: model.state.stampOn) { model.state.stampOn.toggle(); model.commit() }
                ForEach(Array(["Cam", "Trắng", "Xanh"].enumerated()), id: \.offset) { i, n in
                    Chip(title: n.uppercased(), on: model.state.stampColor == i) { model.state.stampColor = i; model.commit() }
                }
            } }
            ScrollView(.horizontal, showsIndicators: false) { HStack {
                ForEach(Array(["Trên trái", "Trên phải", "Dưới trái", "Dưới phải"].enumerated()), id: \.offset) { i, n in
                    Chip(title: n.uppercased(), on: model.state.stampPos == i) { model.state.stampPos = i; model.commit() }
                }
            } }
            TextField(tr("Để trống = ngày hôm nay"), text: $model.state.stampText)
                .textFieldStyle(.roundedBorder)
                .onSubmit { model.commit() }
            Divider()
            Text(tr("KHUNG ẢNH")).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(FrameStyle.allCases) { f in
                        Chip(title: f.title.uppercased(), on: model.state.frame == f) { model.state.frame = f; model.commit() }
                    }
                }
            }
        }
    }
}

struct CropPanel: View {
    @ObservedObject private var loc = Loc.shared
    @ObservedObject var model: EditorModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("TỈ LỆ KHUNG")).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(CropAspect.allCases) { a in
                        Chip(title: a.title.uppercased(), on: model.state.aspect == a) {
                            model.state.aspect = a; model.state.cropX = 0.5; model.state.cropY = 0.5; model.state.cropZoom = 1; model.commit()
                        }
                    }
                }
            }
            Text(tr("Kéo khung để chọn vùng cắt, chụm hai ngón hoặc dùng thanh Thu phóng để zoom")).font(.system(size: 12)).foregroundStyle(.secondary)
            ParamSlider(title: "Thu phóng", value: Binding(get: { model.state.cropZoom * 100 }, set: { model.state.cropZoom = max(1, $0 / 100) }), range: 100...500, onCommit: { model.commit() })
            Text(tr("XOAY & LẬT")).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                toolButton("rotate.left", "Trái 90°") { model.state.rotation = (model.state.rotation + 3) % 4; model.commit() }
                toolButton("rotate.right", "Phải 90°") { model.state.rotation = (model.state.rotation + 1) % 4; model.commit() }
                toolButton("arrow.left.and.right.righttriangle.left.righttriangle.right", "Lật ngang") { model.state.flipH.toggle(); model.commit() }
            }
        }
    }
    private func toolButton(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 18))
                Text(tr(title)).font(.system(size: 11))
            }
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(Color(white: 0.95), in: RoundedRectangle(cornerRadius: 12))
            .foregroundStyle(Color.ink)
        }
    }
}

struct TextPanel: View {
    @ObservedObject private var loc = Loc.shared
    @ObservedObject var model: EditorModel
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(tr("Nhập chữ lên ảnh"), text: $model.state.text.text)
                .textFieldStyle(.roundedBorder)
                .onSubmit { model.commit() }
            Text(tr("KIỂU CHỮ")).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(TextFonts.names.enumerated()), id: \.offset) { i, n in
                        let on = model.state.text.fontIndex == i
                        Button {
                            model.state.text.fontIndex = i; model.commit(); Haptics.tap(.light)
                        } label: {
                            VStack(spacing: 2) {
                                Text("Aa").font(Font(TextFonts.font(i, size: 22, bold: model.state.text.bold)))
                                Text(tr(n)).font(.system(size: 9, weight: .semibold)).lineLimit(1)
                            }
                            .frame(width: 66, height: 58)
                            .background(on ? Color.gold.opacity(0.18) : Color(white: 0.95), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? Color.gold : .clear, lineWidth: 2))
                            .foregroundStyle(Color.ink)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack {
                ForEach(Array(["Trắng", "Đen", "Vàng"].enumerated()), id: \.offset) { i, n in
                    Chip(title: n.uppercased(), on: model.state.text.colorIndex == i) { model.state.text.colorIndex = i; model.commit() }
                }
                Chip(title: "ĐẬM", on: model.state.text.bold) { model.state.text.bold.toggle(); model.commit() }
            }
            ParamSlider(title: "Cỡ chữ", value: Binding(get: { model.state.text.size * 100 }, set: { model.state.text.size = $0 / 100 }), range: 2...20, onCommit: { model.commit() })
            ParamSlider(title: "Vị trí ngang", value: Binding(get: { model.state.text.x * 100 }, set: { model.state.text.x = $0 / 100 }), range: 0...100, onCommit: { model.commit() })
            ParamSlider(title: "Vị trí dọc", value: Binding(get: { model.state.text.y * 100 }, set: { model.state.text.y = $0 / 100 }), range: 0...100, onCommit: { model.commit() })
        }
    }
}

struct ExportSheet: View {
    @ObservedObject private var loc = Loc.shared
    let item: ExportItem
    @State private var saved = false
    @State private var failed = false
    @State private var sharing = false
    @State private var souvenir = false
    var allowSouvenir = true

    var body: some View {
        VStack(spacing: 16) {
            Capsule().fill(Color(white: 0.8)).frame(width: 40, height: 5).padding(.top, 8)
            Text(tr("Ảnh đã sẵn sàng")).font(.system(size: 22, weight: .bold, design: .serif))
            Image(uiImage: item.image).resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 8)).frame(maxHeight: 320)
            Text("\(Int(item.image.size.width)) × \(Int(item.image.size.height)) px")
                .font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
            Button {
                PhotoSaver.save(item.image) { ok in
                    saved = ok
                    failed = !ok
                }
            } label: {
                Text(saved ? tr("Đã lưu vào Ảnh ✓") : tr("Lưu vào Ảnh"))
                    .font(.system(size: 16, weight: .bold))
                    .frame(maxWidth: .infinity).frame(height: 50)
                    .background(Color.gold, in: RoundedRectangle(cornerRadius: 14))
                    .foregroundStyle(Color.black)
            }
            .disabled(saved)
            Button { sharing = true } label: {
                Text(tr("Chia sẻ"))
                    .font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity).frame(height: 50)
                    .background(Color(white: 0.94), in: RoundedRectangle(cornerRadius: 14))
                    .foregroundStyle(Color.ink)
            }
            if allowSouvenir {
                Button { souvenir = true } label: {
                    Label(L("Làm đồ lưu niệm", "Make a souvenir"), systemImage: "seal")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background(Color.ink, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(Color.goldLight)
                }
            }
            if failed {
                Text(tr("Chưa lưu được. Hãy cho phép Vibe thêm ảnh trong Cài đặt → Vibe → Ảnh."))
                    .font(.system(size: 12)).foregroundStyle(.red).multilineTextAlignment(.center)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .presentationDetents([.large])
        .sheet(isPresented: $sharing) { ShareSheet(items: [item.image]) }
        .fullScreenCover(isPresented: $souvenir) { SouvenirView(photo: item.image, onClose: { souvenir = false }) }
    }
}


/// Khung cắt kéo được và zoom được: phần ngoài khung làm tối, có lưới 3x3.
struct CropOverlay: View {
    @ObservedObject var model: EditorModel
    let ratio: Double?
    @State private var start: (Double, Double)? = nil
    @State private var zoomStart: Double? = nil

    var body: some View {
        GeometryReader { g in
            let W = g.size.width, H = g.size.height
            let r = ratio ?? (W / H)
            let zoom = max(1, min(6, model.state.cropZoom))
            let fitW = W / H > r
            let cw = (fitW ? H * r : W) / zoom
            let ch = (fitW ? H : W / r) / zoom
            let x = (W - cw) * model.state.cropX
            let y = (H - ch) * model.state.cropY
            ZStack(alignment: .topLeading) {
                Path { p in
                    p.addRect(CGRect(x: 0, y: 0, width: W, height: H))
                    p.addRect(CGRect(x: x, y: y, width: cw, height: ch))
                }
                .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                Path { p in
                    for k in 1...2 {
                        let fx = x + cw * Double(k) / 3, fy = y + ch * Double(k) / 3
                        p.move(to: CGPoint(x: fx, y: y)); p.addLine(to: CGPoint(x: fx, y: y + ch))
                        p.move(to: CGPoint(x: x, y: fy)); p.addLine(to: CGPoint(x: x + cw, y: fy))
                    }
                }
                .stroke(Color.white.opacity(0.5), lineWidth: 0.5)
                Rectangle().stroke(Color.white, lineWidth: 2)
                    .frame(width: cw, height: ch).offset(x: x, y: y)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if start == nil { start = (model.state.cropX, model.state.cropY) }
                        guard let s = start else { return }
                        let dx = W - cw > 1 ? v.translation.width / (W - cw) : 0
                        let dy = H - ch > 1 ? v.translation.height / (H - ch) : 0
                        model.state.cropX = min(1, max(0, s.0 + dx))
                        model.state.cropY = min(1, max(0, s.1 + dy))
                    }
                    .onEnded { _ in start = nil; model.commit() }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { m in
                        if zoomStart == nil { zoomStart = model.state.cropZoom }
                        guard let z0 = zoomStart else { return }
                        // chụm ra = zoom vào vùng nhỏ hơn
                        model.state.cropZoom = min(6, max(1, z0 * Double(m)))
                    }
                    .onEnded { _ in zoomStart = nil; model.commit() }
            )
        }
    }
}
