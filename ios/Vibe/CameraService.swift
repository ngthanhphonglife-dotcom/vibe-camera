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
        if pos == .back {
            for t in [AVCaptureDevice.DeviceType.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera] {
                if let d = AVCaptureDevice.default(t, for: .video, position: .back) { return d }
            }
        }
        return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: pos)
    }

    /// Tính các ống kính hiển thị (0.5x / 1x / 2x / tele) và đặt về 1x.
    private func setupLenses(_ d: AVCaptureDevice) {
        let types = d.constituentDevices.map { $0.deviceType }
        let hasUW = types.contains(.builtInUltraWideCamera)
        let base: Double = hasUW ? 0.5 : 1
        var opts: [Double] = hasUW ? [0.5, 1] : [1]
        let switches = d.virtualDeviceSwitchOverVideoZoomFactors.map { $0.doubleValue * base }
        let tele = (switches.last ?? 0) > 1.5 ? ((switches.last ?? 2) * 2).rounded() / 2 : 0
        if tele > 2.4 { opts.append(2); opts.append(tele) }
        else if tele > 1.5 { opts.append(tele) }
        else if d.position == .back { opts.append(2) }
        zoomBase = base
        if (try? d.lockForConfiguration()) != nil {
            d.videoZoomFactor = max(d.minAvailableVideoZoomFactor, min(d.maxAvailableVideoZoomFactor, CGFloat(1 / base)))
            if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
            if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
            if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { d.whiteBalanceMode = .continuousAutoWhiteBalance }
            d.setExposureTargetBias(0, completionHandler: nil)
            d.unlockForConfiguration()
        }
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

    /// Chuyển Tự động / Chỉnh tay (tốc độ màn trập + ISO).
    func setManual(_ on: Bool) {
        manual = on
        withDevice { d in
            if on {
                let iso = max(d.activeFormat.minISO, min(d.activeFormat.maxISO, d.iso))
                let sh = d.exposureDuration.seconds
                DispatchQueue.main.async { self.iso = iso; self.shutter = sh }
            } else if d.isExposureModeSupported(.continuousAutoExposure) {
                d.exposureMode = .continuousAutoExposure
                d.setExposureTargetBias(max(d.minExposureTargetBias, min(d.maxExposureTargetBias, self.ev)), completionHandler: nil)
            }
        }
    }

    func setExposure(iso: Float? = nil, shutter: Double? = nil) {
        if let i = iso { self.iso = i }
        if let s = shutter { self.shutter = s }
        let i = self.iso, sh = self.shutter
        withDevice { d in
            guard d.isExposureModeSupported(.custom) else { return }
            let f = d.activeFormat
            let dur = CMTime(seconds: max(f.minExposureDuration.seconds, min(f.maxExposureDuration.seconds, sh)), preferredTimescale: 1_000_000)
            d.setExposureModeCustom(duration: dur, iso: max(f.minISO, min(f.maxISO, i)), completionHandler: nil)
        }
    }

    /// Cân bằng trắng theo độ K (nil = tự động).
    func setKelvin(_ k: Float?) {
        kelvin = k
        withDevice { d in
            if let k = k, d.isWhiteBalanceModeSupported(.locked) {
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
    }

    private func withDevice(_ f: @escaping (AVCaptureDevice) -> Void) {
        sessionQueue.async {
            guard let d = self.input?.device, (try? d.lockForConfiguration()) != nil else { return }
            f(d)
            d.unlockForConfiguration()
        }
    }

    func setZoom(_ display: Double) {
        zoom = display
        let base = zoomBase
        withDevice { d in
            let f = max(d.minAvailableVideoZoomFactor, min(min(d.maxAvailableVideoZoomFactor, 15), CGFloat(display / base)))
            d.ramp(toVideoZoomFactor: f, withRate: 12)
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
        withDevice { d in
            if let k = m.kelvin, d.isWhiteBalanceModeSupported(.locked) {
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
    }

    /// nil = lấy nét tự động; 0 = gần nhất, 1 = xa nhất.
    func setFocus(_ lens: Float?) {
        manualFocus = lens
        withDevice { d in
            if let v = lens, d.isFocusModeSupported(.locked) {
                d.setFocusModeLocked(lensPosition: max(0, min(1, v)), completionHandler: nil)
            } else if d.isFocusModeSupported(.continuousAutoFocus) {
                d.focusMode = .continuousAutoFocus
            }
        }
    }

    /// Chạm để lấy nét + đo sáng (toạ độ thiết bị 0...1).
    func focus(at p: CGPoint) {
        manualFocus = nil
        withDevice { d in
            if d.isFocusPointOfInterestSupported {
                d.focusPointOfInterest = p
                if d.isFocusModeSupported(.autoFocus) { d.focusMode = .autoFocus }
            }
            if d.isExposurePointOfInterestSupported {
                d.exposurePointOfInterest = p
                if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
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
            let s = AVCapturePhotoSettings()
            if useFlash, self.photoOutput.supportedFlashModes.contains(.on) { s.flashMode = .on }
            self.photoOutput.capturePhoto(with: s, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation(), let img = UIImage(data: data) else { return }
        let front = frontCamera
        let prepared = img.prepared(maxSide: 4096, mirrored: front)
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
        var ci = CIImage(cvPixelBuffer: pb)
        let m = max(ci.extent.width, ci.extent.height)
        if m > 1000 {
            let k = 1000 / m
            ci = ci.transformed(by: CGAffineTransform(scaleX: k, y: k))
        }
        var st = EditState()
        st.presetID = livePreset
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
