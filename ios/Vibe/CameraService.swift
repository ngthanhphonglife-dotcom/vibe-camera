import AVFoundation
import UIKit
import CoreImage

final class CameraService: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate {
    @Published var frame: UIImage?
    @Published var authorized = true
    @Published var position: AVCaptureDevice.Position = .back
    @Published var flashOn = false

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
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: pos)
    }

    private func configureIfNeeded() {
        guard !configured else { return }
        session.beginConfiguration()
        session.sessionPreset = .photo
        if let d = device(for: .back), let i = try? AVCaptureDeviceInput(device: d), session.canAddInput(i) {
            session.addInput(i)
            input = i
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
