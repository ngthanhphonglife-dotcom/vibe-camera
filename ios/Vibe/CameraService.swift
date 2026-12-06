import AVFoundation
import UIKit
import CoreImage

final class CameraService: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate {
    @Published var frame: UIImage?
    @Published var authorized = true
    @Published var position: AVCaptureDevice.Position = .back
    @Published var flashOn = false
    // Điều khiển tay
    @Published var lensOptions: [Double] = [1]
    @Published var zoom: Double = 1
    @Published var ev: Float = 0
    @Published var evRange: ClosedRange<Float> = -2...2
    @Published var wb: WBMode = .auto
    @Published var manualFocus: Float? = nil
    @Published var histogram: [Float] = []
    var histogramOn = false
    var zebraOn = false
    var peakingOn = false
    @Published var manual = false
    @Published var iso: Float = 100
    @Published var shutter: Double = 1.0 / 60
    @Published var isoRange: ClosedRange<Float> = 50...3200
    @Published var shutterRange: ClosedRange<Double> = (1.0 / 8000)...(1.0 / 4)
    @Published var kelvin: Float? = nil
    private var zoomBase: Double = 1
    private var frameCount = 0

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "vibe.session")
    private let videoQueue = DispatchQueue(label: "vibe.video")
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var configured = false
    private var input: AVCaptureDeviceInput?
    private var photoHandler: ((UIImage) -> Void)?
    private var busy = false
    var livePreset: String = "none"
    private let liveLock = NSLock()
    private var _liveState: EditState?
    /// Trạng thái màu của bộ đồ nghề (máy + ống kính + phim) để xem trước trực tiếp.
    var liveState: EditState? {
        get { liveLock.lock(); defer { liveLock.unlock() }; return _liveState }
        set { liveLock.lock(); _liveState = newValue; liveLock.unlock() }
    }
    private var frontCamera = false

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { ok in
            DispatchQueue.main.async { self.authorized = ok }
            guard ok else { return }
            self.sessionQueue.async {
                self.configureIfNeeded()
                if !self.session.isRunning { self.session.startRunning() }
            }
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func device(for pos: AVCaptureDevice.Position) -> AVCaptureDevice? {
        // Dùng ống kính vật lý (không dùng ống kính ảo) để chỉnh tay được ISO, màn trập, WB, lấy nét.
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: pos)
    }

    /// Ánh xạ mức zoom hiển thị -> (ống kính vật lý, hệ số zoom trên ống kính đó).
    private var lensMap: [Double: (AVCaptureDevice, CGFloat)] = [:]

    /// Tính các ống kính (0.5x / 1x / 2x / tele) và đặt lại mọi chỉnh tay về tự động.
    private func setupLenses(_ d: AVCaptureDevice) {
        var map: [Double: (AVCaptureDevice, CGFloat)] = [:]
        if d.position == .back {
            let uw = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
            let tele = AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
            map[1] = (d, 1)
            if let uw = uw { map[0.5] = (uw, 1) }
            var teleX: Double = 0
            if let tele = tele {
                teleX = 3
                if let v = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back),
                   let last = v.virtualDeviceSwitchOverVideoZoomFactors.last {
                    teleX = last.doubleValue * 0.5
                } else if let v = AVCaptureDevice.default(.builtInDualCamera, for: .video, position: .back),
                          let last = v.virtualDeviceSwitchOverVideoZoomFactors.last {
                    teleX = last.doubleValue
                }
                teleX = max(2, (teleX * 2).rounded() / 2)
                map[teleX] = (tele, 1)
            }
            if map[2] == nil { map[2] = (d, 2) }
        }
        lensMap = map
        let opts = map.isEmpty ? [1.0] : map.keys.sorted()
        applyDefaults(d)
        let fmt = d.activeFormat
        let isoR = fmt.minISO...fmt.maxISO
        let shR = max(1.0 / 16000, fmt.minExposureDuration.seconds)...min(1.0, fmt.maxExposureDuration.seconds)
        let range = d.minExposureTargetBias...d.maxExposureTargetBias
        let clamped = max(-3, range.lowerBound)...min(3, range.upperBound)
        DispatchQueue.main.async {
            self.lensOptions = opts
            self.zoom = 1
            self.ev = 0
            self.evRange = clamped
            self.wb = .auto
            self.manualFocus = nil
            self.manual = false
            self.kelvin = nil
            self.isoRange = isoR
            self.shutterRange = shR
        }
    }

    private func applyDefaults(_ d: AVCaptureDevice) {
        guard (try? d.lockForConfiguration()) != nil else { return }
        d.videoZoomFactor = 1
        if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
        if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
        if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { d.whiteBalanceMode = .continuousAutoWhiteBalance }
        d.setExposureTargetBias(0, completionHandler: nil)
        d.unlockForConfiguration()
    }

    // MARK: Áp dụng an toàn (luôn kiểm tra ống kính có hỗ trợ không)

    private func applyFocus(_ d: AVCaptureDevice, _ lens: Float?) {
        if let v = lens, d.isLockingFocusWithCustomLensPositionSupported, d.isFocusModeSupported(.locked) {
            d.setFocusModeLocked(lensPosition: max(0, min(1, v)), completionHandler: nil)
        } else if d.isFocusModeSupported(.continuousAutoFocus) {
            d.focusMode = .continuousAutoFocus
        }
    }

    private func applyKelvin(_ d: AVCaptureDevice, _ k: Float?) {
        if let k = k, d.isLockingWhiteBalanceWithCustomDeviceGainsSupported, d.isWhiteBalanceModeSupported(.locked) {
            var g = d.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: k, tint: 0))
            let mx = d.maxWhiteBalanceGain
            g.redGain = max(1, min(mx, g.redGain))
            g.greenGain = max(1, min(mx, g.greenGain))
            g.blueGain = max(1, min(mx, g.blueGain))
            d.setWhiteBalanceModeLocked(with: g, completionHandler: nil)
        } else if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
            d.whiteBalanceMode = .continuousAutoWhiteBalance
        }
    }

    private func applyExposure(_ d: AVCaptureDevice, manual: Bool, iso: Float, shutter: Double, ev: Float) {
        if manual, d.isExposureModeSupported(.custom) {
            let f = d.activeFormat
            let sec = max(f.minExposureDuration.seconds, min(f.maxExposureDuration.seconds, shutter))
            d.setExposureModeCustom(duration: CMTime(seconds: sec, preferredTimescale: 1_000_000),
                                    iso: max(f.minISO, min(f.maxISO, iso)), completionHandler: nil)
        } else {
            if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
            d.setExposureTargetBias(max(d.minExposureTargetBias, min(d.maxExposureTargetBias, ev)), completionHandler: nil)
        }
    }

    /// Chuyển Tự động / Chỉnh tay (tốc độ màn trập + ISO).
    func setManual(_ on: Bool) {
        manual = on
        let ev = self.ev
        withDevice { d in
            if on {
                let iso = max(d.activeFormat.minISO, min(d.activeFormat.maxISO, d.iso))
                let sh = d.exposureDuration.seconds
                DispatchQueue.main.async { self.iso = iso; self.shutter = sh }
            } else {
                self.applyExposure(d, manual: false, iso: 0, shutter: 0, ev: ev)
            }
        }
    }

    func setExposure(iso: Float? = nil, shutter: Double? = nil) {
        if let i = iso { self.iso = i }
        if let s = shutter { self.shutter = s }
        let i = self.iso, sh = self.shutter
        withDevice { d in self.applyExposure(d, manual: true, iso: i, shutter: sh, ev: 0) }
    }

    /// Cân bằng trắng theo độ K (nil = tự động).
    func setKelvin(_ k: Float?) {
        kelvin = k
        withDevice { d in self.applyKelvin(d, k) }
    }

    private func withDevice(_ f: @escaping (AVCaptureDevice) -> Void) {
        sessionQueue.async {
            guard let d = self.input?.device, (try? d.lockForConfiguration()) != nil else { return }
            f(d)
            d.unlockForConfiguration()
        }
    }

    /// Đổi ống kính: chuyển sang ống kính vật lý tương ứng và giữ nguyên các chỉnh tay.
    func setZoom(_ display: Double) {
        zoom = display
        let man = manual, iso = self.iso, sh = shutter, ev = self.ev, k = kelvin, foc = manualFocus
        sessionQueue.async {
            guard let (dev, factor) = self.lensMap[display] else { return }
            if dev.uniqueID != self.input?.device.uniqueID,
               let ni = try? AVCaptureDeviceInput(device: dev) {
                self.session.beginConfiguration()
                let old = self.input
                if let o = old { self.session.removeInput(o) }
                if self.session.canAddInput(ni) {
                    self.session.addInput(ni)
                    self.input = ni
                } else if let o = old {
                    self.session.addInput(o)
                }
                self.session.commitConfiguration()
                self.updateConnection()
                let fmt = dev.activeFormat
                let isoR = fmt.minISO...fmt.maxISO
                let shR = max(1.0 / 16000, fmt.minExposureDuration.seconds)...min(1.0, fmt.maxExposureDuration.seconds)
                DispatchQueue.main.async { self.isoRange = isoR; self.shutterRange = shR }
            }
            guard let d = self.input?.device, (try? d.lockForConfiguration()) != nil else { return }
            d.videoZoomFactor = max(d.minAvailableVideoZoomFactor, min(d.maxAvailableVideoZoomFactor, factor))
            self.applyExposure(d, manual: man, iso: iso, shutter: sh, ev: ev)
            self.applyKelvin(d, k)
            self.applyFocus(d, foc)
            d.unlockForConfiguration()
        }
    }

    func setEV(_ v: Float) {
        ev = v
        withDevice { d in
            d.setExposureTargetBias(max(d.minExposureTargetBias, min(d.maxExposureTargetBias, v)), completionHandler: nil)
        }
    }

    func setWB(_ m: WBMode) {
        wb = m
        withDevice { d in self.applyKelvin(d, m.kelvin) }
    }

    /// nil = lấy nét tự động; 0 = gần nhất, 1 = xa nhất.
    func setFocus(_ lens: Float?) {
        manualFocus = lens
        withDevice { d in self.applyFocus(d, lens) }
    }

    /// Chạm để lấy nét + đo sáng (toạ độ thiết bị 0...1).
    func focus(at p: CGPoint) {
        manualFocus = nil
        let man = manual
        withDevice { d in
            if d.isFocusPointOfInterestSupported, d.isFocusModeSupported(.autoFocus) {
                d.focusPointOfInterest = p
                d.focusMode = .autoFocus
            }
            if !man, d.isExposurePointOfInterestSupported, d.isExposureModeSupported(.continuousAutoExposure) {
                d.exposurePointOfInterest = p
                d.exposureMode = .continuousAutoExposure
            }
        }
    }

    private func configureIfNeeded() {
        guard !configured else { return }
        session.beginConfiguration()
        session.sessionPreset = .photo
        if let d = device(for: .back), let i = try? AVCaptureDeviceInput(device: d), session.canAddInput(i) {
            session.addInput(i)
            input = i
            setupLenses(d)
        }
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        session.commitConfiguration()
        configured = true
        updateConnection()
    }

    private func updateConnection() {
        // Ảnh chụp: luôn dựng đứng; camera trước lật gương theo cài đặt
        if let pc = photoOutput.connection(with: .video) {
            if pc.isVideoRotationAngleSupported(90) { pc.videoRotationAngle = 90 }
            if pc.isVideoMirroringSupported {
                pc.automaticallyAdjustsVideoMirroring = false
                pc.isVideoMirrored = frontCamera && AppSettings.shared.mirrorFront
            }
        }
        if let c = videoOutput.connection(with: .video) {
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
            if c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring = false
                c.isVideoMirrored = frontCamera
            }
        }
    }

    func flip() {
        let target: AVCaptureDevice.Position = frontCamera ? .back : .front
        sessionQueue.async {
            guard let d = self.device(for: target), let ni = try? AVCaptureDeviceInput(device: d) else { return }
            self.session.beginConfiguration()
            if let old = self.input { self.session.removeInput(old) }
            if self.session.canAddInput(ni) {
                self.session.addInput(ni)
                self.input = ni
                self.frontCamera = (target == .front)
                self.setupLenses(d)
            } else if let old = self.input {
                self.session.addInput(old)
            }
            self.session.commitConfiguration()
            self.updateConnection()
            self.sessionQueue.asyncAfter(deadline: .now() + 0.3) { self.updateConnection() }
            DispatchQueue.main.async {
                self.position = target
                if target == .front { self.flashOn = false }
            }
        }
    }

    func capture(completion: @escaping (UIImage) -> Void) {
        photoHandler = completion
        let useFlash = flashOn
        sessionQueue.async {
            self.updateConnection()
            let s = AVCapturePhotoSettings()
            if useFlash, self.photoOutput.supportedFlashModes.contains(.on) { s.flashMode = .on }
            self.photoOutput.capturePhoto(with: s, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation(), let img = UIImage(data: data) else { return }
        let front = frontCamera
        var prepared = img.prepared(maxSide: AppSettings.shared.maxSide)
        // Dự phòng: nếu ảnh vẫn nằm ngang (kết nối chưa xoay kịp), tự dựng đứng
        if prepared.size.width > prepared.size.height, let cg = prepared.cgImage {
            let o: UIImage.Orientation = front ? (AppSettings.shared.mirrorFront ? .leftMirrored : .right) : .right
            prepared = UIImage(cgImage: cg, scale: 1, orientation: o).prepared(maxSide: AppSettings.shared.maxSide)
        }
        DispatchQueue.main.async {
            self.photoHandler?(prepared)
            self.photoHandler = nil
        }
    }

    private func computeHistogram(_ img: CIImage) {
        let bins = 48
        let h = img.applyingFilter("CIAreaHistogram", parameters: [
            kCIInputExtentKey: CIVector(cgRect: img.extent), "inputCount": bins, "inputScale": 1
        ])
        var buf = [Float](repeating: 0, count: bins * 4)
        buf.withUnsafeMutableBytes { ptr in
            FilterEngine.context.render(h, toBitmap: ptr.baseAddress!, rowBytes: bins * 16,
                                        bounds: CGRect(x: 0, y: 0, width: bins, height: 1), format: .RGBAf, colorSpace: nil)
        }
        var luma = [Float](repeating: 0, count: bins)
        for i in 0..<bins {
            let r: Float = buf[i * 4], g: Float = buf[i * 4 + 1], b: Float = buf[i * 4 + 2]
            luma[i] = 0.3 * r + 0.59 * g + 0.11 * b
        }
        let peak: Float = max(luma.max() ?? 1, 0.000001)
        let norm: [Float] = luma.map { (v: Float) -> Float in min(1, v / peak) }
        DispatchQueue.main.async { self.histogram = norm }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if busy { return }
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        busy = true
        // Đảm bảo khung xem trước luôn dựng đứng (camera trước/sau)
        if connection.isVideoRotationAngleSupported(90), connection.videoRotationAngle != 90 {
            connection.videoRotationAngle = 90
        }
        var ci = CIImage(cvPixelBuffer: pb)
        if ci.extent.width > ci.extent.height {
            ci = ci.oriented(frontCamera ? .leftMirrored : .right)
            ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.minX, y: -ci.extent.minY))
        }
        let m = max(ci.extent.width, ci.extent.height)
        if m > 1000 {
            let k = 1000 / m
            ci = ci.transformed(by: CGAffineTransform(scaleX: k, y: k))
        }
        var st = liveState ?? EditState()
        if liveState == nil { st.presetID = livePreset }
        var out = FilterEngine.render(FilterEngine.normalize(ci), state: st)
        frameCount += 1
        if histogramOn && frameCount % 4 == 0 { computeHistogram(out) }
        if zebraOn { out = Overlays.zebra(out) }
        if peakingOn { out = Overlays.peaking(out) }
        if let img = FilterEngine.uiImage(out) {
            DispatchQueue.main.async {
                self.frame = img
                self.busy = false
            }
        } else {
            busy = false
        }
    }
}

enum WBMode: String, CaseIterable, Identifiable {
    case auto, sunny, cloudy, tungsten, fluorescent
    var id: String { rawValue }
    var kelvin: Float? {
        switch self {
        case .auto: return nil
        case .sunny: return 5500
        case .cloudy: return 6500
        case .tungsten: return 3200
        case .fluorescent: return 4200
        }
    }
    var title: String {
        switch self {
        case .auto: return "Tự động"
        case .sunny: return "Nắng"
        case .cloudy: return "Nhiều mây"
        case .tungsten: return "Đèn vàng"
        case .fluorescent: return "Đèn trắng"
        }
    }
    var icon: String {
        switch self {
        case .auto: return "a.circle"
        case .sunny: return "sun.max"
        case .cloudy: return "cloud"
        case .tungsten: return "lightbulb"
        case .fluorescent: return "lightbulb.fill"
        }
    }
}

/// Lớp hỗ trợ trên khung ngắm (không lưu vào ảnh).
enum Overlays {
    private static func luma(_ img: CIImage) -> CIImage {
        img.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0.3, y: 0.59, z: 0.11, w: 0),
            "inputGVector": CIVector(x: 0.3, y: 0.59, z: 0.11, w: 0),
            "inputBVector": CIVector(x: 0.3, y: 0.59, z: 0.11, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
        ])
    }

    private static func stripes(_ ext: CGRect, _ color: CIColor) -> CIImage {
        let g = CIImage(color: .clear)
        let f = CIFilter(name: "CIStripesGenerator")!
        f.setValue(color, forKey: "inputColor0")
        f.setValue(CIColor.clear, forKey: "inputColor1")
        f.setValue(5, forKey: "inputWidth")
        let st = (f.outputImage ?? g).transformed(by: CGAffineTransform(rotationAngle: .pi / 4))
        return st.cropped(to: ext)
    }

    /// Sọc đỏ: vùng cháy sáng; sọc xanh: vùng quá tối.
    static func zebra(_ img: CIImage) -> CIImage {
        let ext = img.extent
        let l = luma(img)
        let over = l.applyingFilter("CIColorThreshold", parameters: ["inputThreshold": 0.96])
        let under = l.applyingFilter("CIColorInvert").applyingFilter("CIColorThreshold", parameters: ["inputThreshold": 0.96])
        var out = stripes(ext, CIColor(red: 1, green: 0.15, blue: 0.1)).applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: img, kCIInputMaskImageKey: over
        ])
        out = stripes(ext, CIColor(red: 0.2, green: 0.45, blue: 1)).applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: out, kCIInputMaskImageKey: under
        ])
        return out.cropped(to: ext)
    }

    /// Viền trắng ở chi tiết đang nét.
    static func peaking(_ img: CIImage) -> CIImage {
        let ext = img.extent
        let edges = luma(img).applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: 5])
            .applyingFilter("CIColorThreshold", parameters: ["inputThreshold": 0.35])
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: ext)
        return white.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: img, kCIInputMaskImageKey: edges
        ]).cropped(to: ext)
    }
}
