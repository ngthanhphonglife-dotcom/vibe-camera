import SwiftUI
import CoreImage
import Photos

final class EditorModel: ObservableObject {
    @Published var state = EditState() {
        didSet {
            guard state != oldValue else { return }
            // Đang kéo vùng cắt: ảnh xem trước không đổi, khỏi render lại
            if cropEditing {
                var a = state, b = oldValue
                a.cropX = 0; a.cropY = 0; a.cropZoom = 1; b.cropX = 0; b.cropY = 0; b.cropZoom = 1
                if a == b { return }
            }
            scheduleRender()
        }
    }
    /// Khi mở công cụ Cắt: hiện toàn bộ ảnh để kéo khung cắt.
    @Published var cropEditing = false {
        didSet { if cropEditing != oldValue { scheduleRender() } }
    }
    @Published var analysis: RetouchAnalysis?
    @Published var analyzing = false
    @Published var working = false
    /// Đang ở tab Đẹp: hiện ảnh gốc nguyên khung để toạ độ tô xóa khớp ảnh.
    @Published var retouchEditing = false {
        didSet { if retouchEditing != oldValue { scheduleRender() } }
    }
    @Published var eraseMode = false
    @Published var eraseR = 0.03
    @Published var preview: UIImage?
    @Published var thumbs: [String: UIImage] = [:]
    @Published var showOriginal = false
    @Published var canUndo = false
    @Published var canRedo = false

    private let fullImage: UIImage
    private let smallCI: CIImage
    private let fullCI: CIImage
    private let queue = DispatchQueue(label: "vibe.render", qos: .userInitiated)
    private var token = 0
    private let tokenLock = NSLock()
    var currentToken: Int { tokenLock.lock(); defer { tokenLock.unlock() }; return token }
    private var history: [EditState] = []
    private var hIndex = 0

    init(image: UIImage, presetID: String, stamp: Bool) {
        fullImage = image
        let full = image.cgImage.map { CIImage(cgImage: $0) } ?? CIImage()
        fullCI = full
        let small = image.prepared(maxSide: 1400)
        smallCI = small.cgImage.map { CIImage(cgImage: $0) } ?? CIImage()
        var s = EditState()
        s.presetID = presetID
        s.stampOn = stamp
        s.applyKit(presetID, userStamp: stamp)
        state = s
        history = [s]
        scheduleRender()
        buildThumbs()
    }

    var originalPreview: UIImage {
        UIImage(cgImage: fullImage.cgImage ?? CGImage.emptyImage)
    }

    func scheduleRender() {
        tokenLock.lock(); token += 1; let tok = token; tokenLock.unlock()
        var st = state
        if cropEditing && (st.aspect.ratio != nil || st.cropZoom > 1.001) {
            st.aspect = .original
            st.cropZoom = 1
            st.frame = .none
            st.stampOn = false
            st.text.text = ""
        }
        if retouchEditing {
            st.rotation = 0; st.flipH = false; st.aspect = .original; st.cropZoom = 1
            st.frame = .none; st.stampOn = false; st.text.text = ""
        }
        let src = smallCI
        let an = analysis
        let slow = !st.retouch.erase.isEmpty && !Eraser.isCached(st.retouch.erase, extent: src.extent)
        if slow { working = true }
        queue.async { [weak self] in
            // Bỏ qua lượt vẽ đã cũ (kéo thanh trượt nhanh) để khỏi dồn việc và tốn bộ nhớ
            if let s = self, s.currentToken != tok { return }
            let base = Retouch.apply(src, st.retouch, analysis: an)
            let out = FilterEngine.final(source: base, state: st)
            DispatchQueue.main.async {
                guard let self = self else { return }
                if tok == self.token { self.preview = out; self.working = false }
            }
        }
    }

    /// Nhận diện khuôn mặt, dáng người và nền (chạy một lần, hoàn toàn trên máy).
    func ensureAnalysis() {
        if analysis != nil || analyzing { return }
        analyzing = true
        guard let cg = fullImage.prepared(maxSide: 1200).cgImage else { analyzing = false; return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let a = Analyzer.run(cg)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.analysis = a
                self.analyzing = false
                self.scheduleRender()
            }
        }
    }

    func buildThumbs() {
        let src = fullImage.prepared(maxSide: 180)
        guard let cg = src.cgImage else { return }
        let ci = CIImage(cgImage: cg)
        queue.async { [weak self] in
            for p in Presets.available {
                var st = EditState()
                st.presetID = p.id
                let out = FilterEngine.render(FilterEngine.normalize(ci), state: st)
                if let img = FilterEngine.uiImage(out) {
                    DispatchQueue.main.async { self?.thumbs[p.id] = img }
                }
            }
        }
    }

    // MARK: Lịch sử
    func commit() {
        if history[hIndex] == state { return }
        history = Array(history[0...hIndex])
        history.append(state)
        if history.count > 60 { history.removeFirst() }
        hIndex = history.count - 1
        syncHistory()
    }

    func undo() {
        guard hIndex > 0 else { return }
        hIndex -= 1
        state = history[hIndex]
        syncHistory()
    }

    func redo() {
        guard hIndex < history.count - 1 else { return }
        hIndex += 1
        state = history[hIndex]
        syncHistory()
    }

    func resetHistory() {
        history = [state]
        hIndex = 0
        syncHistory()
    }

    private func syncHistory() {
        canUndo = hIndex > 0
        canRedo = hIndex < history.count - 1
    }

    // MARK: Xuất ảnh
    func renderFull(_ done: @escaping (UIImage?) -> Void) {
        let st = state
        let src = fullCI
        let an = analysis
        queue.async {
            let base = Retouch.apply(src, st.retouch, analysis: an)
            let out = FilterEngine.final(source: base, state: st)
            DispatchQueue.main.async { done(out) }
        }
    }
}

extension CGImage {
    static var emptyImage: CGImage {
        let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }
}

enum PhotoSaver {
    static func save(_ image: UIImage, completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            let heic: Data? = AppSettings.shared.heif ? image.heicData() : nil
            PHPhotoLibrary.shared().performChanges({
                if let data = heic {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
                } else {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
            }, completionHandler: { ok, _ in
                DispatchQueue.main.async { completion(ok) }
            })
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
