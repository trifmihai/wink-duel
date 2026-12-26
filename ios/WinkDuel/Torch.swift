import AVFoundation

/// The flash, at any brightness. Whatever the page asks for, it never goes dark more than 3 times in a second.
final class Torch {
    var device: AVCaptureDevice?
    var level: Float = 0.35 { didSet { queue.async { if self.lit { self.apply(true) } } } }
    private let queue = DispatchQueue(label: "torch", qos: .userInteractive)
    private var lit = false, darkAt: [Double] = []

    func set(_ on: Bool, _ done: @escaping (Bool) -> Void) {
        queue.async {
            let now = CACurrentMediaTime()
            var ok = true
            if on != self.lit {
                self.darkAt.removeAll { now - $0 > 1 }
                // Too soon: stay lit a little longer, then go dark. The flash still always ends up in the state asked for.
                if !on, self.darkAt.count >= 3 { Thread.sleep(forTimeInterval: max(0, 1.005 - (now - self.darkAt[self.darkAt.count - 3]))) }
                ok = self.apply(on)
                if ok { self.lit = on; if !on { self.darkAt.append(CACurrentMediaTime()) } }
            }
            DispatchQueue.main.async { done(ok) }
        }
    }
    @discardableResult private func apply(_ on: Bool) -> Bool {
        #if targetEnvironment(simulator)
        Rehearsal.flash(on); return true
        #else
        guard let device, device.hasTorch, (try? device.lockForConfiguration()) != nil else { return false }
        defer { device.unlockForConfiguration() }
        guard on else { device.torchMode = .off; return true }
        guard device.isTorchAvailable else { return false }          // the phone is too hot
        let wanted = min(max(level, 0.05), AVCaptureDevice.maxAvailableTorchLevel)
        do { try device.setTorchModeOn(level: wanted) } catch { device.torchMode = .on }
        return true
        #endif
    }
}
