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
        state = s
        history = [s]
        scheduleRender()
        buildThumbs()
    }

    var originalPreview: UIImage {
        UIImage(cgImage: fullImage.cgImage ?? CGImage.emptyImage)
    }

    func scheduleRender() {
        token += 1
        let tok = token
        var st = state
        if cropEditing && (st.aspect.ratio != nil || st.cropZoom > 1.001) {
            st.aspect = .original
            st.cropZoom = 1
            st.frame = .none
            st.stampOn = false
            st.text.text = ""
        }
        let src = smallCI
        queue.async { [weak self] in
            let out = FilterEngine.final(source: src, state: st)
            DispatchQueue.main.async {
                guard let self = self, tok == self.token else { return }
                self.preview = out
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
        queue.async {
            let out = FilterEngine.final(source: src, state: st)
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
