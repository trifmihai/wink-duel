import AVFoundation

/// The flash, at any brightness. It goes dark at this player's own moments on the shared clock, and reports exactly when it
/// really switched: that is what the other phones recognise it by. It never goes dark, or lights up, more than 3 times in any second. tests/flash.c measures that.
final class Torch {
    var device: AVCaptureDevice?
    /// On the torch's own queue: change number, when it was done (ms on this phone's clock), and whether the light is now on.
    var onChange: ((Int, Double, Bool) -> Void)?
    /// Called just before onChange: when the next changes will be done if nothing gets in the way. The others then never have to wait for a message.
    var onPlan: (([(k: Int, t: Double, on: Bool)]) -> Void)?
    /// true: the flash refuses to light up, for example because the phone is too hot. false: it works again.
    var onTrouble: ((Bool) -> Void)?
    /// This phone's clock + offset() = the host's clock.
    var offset: () -> Double = { 0 }
    /// How long this phone's flash takes to really go dark and to really light up, once that is known. It is switched that much earlier.
    var lag: () -> (off: Double, on: Double)? = { nil }
    private let queue = DispatchQueue(label: "torch", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var level = Float(BC_LEVEL), lit = false, darkAt: [Double] = [], litAt: [Double] = [], failed = 0, slot = 0, players = 2, start = 0.0, next = 0, turn = 0
    private var took: [Double] = [], tired = Float(BC_LEVEL), tiredTo = 0.0
    /// How long the last switches took, for the log.
    var times: [Double] { queue.sync { took } }

    func setLevel(_ v: Float) { queue.async { self.level = v } }

    /// Light up now, and keep flashing until stop(). `slot`: the how-manieth of `players`, counted without empty seats. `start` is on the host's clock.
    func run(slot: Int, players: Int, start: Double) {
        queue.async {
            self.turn += 1; self.slot = slot; self.players = players; self.start = start
            if self.failed >= 3 { self.onTrouble?(false) }; self.failed = 0          // try again from the start
            let rest = self.lit ? 0 : self.rest(self.litAt), mine = self.turn
            if rest > 0 { self.queue.asyncAfter(deadline: .now() + rest) { if self.turn == mine { self.run(slot: slot, players: players, start: start) } }; return }
            var up = 0.0
            if !self.lit { self.lit = self.apply(true); if self.lit { up = clockMs(); self.litAt.append(up / 1000) } }
            let now = clockMs() + self.offset()
            var k = max(0, Int(((now - start) / BC_HALF).rounded(.down)) - 2)
            while k % 2 != 0 || bc_when(Int32(slot), Int32(players), start, k) < now + 60 { k += 1 }
            self.next = k
            // Lighting up is a moment to be recognised by as well. It takes the number of the change just before the first dark one.
            self.plan(from: k); if up > 0, k > 0 { self.onChange?(k - 1, up, true) }
            self.wait()
        }
    }
    func stop() {
        queue.async {
            self.turn += 1; self.timer?.cancel(); self.timer = nil
            guard self.lit else { return }
            let mine = self.turn
            self.queue.asyncAfter(deadline: .now() + self.rest(self.darkAt)) { if self.turn == mine, self.lit { _ = self.apply(false); self.lit = false; self.darkAt.append(CACurrentMediaTime()) } }
        }
    }

    /// Seconds to wait so that this doesn't become the fourth time within one second.
    private func rest(_ times: [Double], ahead: Double = 0) -> Double { times.count < 3 ? 0 : max(0, times[times.count - 3] + 1.01 - CACurrentMediaTime() - ahead) }
    private func when(_ k: Int) -> Double { let l = lag(); return bc_when(Int32(slot), Int32(players), start, k) - offset() - max(0, min(80, (k % 2 == 1 ? l?.on : l?.off) ?? 0)) }
    private func plan(from k: Int) { let usual = took.isEmpty ? 3 : took.sorted()[took.count / 2]; onPlan?((k..<k + 5).map { (k: $0, t: when($0) + usual, on: $0 % 2 == 1) }) }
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
        darkAt.removeAll { now - $0 > 1.05 }; litAt.removeAll { now - $0 > 1.05 }
        // A flash that comes too late, or would be the fourth within a second to go dark or to come back, is left out completely.
        if !on, clockMs() - due > 70 || rest(darkAt) > 0 || rest(litAt, ahead: max(0, (when(next + 1) - clockMs()) / 1000)) > 0 { next += 2; return wait() }
        if on, rest(litAt) > 0 { let mine = turn; return queue.asyncAfter(deadline: .now() + rest(litAt)) { if self.turn == mine { self.change(due) } } }
        if apply(on) {
            let done = clockMs()
            if on { litAt.append(done / 1000) } else { darkAt.append(done / 1000) }
            if on { if failed >= 3 { onTrouble?(false) }; failed = 0 }
            lit = on; took.append(done - now * 1000); if took.count > 60 { took.removeFirst() }
            plan(from: next + 1); onChange?(next, done, on)
        } else if on { failed += 1; if failed == 3 { onTrouble?(true) } }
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
        // A warm phone refuses a brighter flash, although a normal one still works: then stay at what works for a minute.
        let now = CACurrentMediaTime(), want = now < tiredTo ? min(level, tired) : level
        for l in [want, min(want, Float(BC_LEVEL))] { if (try? device.setTorchModeOn(level: max(l, 0.05))) != nil { if l < want { tired = l; tiredTo = now + 60 }; return true } }
        guard (try? device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)) != nil else { return false }
        return true
        #endif
    }
}

/// This phone's clock, in milliseconds. Camera pictures, motion and the flash all use the same one.
func clockMs() -> Double { CACurrentMediaTime() * 1000 }
