import CoreMotion
import CoreVideo
import Foundation

/// Joins the camera, the motion sensors and the moments the other phones report, and answers one question: who is where in the picture?
/// The recognising itself is in Core/beacon.c, which is tested on its own. Safe to use from any queue.
final class Radar {
    struct Light { var x: Double, y: Double, r: Double, who: Int, state: Int, born: Double, seen: Double, mirrored = false, crowd = false, hint = -1 }
    private let b = bc_new()!, lock = NSLock(), motion = CMMotionManager(), queue = OperationQueue()
    private var own = BCOwn(), switched = 0.0, switchedOn = true, newest = 0.0, frames = 0, lights = 0, me = -1, opened = 1.0, least = 1.0
    private var axes: (right: [Double], up: [Double], forward: [Double])?, before: (t: Double, forward: [Double])?, spin = [0.0, 0.0]
    private var care = 1, gloom = 90.0
    private var sky = BCSky(), wide = BCSky(), sun = BCSky(), byDay = false, shaded = false, saving = false, patches: [String] = []
    private var newestLights: [(x: Double, y: Double, r: Double)] = []
    private var log: [(Character, Double, [Double])] = []
    var onShake: (() -> Void)?
    private var shookAt = 0.0

    init() { queue.maxConcurrentOperationCount = 1; queue.qualityOfService = .userInteractive }
    deinit { bc_free(b) }
    private func locked<T>(_ work: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return work() }
    private func note(_ kind: Character, _ t: Double, _ v: [Double]) { log.append((kind, t, v)); if log.count > 40000 { let start = ["R", "S", "Y"].compactMap { k in log.prefix(8000).last { $0.0 == k } }; log.removeFirst(8000); log.insert(contentsOf: start, at: 0) } }

    // ---- which way the phone points
    func start() {
        guard motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 0.01
        motion.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: queue) { [weak self] m, _ in if let m { self?.moved(m) } }
    }
    func stop() { motion.stopDeviceMotionUpdates(); locked { axes = nil; before = nil } }
    private func moved(_ m: CMDeviceMotion) {
        let r = m.attitude.rotationMatrix, g = m.gravity, t = m.timestamp * 1000
        // The phone's own axes, written in the room's directions. Gravity shows which way round the matrix is meant.
        let rows = [[r.m11, r.m12, r.m13], [r.m21, r.m22, r.m23], [r.m31, r.m32, r.m33]], cols = [[r.m11, r.m21, r.m31], [r.m12, r.m22, r.m32], [r.m13, r.m23, r.m33]]
        func off(_ a: [[Double]]) -> Double { abs(a[0][2] + g.x) + abs(a[1][2] + g.y) + abs(a[2][2] + g.z) }
        let a = off(rows) <= off(cols) ? rows : cols, forward = a[2].map { -$0 }, u = m.userAcceleration
        locked {
            axes = (a[0], a[1], forward)
            if let p = before, t - p.t > 15 { let s = 1000 / (t - p.t); spin = [dot(forward, a[0]) - dot(p.forward, a[0]), dot(forward, a[1]) - dot(p.forward, a[1])].map { $0 * s }; before = (t, forward) } else if before == nil { before = (t, forward) }
            var pose = a[0] + a[1] + forward
            bc_pose(b, t, &pose); note("P", t, pose)
        }
        if (u.x * u.x + u.y * u.y + u.z * u.z).squareRoot() > 1.33, t - shookAt > 140 { shookAt = t; DispatchQueue.main.async { self.onShake?() } }
    }
    private func dot(_ a: [Double], _ b: [Double]) -> Double { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
    var hasMotion: Bool { locked { axes != nil } }
    /// This phone has motion sensors. Their first answer comes a moment after start().
    var canMove: Bool { motion.isDeviceMotionAvailable }
    /// How fast the picture sweeps sideways and up, in radians a second.
    var turning: (Double, Double) { locked { (spin[0], spin[1]) } }
    /// A direction exactly `away` degrees from where the phone points now and `up` degrees above the horizon, so everyone turns equally far.
    func direction(up: Double, away: Double) -> [Double]? {
        guard let f = locked({ axes?.forward }) else { return Self.pretend(up > 15 ? 0 : 0.22) }
        let e = asin(max(-1, min(1, f[2]))), az = atan2(f[1], f[0]), u = up * .pi / 180
        let c = max(-1, min(1, (cos(away * .pi / 180) - sin(e) * sin(u)) / max(0.02, cos(e) * cos(u)))), h = az + acos(c) * (Bool.random() ? -1 : 1)
        return [cos(u) * cos(h), cos(u) * sin(h), sin(u)]
    }
    /// `up` degrees above the horizon, straight above wherever the phone points now: you only have to raise it.
    func above(_ up: Double) -> [Double]? {
        guard let a = locked({ axes }) else { return Self.pretend(0) }
        let f = a.forward[2] > 0.9 ? a.up.map { -$0 } : a.forward[2] < -0.9 ? a.up : a.forward, n = max(0.001, hypot(f[0], f[1])), u = up * .pi / 180
        return [cos(u) * f[0] / n, cos(u) * f[1] / n, sin(u)]
    }
    /// A simulated iPhone has no motion sensors. There, things are simply placed on the screen.
    private static func pretend(_ y: Double) -> [Double]? {
        #if targetEnvironment(simulator)
        return Rehearsal.isOn ? [0, y, 1] : nil
        #else
        return nil
        #endif
    }
    /// Where such a direction is in the picture taken at `t`, from its middle in picture points. nil: behind you, `side` then says which way to turn.
    func find(_ d: [Double], at t: Double) -> (point: CGPoint?, side: CGPoint) {
        locked {
            var x: Float = 0, y: Float = 0, dir = d
            let ok = bc_place(b, t, &dir, &x, &y) != 0, side = axes.map { CGPoint(x: dot(d, $0.right), y: -dot(d, $0.up)) } ?? .zero
            return (ok ? CGPoint(x: Double(x) - 360, y: Double(y) - 640) : nil, side)
        }
    }

    /// The direction in the room of a place in the picture taken at `t`, measured from its middle in picture points.
    func direction(_ x: Double, _ y: Double, at t: Double) -> [Double] { locked { var d = [0.0, 0.0, 0.0]; bc_dir(b, t, Float(x + 360), Float(y + 640), &d); return d } }

    /// With three or more players: can nobody else be nearer to the dot (picture points from the middle) than this circle? since: when the shot was fired, if it had to wait. Always true with two.
    func only(_ l: Light, _ dot: CGPoint, at t: Double, since: Double) -> Bool {
        locked { bc_only(b, t, Float(dot.x + 360), Float(dot.y + 640), Int32(l.who + (l.state < 2 ? 8 : 0)), Float(l.x + 360), Float(l.y + 640), since) != 0 }
    }

    // ---- pictures and flashes
    /// Returns how much light the camera should let in, from 1 down to 0.15: less when bright windows would hide a flash in front of them.
    func picture(_ p: CVPixelBuffer, _ t: Double, _ focal: Double) -> Double {
        CVPixelBufferLockBaseAddress(p, .readOnly); defer { CVPixelBufferUnlockBaseAddress(p, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(p, 0) else { return 1 }
        let luma = base.assumingMemoryBound(to: UInt8.self), w = Int32(CVPixelBufferGetWidthOfPlane(p, 0)), h = Int32(CVPixelBufferGetHeightOfPlane(p, 0)), row = Int32(CVPixelBufferGetBytesPerRowOfPlane(p, 0))
        var found = [BCLight](repeating: BCLight(), count: Int(BC_LIGHTS))
        var n = bc_find(luma, w, h, row, &found); let bright = bc_brightness(luma, w, h, row)
        return locked {
            n = bc_check(b, t, &found, n, w, h, Float(focal))
            bc_frame(b, t, found, n, w, h, Float(focal))
            if switched > 0 { bc_own(&own, t, bright, switched, switchedOn ? 1 : 0) }
            gloom += (bright - gloom) * 0.012; shone = bright; newest = t; frames += 1; lights = Int(n)
            newestLights = found.prefix(Int(n)).map { (Double($0.x) - 360, Double($0.y) - 640, Double($0.r)) }
            note("F", t, [focal, bright] + found.prefix(Int(n)).flatMap { [Double($0.x), Double($0.y), Double($0.r), Double($0.big)] })
            // Outside in the shade one step darker: a flash stands out more. Not in the sun, where the camera is so fast already that a far flash would vanish.
            opened = bc_glare(b, luma, w, h, row) * (shaded ? 0.5 : 1); least = min(least, opened)
            if saving, byDay { keepPatches(t) }
            return opened
        }
    }
    /// How bright the place is, a few times a second. By day the recogniser looks in a third way as well; in the dark nothing at all changes. `choice`: 0 by itself, 1 always, 2 never.
    func light(_ t: Double, _ cd: Double, _ shutter: Double, _ iso: Double, _ choice: Int) {
        locked {
            let a = bc_daytime(&sky, t, cd, BC_DAY, BC_DUSK) != 0, c = bc_daytime(&wide, t, cd, BC_OUTSIDE, BC_INSIDE) != 0, bright = bc_daytime(&sun, t, cd, BC_SUN, BC_NOSUN) != 0
            let day = choice == 1 || choice == 0 && a, out = day && c && !bright
            if day != byDay || out != shaded { byDay = day; shaded = out; bc_day(b, day ? 1 : 0) }
            note("Y", t, [day ? 1 : 0, out ? 1 : 0, cd, shutter, iso])
            if day { for o in 0..<Int(BC_PLAYERS) { var l = 0.0; let n = bc_daylag(b, Int32(o), &l); if n > 0 { note("L", t, [Double(o), l, Double(n)]) } } }
        }
    }
    var isDay: Bool { locked { byDay } }
    /// The brightness test: small coarse patches around the lights, for the log. Only when asked for, and at most the last three minutes or so.
    func save(_ on: Bool) { locked { saving = on; if !on { patches = [] } } }
    private func keepPatches(_ t: Double) {
        var p = [BCPatch](repeating: BCPatch(), count: 3)
        for i in 0..<Int(bc_patches(b, t, &p)) { patches.append(String(format: "B %.1f %d %d %d ", t, p[i].who, p[i].x, p[i].y) + withUnsafeBytes(of: &p[i].v) { Data($0).base64EncodedString() }) }
        if patches.count > 22000 { patches.removeFirst(2000) }
    }
    func players(_ n: Int) { locked { bc_players(b, Int32(n)) } }
    /// 0 circles come quickly, 1 normal, 2 only after more proof.
    func strict(_ v: Int) { locked { guard v != care else { return }; care = v; bc_strict(b, Int32(v)); note("S", clockMs(), [Double(v)]) } }
    /// Every bright spot in the newest picture, from its middle, and for how many more seconds circles need more proof.
    var spots: [(x: Double, y: Double, r: Double)] { locked { newestLights } }
    var careful: Double { locked { bc_careful(b, newest) / 1000 } }
    /// Up (1), level (0) or down (-1). nil: no motion sensors.
    var tilt: Double? {
        #if targetEnvironment(simulator)
        if Rehearsal.isOn { return Rehearsal.tilt }
        #endif
        return locked { axes?.forward[2] }
    }
    /// How bright the room is on average, 0 to 255, over the last seconds.
    var daylight: Double { locked { byDay ? max(gloom, 110) : gloom } }          // by day the camera may be darkened, and it is still day
    /// 1 normal, less while the camera is darkened because of bright windows.
    var opening: Double { locked { opened } }
    var darkest: Double { locked { least } }
    func reset(players: Int, me slot: Int) { locked { me = slot; least = 1; patches = []; bc_reset(b, Int32(players)); bc_mine(b, Int32(slot)); note("R", clockMs(), [Double(players), Double(slot)]); note("S", clockMs(), [Double(care)]) } }
    func gone(_ who: Int) { locked { bc_gone(b, Int32(who)); note("G", clockMs(), [Double(who)]) } }
    /// Another phone's flash changed at `t` on this phone's clock.
    func changed(_ who: Int, _ k: Int, _ t: Double, _ on: Bool) { locked { bc_edge(b, Int32(who), k, t, on ? 1 : 0); note("E", clockMs(), [Double(who), Double(k), t, on ? 1 : 0]) } }
    /// Another phone will change its flash at `t`, unless it says otherwise.
    func planned(_ who: Int, _ k: Int, _ t: Double, _ on: Bool) { locked { bc_plan(b, Int32(who), k, t, on ? 1 : 0); note("N", clockMs(), [Double(who), Double(k), t, on ? 1 : 0]) } }
    /// One line a second about how the phone is doing, for the log. W: for every opponent the delays believed now, off and on, how many times they were measured, and for how many seconds more proof is asked for.
    func health(_ v: [Double]) {
        locked {
            let t = clockMs(); note("H", t, v + [opened])
            for o in 0..<Int(BC_PLAYERS) where o != me { var x = 0.0, y = 0.0, n: Int32 = 0; bc_lag(b, Int32(o), &x, &y, &n); if n > 0 { note("W", t, [Double(o), x, y, Double(n), bc_careful(b, newest) / 1000]) } }
        }
    }
    func delay(_ who: Int, _ off: Double, _ on: Double) { locked { bc_prior(b, Int32(who), off, on); note("D", clockMs(), [Double(who), off, on]) } }
    /// This phone's own flash changed. The recogniser is told as well: its light in a mirror or a window is then never taken for an opponent.
    func mine(_ k: Int, _ t: Double, _ on: Bool) {
        let own = ownDelay
        locked {
            switched = t; switchedOn = on
            guard me >= 0 else { return }
            if let own { bc_prior(b, Int32(me), own.off, own.on); note("D", clockMs(), [Double(me), own.off, own.on]) }
            bc_edge(b, Int32(me), k, t, on ? 1 : 0); note("E", clockMs(), [Double(me), Double(k), t, on ? 1 : 0])
        }
    }
    /// How long this phone's own flash takes before the room really changes, once that is known.
    /// It stays the same from match to match, and in a bright room it can't be measured at all: so the last good measurement is kept.
    var ownDelay: (off: Double, on: Double)? {
        locked {
            var a = 0.0, c = 0.0
            guard bc_ownlag(&own, &a, &c) != 0, a < 80, c < 100 else { return kept }
            if own.got.0 >= 9, own.got.1 >= 9, kept == nil || abs(kept!.off - a) > 3 || abs(kept!.on - c) > 3 { kept = (a, c); UserDefaults.standard.set([a, c], forKey: "delay") }
            return (a, c)
        }
    }
    private var kept: (off: Double, on: Double)? = { let v = UserDefaults.standard.array(forKey: "delay") as? [Double] ?? []; return v.count == 2 && v.allSatisfy { $0 > 0 && $0 < 100 } ? (v[0], v[1]) : nil }()
    var last: Double { locked { newest } }
    var count: (frames: Int, lights: Int) { locked { (frames, lights) } }
    /// Every light that is, or may be, a player, in the picture taken at `t`. Measured from the picture's middle.
    func seen(at t: Double) -> [Light] {
        locked {
            var out = [BCTarget](repeating: BCTarget(), count: 2 * Int(BC_LIGHTS))
            let n = Int(bc_targets(b, t, &out))
            return out.prefix(n).map { Light(x: Double($0.x) - 360, y: Double($0.y) - 640, r: Double($0.r), who: $0.twin > 0 ? Int($0.twin) - 1 : Int($0.who), state: Int($0.state), born: $0.born, seen: $0.seen, mirrored: $0.twin > 0, crowd: $0.crowd != 0, hint: Int($0.hint)) }
        }
    }
    /// How bright the newest picture is on average, 0 to 255.
    var newestBright: Double { locked { shone } }
    private var shone = 0.0
    func learned(_ who: Int) -> [Double] { locked { var a = 0.0, c = 0.0, n: Int32 = 0; bc_lag(b, Int32(who), &a, &c, &n); return [a, c, Double(n)] } }
    /// Everything the recogniser was given: where bright spots were, how the phone was held, when flashes changed. No pictures.
    /// tests/replay.c runs it through the same code again.
    /// Takes a second or so after a long match: not on the main queue.
    func recording() -> String { let (all, more) = locked { (log, patches) }; return all.map { "\($0.0) " + ([$0.1] + $0.2).map { String(format: "%.4f", $0) }.joined(separator: " ") }.joined(separator: "\n") + (more.isEmpty ? "" : "\n" + more.joined(separator: "\n")) }
}
