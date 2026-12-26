import AVFoundation

/// The flash, at any brightness. It goes dark at this player's own moments on the shared clock, and reports exactly when it
/// really switched: that is what the other phones recognise it by. It never goes dark more than 3 times in any second.
final class Torch {
    var device: AVCaptureDevice?
    /// On the torch's own queue: change number, when it was done (ms on this phone's clock), and whether the light is now on.
    var onChange: ((Int, Double, Bool) -> Void)?
    /// This phone's clock + offset() = the host's clock.
    var offset: () -> Double = { 0 }
    /// How long this phone's flash takes to really go dark and to really light up, once that is known. It is switched that much earlier.
    var lag: () -> (off: Double, on: Double)? = { nil }
    private let queue = DispatchQueue(label: "torch", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var level = Float(BC_LEVEL), lit = false, darkAt: [Double] = [], slot = 0, start = 0.0, next = 0, turn = 0
    private(set) var took: [Double] = []                    // how long the last switches took, for the log

    func setLevel(_ v: Float) { queue.async { self.level = v } }

    /// Light up now, and keep flashing until stop(). `start` is on the host's clock.
    func run(slot: Int, start: Double) {
        queue.async {
            self.turn += 1; self.slot = slot; self.start = start
            var up = 0.0
            if !self.lit { self.lit = self.apply(true); if self.lit { up = clockMs() } }
            let now = clockMs() + self.offset()
            var k = max(0, Int(((now - start) / BC_HALF).rounded(.down)) - 2)
            while k % 2 != 0 || bc_due(Int32(slot), start, k) < now + 60 { k += 1 }
            self.next = k
            // Lighting up is a moment to be recognised by as well. It takes the number of the change just before the first dark one.
            if up > 0, k > 0 { self.onChange?(k - 1, up, true) }
            self.wait()
        }
    }
    func stop() {
        queue.async { self.turn += 1; self.timer?.cancel(); self.timer = nil; if self.lit { _ = self.apply(false); self.lit = false; self.darkAt.append(CACurrentMediaTime()) } }
    }

    private func when(_ k: Int) -> Double { let l = lag(); return bc_due(Int32(slot), start, k) - offset() - max(0, min(80, (k % 2 == 1 ? l?.on : l?.off) ?? 0)) }
    private func wait() {
        timer?.cancel()
        let mine = turn, due = when(next)
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        t.schedule(deadline: .now() + max(0, (due - clockMs()) / 1000), leeway: .nanoseconds(0))
        t.setEventHandler { [weak self] in if let self, self.turn == mine { self.change(due) } }
        t.resume(); timer = t
    }
    private func change(_ due: Double) {
        let on = next % 2 == 1, now = CACurrentMediaTime()
        darkAt.removeAll { now - $0 > 1.05 }
        // A flash that comes too late, or would be the fourth within a second, is left out completely.
        if !on, clockMs() - due > 70 || (darkAt.count >= 3 && now - darkAt[darkAt.count - 3] < 1.01) { next += 2; return wait() }
        if apply(on) {
            let done = clockMs()
            if !on { darkAt.append(done / 1000) }
            lit = on; took.append(done - now * 1000); if took.count > 60 { took.removeFirst() }
            onChange?(next, done, on)
        }
        next += 1
        // After a hold-up, skip whole flashes rather than rushing them. The light always comes back.
        if next % 2 == 0 { while when(next) < clockMs() - 40 { next += 2 } }
        wait()
    }
    private func apply(_ on: Bool) -> Bool {
        #if targetEnvironment(simulator)
        Rehearsal.flash(on); return true
        #else
        guard let device, device.hasTorch, (try? device.lockForConfiguration()) != nil else { return false }
        defer { device.unlockForConfiguration() }
        guard on else { device.torchMode = .off; return true }
        guard device.isTorchAvailable else { return false }          // the phone is too hot
        do { try device.setTorchModeOn(level: min(max(level, 0.05), AVCaptureDevice.maxAvailableTorchLevel)) } catch { return false }
        return true
        #endif
    }
}

/// This phone's clock, in milliseconds. Camera pictures, motion and the flash all use the same one.
func clockMs() -> Double { CACurrentMediaTime() * 1000 }
