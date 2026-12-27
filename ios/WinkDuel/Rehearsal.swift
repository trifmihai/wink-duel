#if targetEnvironment(simulator)
import CoreMedia
import CoreVideo
import SwiftUI

/// Only for automatic checks on a Mac, where a simulated iPhone has no camera and no flash. Two simulated iPhones play
/// each other: each one's flash is a file, and each one's camera draws a room with the other one's flash in it.
enum Rehearsal {
    static func value(_ name: String) -> String? { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: name).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } }
    static let me = value("-rehearse") ?? "", isOn = !me.isEmpty, folder = value("-folder") ?? NSTemporaryDirectory()
    static var go: Bool { FileManager.default.fileExists(atPath: "\(folder)/go") }
    static var labShown = false
    static func file(_ who: String) -> String { "\(folder)/flash-\(who)" }
    static func flash(_ on: Bool) { if isOn { changes.append((clockMs(), on)); FileManager.default.createFile(atPath: file(me), contents: Data((on ? "1" : "0").utf8)) } }
    private static var changes: [(t: Double, on: Bool)] = []
    /// What this phone's flash really did: how often it lit up, and the most times it did so within any one second.
    private static var pattern: String {
        let ups = changes.filter { $0.on }.map { $0.t }, downs = changes.filter { !$0.on }.map { $0.t }
        func most(_ a: [Double]) -> Int { a.map { t in a.filter { $0 >= t && $0 < t + 1000 }.count }.max() ?? 0 }
        func middle(_ from: [Double], _ to: [Double]) -> Double { let d = from.compactMap { t in to.first { $0 > t }.map { $0 - t } }.sorted(); return d.isEmpty ? 0 : d[d.count / 2] }
        return String(format: "%d flashes, lit %.0f ms, dark %.0f ms, most in one second: %d", ups.count, middle(ups, downs), middle(downs, ups), max(most(ups), most(downs)))
    }
    /// Pictures are taken one at a time, from outside, and that can take seconds. `still`: the screen stands still until its picture is taken.
    private static var asked = "", askedAt = 0.0, standing = false
    private static var waiting: Bool { !asked.isEmpty && clockMs() - askedAt < 15000 && !FileManager.default.fileExists(atPath: "\(folder)/got-\(me)-\(asked)") }
    static var frozen: Bool { isOn && standing && waiting }
    static func shoot(_ name: String, after: Double = 0, still: Bool = false) {
        guard isOn, !waiting else { return }
        once("shot " + name) { asked = name; askedAt = clockMs() + after * 1000; standing = false; DispatchQueue.main.asyncAfter(deadline: .now() + after) { standing = still; note("SHOT " + name) } }
    }
    static func note(_ text: String) {
        let path = "\(folder)/notes-\(me)"
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        if let f = FileHandle(forWritingAtPath: path) { f.seekToEndOfFile(); f.write(Data((text + "\n").utf8)); f.closeFile() }
    }
    /// With "-partner 1" the opponent plays inside this phone too, over the same connection, so one simulated iPhone is enough.
    static let hasPartner = value("-partner") != nil
    static var partnerLit = false, partner: Partner?
    /// With "-hide 1" nobody can be seen for a while, so that the monster can come.
    static var hidden: Bool { value("-hide") != nil && playFrom > 0 && clockMs() - playFrom > 20000 && clockMs() - playFrom < 100000 }
    /// Pulls out the headphones, so to speak, five times, and measures how long nothing is heard.
    private static var silences: [Double] = []
    private static func plugs(_ g: Game) { g.sound.pullPlug { ms in silences.append(ms); if silences.count < 5 { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { plugs(g) } } else { let worst = silences.contains { $0 < 0 } ? -1 : silences.max()!; note("CHECK sound back after \(silences.map { "\(Int($0))" }.joined(separator: ", ")) ms"); if worst < 0 || worst > 500 { note("FAIL sound took too long to come back") } } } }
    private static var saw = 0, lastBeast = 0.0
    private(set) static var playFrom = 0.0        // nobody fires in the first 8 seconds, so that there is time to picture the circle
    /// Picks every sound there is once, as a person would in the Sounds menu, then goes back to the normal ones.
    @MainActor static func trySounds(_ g: Game) async {
        var n = 0
        for s in Sounds.slots { for c in Sounds.choices[s.id] ?? [] { g.pick(s.id, c.id); n += 1; try? await Task.sleep(for: .seconds(0.05)); if Sounds.choice(s.id, Sounds.load())?.id != c.id { note("FAIL the pick \(s.id) \(c.id) wasn't kept") } } }
        g.normalSounds(); try? await Task.sleep(for: .seconds(1))
        note(n > 0 && g.sound.problem.isEmpty && Sounds.load().isEmpty ? "CHECK tried \(n) sounds for \(Sounds.slots.count) moments" : "FAIL sounds: \(n) tried, \(g.sound.problem)")
    }
    private static var keptFrom = 0.0, bangsBefore = 0
    private static var did = Set<String>(), began = false, lastTap = 0.0, wait = 0.0, tries = 0
    private static func once(_ s: String, _ work: () -> Void) { if did.insert(s).inserted { work() } }

    static func begin(_ g: Game, _ finder: Finder) {
        guard isOn, !began else { return }
        began = true; flash(false); note("READY")
        g.name = me == "a" ? "Host" : "Guest"
        // "-lab hits=1,view=2" tries the choices of the Lab.
        var picks = Int(value("-minutes") ?? "") == 2 ? ["end": 4] : [:]
        for p in (value("-lab") ?? "").split(separator: ",") { let q = p.split(separator: "="); if q.count == 2, let n = Int(q[1]) { picks[String(q[0])] = n } }
        g.lab = Lab.clean(picks); note("LAB " + (Lab.words(g.lab).joined(separator: ". ")))
        var searching = 0
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            if g.screen != .game, !g.message.isEmpty { once("m" + g.message) { note("SAYS " + g.message) } }
            if go, g.screen == .home, !did.contains("in") {
                if me == "a" { once("in") { g.start(host: true) } } else { g.screen = .seek; finder.start() }
            }
            if g.screen == .seek, !g.busy {
                searching += 1
                if let d = finder.duels.first { once("in") { note("SHOT join"); note("CHECK found nearby: \(d.name)"); DispatchQueue.main.asyncAfter(deadline: .now() + 2) { g.start(join: d) } } } else if searching > 30 { once("in") { note("NOTE nearby search found nothing here, connecting directly"); g.start(here: true) } }
            }
            guard g.screen == .game else { return }
            if g.me.dead > 0, g.table.ph == .play { for _ in 0..<2 { g.radar.onShake?() }; if g.shaken >= 0.3 { shoot("revive") } }
            if g.table.ph == .lobby, me == "a" {
                once("lobby") { note("SHOT lobby"); if hasPartner { DispatchQueue.main.asyncAfter(deadline: .now() + 4) { partner = Partner() } } }
                if !g.others.isEmpty { once("begin") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { note("CHECK joined: \(g.nameOf(1))"); if g.nameOf(1) != "Guest" { note("FAIL the guest's name is missing in the lobby") }; g.begin() } } }
            }
            if g.table.ph == .count { shoot("count") }
            if g.table.ph == .play {
                once("from") { playFrom = clockMs() + 8000 }
                if clockMs() > playFrom + 3000 { once("plug") { plugs(g) } }
                if !g.circles.isEmpty { shoot("circle", still: true) }
                if g.me.dead > 0 { shoot("dead", after: 1) } else if g.me.life < 100 { shoot("hurt") }
            }
            if g.table.ph == .end { once("end") {
                note("SHOT result")
                let ok = g.shots.filter { $0.result == "hit" }.count
                note("NUMBERS " + g.table.stats.enumerated().map { "\($0.offset):" + $0.element.map(String.init).joined(separator: "/") }.joined(separator: " "))
                note("FLASH " + pattern + ". camera at its darkest \(g.radar.darkest)")
                note("CHECK \(g.winner). shots \(g.shots.count), landed \(ok). \(g.speed ?? "no circle"). frames \(g.radar.count.frames), sound: \(g.sound.problem.isEmpty ? "ok" : g.sound.problem)")
                if value("-hide") != nil { note(saw > 0 ? "CHECK the monster came \(saw) times, never together with a circle" : "FAIL no monster") }
                let bangs = g.me.bang, taken = g.shots.filter { $0.result == "flashbang" }.count
                if bangs > taken { note("FAIL \(bangs) flashbangs set off, only \(taken) taken") }
                note("CHECK flashbangs: taken \(taken), set off \(bangs), blinded by \(g.blinds.count). reloads \(g.me.rel)")
                // With the opponent hidden for the monster there is less time to find a flashbang: the other matches check that.
                note(value("-minutes") == "2" && (value("-hide") != nil ? g.blinds.isEmpty : hasPartner ? bangs == 0 || g.blinds.isEmpty : bangs == 0 && g.blinds.isEmpty) ? "FAIL no flashbang" : g.speed == nil ? "FAIL no circle" : ok == 0 ? "FAIL no hits" : g.full == 6 && g.me.rel == 0 ? "FAIL no reload" : "PASS")
                func finish(_ tries: Int) {
                    if let u = g.saved, let s = try? String(contentsOf: u, encoding: .utf8) { try? s.write(toFile: "\(folder)/log-\(me).txt", atomically: true, encoding: .utf8); note("DONE") } else if tries > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { finish(tries - 1) } } else { note("FAIL no log"); note("DONE") }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { finish(20) }
            } }
        }
    }
    /// Fires whenever a circle shows, about once a second, on it or beside it, so there are hits and misses. The host is a slower shot, so both get to feel everything.
    static func step(_ g: Game) {
        guard isOn else { return }
        // One picture of everything that can be found or can happen.
        if let b = g.beast {
            if b.born != lastBeast { lastBeast = b.born; saw += 1 }
            if !g.circles.isEmpty { note("FAIL monster together with an opponent") }
            if b.face, b.half > 100 { shoot("monster-face", still: true) } else if !b.face, b.shown > 0.9, did.contains("shot monster-face") { shoot("monster", still: true) }
        }
        if g.blind { shoot("flashbang", after: 0.15, still: true) } else if g.reloadSky?.spoken == true { shoot("reload", still: true) } else if g.bangSky != nil { shoot("find-flashbang", still: true) } else if g.lifeSky != nil { shoot("life", still: true) }
        // A flashbang that was taken: nothing may happen by itself. After 3 seconds the button is pressed.
        if g.held {
            if keptFrom == 0 { keptFrom = clockMs(); bangsBefore = g.me.bang }
            if g.me.bang != bangsBefore { note("FAIL the flashbang went off by itself") }
            if g.ready, g.fighting { shoot("have-flashbang", still: true); if !frozen, clockMs() - keptFrom > 3000 { g.useBang(); if !g.held { note("CHECK kept a flashbang \(Int((clockMs() - keptFrom) / 1000)) s, then used it"); keptFrom = 0; if g.me.bang != bangsBefore + 1 { note("FAIL the button didn't set it off") } } } }
        } else { keptFrom = 0 }
        guard isOn, g.fighting, playFrom > 0, clockMs() > playFrom, clockMs() - lastTap > (me == "a" ? 900 : 700), !frozen, !g.circles.isEmpty else { return }
        lastTap = clockMs(); g.tap(radius: g.aimRadius(UIScreen.main.bounds.width, UIScreen.main.bounds.height))
        if let r = g.shots.last?.result { if r == "hit" { shoot("hit", after: 0.16, still: true) } else if r == "miss" { shoot("miss", after: 0.08, still: true) } }
    }
}

/// A second player without a screen: joins, flashes at its own moments, fires every 1.6 seconds, goes down and gets up.
final class Partner {
    private let link = Link(host: false)
    private var p = Player(), table = Table(), host = Player(), taken = 0, k = 0, flashing = false, told = false, firedAt = 0.0, blindTo = 0.0, seenBang = 0, bangAt = 0.0, deafAt = 0.0, timer: Timer?
    init() {
        p.name = "Guest"; p.id = 7
        link.onTable = { [weak self] t in self?.on(t) }
        link.onPlayer = { [weak self] s, h in if s == 0 { self?.felt(h) } }
        link.onEnd = { Rehearsal.note("PARTNER " + $0) }
        link.joinHere(); link.tell(p)
        timer = Timer.scheduledTimer(withTimeInterval: 0.004, repeats: true) { [weak self] _ in self?.step() }
    }
    private func on(_ t: Table) {
        table = t
        if t.ph == .count || t.ph == .play, p.rd != t.rd { p = Player(); p.name = "Guest"; p.id = 7; p.rd = t.rd; taken = 0; seenBang = 0; light(true); link.tell(p) }
        if t.ph == .end || t.ph == .lobby, flashing { light(false) }
        if t.ph == .end, !told { told = true; Rehearsal.note("NUMBERS " + t.stats.enumerated().map { "\($0.offset):" + $0.element.map(String.init).joined(separator: "/") }.joined(separator: " ")); Rehearsal.note(t.stats[link.slot] == [t.ko[link.slot], p.hit, p.miss] ? "PARTNER counted the same itself" : "FAIL partner counted \(p.hit) hits and \(p.miss) misses itself") }
    }
    private func light(_ on: Bool) {
        flashing = on; Rehearsal.partnerLit = on; if !on { link.clearChanges() }
        k = max(0, Int(link.time / BC_HALF) - 2); while k % 2 != 0 || bc_when(Int32(table.place(link.slot)), Int32(table.count4), 0, k) < link.time + 60 { k += 1 }
        if on, k > 0 { link.changed(k - 1, clockMs(), true, nil) }
    }
    private func felt(_ h: Player) {
        host = h
        guard table.ph == .play, h.rd == table.rd else { return }
        if h.bang > seenBang { seenBang = h.bang; blindTo = link.time + table.rules.blind; Rehearsal.note("PARTNER blinded") }
        while taken < h.dmg[link.slot] {
            taken += 1
            guard p.dead == 0, link.time > p.prot else { continue }
            p.life -= table.rules.damage; p.got += 1
            if p.life <= 0 { p.life = 0; p.kod[0] += 1; p.dead = link.time + table.rules.out; light(false) }
            link.tell(p)
        }
    }
    private func step() {
        let now = link.time
        if flashing, now >= bc_when(Int32(table.place(link.slot)), Int32(table.count4), 0, k) { let on = k % 2 == 1; Rehearsal.partnerLit = on; link.changed(k, clockMs(), on, nil); k += 1 }
        guard table.ph == .play else { return }
        if p.dead > 0, now > p.dead { p.dead = 0; p.life = 100; p.prot = now + table.rules.safe; light(true); link.tell(p) }
        // A minute in, the connection breaks for 9 seconds. The match has to go on afterwards.
        if table.rules.minutes > 1, Rehearsal.playFrom > 0 {
            if deafAt == 0, clockMs() > Rehearsal.playFrom + 60000 { deafAt = clockMs(); link.deaf = true; Rehearsal.note("PARTNER connection broken") }
            if link.deaf, clockMs() > deafAt + 9000 { link.deaf = false; Rehearsal.note("PARTNER connection back") }
        }
        if bangAt == 0, Rehearsal.playFrom > 0 { bangAt = clockMs() + 25000 }
        if bangAt > 0, clockMs() > bangAt, !link.deaf, p.dead == 0, host.dead == 0, now > host.prot, table.stop == 0 || now < table.stop { bangAt = clockMs() + 40000; p.bang += 1; link.tell(p) }
        if now > blindTo, !Rehearsal.hidden, Rehearsal.playFrom > 0, clockMs() > Rehearsal.playFrom, p.dead == 0, host.dead == 0, now > host.prot, now - firedAt > 1600, table.stop == 0 || now < table.stop { firedAt = now; p.shot += 1; if p.shot % 4 != 0 { p.hit += 1; p.dmg[0] += 1 } else { p.near[0] += 1 }; link.tell(p) }
    }
}

final class PretendCamera {
    private let send: (CVPixelBuffer, Double) -> Void
    private let queue = DispatchQueue(label: "pretend", qos: .userInteractive)
    private var timer: DispatchSourceTimer?, pool: CVPixelBufferPool?, room = [UInt8]()
    init(_ send: @escaping (CVPixelBuffer, Double) -> Void) { self.send = send }

    func start() {
        guard timer == nil else { return }
        let w = Camera.width, h = Camera.height
        CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelBufferWidthKey: w, kCVPixelBufferHeightKey: h, kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: Any], kCVPixelBufferMetalCompatibilityKey: true] as CFDictionary, &pool)
        room = (0..<(w * h)).map { i in let x = Double(i % w) / Double(w) - 0.5, y = Double(i / w) / Double(h) - 0.5; let far = max(abs(x) * 1.6, abs(y)); let v = min(190, 40 + 150 * far + (far < 0.12 ? 30 : 0)); return UInt8(Rehearsal.value("-day") != nil ? 100 + v * 0.62 : v * (Rehearsal.value("-dark") == nil ? 1 : 0.14)) }          // -day: a bright room
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: .milliseconds(33), leeway: .milliseconds(2))
        t.setEventHandler { [weak self] in self?.picture() }
        t.resume(); timer = t
    }
    func stop() { timer?.cancel(); timer = nil }

    private func picture() {
        guard let pool else { return }
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
        guard let p = made else { return }
        let now = clockMs()
        let other = Rehearsal.me == "a" ? "b" : "a", on = Rehearsal.hidden ? false : Rehearsal.hasPartner ? Rehearsal.partnerLit : (try? Data(contentsOf: URL(fileURLWithPath: Rehearsal.file(other)))).map { $0.first == 49 } ?? false
        CVPixelBufferLockBaseAddress(p, [])
        let row = CVPixelBufferGetBytesPerRowOfPlane(p, 0), y = CVPixelBufferGetBaseAddressOfPlane(p, 0)!.assumingMemoryBound(to: UInt8.self), w = Camera.width, h = Camera.height
        room.withUnsafeBufferPointer { r in for j in 0..<h { memcpy(y + j * row, r.baseAddress! + j * w, w) } }
        if on {
            let cx = 360 + Int(sin(now / 700) * 95), cy = 640
            for j in -40...40 { for i in -40...40 { let d = Double(i * i + j * j).squareRoot(); if d < 40 { let v = d < 16 ? 255 : UInt8(255 * (1 - (d - 16) / 24)); let q = (cy + j) * row + cx + i; if y[q] < v { y[q] = v } } } }
        }
        memset(CVPixelBufferGetBaseAddressOfPlane(p, 1)!, 128, CVPixelBufferGetBytesPerRowOfPlane(p, 1) * h / 2)
        CVPixelBufferUnlockBaseAddress(p, [])
        send(p, now)
    }
}
#endif
