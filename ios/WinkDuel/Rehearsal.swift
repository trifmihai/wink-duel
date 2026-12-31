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
    /// The warning about flashing lights is being tried, so no match starts yet.
    private static var hold = value("-story") == "evening"
    @MainActor static func warning(_ enter: (@escaping () -> Void) -> Void, _ answer: (Bool) -> Void, _ shown: () -> Bool) async {
        UserDefaults.standard.removeObject(forKey: "warned"); await pause(0.5); var ran = 0
        enter { ran += 1 }; await pause(1); check(shown() && ran == 0, "the warning about flashing lights comes before the first match"); await picture("warning")
        answer(false); await pause(1.5); check(!shown() && ran == 0, "Not now: nothing starts")
        enter { ran += 1 }; await pause(1); check(shown() && ran == 0, "it asks again"); answer(true); check(await until(8) { ran == 1 } && !shown(), "I understand: what was tapped goes on")
        await pause(1); enter { ran += 1 }; await pause(0.5); check(ran == 2 && !shown(), "and the warning doesn't come a second time"); check(!Lab.developer && Opt.parts(.new).allSatisfy { !$0.opts.contains(.load) }, "no developer options"); hold = false
    }
    /// With "-story result" or "-story away" a fixed sequence is played instead of an ordinary match.
    static let story = value("-story"), press = Notification.Name("rehearsal.press")
    /// How this phone is held, and how far away the others are, as if its sensors said so. nil: like a simulated phone, which has none.
    static var tilt: Double?, metres: Double?, heard: [Int] = []
    /// How often the screen turned white. One flashbang may never do it twice.
    private(set) static var whites = 0
    /// When each reason for a tap that fires nothing was last put on the screen.
    static var reasons: [Game.Stop: Double] = [:]
    /// How far the ring that says "empty", "loading" or "loaded" is from the dot. nil: it was never there.
    static var apart: Double?
    /// The phone is held level and knows it, so the reload circle hangs out of sight above.
    static var level = false
    private static var dimmed = true
    static func whiter(_ w: Double) { if w > 0.9, dimmed { dimmed = false; whites += 1 } else if w < 0.8 { dimmed = true } }
    static var held = 0.0, asks = false, calm = false          // held: how long a picture kept the end of "Last fall" waiting. calm: this phone doesn't fire
    static func file(_ who: String) -> String { "\(folder)/flash-\(who)" }
    static func flash(_ on: Bool) { if isOn { changes.append((clockMs(), on)); FileManager.default.createFile(atPath: file(me), contents: Data((on ? "1" : "0").utf8)) } }
    private static var changes: [(t: Double, on: Bool)] = []
    /// What this phone's flash really did: how often it lit up, and the most times it did so within any one second.
    private static var pattern: String {
        let ups = changes.filter { $0.on }.map { $0.t }, downs = changes.filter { !$0.on }.map { $0.t }
        func middle(_ from: [Double], _ to: [Double]) -> Double { let d = from.compactMap { t in to.first { $0 > t }.map { $0 - t } }.sorted(); return d.isEmpty ? 0 : d[d.count / 2] }
        return String(format: "%d flashes, lit %.0f ms, dark %.0f ms, most in one second: %d", ups.count, middle(ups, downs), middle(downs, ups), most)
    }
    /// The most times it lit up, or went dark, within any one second.
    private static var most: Int {
        func count(_ a: [Double]) -> Int { a.map { t in a.filter { $0 >= t && $0 < t + 1000 }.count }.max() ?? 0 }
        return max(count(changes.filter { $0.on }.map { $0.t }), count(changes.filter { !$0.on }.map { $0.t }))
    }
    /// Pictures are taken one at a time, from outside, and that can take seconds. `still`: the screen stands still until its picture is taken.
    private static var asked = "", askedAt = 0.0, standing = false
    private static var patience: Double { story == "taps" ? 60 : 15 }
    static var waiting: Bool { !asked.isEmpty && clockMs() - askedAt < patience * 1000 && !FileManager.default.fileExists(atPath: "\(folder)/got-\(me)-\(asked)") }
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
    static var hidden: Bool { value("-hide") != nil && playFrom > 0 && clockMs() - playFrom > 15000 && clockMs() - playFrom < 108000 }
    /// Pulls out the headphones, so to speak, five times, and measures how long nothing is heard.
    private static var silences: [Double] = []
    private static func plugs(_ g: Game) { g.sound.pullPlug { ms in silences.append(ms); if silences.count < 5 { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { plugs(g) } } else { let worst = silences.contains { $0 < 0 } ? -1 : silences.max()!; note("CHECK sound back after \(silences.map { "\(Int($0))" }.joined(separator: ", ")) ms"); if worst < 0 || worst > 500 { note("FAIL sound took too long to come back") } } } }
    private static var saw = Set<String>()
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
        g.name = me == "a" ? "Host" : "Guest"; g.pass = story == "evening" ? .none : .bought          // no ads in the older checks
        // "-lab hits=1,view=2" tries the choices of the Lab.
        var picks = Int(value("-minutes") ?? "") == 2 ? ["end": 4] : [:]
        for p in (value("-lab") ?? "").split(separator: ",") { let q = p.split(separator: "="); if q.count == 2, let n = Int(q[1]) { picks[String(q[0])] = n } }
        // The older checks count with 25 life for every hit, so classes are off in them. "-kinds 0,2": classes on, the first phone plays class 0 and the second one class 2.
        let kinds = (value("-kinds") ?? "").split(separator: ",").compactMap { Int($0) }
        if picks["kinds"] == nil { picks["kinds"] = kinds.isEmpty ? 0 : 1 }
        if kinds.count == 2 { g.choose(kinds[me == "a" ? 0 : 1]) }
        g.lab = Lab.clean(picks); note("LAB " + (Lab.words(g.lab).joined(separator: ". ")))
        var searching = 0
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            if g.screen != .game, !g.message.isEmpty { once("m" + g.message) { note("SAYS " + g.message) } }
            if go, !hold, g.screen == .home, !did.contains("in") {
                if me == "a" { once("in") { g.start(host: true) } } else { g.screen = .seek; finder.start() }
            }
            if g.screen == .seek, !g.busy {
                searching += 1
                if let d = finder.duels.first { once("in") { note("SHOT join"); note("CHECK found nearby: \(d.name)"); DispatchQueue.main.asyncAfter(deadline: .now() + 2) { g.start(join: d) } } } else if searching > 30 { once("in") { note("NOTE nearby search found nothing here, connecting directly"); g.start(here: true) } }
            }
            guard g.screen == .game else { return }
            if let s = story { once("story") { Task { @MainActor in if s == "result" { await result(g) } else if s == "evening" { await evening(g) } else if s == "new" { await moves(g) } else if s == "classes" { await classes(g) } else if s == "taps" { await taps(g) } else if me == "a" { await kept(g) } else { await away(g) }; note(failed ? "FAIL see above" : "PASS"); note("DONE") } }; return }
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
                if value("-hide") != nil { note(saw.count == Game.Fright.allCases.count ? "CHECK all \(saw.count) monsters came, never together with a circle" : "FAIL only these monsters came: \(saw.sorted().joined(separator: ", "))") }
                note((value("-day") != nil) == g.radar.isDay ? "CHECK \(g.radar.isDay ? "daylight, seen as day" : "no daylight, seen as dark")" : "FAIL day and dark mixed up")
                if g.births > 60 { note("FAIL the circle was new again and again: \(g.births) times") }
                let bangs = g.me.bang + g.me.cat, taken = g.shots.filter { $0.result == "flashbang" || $0.result == "copycat" }.count
                if g.classes { note((g.uses.contains { $0.by == g.slot && ["flashbang", "shield", "hide"].contains($0.what) } ? "CHECK " : "FAIL ") + "as \(g.kindOf(g.slot).name) against \(g.kindOf(g.slot == 0 ? 1 : 0).name): used \(g.uses.map { $0.what + ($0.by == g.slot ? " by me" : "") }.joined(separator: ", "))"); note(most > 3 ? "FAIL the flash lit up or went dark \(most) times within one second" : "CHECK the flash never changed the same way more than \(most) times in one second") }
                if g.on(.cat) || g.on(.loud) || g.on(.clear) {
                    var sorts: [String: Int] = [:]; for u in g.uses { sorts[u.what + (u.by == g.slot ? " by me" : "") + (u.end.isEmpty ? "" : ", " + u.end), default: 0] += 1 }
                    note((g.on(.cat) && !g.uses.contains { $0.what == "copycat" } ? "FAIL no Copycat: " : "CHECK used: ") + sorts.sorted { $0.key < $1.key }.map { "\($0.value)x \($0.key)" }.joined(separator: "; "))
                }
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
    // ---- the stories
    private static var failed = false
    private static func check(_ ok: Bool, _ s: String) { if !ok { failed = true }; note((ok ? "CHECK " : "FAIL ") + s) }
    @MainActor private static func pause(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    @MainActor private static func until(_ s: Double, _ f: () -> Bool) async -> Bool { let end = clockMs() + s * 1000; while clockMs() < end { if f() { return true }; await pause(0.05) }; return f() }
    @MainActor private static func picture(_ n: String, still: Bool = false) async { shoot(n, still: still); await pause(0.2); _ = await until(patience) { !waiting } }
    @MainActor private static func push(_ s: String) async { NotificationCenter.default.post(name: press, object: s); await pause(0.8) }
    private static func numbers(_ g: Game) -> String { "NUMBERS " + g.table.stats.enumerated().map { "\($0.offset):" + $0.element.map(String.init).joined(separator: "/") }.joined(separator: " ") }
    /// Waits for the deciding knockout, then checks the 4 seconds after it.
    @MainActor private static func fallen(_ g: Game, lost: Bool) async {
        check(await until(70) { g.falling }, "the deciding knockout was followed by the last fall")
        let from = clockMs(), shots = g.shots.count, shaken = g.shaken; held = 0
        await pause(0.7)
        check(g.red == lost, lost ? "whoever fell sees only red" : "the winner sees the room, not red")
        for _ in 0..<4 { g.radar.onShake?(); g.tap(radius: 200) }
        check(g.shots.count == shots && g.shaken == shaken && g.falling, "taps and shaking did nothing")
        await picture(lost ? "fall-lost" : "fall-won", still: true)
        check(await until(12) { !g.falling }, "the last fall ended")
        let long = clockMs() - from - held
        check(long > 3300 && long < 4900 && g.table.ph == .end && g.me.dead == 0, "then came the result, \(Int(long)) ms after the knockout")
        check(g.winner == (lost ? "Guest wins" : "You win"), "the result says: \(g.winner)")
    }
    /// The host: a silent phone in the lobby and on the result, "One more?", "Last fall", the X, and the log of a match without a shot.
    @MainActor private static func result(_ g: Game) async {
        partner = Partner()
        check(await until(30) { !g.others.isEmpty }, "the guest is in the lobby"); await pause(1)
        partner?.deaf = true
        check(await until(6) { g.unheard != nil }, "the lobby says: \(g.unheard ?? "nothing")"); await picture("lobby-silent")
        partner?.deaf = false
        check(await until(15) { !g.others.isEmpty && g.unheard == nil }, "the guest can be heard again"); await pause(1)
        // First match: this phone doesn't fire, so it loses.
        calm = true; g.begin()
        check(await until(15) { g.table.ph == .play }, "the match began"); playFrom = clockMs() + 1500
        await fallen(g, lost: true); note(numbers(g))
        partner?.deaf = true; let rd = g.table.rd; g.again()
        await pause(14); await picture("result-silent")
        check(g.others[1] != nil && g.table.ph == .end && g.table.rd == rd, "a phone that was silent for 14 s kept its place, and nothing began without it")
        partner?.deaf = false
        check(await until(10) { g.unheard == nil }, "it is back"); g.waiting = false; g.me.again = 0
        partner?.again()
        check(await until(5) { g.call != nil }, "the key says: \(g.call ?? "nothing")"); await pause(2)
        check(g.calls == 1, "asked \(g.calls) time, not again and again"); await picture("one-more")
        await push("x"); check(asks && g.screen == .game, "the X asks before it ends the duel"); await picture("leave-result"); await push("stay"); check(!asks && g.table.ph == .end, "staying keeps the duel")
        await push("lab"); await picture("lab-one-more"); await push("close"); await pause(1)
        check(g.calls == 1 && g.table.ph == .end, "nothing began by itself"); await push("setup"); await picture("setup-result"); await push("close"); await pause(1)
        g.again()
        check(await until(10) { g.table.ph == .play && g.table.rd == rd + 1 }, "one tap, and the next match began")
        // Second match: the guest doesn't fire, so this phone wins.
        partner?.calm = true; calm = false; playFrom = clockMs() + 1500
        await fallen(g, lost: false); await pause(1.5); await picture("result-new"); g.leave(); partner = nil; await pause(3); g.screen = .seek; await pause(1); await picture("join"); g.screen = .home; await pause(1)
        // A match without a single shot, and with a lost connection.
        calm = true; g.start(host: true)
        check(await until(20) { g.screen == .game }, "a new duel is open"); partner = Partner(); partner?.calm = true
        check(await until(30) { !g.others.isEmpty }, "the guest joined it"); await pause(1); g.begin()
        check(await until(15) { g.table.ph == .play }, "the match began"); await pause(1)
        partner?.deaf = true; await pause(5); partner?.deaf = false
        check(await until(8) { g.unheard == nil }, "the connection broke for 5 s"); check(g.shots.isEmpty, "nobody fired"); g.leave()
        check(await until(15) { g.saved != nil }, "leaving wrote a log")
        let log = g.saved.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "", head = log.split(separator: "\n").first.map(String.init) ?? ""
        try? log.write(toFile: "\(folder)/log-\(me).txt", atomically: true, encoding: .utf8)
        check(head.contains("\"drops\":[{") && !head.contains("Guest"), "the log has the lost connection, and no name")
        // Four players. The third disappears, someone new takes the place, the second leaves, and the lost phone comes back to another place with its old totals.
        partner = nil; await pause(3); g.lab[Opt.end.rawValue] = 2; g.start(host: true); _ = await until(20) { g.screen == .game }
        let second = Partner(id: 11); _ = await until(20) { g.others[1] != nil }; let third = Partner(id: 12); _ = await until(20) { g.others[2] != nil }; let fourth = Partner(id: 13); _ = await until(20) { g.others[3] != nil }
        for q in [second, third, fourth] { q.calm = true }          // nobody fires here by itself, or this phone is knocked out before the counting begins
        g.begin(); check(await until(15) { g.table.ph == .play && g.others.count == 3 }, "a match of four"); await pause(3)
        third.score(); check(await until(5) { g.me.life == 25 && g.table.ko[0] == 1 }, "hits and a knockout of the third arrived"); let life = g.me.life, ko = g.table.ko
        third.deaf = true; check(await until(40) { g.others[2] == nil }, "its place was given up")
        let new = Partner(id: 14); new.calm = true; check(await until(20) { g.others.count == 3 }, "someone new came in"); second.leave(); _ = await until(10) { g.others.count == 2 }
        third.deaf = false; check(await until(20) { g.others.count == 3 }, "the lost phone is back"); await pause(2)
        check(g.me.life == life && g.table.ko == ko && g.table.ph == .play, "nothing was counted twice: life \(g.me.life), knockouts \(g.table.ko)")
        for q in [third, fourth, new] { q.leave() }; await pause(1); g.leave()
        note("FLASH " + pattern)
    }
    /// The three new moves, one case after the other, each with a known right answer. Two players, and the second one lives in this phone.
    @MainActor private static func moves(_ g: Game) async {
        calm = true; tilt = 0; let q = Partner(); partner = q; q.calm = true
        check(await until(30) { !g.others.isEmpty }, "the guest is in the lobby"); await pause(1); g.begin()
        check(await until(15) { g.table.ph == .play }, "the match began"); let from = clockMs(), life = { g.me.life }
        check(!g.armed, "nobody has earned a flashbang yet")
        check(await until(25) { g.bangSky?.at != nil }, "a circle came"); let late = (clockMs() - from) / 1000
        check(g.skyCat && late > 9.5 && late < 21.5, String(format: "the first one is a Copycat, after %.1f s", late)); await picture("find-copycat", still: true)
        if g.bangSky == nil { g.hurry(); _ = await until(3) { g.bangSky?.at != nil } }          // the picture took too long
        g.tap(radius: 60); check(g.held && g.cat, "it is in the pocket"); await pause(1); check(g.ready, "its button listens"); await picture("have-copycat")
        g.pretend(false); await picture("fizz-up"); tilt = -1; await pause(0.3); await picture("fizz-down"); g.pretend(nil); tilt = 0
        // This phone throws. Both up: they are blind. Then the other way round: nothing.
        q.pose = 1; var had = q.caught; g.useBang(); g.hurry(600); check(!g.held && g.me.cat == 1, "pressed")
        await pause(1.2); check(q.caught == had && g.sign != nil, "nothing happens while it fizzes")
        check(await until(2) { q.caught == had + 1 }, "both up: it got them"); check(await until(1) { g.say.contains("blind") }, "and says so: \(g.say)"); check(!g.blind && life() == 100, "never the one who threw it")
        q.pose = 2; had = q.caught; g.give(true); g.useBang(); g.hurry(600); await pause(1.8); check(await until(1.5) { g.say.contains("other way") }, "up against down: \(g.say)"); check(q.caught == had, "nobody was hit")
        // The other one throws. Both down: half the life, but never the last 25. Then the bullets.
        tilt = -1; q.copy(); check(await until(3) { life() == 50 }, "both down: 50 life"); check(!g.blind && g.say == "Same as them.", "and it says why")
        await pause(0.5); q.copy(); check(await until(3) { life() == 25 }, "again: 25 is left"); await pause(0.5)
        q.copy(); check(await until(3) { g.ammo == 0 }, "again: the bullets instead"); check(life() == 25 && g.me.dead == 0, "nobody is knocked out by it"); tilt = 0; check(await until(8) { g.ammo == g.full }, "reloaded")
        tilt = -1; q.pose = 1; q.copy(); await pause(2.4); check(life() == 25 && !g.blind && g.ammo == g.full, "the other way: nothing"); check(g.uses.last { $0.what == "copycat" }?.end == "other way", "and the log says so")
        // Both up: white. It clears by itself while the phone is up, waits while it is down, and never longer than 6 seconds.
        tilt = 0; var white = whites
        for (name, down) in [("the phone stays up", 0.0), ("down for 2 seconds", 2.0), ("down all the time", 20.0)] {
            q.copy(); check(await until(3) { g.blind }, "both up: white"); let t = clockMs(); if down > 0 { await pause(0.2); tilt = -1 }
            if down > 5 { shoot("white-down", after: 0.4) }
            if down > 0, down < 5 { await pause(down); check(g.blind && g.waitsUp, "it waits for the phone"); tilt = 0 }
            check(await until(8) { !g.blind }, "it cleared"); let long = (clockMs() - t) / 1000
            check(down == 0 ? long > 0.8 && long < 1.5 : down < 5 ? long > 2.7 && long < 4 : long > 5.5 && long < 6.8, String(format: "%@: white for %.1f s", name, long)); tilt = 0; await pause(1)
        }
        check(whites - white == 3, "3 flashbangs, and the screen turned white \(whites - white) times"); white = whites
        // Who can't be hit.
        g.me.prot = (g.link?.time ?? 0) + 4000; q.copy(); await pause(2.4); check(!g.blind && whites == white, "safe is safe"); g.me.prot = 0
        q.copy(400); await pause(1.5); check(!g.blind && g.uses.last?.end == "heard too late", "no hit without a warning")
        q.copy(); await pause(0.6); q.fall(1500); await pause(2); check(!g.blind && whites == white && g.uses.last { $0.what == "copycat" }?.end == "put out" && g.sign == nil, "they were knocked out first: nothing happens"); await pause(2.5)
        had = q.caught; g.give(true); g.useBang(); g.hurry(600); await pause(0.5); q.score(); check(await until(2) { g.me.dead > 0 }, "this phone is knocked out while it fizzes"); check(g.me.catAt == 0, "so it is put out")
        await pause(2); check(q.caught == had, "and hits nobody")
        check(await until(15) { g.radar.onShake?(); return g.me.dead == 0 }, "up again")
        // Out once: from now on the two take turns.
        check(g.armed, "one time out is enough for a flashbang"); await pause(2.5)
        for want in [false, true] { g.hurry(); check(await until(3) { g.bangSky?.at != nil }, "a circle"); check(g.skyCat == want, want ? "then a Copycat again" : "now a flashbang"); g.tap(radius: 60); await pause(0.9); q.pose = 1; had = q.blinded + q.caught; g.useBang(); check(await until(3) { q.blinded + q.caught == had + 1 }, "used"); await pause(1) }
        // Loud means close.
        heard = []; for m in [1.8, 5, 12, nil] as [Double?] { metres = m; q.fire(); await pause(0.6) }
        check(heard == [1, 2, 3, 0], "shots from 1.8, 5 and 12 metres and one that can't be measured: \(heard)"); metres = nil
        await pause(10.5)
        check(g.uses.contains { $0.what == "copycat" && $0.by == 0 && $0.end.isEmpty == false || $0.what == "flashbang" && $0.by == 0 }, "the log has what this phone threw")
        let done = g.uses.filter { $0.long >= 10000 }; check(!done.isEmpty && done.allSatisfy { $0.tilt.count >= 9 && $0.life.count == 2 }, "\(done.count) of \(g.uses.count) uses were followed for 10 seconds")
        g.leave(); check(await until(15) { g.saved != nil }, "leaving wrote a log")
        let log = g.saved.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "", head = log.split(separator: "\n").first.map(String.init) ?? ""
        try? log.write(toFile: "\(folder)/log-\(me).txt", atomically: true, encoding: .utf8)
        check(["\"uses\":[{", "copycat", "flashbang", "shot heard", "other way", "bullets", "put out"].allSatisfy { head.contains($0) } && !head.contains("Guest"), "all of it is in the log, and no name")
        note("FLASH " + pattern); note("NUMBERS none"); note("NUMBERS none"); await pause(1)
    }
    /// The classes, one after the other, each rule with a known right answer. The second player lives in this phone.
    @MainActor private static func classes(_ g: Game) async {
        calm = true; let q = Partner(); partner = q; q.calm = true; q.kind = 2; level = true          // the reload circle hangs above, out of the way
        let r = g.aimRadius(UIScreen.main.bounds.width, UIScreen.main.bounds.height), life = { g.me.life }
        let on: () -> Bool = { g.circles.contains { $0.d < $0.r * 0.6 && $0.light.state == 2 } }          // the light wanders: tap when it is in the middle
        let tank = Kind.of(1), sneak = Kind.of(2), wall = Kind.ward
        check(Kind.all.map { [$0.life, $0.damage, $0.bullets] } == [[156, 19, 15], [240, 10, 49], [55, 110, 3]] && Kind.quick.map { [$0.life, $0.damage, $0.bullets, Int($0.load)] } == [[156, 19, 10, 0], [240, 10, 49, 0], [38, 110, 3, 0]] && Kind.all.map(\.load) == [2600, 4800, 2200] && wall == 50 && tank.bite(1000 / 3) == 10 && tank.bite(1000 / 6) == 6 && tank.bite(1000 / 9) == 4 && Kind.of(0).bite(100) < 14 && sneak.bite(1) == 110 && Set(Opt.Group.allCases.flatMap { g in Opt.parts(g).flatMap(\.opts).filter { $0.group == g } }) == Set(Opt.allCases.filter { Lab.developer || $0 != .load }), "the classes have the numbers the council's judge chose")
        check(Kind.all.map(\.kills) == [0, 25, 75] && Kind.all.allSatisfy { g.opens($0) }, "the menu says 0, 25 and 75 kills, and all are open")
        check(await until(30) { !g.others.isEmpty }, "the guest is in the lobby"); await pause(1)
        // Tank against Assassin.
        g.choose(1); check(g.me.kind == 1, "Tank is picked"); await push("classes"); await picture("classes-lobby"); await push("close"); await picture("lobby-class"); await push("setup"); await picture("setup-lobby"); await push("close")
        g.begin(); check(await until(15) { g.table.ph == .play }, "the match began"); g.hurry(600); await pause(0.5)          // no circle in the way of the first shots
        check(life() == tank.life && g.full == tank.bullets && g.kindOf(1).name == "Assassin" && g.others[1]?.life == sneak.life, "Tank has \(life()) life, their Assassin \(g.others[1]?.life ?? 0)")
        let kills = g.kills
        var left = tank.life - sneak.damage; q.hit(1); check(await until(3) { life() == left }, "their hit took \(sneak.damage): \(life()) life")
        check(await until(15) { on() }, "a circle is on them, in the middle"); var had = g.shots.count
        for _ in 0..<3 { g.tap(radius: r); await pause(0.1) }; check(g.shots.count == had + 3, "three taps within 0.3 s are three shots: \(g.shots.count - had)")
        let took = { g.shots.filter { $0.result == "hit" }.compactMap(\.took) }; check(await until(3) { g.me.hit > 0 && took().count == g.me.hit && q.life == sneak.life - took().reduce(0, +) }, "the Tank's hits took \(took().map(String.init).joined(separator: ", ")): \(q.life) left"); shoot("pieces")
        check(!g.held && g.bangSky == nil, "nothing in the pocket at the start"); g.useBang(); check(!g.moving, "and so no shield"); await find(g, "shield", r, "tank-find")
        await picture("tank-button"); let raised = clockMs(); g.useBang(); check(g.moving && !g.held && g.me.ward == wall, "the shield is up, with \(g.me.ward)"); await pause(0.4); shoot("shield")
        had = g.shots.count; g.tap(radius: r); check(g.shots.count == had + 1, "a shot leaves while it is up"); var stands = wall
        while stands > 0 { let rest = max(0, sneak.damage - stands); stands = max(0, stands - sneak.damage); left -= rest; q.hit(1); check(await until(1) { g.me.ward == stands && life() == left }, "a hit goes into the shield first: \(g.me.ward) of it left, \(life()) life") }
        check(!g.moving, "that broke it"); check(clockMs() - raised < Kind.wardLasts, "before its time was over")
        g.useBang(); check(!g.moving, "there is no second one before you find it"); await find(g, "shield", r, nil); g.useBang(); check(g.moving, "found again, up again"); await pause(Kind.wardLasts / 1000 - 0.6); check(g.moving, "still up shortly before its time is over")
        check(await until(1.5) { !g.moving && g.me.ward == 0 }, "it went down by itself"); check(life() == left, "with nothing lost")
        await pause(0.3); g.mend(); left = tank.life - sneak.damage; q.hit(1); check(await until(3) { life() == left }, "without the shield a hit counts again: \(life()) life")
        await pause(1); q.hide(); check(await until(1.5) { g.circles.isEmpty && g.hiding(1) }, "they went dark: no circle"); await pause(1.5); check(g.circles.isEmpty, "still none"); await pause(max(0.5, Kind.lasts / 1000 - 1)); check(await until(4) { !g.circles.isEmpty }, "they are back, and so is the circle")
        // Knock them out: it counts for the menu.
        var pictured = false
        for _ in 0..<40 where g.kills == kills { _ = await until(3) { on() }; if !pictured, q.life <= tank.damage, q.life > 0 { pictured = true; await pause(0.6); shoot("last-hit"); await pause(0.6); _ = await until(3) { on() } }; if g.ammo == 0 { g.leave(bullets: g.full) }; g.tap(radius: r); await pause(0.35) }
        check(await until(3) { g.kills == kills + 1 }, "one kill more on the menu: \(g.kills)")
        g.leave(); await pause(1); partner = nil; q.leave(); await pause(3)
        // Assassin against Tank: dark once for 3 seconds, and the first shot afterwards counts double.
        g.choose(2); g.start(host: true); check(await until(20) { g.screen == .game }, "a new duel is open"); let p = Partner(id: 8); partner = p; p.calm = true; p.kind = 1
        check(await until(30) { !g.others.isEmpty }, "the guest joined"); await pause(1); g.begin(); check(await until(15) { g.table.ph == .play }, "the match began"); await pause(2)
        check(life() == sneak.life && g.full == sneak.bullets && p.life == tank.life, "Assassin has \(life()) life, their Tank \(p.life)")
        await find(g, "hide", r, "hide-find"); g.useBang(); await pause(0.8); let dark = changes.count, off = clockMs(); shoot("hidden")
        await pause(Kind.lasts / 1000 - 1.3); check(changes.count == dark && changes.last?.on == false && g.moving, "the flash stayed dark")
        check(await until(2) { !g.moving && changes.last?.on == true }, String(format: "and came back after %.1f s", (clockMs() - off) / 1000 + 0.8))
        check(await until(6) { on() }, "a circle is on them"); g.tap(radius: r); check(await until(3) { p.life == tank.life - 2 * sneak.damage }, "the first shot afterwards took double: \(p.life) left")
        p.mend(); await pause(0.8); _ = await until(4) { on() }; g.tap(radius: r); check(await until(3) { p.life == tank.life - sneak.damage }, "the next one not: \(p.life) left")
        // Hidden, and firing all the same: the shot leaves, counts once, and the flash is back at once.
        p.mend(); g.leave(bullets: g.full); await find(g, "hide", r, nil); _ = await until(6) { on() }; g.useBang(); check(g.dark, "hidden again"); await pause(0.7); check(changes.last?.on == false, "and dark")
        _ = await until(1.8) { on() }; had = g.shots.count; let lit = clockMs(); g.tap(radius: r); check(g.shots.count == had + 1 && !g.moving && g.me.moveTo == 0, "a shot leaves while hidden, and ends it"); check(await until(1) { changes.last?.on == true }, "the flash is back after \(Int(clockMs() - lit)) ms")
        if g.shots.last?.result == "hit" || g.shots.last?.result == "waiting" { check(await until(3) { p.life == tank.life - sneak.damage }, "that shot counted once: \(p.life) left") } else { note("NOTE that shot was a \(g.shots.last?.result ?? "none")") }
        await picture("revealed")
        g.leave(bullets: g.full); await pause(0.7); p.shield(); check(await until(2) { g.shielded(1) }, "their shield is seen here"); if await until(2.5, { on() }) { had = p.life; g.tap(radius: r); check(await until(0.6) { p.ward == max(0, wall - sneak.damage) }, "a shot at their shield: \(g.shots.last?.result ?? "none"), \(p.ward) of it left"); check(p.life == had - max(0, sneak.damage - wall), "and only the rest from the life"); shoot("their-shield") } else { check(false, "no circle on them while their shield was up") }
        g.leave(); await pause(1); partner = nil; p.leave(); await pause(3)
        // Soldier: the flashbang.
        g.choose(0); g.start(host: true); check(await until(20) { g.screen == .game }, "a new duel is open"); let s = Partner(id: 9); partner = s; s.calm = true; s.kind = 0
        check(await until(30) { !g.others.isEmpty }, "the guest joined"); await pause(1); g.begin(); check(await until(15) { g.table.ph == .play }, "the match began"); await pause(1)
        check(life() == Kind.of(0).life && !g.held, "Soldier has \(life()) life and no flashbang yet"); await find(g, "flashbang", r, "soldier-find"); had = s.blinded; g.useBang(); check(await until(3) { s.blinded == had + 1 }, "it went off, once"); check(!g.blind && !g.ready, "not for the one who used it"); await pause(1); shoot("soldier")
        await pause(1); g.leave(); check(await until(15) { g.saved != nil }, "leaving wrote a log")
        let log = g.saved.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "", head = log.split(separator: "\n").first.map(String.init) ?? ""
        try? log.write(toFile: "\(folder)/log-\(me).txt", atomically: true, encoding: .utf8)
        check(head.contains("\"kinds\":[0,0,-1,-1]") && !head.contains("Guest"), "the log has the classes, and no name")
        // Practice: another class at once.
        await pause(1); partner = nil; s.leave(); await pause(1); level = false; g.choose(1); g.start(); check(await until(20) { g.practice && g.screen == .game }, "practice"); await pause(1.5); check(life() == tank.life / 2, "Tank starts practice with half: \(life())")
        // Here the reload circle is always in the middle, so it starts by itself as soon as half of the bullets are gone.
        for _ in 0..<120 where !g.loading { g.tap(radius: r); await pause(0.05) }
        let began = clockMs(); had = g.me.shot; check(g.loading && had >= tank.bullets / 2, "after \(had) shots the reload began"); await pause(0.5); g.tap(radius: r); check(g.me.shot == had && g.ammo < g.full, "no shot leaves while it loads"); shoot("loading")
        check(await until(10) { !g.loading && g.ammo == g.full }, String(format: "loaded after %.1f s", (clockMs() - began) / 1000)); check(clockMs() - began > tank.load - 300, "and not sooner"); await pause(0.5)
        g.choose(2); check(await until(2) { life() == sneak.life / 2 && !g.held }, "Assassin at once: \(life())"); await find(g, "hide", r, nil); g.useBang(); check(g.moving, "and hides"); check(await until(4) { !g.moving }, "3 seconds later that is over"); shoot("practice-class"); await pause(1); g.leave()
        check(most <= 3, "the flash never changed the same way more than \(most) times in one second")
        note("FLASH " + pattern); note("NUMBERS none"); note("NUMBERS none"); await pause(1)
    }
    /// Three matches in a row: the licence, what the result says, "One more?", and an ad that keeps nobody out.
    @MainActor private static func evening(_ g: Game) async {
        let d = UserDefaults.standard; for k in ["diary", "clock", Rival.key] { d.removeObject(forKey: k) }
        g.pass = .none; let kills = g.kills
        check(kills >= 25 || !g.opens(Kind.of(1)) && !g.opens(Kind.of(2)), "not bought, \(kills) kills: Tank and Assassin are closed"); g.choose(1); check(kills >= 25 || g.kind == 0, "and can't be picked"); check(kills >= 25 || g.ahead?.kills == 25 - kills, "\(g.ahead?.kills ?? 0) kills to go")
        g.pass = .bought; g.choose(1); check(g.kind == 1, "bought: Tank can be picked"); g.pass = .none; check(kills >= 25 || g.kind == 0, "without the licence it is closed again"); g.choose(0)
        g.wind(PlayClock()); let had = g.diary.count
        check(await until(20) { g.screen == .game }, "a duel is open"); let q = Partner(); partner = q
        check(await until(30) { !g.others.isEmpty }, "the guest is in the lobby"); await pause(1); await push("classes"); await picture("classes-closed"); await push("close")
        /// Plays until the result. lost: the guest hits until this phone is out.
        func play(_ lost: Bool) async {
            check(await until(20) { g.table.ph == .play }, "the match began"); calm = true; q.calm = true; await pause(2)
            if lost { q.hit(Kind.of(0).hits(Kind.of(0))) } else { let r = g.aimRadius(UIScreen.main.bounds.width, UIScreen.main.bounds.height); for _ in 0..<90 where g.table.ph == .play && g.table.ko[0] == 0 { if g.ammo == 0 { g.leave(bullets: g.full) }; if g.circles.contains(where: { $0.d < $0.r * 0.6 && $0.light.state == 2 }) { g.tap(radius: r) }; await pause(0.35) } }
            check(await until(15) { g.table.ph == .end }, "it ended"); await pause(1.2)
        }
        g.begin(); await play(true)
        check(g.winner == "Guest wins" && g.evening == nil && !g.adDue, "first match: no score of the evening yet, and no ad"); check(g.diary.count == had + 1 && g.diary.last?.end == .lost && g.diary.last?.again == false, "one line in the diary: \(Diary.words(g.diary))"); note(numbers(g)); await picture("result-first")
        check(await until(3) { g.call == nil }, "nobody has asked yet"); q.again(); check(await until(5) { g.call != nil }, "“One more?” is on without the Lab: \(g.call ?? "nothing")"); g.again()
        await play(false)
        check(g.winner == "You win" && g.evening == "Tonight: you 1, Guest 1.", "second match: \(g.evening ?? "nothing")"); check(g.moment != nil, "a true sentence: \(g.moment ?? "nothing")"); check(g.diary.suffix(2).first?.again == true && g.diary.suffix(2).first?.first == false, "the diary knows that they played on, and who asked"); check(!g.adDue, "no ad after the first two matches"); await picture("result-tonight")
        // From here on 6 minutes have been played.
        g.wind(PlayClock(bank: 360, matches: 5)); g.again(); q.again(); await play(true); check(g.adDue, "now an ad may come"); check(!g.ad, "but not over the result"); let rd = g.table.rd
        g.again(); check(g.ad && g.me.again == -1 && !g.waiting && g.clock.bank < PlayClock.every, "it comes after Play again, and is counted at once"); q.again(); await pause(2); check(g.table.rd == rd && g.table.ph == .end, "the guest is ready, but nothing begins without this phone"); await picture("ad"); check(g.call == nil, "and nobody asks over it")
        g.adOver(); check(!g.ad && g.clock.bank < PlayClock.every, "closed, and no second one can follow"); check(await until(10) { g.table.rd == rd + 1 && g.table.ph != .end }, "the next match began at once"); check(g.diary.last?.due == true && g.diary.last?.ad == 2 && g.diary.last?.again == true && g.diary.last?.first == true, "the diary has the ad")
        // The other way round: this phone is ready, and the guest has the ad.
        await play(true); let r2 = g.table.rd; check(!g.adDue, "no ad after this one"); q.rest(); check(await until(5) { g.breaking(1) && g.call != nil }, "the guest has an ad, and this phone is asked already"); g.again(); await pause(5); check(g.table.rd == r2 && g.table.ph == .end, "the match waits for them"); await picture("ad-theirs"); q.again(); check(await until(10) { g.table.rd == r2 + 1 }, "and begins when it is over"); check(g.diary.last?.theirs == true && g.diary.last?.ad == 0, "the diary knows whose ad it was")
        await play(true); g.wind(PlayClock(bank: 500, matches: 9)); g.pass = .bought; g.again(); q.again(); await play(true); check(!g.adDue, "bought: never an ad"); let n = g.diary.count
        check(!Diary.table(g.diary).contains("Guest") && Diary.load().count == n, "the diary is kept, without names"); let stands = g.rivalry; check(stands == "You and Guest so far: 1 to 5.", "the score that stays: \(stands ?? "nothing")"); g.leave(); await pause(1); partner = nil; q.leave(); await pause(3); g.start(host: true); _ = await until(20) { g.screen == .game }; let back = Partner(id: 15); partner = back; back.calm = true; check(await until(30) { g.rivalry == stands }, "and the lobby says it when they meet again"); await picture("lobby-again"); back.leave(); g.leave(); g.pass = .open; note("FLASH " + pattern); await pause(1)
        FileManager.default.createFile(atPath: "\(folder)/log-\(me).txt", contents: Data(Diary.table(g.diary).utf8))
    }
    /// Every reason for a tap to fire nothing: the screen has to say it within 0.1 seconds, and each gets its picture.
    @MainActor private static func taps(_ g: Game) async {
        let r = g.aimRadius(UIScreen.main.bounds.width, UIScreen.main.bounds.height)
        var seen = Set<Game.Stop>()
        /// Taps five times. The middle one of the five times counts: this Mac draws two phones and a camera without a graphics chip, and now and then stops for a moment.
        func refused(_ s: Game.Stop, _ times: Int = 5, after shot: Double = 0, name: String? = nil) async {
            var took: [Double] = []
            for _ in 0..<times {
                if shot > 0 { await pause(shot); g.tap(radius: r); await pause(0.03) }          // a reason that only lasts a moment after a shot
                let fired = g.me.shot, n = g.refusals, t = clockMs(); g.tap(radius: r)
                guard g.refusals == n + 1, g.refusal?.stop == s, g.me.shot == fired else { check(false, "a tap should be stopped by \(s.rawValue), but was \(g.refusals == n ? "not stopped" : "stopped by \(g.refusal?.stop.rawValue ?? "nothing")")"); return }
                while (reasons[s] ?? 0) < t, clockMs() - t < 1000 { try? await Task.sleep(for: .milliseconds(4)) }
                took.append((reasons[s] ?? 0) < t ? 1000 : reasons[s]! - t); await pause(0.06)
            }
            let mid = took.sorted()[took.count / 2]; seen.insert(s)
            check(mid <= 100, "the reason \(s.rawValue) is on the screen after \(Int(mid)) ms (\(took.map { "\(Int($0))" }.joined(separator: ", ")))")
            await picture("stop-" + (name ?? s.rawValue))
        }
        calm = true; let q = Partner(); partner = q; q.calm = true; q.told = true; q.kind = 0; g.choose(2)
        check(await until(30) { !g.others.isEmpty }, "the guest is in the lobby"); await pause(1); g.begin()
        check(await until(10) { g.table.ph == .count }, "the countdown runs"); await refused(.count)
        check(await until(15) { g.table.ph == .play }, "the match began"); g.hurry(600); await pause(1)
        // Empty: the words come with the last bullet, before any tap.
        level = true; g.leave(bullets: 1); let last = clockMs(); g.tap(radius: r); check(g.ammo == 0, "the last bullet is gone")
        check(await until(1) { (reasons[.empty] ?? 0) >= last }, "the ring turned red by itself, \(Int((reasons[.empty] ?? 0) - last)) ms after the last shot"); check(apart == 0, "the ring and the dot have the same centre: \(apart ?? -1) apart"); await picture("empty-0")
        g.leave(bullets: 0); check(g.hint == 0, "only the ring at first"); g.tap(radius: r); check(g.hint == 0, "one tap: only the ring"); await pause(0.15); g.tap(radius: r); check(g.hint == 1, "the second tap: the red arrow"); await picture("empty-1")
        g.leave(bullets: 0); let from = clockMs(); for _ in 0..<8 { g.tap(radius: r); await pause(0.045) }; let early = clockMs() - from < Game.wordsAfter ? g.hint : 1; await pause(1); g.tap(radius: r); check(early < 2 && g.hint == 2, "words only for whoever still taps after a second: \(early), then \(g.hint)"); await refused(.empty)
        g.leave(bullets: 0); let quiet = clockMs(); check(await until(9) { g.hint == 1 } && clockMs() - quiet >= Game.arrowAfter, "empty and not one tap: the arrow turns red by itself after \(Int(clockMs() - quiet)) ms")
        // Up with the phone: loaded, and the tap that was meant for the circle costs nothing.
        q.hide(); _ = await until(2) { g.circles.isEmpty }
        let before = g.loadedAt; level = false
        check(await until(9) { g.loadedAt > before }, "raising the phone reloaded it"); g.justLoaded(); await refused(.raised, 1)
        await pause(0.6); let fired = g.me.shot; g.tap(radius: r); check(g.me.shot == fired + 1, "and then it fires again")
        await pause(0.2); g.give(false); g.useBang(); check(g.dark, "hidden"); await pause(0.4); await picture("hidden"); _ = await until(5) { !g.moving }
        g.heat(true); await refused(.hot); g.heat(false)
        g.whiten(6); await pause(0.3); await refused(.blind); check(await until(9) { !g.blind }, "the white cleared")
        for _ in 0..<40 where g.me.dead == 0 { q.hit(1); await pause(0.25) }
        check(g.me.dead > 0, "knocked out"); await refused(.out); _ = await until(20) { g.me.dead == 0 }
        for _ in 0..<3 { q.score(); await pause(0.4) }
        check(await until(20) { g.falling || g.stopped }, "the deciding knockout"); await refused(.over)
        _ = await until(15) { g.saved != nil }; let log = g.saved.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        try? log.write(toFile: "\(folder)/log-\(me).txt", atomically: true, encoding: .utf8)
        check(log.contains("\"stops\":{") && log.contains("\"guns\":\"shot="), "the log counts them, and names the sounds that were played: \(g.sound.guns)")
        g.leave(); await pause(1); partner = nil; q.leave(); await pause(2)
        // The Tank's long reload: it says how long, and the bullets go in one after the other.
        g.choose(1); g.start(); check(await until(20) { g.practice && g.screen == .game }, "practice as Tank"); await pause(1.5); g.leave(bullets: 0)
        check(await until(9) { g.loading }, "it reloads"); let left = g.loadLeft; check(g.hint == 0, "only the ring and its number at first"); await picture("loading-0"); await pause(1); await refused(.loading); check(g.hint == 2, "words after many taps: \(g.hint)")
        check(left > 1 && abs(left * 1000 - Kind.of(1).load) < 400, String(format: "the ring began with %.1f s", left))
        check(await until(9) { !g.loading && g.ammo == g.full }, "loaded: \(g.ammo) bullets"); g.justLoaded(); await picture("loaded"); await pause(1.5)
        // Whatever happens, every single tap does something: it fires, it starts a reload, or the screen says why not.
        let shot = g.me.shot, no = g.refusals, all = g.full * 2 + 20; var loads = 0
        for _ in 0..<all { let was = g.loading; g.tap(radius: r); if !was, g.loading { loads += 1 }; await pause(0.045) }
        check(g.me.shot - shot + g.refusals - no + loads == all, "\(all) quick taps: \(g.me.shot - shot) shots, \(g.refusals - no) with a reason, \(loads) reloads, none lost")
        // The two other versions of reloading. "Text box": the words are there without a tap.
        _ = await until(9) { !g.loading }; g.leave(bullets: g.full); g.lab[Opt.load.rawValue] = 2; await pause(0.5); level = true; g.leave(bullets: 0); await pause(0.5); await refused(.empty, name: "box-empty"); level = false
        check(await until(9) { g.loading }, "it reloads"); await refused(.loading, name: "box-loading"); check(await until(9) { !g.loading && g.ammo == g.full }, "loaded"); g.justLoaded(); await picture("box-loaded"); await pause(1.2)
        // "Instant": no wait, but the phone still has to come up. Practice changes the class numbers at once.
        level = true; g.lab[Opt.load.rawValue] = 1; g.choose(2); await pause(0.5); check(g.full == 3 && g.fullLife(g.slot) == 38 && g.kindOf(g.slot).load == 0, "instant: the Assassin has \(g.fullLife(g.slot)) life"); g.leave(bullets: 0); await pause(1); check(g.ammo == 0 && !g.loading, "level, so nothing is loaded")
        level = false; let up = clockMs(); check(await until(5) { g.ammo == 3 }, "raised and loaded after \(Int(clockMs() - up)) ms, without a wait"); check(!g.loading, "no ring that fills"); g.lab[Opt.load.rawValue] = nil; g.choose(1); await pause(0.3)
        g.leave(); await pause(1)
        // Two choices of the Lab can stop a tap as well.
        g.lab[Opt.rate.rawValue] = 3; g.start(); check(await until(20) { g.practice && g.screen == .game }, "practice with slow fire"); await pause(1.5)
        await refused(.slow, 3, after: 0.7); g.leave(); await pause(1); g.lab[Opt.rate.rawValue] = nil
        g.lab[Opt.range.rawValue] = 1; g.start(host: true); check(await until(20) { g.screen == .game }, "the accuracy test"); let p = Partner(id: 8); partner = p; p.calm = true
        check(await until(30) { !g.others.isEmpty }, "the guest joined"); await pause(1); g.begin(); check(await until(15) { g.table.ph == .play }, "it began"); await pause(1)
        await refused(.test, 1, after: 0.1); g.leave(); await pause(1); g.lab[Opt.range.rawValue] = nil; partner = nil; p.leave()
        check(seen == Set(Game.Stop.allCases), "all \(Game.Stop.allCases.count) reasons were tried: \(Game.Stop.allCases.filter { !seen.contains($0) }.map(\.rawValue))")
        check(most <= 3, "the flash never changed the same way more than \(most) times in one second")
        note("FLASH " + pattern); note("NUMBERS none"); note("NUMBERS none"); await pause(1)
    }
    /// The circle with your ability comes now. A shot takes it, and then the button works.
    @MainActor private static func find(_ g: Game, _ what: String, _ r: Double, _ name: String?) async {
        g.hurry(); check(await until(3) { g.bangSky?.at != nil }, "a circle with the \(what) came: \(g.say)")
        if let name { await picture(name); if g.bangSky.map({ clockMs() - $0.born > 9000 }) ?? true { await pause(3); g.hurry(); _ = await until(3) { g.bangSky?.at != nil } } }          // the picture took too long
        await pause(0.7); g.tap(radius: r); check(g.held && g.shots.last?.result == what, "a shot takes it: \(g.shots.last?.result ?? "none")"); check(await until(2) { g.ready }, "its button works")
    }
    /// Three players. The host: one of them disappears for 32 seconds, and comes back into the same match.
    @MainActor private static func kept(_ g: Game) async {
        calm = true; partner = Partner()
        check(await until(120) { g.others.count == 2 }, "two others are in the lobby"); await pause(2); g.begin()
        check(await until(15) { g.table.ph == .play }, "the match began"); let rd = g.table.rd
        check(await until(120) { g.others.count == 1 }, "one place was given up after a long silence")
        check(await until(60) { g.others.count == 2 }, "that player is back")
        await pause(6); check(g.table.ph == .play && g.table.rd == rd, "the same match is still going"); note("NUMBERS none"); await pause(3)
    }
    /// Three players. This phone can't hear the host for 32 seconds.
    @MainActor private static func away(_ g: Game) async {
        calm = true
        check(await until(120) { g.table.ph == .play }, "the match began"); let rd = g.table.rd; await pause(2)
        g.link?.deaf = true
        check(await until(40) { g.away }, "the host can't be reached"); await picture("away"); await pause(5)
        check(g.screen == .game && g.table.ph == .play, "still in the match, still trying"); let lights = changes.count; await pause(3)
        check(changes.count == lights, "its flash stays dark meanwhile, so nobody is taken for someone else"); g.link?.deaf = false
        check(await until(20) { !g.away && !g.quiet && g.others.count == 2 }, "back in"); await pause(1.5); check(changes.count > lights, "it flashes again"); await picture("back")
        check(g.screen == .game && g.table.ph == .play && g.table.rd == rd && g.me.rd == rd, "it is the same match"); note("NUMBERS none")
    }
    /// Fires whenever a circle shows, about once a second, on it or beside it, so there are hits and misses. The host is a slower shot, so both get to feel everything.
    static func step(_ g: Game) {
        guard isOn else { return }
        if story != nil {
            guard !calm, g.fighting, playFrom > 0, clockMs() > playFrom, clockMs() - lastTap > 900, !g.circles.isEmpty else { return }
            lastTap = clockMs(); return g.tap(radius: g.aimRadius(UIScreen.main.bounds.width, UIScreen.main.bounds.height))
        }
        if g.on(.cat) || g.on(.clear) { tilt = Int(clockMs() / 2300 + (me == "a" ? 0 : 1)) % 3 == 0 ? -1 : 0 }          // now and then the phone points at the floor
        if g.on(.loud) { metres = [1.8, 5, 12][Int(clockMs() / 9000) % 3] }
        // One picture of everything that can be found or can happen.
        if let b = g.beast {
            if b.worst { saw.insert("\(b.kind)") }
            if !g.circles.isEmpty { note("FAIL monster together with an opponent") }
            if b.worst, b.shown > 0.9 { shoot("monster-\(b.kind)", still: true) }
        }
        if g.blind { shoot("flashbang", after: 0.15, still: true) } else if g.reloadSky?.spoken == true { shoot("reload", still: true) } else if g.bangSky != nil { shoot("find-flashbang", still: true) } else if g.lifeSky != nil { shoot("life", still: true) }
        if g.classes {          // the button of the class, now and then
            if g.ready, g.fighting, !frozen, playFrom > 0, clockMs() > playFrom + 4000 { shoot("have-button", still: true); if !waiting { g.useBang() } }
            if g.moving { shoot("move", still: true) }
        } else
        // A flashbang that was taken: nothing may happen by itself. After 3 seconds the button is pressed.
        if g.held {
            if keptFrom == 0 { keptFrom = clockMs(); bangsBefore = g.me.bang + g.me.cat }
            if g.me.bang + g.me.cat != bangsBefore { note("FAIL the flashbang went off by itself") }
            if g.ready, g.fighting { shoot("have-flashbang", still: true); if !frozen, clockMs() - keptFrom > 3000 { g.useBang(); if !g.held { note("CHECK kept a flashbang \(Int((clockMs() - keptFrom) / 1000)) s, then used it"); keptFrom = 0; if g.me.bang + g.me.cat != bangsBefore + 1 { note("FAIL the button didn't set it off") } } } }
        } else { keptFrom = 0 }
        guard isOn, g.fighting, playFrom > 0, clockMs() > playFrom, clockMs() - lastTap > (me == "a" ? 900 : 700), !frozen else { return }
        // It also takes a flashbang that hangs right in front of it, as anybody would. Before, that only happened when an opponent was in view at the same time.
        let r = g.aimRadius(UIScreen.main.bounds.width, UIScreen.main.bounds.height), found = g.bangSky?.at.map { hypot($0.x, $0.y) < r } ?? false
        guard found || !g.circles.isEmpty else { return }
        lastTap = clockMs(); g.tap(radius: r)
        if let r = g.shots.last?.result { if r == "hit" { shoot("hit", after: 0.16, still: true) } else if r == "miss" { shoot("miss", after: 0.08, still: true) } }
    }
}

/// A second player without a screen: joins, flashes at its own moments, fires every 1.6 seconds, goes down and gets up.
final class Partner {
    private let link = Link(host: false)
    var calm = false
    var deaf: Bool { get { link.deaf } set { link.deaf = newValue; Rehearsal.note("PARTNER connection " + (newValue ? "broken" : "back")) } }
    func again() { p.again = table.rd; link.tell(p) }
    func rest() { p.again = -1; link.tell(p) }          // it has an ad on the screen
    private var p = Player(), table = Table(), host = Player(), taken = 0, k = 0, flashing = false, firedAt = 0.0, blindTo = 0.0, seenBang = 0, bangAt = 0.0, deafAt = 0.0, timer: Timer?
    private let ident: Int
    var told = false          // the numbers of this match are written down
    /// Three hits on the host, and once knocked out by the host.
    private var one: Int { classed ? Kind.of(kind).damage : table.rules.damage }
    func score() { p.dmg[0] += 3 * one; p.kod[0] += 1; link.tell(p) }
    func leave() { timer?.invalidate(); link.close() }
    // For the classes.
    var kind = 0
    private var classed: Bool { table.rules.classes }
    private var full: Int { classed ? Kind.of(kind).life : 100 }
    var life: Int { p.life }
    private(set) var last = 0          // what the newest hit on it took
    func hit(_ n: Int) { p.shot += n; p.hit += n; p.dmg[0] += n * one; link.tell(p) }
    func mend() { p.life = full; link.tell(p) }
    func shield() { p.moveTo = link.time + Kind.wardLasts; p.ward = Kind.ward; link.tell(p) }
    var ward: Int { p.ward }
    func hide() { p.moveTo = link.time + Kind.lasts; light(false); link.tell(p) }
    // For the new moves: how it holds its phone, how often a Copycat or a flashbang got it, and its own Copycat.
    var pose = 1
    private(set) var caught = 0, blinded = 0
    private var fizzes: (n: Int, at: Double, mine: Int)?, seenCat = 0
    func copy(_ fuse: Double = Game.fuse) { p.cat += 1; p.catAt = link.time + fuse; p.catLow = 0; link.tell(p) }
    func fire() { p.shot += 1; link.tell(p) }
    func fall(_ ms: Double) { p.life = 0; p.dead = link.time + ms; p.catAt = 0; light(false); link.tell(p) }
    private func answer() {
        guard var f = fizzes else { return }
        if host.cat != f.n || host.catAt == 0 { fizzes = nil; return }
        if f.mine == 0, link.time >= f.at { f.mine = pose; fizzes = f }
        guard f.mine > 0, host.catLow > 0 else { return }
        fizzes = nil; if p.dead == 0, link.time > p.prot, f.mine == host.catLow { caught += 1; p.same[0] += 1; if f.mine == 1 { blindTo = link.time + table.rules.blind }; link.tell(p); Rehearsal.note("PARTNER held it the same way") }
    }
    init(id: Int = 7) {
        ident = id; p.name = "Guest"; p.id = id
        link.onTable = { [weak self] t in self?.on(t) }
        link.onPlayer = { [weak self] s, h in if s == 0 { self?.felt(h) } }
        link.onEnd = { Rehearsal.note("PARTNER " + $0) }
        link.joinHere(); link.tell(p)
        timer = Timer.scheduledTimer(withTimeInterval: 0.004, repeats: true) { [weak self] _ in self?.step() }
    }
    private func on(_ t: Table) {
        table = t
        if t.ph == .count || t.ph == .play, p.rd != t.rd { p = Player(); p.name = "Guest"; p.id = ident; p.rd = t.rd; p.kind = kind; p.life = full; taken = 0; seenBang = 0; seenCat = 0; fizzes = nil; light(true); link.tell(p) }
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
        if h.bang > seenBang { seenBang = h.bang; blindTo = link.time + table.rules.blind; blinded += 1; Rehearsal.note("PARTNER blinded") }
        if h.cat > seenCat { seenCat = h.cat; if h.catAt > 0 { fizzes = (h.cat, h.catAt, 0) } }
        if taken < h.dmg[link.slot] {
            let one = h.dmg[link.slot] - taken; taken = h.dmg[link.slot]; last = one
            guard p.dead == 0, link.time > p.prot else { return }
            let held = link.time < p.moveTo ? min(p.ward, one) : 0
            p.ward -= held; p.life -= one - held; p.got += 1; if held > 0, p.ward == 0 { p.moveTo = 0 }
            if p.life <= 0 { p.life = 0; p.kod[0] += 1; p.dead = link.time + table.rules.out; light(false) }
            link.tell(p)
        }
    }
    private func step() {
        let now = link.time
        if flashing, now >= bc_when(Int32(table.place(link.slot)), Int32(table.count4), 0, k) { let on = k % 2 == 1; Rehearsal.partnerLit = on; link.changed(k, clockMs(), on, nil); k += 1 }
        guard table.ph == .play else { return }
        if p.dead > 0, now > p.dead { p.dead = 0; p.life = full; p.prot = now + table.rules.safe; light(true); link.tell(p) }
        if p.moveTo > 0, now >= p.moveTo { p.moveTo = 0; p.ward = 0; if !flashing, p.dead == 0 { light(true) }; link.tell(p) }
        answer()
        if p.catAt > 0, p.catLow == 0, now >= p.catAt { p.catLow = pose; link.tell(p) }
        // A minute in, the connection breaks for 9 seconds. The match has to go on afterwards.
        if Rehearsal.story == nil, table.rules.minutes > 1, Rehearsal.playFrom > 0 {
            if deafAt == 0, clockMs() > Rehearsal.playFrom + 60000 { deafAt = clockMs(); link.deaf = true; Rehearsal.note("PARTNER connection broken") }
            if link.deaf, clockMs() > deafAt + 9000 { link.deaf = false; Rehearsal.note("PARTNER connection back") }
        }
        guard !calm else { return }
        if Rehearsal.story == nil, bangAt == 0, Rehearsal.playFrom > 0 { bangAt = clockMs() + 25000 }
        if bangAt > 0, clockMs() > bangAt, !link.deaf, p.dead == 0, host.dead == 0, now > host.prot, table.stop == 0 || now < table.stop { bangAt = clockMs() + 40000; if table.rules.pick(.cat) == 1, p.cat <= p.bang { pose = 3 - pose; copy() } else { p.bang += 1; link.tell(p) } }
        if now > blindTo, !Rehearsal.hidden, Rehearsal.playFrom > 0, clockMs() > Rehearsal.playFrom, p.dead == 0, host.dead == 0, now > host.prot, now - firedAt > 1600, table.stop == 0 || now < table.stop { firedAt = now; p.shot += 1; if p.shot % 4 != 0 { p.hit += 1; p.dmg[0] += one } else { p.near[0] += 1 }; link.tell(p) }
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
