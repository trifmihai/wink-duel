import AVFoundation
import CoreMedia

/// The back camera at 60 pictures a second, upright. Every picture is handed on the moment it arrives.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Problem: Error { case denied, missing }
    static let width = 720, height = 1280
    /// On the camera's own queue: the picture, when it was taken (ms on this phone's clock), and the focal length in pixels.
    var onPicture: ((CVPixelBuffer, Double, Double) -> Void)?
    private var bias: Float = Camera.normal, biasAt = 0.0
    private static let normal: Float = -0.7                    // a little darker than normal, so that lights stand out from white walls
    private(set) var device: AVCaptureDevice?
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "camera", qos: .userInteractive)
    private let control = DispatchQueue(label: "camera.control")
    private var ready = false, focal = 0.785
    #if targetEnvironment(simulator)
    private lazy var pretend = PretendCamera { [weak self] in self?.handle($0, $1) }
    #endif

    func start(_ done: @escaping (Problem?) -> Void) {
        #if targetEnvironment(simulator)
        pretend.start(); DispatchQueue.main.async { done(nil) }
        #else
        AVCaptureDevice.requestAccess(for: .video) { ok in
            self.control.async {
                var answer: Problem? = ok ? .missing : .denied
                if ok, self.ready || self.prepare() { if !self.session.isRunning { self.session.startRunning() }; answer = nil }
                DispatchQueue.main.async { done(answer) }
            }
        }
        #endif
    }
    func stop() {
        #if targetEnvironment(simulator)
        pretend.stop()
        #else
        control.async { if self.session.isRunning { self.session.stopRunning() } }
        #endif
    }

    private func prepare() -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back), let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.automaticallyConfiguresApplicationAudioSession = false
        session.sessionPreset = .inputPriority
        let output = AVCaptureVideoDataOutput()
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.addInput(input)
        session.addOutput(output)
        let kind = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kind]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)

        let formats = device.formats.filter {
            let size = CMVideoFormatDescriptionGetDimensions($0.formatDescription)
            return size.width == Self.height && size.height == Self.width && CMFormatDescriptionGetMediaSubType($0.formatDescription) == kind
        }
        let fast = formats.filter { $0.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 60 } }
        guard let format = fast.min(by: { top($0) < top($1) }) ?? formats.first, (try? device.lockForConfiguration()) != nil else { return false }
        device.activeFormat = format
        let rate = CMTime(value: 1, timescale: CMTimeScale(min(60, top(format))))
        device.activeVideoMinFrameDuration = rate
        device.activeVideoMaxFrameDuration = rate
        device.setExposureTargetBias(max(device.minExposureTargetBias, Self.normal)); bias = Self.normal
        if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        if device.isSmoothAutoFocusSupported { device.isSmoothAutoFocusEnabled = true }
        device.unlockForConfiguration()
        focal = 0.5 / tan(Double(format.videoFieldOfView) * .pi / 360)
        if let link = output.connection(with: .video) {
            if link.isVideoRotationAngleSupported(90) { link.videoRotationAngle = 90 }
            if link.isVideoStabilizationSupported { link.preferredVideoStabilizationMode = .off }
        }
        self.device = device
        ready = true
        return true
    }
    /// Sunglasses for the camera: 1 normal, 0.5 half the light. In front of a burnt-out window a flash can't be seen at all.
    func open(_ x: Double) {
        let want = Self.normal + Float(log2(max(0.1, min(1, x)))), now = clockMs()
        control.async {
            guard abs(want - self.bias) > 0.2, now - self.biasAt > 60, let device = self.device, (try? device.lockForConfiguration()) != nil else { return }
            self.bias = want; self.biasAt = now
            device.setExposureTargetBias(min(device.maxExposureTargetBias, max(device.minExposureTargetBias, want)))
            device.unlockForConfiguration()
        }
    }
    private func top(_ format: AVCaptureDevice.Format) -> Double { format.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 30 }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let picture = CMSampleBufferGetImageBuffer(sample) else { return }
        var time = CMSampleBufferGetPresentationTimeStamp(sample)
        if let clock = session.synchronizationClock { time = CMSyncConvertTime(time, from: clock, to: CMClockGetHostTimeClock()) }
        handle(picture, CMTimeGetSeconds(time) * 1000)
    }
    private func handle(_ picture: CVPixelBuffer, _ taken: Double) { onPicture?(picture, taken, focal * Double(Self.height)) }
}
