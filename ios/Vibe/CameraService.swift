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
        let range = d.minExposureTargetBias...d.maxExposureTargetBias
        let clamped = max(-3, range.lowerBound)...min(3, range.upperBound)
        DispatchQueue.main.async {
            self.lensOptions = opts
            self.zoom = 1
            self.ev = 0
            self.evRange = clamped
            self.wb = .auto
            self.manualFocus = nil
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
        let luma = (0..<bins).map { i in 0.3 * buf[i * 4] + 0.59 * buf[i * 4 + 1] + 0.11 * buf[i * 4 + 2] }
        let m = max(luma.max() ?? 1, 0.000001)
        let norm = luma.map { min(1, $0 / m) }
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
        let out = FilterEngine.render(FilterEngine.normalize(ci), state: st)
        frameCount += 1
        if histogramOn && frameCount % 4 == 0 { computeHistogram(out) }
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
