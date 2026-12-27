import AVFoundation
import CoreMedia

/// The back camera at 60 pictures a second, upright. Every picture is handed on the moment it arrives.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Problem: Error { case denied, missing }
    static let width = 720, height = 1280, dark = 0.35
    /// On the camera's own queue: the picture, when it was taken (ms on this phone's clock), and the focal length in pixels.
    var onPicture: ((CVPixelBuffer, Double, Double) -> Void)?
    private var bias: Float = Camera.normal, biasAt = 0.0
    private static let normal: Float = -0.7                    // a little darker than normal, so that lights stand out from white walls
    private(set) var device: AVCaptureDevice?
    /// Facing bright light: 0 darkens itself, 1 never, 2 always dark. See Lab.swift.
    var sun = 0
    var day = 0          // the Lab's choice: the daylight part by itself, always or never
    /// Pictures a second. Used from the next start on.
    var speed = 60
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
                if ok, self.ready || self.prepare() { self.pace(); if !self.session.isRunning { self.session.startRunning() }; answer = nil }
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

        guard format(device, 60) != nil, (try? device.lockForConfiguration()) != nil else { return false }
        device.setExposureTargetBias(max(device.minExposureTargetBias, Self.normal)); bias = Self.normal
        if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        if device.isSmoothAutoFocusSupported { device.isSmoothAutoFocusEnabled = true }
        device.unlockForConfiguration()
        if let link = output.connection(with: .video) {
            if link.isVideoRotationAngleSupported(90) { link.videoRotationAngle = 90 }
            if link.isVideoStabilizationSupported { link.preferredVideoStabilizationMode = .off }
        }
        self.device = device
        ready = true
        return true
    }
    /// The simplest 1280 x 720 format that is fast enough, or the fastest there is.
    private func format(_ device: AVCaptureDevice, _ speed: Int) -> AVCaptureDevice.Format? {
        let all = device.formats.filter {
            let size = CMVideoFormatDescriptionGetDimensions($0.formatDescription)
            return size.width == Self.height && size.height == Self.width && CMFormatDescriptionGetMediaSubType($0.formatDescription) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        }
        return all.filter { top($0) >= Double(speed) }.min { top($0) < top($1) } ?? all.max { top($0) < top($1) }
    }
    private var paced = 0
    private func pace() {
        let want = speed
        guard want != paced, let device, let f = format(device, max(60, want)), (try? device.lockForConfiguration()) != nil else { return }
        session.beginConfiguration()
        device.activeFormat = f
        let rate = CMTime(value: 1, timescale: CMTimeScale(min(Double(want), top(f))))
        device.activeVideoMinFrameDuration = rate
        device.activeVideoMaxFrameDuration = rate
        device.setExposureTargetBias(max(device.minExposureTargetBias, Self.normal)); bias = Self.normal
        device.unlockForConfiguration()
        session.commitConfiguration()
        focal = 0.5 / tan(Double(f.videoFieldOfView) * .pi / 360)
        paced = want
    }
    /// By how many steps the picture still misses the brightness the camera is aiming for. For the log.
    var missed: Double { device.map { Double($0.exposureTargetOffset) } ?? 0 }
    /// Sunglasses for the camera: 1 normal, 0.5 half the light. In front of a burnt-out window a flash can't be seen at all.
    func open(_ opening: Double) {
        let x = sun == 1 ? 1 : sun == 2 ? Camera.dark : opening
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
    /// How bright the place really is that the camera points at, in candela per square metre: below 10 in a home in the evening, about 50 in a well lit room, hundreds by a window, thousands outside.
    /// Worked out from how long and how sensitively the camera looks, and by how much the picture still misses the brightness the camera is aiming for.
    var brightness: Double? { look?.cd }
    /// The same, a few times a second at most, and how long and how sensitively the camera looks.
    func glance(_ t: Double) -> (cd: Double, shutter: Double, iso: Double)? { guard t - glanced > 250 || t < glanced else { return nil }; glanced = t; return look }
    private var glanced = 0.0
    private var look: (cd: Double, shutter: Double, iso: Double)? {
        #if targetEnvironment(simulator)
        guard Rehearsal.isOn else { return nil }
        return (cd: Rehearsal.value("-day") != nil ? 900.0 : 8.0, shutter: 1.0, iso: 50.0)
        #else
        guard let d = device else { return nil }
        let t = CMTimeGetSeconds(d.exposureDuration), n = Double(d.lensAperture), s = Double(d.iso)
        guard t > 0, s > 0, n > 0 else { return nil }
        return (cd: 12.5 * n * n / (t * s) * pow(2, Double(d.exposureTargetBias + d.exposureTargetOffset)), shutter: t * 1000, iso: s)
        #endif
    }
    /// Pictures the phone was too busy to hand over, since the app started.
    private(set) var lost = 0
    func captureOutput(_ output: AVCaptureOutput, didDrop sample: CMSampleBuffer, from connection: AVCaptureConnection) { lost += 1 }
    private func handle(_ picture: CVPixelBuffer, _ taken: Double) { onPicture?(picture, taken, focal * Double(Self.height)) }
}
