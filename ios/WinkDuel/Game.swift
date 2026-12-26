import SwiftUI
import UIKit

/// The match: the same rules as the web game. Everything here runs on the main queue.
final class Game: ObservableObject {
    // ---- rules
    static let damage = 25, bullets = 20, kos = 3, lifeGain = 25, most = 4
    static let out = 8000.0, outMin = 4000.0, shakeCut = 250.0, safe = 2000.0
    static let aim = 0.09                                            // aiming circle radius / short side of the picture
    static let skyUp = 45.0, skyAway = 50.0, lifeAway = 45.0         // degrees: reload circle height above the horizon, and its distance from where you aim
    static let lifeStays = 9000.0, lifeEvery = 20000.0...34000.0
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    static let names = ["Host", "Two", "Three", "Four"]

    enum Screen { case home, seek, game }
    struct Tag: Identifiable, Equatable { let id = UUID(), text: String, good: Bool }
    struct Row: Identifiable { let id: Int, name: String, title: String, ko: Int, shot: Int, hit: Int }
    @Published var screen = Screen.home
    @Published var message = ""
    @Published var busy = false
    @Published var table = Table()
    @Published var me = Player()
    @Published var others: [Int: Player] = [:]
    @Published var slot = 0
    @Published var ammo = Game.bullets
    @Published var say = ""
    @Published var big = ""
    @Published var tag: Tag?
    @Published var practice = false
    @Published var waiting = false
    @Published var motionOff = false
    @Published var rules = Rules() { didSet { UserDefaults.standard.set([rules.arrow, rules.prot, rules.heart, rules.titles], forKey: "rules") } }
    @Published var name = "" { didSet { UserDefaults.standard.set(name, forKey: "name") } }
    @Published var bright = false { didSet { UserDefaults.standard.set(bright, forKey: "bright"); torch.setLevel(bright ? 0.9 : 0.35) } }

    let camera = Camera(), torch = Torch(), radar = Radar(), lens = Lens(), sound = Sound(), haptics = Haptics()
    private(set) var link: Link?
    weak var field: Field?
    var playing: Bool { screen == .game && (table.ph == .play || practice) }
    var fighting: Bool { playing && me.dead == 0 }
    var low: Bool { me.life <= 25 && me.dead == 0 }

    // ---- a circle on the screen, measured from its middle
    struct Circle { var light: Radar.Light, at: CGPoint, r: Double; var d: Double { hypot(at.x, at.y) } }
    private(set) var circles: [Circle] = []                          // red: recognised opponents. In practice: any light
    private(set) var maybe: Circle?                                  // white: the light nearest your aim that could be an opponent
    struct Sky { var dir: [Double], born: Double, at: CGPoint? = nil, side = CGPoint.zero }
    private(set) var reloadSky: Sky?, lifeSky: Sky?
    var adrenaline = 0.0                                              // 0 to 1: drives your heart, your breathing and how steady you hold the camera
    private var cut = 0.0, seenLife = 0, taken = [0, 0, 0, 0], fed: [String: Int] = [:], round = -1
    private var ticker: Timer?, beatAt = 0.0, clothAt = 0.0, paceAt = 0.0, seenAt = 0.0, hintAt = 0.0, sayTurn = 0
    private struct Late { var born: Double, at: Double, note: Int }
    private var late: [Late] = []
    struct Shot: Codable { var n: Int, at: Double, result: String, who: Int? = nil, off: Double? = nil, size: Double? = nil, waited: Double? = nil, metres: Int? = nil, asked: String? = nil }
    private(set) var shots: [Shot] = []
    private var flashFrom: [Int: Double] = [:], met: Set<Double> = []
    /// How long each circle took, from the moment the camera could first see that opponent flash. In ms.
    private(set) var quick: [Double] = []
    private var test: Accuracy?
    // host only
    private var kod = [Int](repeating: 0, count: 16), nextLife = 0.0, lifeEnd = 0.0, claimAt = 0.0

    init() {
        let d = UserDefaults.standard
        name = d.string(forKey: "name") ?? ""
        if let r = d.array(forKey: "rules") as? [Bool], r.count == 4 { rules = Rules(arrow: r[0], prot: r[1], heart: r[2], titles: r[3]) }
        bright = d.bool(forKey: "bright")
        torch.setLevel(bright ? 0.9 : 0.35)
        camera.onPicture = { [radar, lens] p, t, f in radar.picture(p, t, f); lens.show(p, t) }
        torch.onChange = { [weak self] k, t, on in guard let self else { return }; self.radar.mine(t, on); self.link?.changed(k, t, on, self.radar.ownDelay) }
        torch.offset = { [weak self] in self?.link?.offset ?? 0 }
        radar.onShake = { [weak self] in guard let self, self.me.dead > 0, self.table.ph == .play else { return }; self.me.shake += 1; self.cut = min(Game.out - Game.outMin, self.cut + Game.shakeCut); self.haptics.play(.tick) }
        sound.prepare()
    }

    // ---- starting and leaving
    func start(host: Bool = false, join: Link.Found? = nil, here: Bool = false) {
        guard !busy else { return }
        busy = true; message = "Starting the camera…"
        camera.start { [self] problem in
            guard problem == nil else {
                busy = false
                message = problem == .denied ? "The camera is off for this app. Allow it in iPhone Settings, Apps, Wink Duel." : "No camera found."
                return
            }
            torch.device = camera.device
            name = Player.tidy(name)
            me = Player(); me.name = name; others = [:]; slot = 0; round = -1; shots = []; quick = []; waiting = false
            if host || join != nil || here {
                practice = false
                let l = Link(host: host); link = l
                l.onPlayer = { [weak self, weak l] s, p in if let self, self.link === l { self.heard(s, p) } }
                l.onGone = { [weak self, weak l] s in if let self, self.link === l { self.others[s] = nil; self.radar.gone(s); self.referee() } }
                l.onTable = { [weak self, weak l] t in if let self, self.link === l { self.slot = l?.slot ?? 0; self.onTable(t) } }
                l.onEnd = { [weak self, weak l] why in if let self, self.link === l { self.leave(why) } }
                l.onJoined = { [weak self, weak l] in if let self, self.link === l { self.enter() } }
                l.onChanges = { [weak self, weak l] s, all, delay in
                    guard let self, let l else { return }
                    let off = l.offset
                    if delay.count == 2, delay.allSatisfy({ $0.isFinite && $0 > 0 && $0 < 200 }) { self.radar.delay(s, delay[0], delay[1]) }
                    for c in all { self.radar.changed(s, c.k, c.t - off, c.on) }
                    if let first = all.first { let t = first.t - off; DispatchQueue.main.async { if self.flashFrom[s] == nil { self.flashFrom[s] = t } } }
                }
                if host { kod = .init(repeating: 0, count: 16); var t = Table(); t.rules = rules; table = t; l.open(name: name); l.tell(me); l.share(t); enter() } else { message = "Connecting…"; if let join { l.join(join) } else { l.joinHere() } }
            } else {
                practice = true; table = Table(); table.rd = 0; me.life = 50; ammo = Game.bullets
                radar.reset(players: 1); seenLife = 0; enter()
                show(radar.hasMotion ? "Aim at any lamp and tap." : "Aim at any lamp and tap.", 3.5)
            }
        }
    }
    private func enter() {
        busy = false; message = ""; screen = .game
        reloadSky = nil; lifeSky = nil; adrenaline = 0; late = []; met = []; ammo = Game.bullets; seenAt = clockMs(); hintAt = seenAt; big = ""
        UIApplication.shared.isIdleTimerDisabled = true
        radar.start(); sound.start(); haptics.start(); sound.muffle(16000)
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.pulse() }
    }
    func leave(_ why: String = "") {
        ticker?.invalidate(); ticker = nil
        link?.close(); link = nil
        torch.stop(); camera.stop(); radar.stop(); haptics.stop(); sound.muffle(16000); sound.stop(); lens.show(nil, 0); lens.crack(0)
        field?.calmDown()
        UIApplication.shared.isIdleTimerDisabled = false
        busy = false; practice = false; test = nil; table = Table(); me = Player(); others = [:]; say = ""; big = ""; tag = nil; circles = []; maybe = nil; reloadSky = nil; lifeSky = nil
        screen = .home; message = why
    }
    func awake(_ on: Bool) {
        guard screen == .game else { return }
        if on { camera.start { [weak self] _ in self?.torch.device = self?.camera.device }; sound.start(); haptics.start(); flash() } else { torch.stop(); link?.clearChanges() }
    }

    // ---- names
    var seats: [Int] { (0..<4).filter { $0 == slot || others[$0] != nil } }
    func nameOf(_ s: Int) -> String { if let n = others[s]?.name, !n.isEmpty { return n }; return seats.count == 2 ? "Them" : Game.names[s] }
    private func theyAre(_ s: Int, _ them: String, _ named: String) -> String { let n = nameOf(s); return n == "Them" ? them : n + " " + named }
    private var rivals: [Int] { others.filter { $0.value.rd == table.rd && $0.value.dead == 0 }.map(\.key) }

    // ---- messages
    func show(_ s: String, _ seconds: Double = 1.6) { sayTurn += 1; let n = sayTurn; say = s; if seconds > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { if n == self.sayTurn { self.say = "" } } } }
    private func badge(_ s: String, _ good: Bool) { let t = Tag(text: s, good: good); tag = t; DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { if self.tag == t { self.tag = nil } } }
    private func publish() { link?.tell(me); if link?.host == true { referee() } }
    private func rush(_ x: Double) { adrenaline = min(1, adrenaline + x) }
    private var time: Double { link?.time ?? clockMs() }

    // ---- the picture: called for every picture on the screen, with the moment it was taken
    func look(_ t: Double, width w: Double, height h: Double, place: (Double, Double) -> CGPoint) {
        let k = max(w / 720, h / 1280), r = Game.aim * 720 * k * Lens.zoom
        func circle(_ l: Radar.Light) -> Circle { Circle(light: l, at: place(l.x, l.y), r: max(r, min(w * 0.36, l.r * k * Lens.zoom * 1.7))) }
        let all = radar.seen(at: t).map(circle)
        if practice { circles = all.filter { t - $0.light.born > 250 }.sorted { $0.d < $1.d }; maybe = nil } else {
            circles = all.filter { c in c.light.who >= 0 && others[c.light.who].map { $0.dead == 0 && $0.rd == table.rd } == true }.sorted { $0.d < $1.d }
            maybe = all.filter { $0.light.who < 0 && $0.d < w * 0.5 }.min { $0.d < $1.d }
            if !circles.isEmpty { seenAt = clockMs() }
            for c in circles where !met.contains(c.light.born) { met.insert(c.light.born); if let from = flashFrom[c.light.who], table.ph == .play { let ms = t - max(from, c.light.born); if ms >= 0, ms < 5000 { quick.append(ms) } } }
        }
        func sky(_ s: inout Sky?) { guard s != nil else { return }; let f = radar.find(s!.dir, at: t); s!.at = f.point.map { place($0.x, $0.y) }; s!.side = f.side }
        sky(&reloadSky); sky(&lifeSky)
        settle(all)
        #if targetEnvironment(simulator)
        Rehearsal.step(self)
        #endif
    }
    private func aimed(_ s: Sky?, _ r: Double) -> Bool { s?.at.map { hypot($0.x, $0.y) < r * 1.3 } ?? false }
    func aimRadius(_ w: Double, _ h: Double) -> Double { Game.aim * 720 * max(w / 720, h / 1280) * Lens.zoom }

    // ---- tapping. True if something was fired or pressed.
    func tap(radius r: Double) {
        guard screen == .game else { return }
        if me.dead > 0, table.ph == .play { haptics.play(.beat, 0.7); return }           // while you're out, a tap is a heartbeat under your finger
        guard fighting else { return }
        if let test, !late.isEmpty || !test.ready() { return }
        if ammo <= 0 {
            if aimed(reloadSky, r) { return reload() }
            me.dry += 1; sound.play("empty"); haptics.play(.dry)
            return show(reloadSky != nil ? "Empty. Raise your phone to the reload circle and tap it." : "Reloading…")
        }
        if !table.rules.range { ammo -= 1 }
        me.shot += 1; rush(0.05)
        sound.play("shot"); sound.play("kick"); sound.play("casing", 1, after: 0.36 + .random(in: 0...0.2), side: 0.35); haptics.play(.shot); field?.kick(.shot)
        let t = clockMs(), c = circles.first
        var e = Shot(n: me.shot, at: t.rounded(), result: "miss")
        if aimed(lifeSky, r) {
            e.result = "life pickup"
            if practice { gain() } else { me.claimN = seenLife; me.claimMs = (t - lifeSky!.born).rounded(); lifeSky = nil }
        } else if let c, c.d < c.r {
            e.off = (c.d / c.r * 100).rounded() / 100; e.size = c.light.r.rounded(); e.who = c.light.who
            if practice { e.result = "hit"; landed(nil) } else if others[c.light.who]!.prot > time { e.result = "protected"; show("They just got up. Give them a second.") } else if c.light.state < 2 {
                e.result = "waiting"; late.append(Late(born: c.light.born, at: t, note: shots.count))        // not proven yet: their next flash decides
            } else { e.result = "hit"; landed(c.light.who) }
        } else if let m = maybe, m.d < m.r { e.result = "waiting"; late.append(Late(born: m.light.born, at: t, note: shots.count)) }      // it may be a player who hasn't flashed yet
        if e.result == "miss" || e.result == "waiting", !practice, let c, c.d < c.r * 3.2 { me.near[c.light.who] += 1 }                   // close enough for them to hear it go past
        shots.append(e); if e.result != "waiting" { test?.shot(e.result == "hit", &shots[shots.count - 1]) }
        if ammo == 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { self.empty() } }
        publish()
    }
    /// Shots at a light that wasn't proven yet. If its next change proves it is a player, the shot counts after all.
    private func settle(_ all: [Circle]) {
        guard !late.isEmpty else { return }
        let t = clockMs()
        late.removeAll { l in
            func done(_ r: String) -> Bool { if l.note < shots.count { shots[l.note].result = r; shots[l.note].waited = (t - l.at).rounded(); test?.shot(r == "hit", &shots[l.note]) }; publish(); return true }
            guard fighting else { return done("too late") }
            if let c = all.first(where: { $0.light.born == l.born }), c.light.state == 2, c.light.who >= 0, let o = others[c.light.who] {
                if o.dead > 0 || o.prot > time { return done("protected") }
                shots[l.note].who = c.light.who; landed(c.light.who); return done("hit")
            }
            return t - l.at < 1300 ? false : done("light not confirmed")
        }
    }
    private func landed(_ who: Int?) {
        me.hit += 1; rush(0.08); if let who { me.dmg[who] += 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) { self.sound.play("hit"); self.sound.play("kick", 0.6); self.haptics.play(.hit); self.field?.mark(who, false) }
    }
    private func empty() {
        guard fighting, ammo == 0, reloadSky == nil else { return }
        sound.play("empty"); haptics.play(.dry)
        guard let d = radar.direction(up: Game.skyUp, away: Game.skyAway) else {        // no motion sensors
            show("Reloading…", 3); let r = round
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if r == self.round, self.ammo == 0, self.fighting { self.reload() } }
            return
        }
        reloadSky = Sky(dir: d, born: clockMs())
        show("Empty. Raise your phone to the reload circle and tap it.", 3.5)
    }
    private func reload() { ammo = Game.bullets; reloadSky = nil; me.rel += 1; sound.play("reload"); haptics.play(.reload); badge("+\(Game.bullets) bullets", true); say = ""; publish() }
    private func gain() { lens.crack(-1); me.pick += 1; me.life = min(100, me.life + Game.lifeGain); lifeSky = nil; sound.play("pickup"); haptics.play(.revive, 0.7); badge("+\(Game.lifeGain) life", true); publish() }

    // ---- life and revival
    private func hurt(_ from: Int) {
        me.life = max(0, me.life - Game.damage); me.got += 1; badge("-\(Game.damage) life", false); field?.kick(.hurt); rush(0.45)
        if me.life > 0 {
            lens.crack(1); sound.play("crack", 1, after: 0.03); sound.play("hurt"); sound.play("kick"); sound.play("buzz", 1, after: 0.05); haptics.play(.hurt); sound.muffle(550, 1.8)
            return publish()
        }
        me.kod[from] += 1; me.dead = time + Game.out; cut = 0
        torch.stop(); link?.clearChanges(); reloadSky = nil; lifeSky = nil; late = []
        sound.play("down"); sound.play("pulse", 0.7, after: 0.35); haptics.play(.out); sound.muffle(420)
        show(theyAre(from, "They", "") .trimmingCharacters(in: .whitespaces) + " knocked you out. Shake to get up faster.", 4)
        publish()
    }
    private func revive() {
        lens.crack(0); adrenaline = 0.35; me.dead = 0; cut = 0; me.life = 100; ammo = Game.bullets
        me.prot = table.rules.prot ? time + Game.safe : 0; big = ""
        flash(); sound.play("revive"); haptics.play(.revive); sound.muffle(420, 1.6)
        show(me.prot > 0 ? "You’re up. Safe for 2 seconds." : "You’re up."); publish()
    }
    /// Keep flashing while you're in the match and on your feet.
    private func flash() { if link != nil, table.ph == .count || table.ph == .play, me.dead == 0, me.rd == table.rd { torch.run(slot: slot, start: 0) } }

    private func pulse() {                                     // ten times a second
        let t = clockMs()
        if table.ph == .play, me.dead > 0 { let left = me.dead - cut - time; if left <= 0 { revive() } else { let n = "\(Int((left / 1000).rounded(.up)))"; if big != n { big = n } } }
        // Your heart: from about 60 beats a minute to 150. You hear it once you're in trouble, and feel it when you're nearly out.
        if fighting, !practice, t - beatAt > 60000 / (60 + 90 * adrenaline) {
            beatAt = t
            if adrenaline > 0.3 { field?.beat(min(1, adrenaline * 1.1)) }
            if table.rules.heart, low || adrenaline > 0.35 { if low || adrenaline > 0.5 { sound.play("heart", low ? 1 : Float(0.55 * adrenaline)) }; haptics.play(.beat, low ? 1 : Float(adrenaline * 0.6)) }
        }
        if t - paceAt > 700 { paceAt = t; sound.setPace(Float(adrenaline)) }
        if table.ph == .count { let n = Int(((table.at - time) / 1000).rounded(.up)); if n > 0, n < 4, big != "\(n)" { big = "\(n)"; sound.play("tick"); haptics.play(.tick) } }
        if practice, lifeSky == nil, t > Double(seenLife), t - seenAt > 9000 { seenLife = Int(t) + 22000; if let d = radar.direction(up: 12, away: Game.lifeAway) { lifeSky = Sky(dir: d, born: t) } }
        if let s = lifeSky, t - s.born > Game.lifeStays { lifeSky = nil }
        sound.setMood(!playing ? .off : me.dead > 0 ? .down : table.ph == .play && table.rules.heart && (low || adrenaline > 0.72) ? .hard : .calm)
        let turn = radar.turning
        if playing, t - clothAt > 650, hypot(turn.0, turn.1) > 2.6 { clothAt = t; sound.play("cloth") }
        if table.ph == .play, me.dead == 0, test == nil, ammo > 0, t - seenAt > 8000, t - hintAt > 14000 { hintAt = t; show(maybe != nil ? "Hold on their light until the circle turns red." : "Turn until you see their flash.", 3) }
        if link?.host == true { referee() }
    }

    // ---- the match
    private func newRound() {
        me = Player(); me.name = name; me.rd = table.rd; round = table.rd
        radar.reset(players: max(2, table.seats.filter { $0 }.count)); flashFrom = [:]; met = []; late = []; lens.crack(0); adrenaline = 0; ammo = Game.bullets; taken = [0, 0, 0, 0]; fed = [:]; reloadSky = nil; lifeSky = nil
        seenLife = table.pickN; seenAt = clockMs() + 4000; hintAt = seenAt; waiting = false; sound.muffle(16000)
        test = table.rules.range ? Accuracy { [weak self] s in self?.show(s, 0) } : nil
        flash(); publish()
    }
    private func heard(_ s: Int, _ p: Player) {
        let was = others[s]; others[s] = p
        if p.dead > 0 && was?.dead == 0 || p.rd != was?.rd { radar.gone(s); flashFrom[s] = nil }
        if table.ph == .play, p.rd == table.rd, me.rd == table.rd { felt(s, p) }
        if link?.host == true { referee() }
    }
    /// What another player's news means for you.
    private func felt(_ s: Int, _ p: Player) {
        let n = p.dmg[slot]
        for _ in taken[s]..<max(taken[s], n) where me.dead == 0 && time > me.prot && !table.rules.range { hurt(s) }
        taken[s] = max(taken[s], n)
        if let had = fed["s\(s)"], p.shot > had { let c = circles.first { $0.light.who == s }; sound.play("far", 1, side: Float(c.map { max(-0.8, min(0.8, $0.light.x / 360 * 0.8)) } ?? 0)) }      // you hear them fire
        fed["s\(s)"] = p.shot
        if let had = fed["n\(s)"], p.near[slot] > had, me.dead == 0 { sound.play("whiz", 1, after: 0.03, side: .random(in: 0.5...0.9) * (Bool.random() ? 1 : -1)); haptics.play(.near); field?.kick(.near); rush(0.14) }
        fed["n\(s)"] = p.near[slot]
        if p.kod[slot] > fed["k\(s)"] ?? 0 { sound.play("knockout"); sound.play("kick", 1, after: 0.06); sound.play("kick", 0.8, after: 0.3); haptics.play(.knockout); field?.mark(s, true); show(theyAre(s, "They’re out", "is out")) }
        fed["k\(s)"] = p.kod[slot]
    }
    private func onTable(_ t: Table) {
        let before = table; if t != table { table = t }
        if (t.ph == .count || t.ph == .play), me.rd != t.rd { newRound() }
        if t.ph == .play {
            if before.ph != .play {
                big = ""; sound.play("tick", 1.4); haptics.play(.tick)
                if let test { test.ask() } else { show("Find their flash. A red circle means it’s them.", 3.5) }
                for (s, p) in others where p.rd == t.rd { felt(s, p) }
            }
            if t.pickN > seenLife, t.pickWho < 0, me.dead == 0, let d = radar.direction(up: 12, away: Game.lifeAway) { seenLife = t.pickN; lifeSky = Sky(dir: d, born: clockMs()); show("Life! First to shoot it gets it.") }
            if t.pickWho >= 0, fed["pick"] != t.pickN { fed["pick"] = t.pickN; lifeSky = nil; if t.pickWho == slot { if me.dead == 0 { gain() } } else { show(theyAre(t.pickWho, "They got the life", "got the life")) } }
        }
        if t.ph == .lobby, before.ph != .lobby { torch.stop(); link?.clearChanges(); me = Player(); me.name = name; big = ""; ammo = Game.bullets; reloadSky = nil; lifeSky = nil; lens.crack(0); sound.muffle(16000); publish() }
        if t.ph == .end, before.ph != .end {
            torch.stop(); link?.clearChanges(); me.dead = 0; reloadSky = nil; lifeSky = nil; big = ""; say = ""; sound.muffle(16000); sound.play(t.win == slot ? "pickup" : "down"); haptics.play(t.win == slot ? .knockout : .hurt)
        }
    }
    func again() { waiting = true; me.again = table.rd; publish() }

    // ---- host only: the referee
    func begin() {
        guard link?.host == true, others.count >= 1 else { return }
        var t = table; t.ph = .count; t.rd += 1; t.at = time + 3600; t.win = -1; t.pickN = 0; t.pickWho = -1; t.ko = [0, 0, 0, 0]; t.note = ""; t.rules = rules; t.seats = (0..<4).map { $0 == 0 || others[$0] != nil }
        kod = .init(repeating: 0, count: 16); nextLife = 0; claimAt = 0
        decide(t)
    }
    private var deciding = false
    private func decide(_ t: Table) { guard t != table else { return }; deciding = true; link?.share(t); onTable(t); deciding = false }
    private func referee() {
        guard link?.host == true, !deciding, screen == .game else { return }
        var t = table; let now = time
        var all = others; all[0] = me
        let ids = all.keys.filter { all[$0]!.rd == t.rd }
        t.seats = (0..<4).map { all[$0] != nil }
        if t.ph == .count, now >= t.at { t.ph = .play }
        if t.ph == .play {
            for v in ids { for a in 0..<4 { let d = all[v]!.kod[a] - kod[v * 4 + a]; if d > 0 { kod[v * 4 + a] += d; t.ko[a] += d } } }
            if !t.rules.range {
                if t.pickN == 0 || t.pickWho >= 0 || now > lifeEnd {
                    if nextLife == 0 { nextLife = now + .random(in: Game.lifeEvery) }
                    if now > nextLife { nextLife = 0; t.pickN += 1; t.pickWho = -1; lifeEnd = now + Game.lifeStays + 1500; claimAt = 0 }
                } else {                                      // everyone's reaction time counts, not how fast their connection is
                    let claims = ids.filter { all[$0]!.claimN == t.pickN }
                    if !claims.isEmpty { if claimAt == 0 { claimAt = now }; if now - claimAt > 400 || claims.count == ids.count { t.pickWho = claims.min { all[$0]!.claimMs < all[$1]!.claimMs }! } }
                }
            }
            if let w = (0..<4).filter({ all[$0] != nil }).max(by: { t.ko[$0] < t.ko[$1] }), t.ko[w] >= Game.kos { t.ph = .end; t.win = w }
        }
        if t.ph != .lobby, others.isEmpty { t.ph = .lobby; t.note = "Everyone else left." }
        decide(t)
        if t.ph == .end, all.values.allSatisfy({ $0.again == t.rd }) { begin() }
    }

    // ---- the result
    var rows: [Row] {
        var all = others; all[slot] = me
        let titles = table.rules.titles ? Game.titles(all) : [:]
        return all.keys.sorted { (table.ko[$0], -$0) > (table.ko[$1], -$1) }.map { Row(id: $0, name: $0 == slot ? "You" : nameOf($0), title: titles[$0] ?? "", ko: table.ko[$0], shot: all[$0]!.shot, hit: all[$0]!.hit) }
    }
    /// Each title goes to whoever did it most. Worked out the same way on every phone.
    static func titles(_ all: [Int: Player]) -> [Int: String] {
        let list: [(String, (Player) -> Double)] = [
            ("the Human Cocktail Shaker", { $0.shake > 9 ? Double($0.shake) / 8 : 0 }), ("Thief of Life", { $0.pick > 1 ? Double($0.pick) * 2 : 0 }), ("Dry Trigger Finger", { $0.dry > 3 ? Double($0.dry) / 2 : 0 }),
            ("Enemy of Lamps", { $0.shot > 9 && Double($0.hit) / Double($0.shot) < 0.3 ? 3 : 0 }), ("Sniper, Allegedly", { $0.shot > 5 && Double($0.hit) / Double($0.shot) > 0.7 ? 3 : 0 }), ("Ceiling Inspector", { $0.rel > 2 ? Double($0.rel) * 0.7 : 0 }), ("Walking Bullseye", { $0.got > 7 ? Double($0.got) / 4 : 0 })]
        let seats = all.keys.sorted()
        var got: [(v: Double, name: String, who: Int, n: Int)] = []
        for (name, f) in list { for s in seats { let v = f(all[s]!); if v > 0 { got.append((v, name, s, got.count)) } } }
        var out: [Int: String] = [:], used = Set<String>()
        for g in got.sorted(by: { ($0.v, -$0.n) > ($1.v, -$1.n) }) where out[g.who] == nil && !used.contains(g.name) { out[g.who] = g.name; used.insert(g.name) }
        var spare = ["Mostly Harmless", "Innocent Bystander", "Just Here for the Flash", "Pacifist"]
        for s in seats where out[s] == nil { out[s] = spare.removeFirst() }
        return out
    }
    var winner: String { table.win == slot ? "You win" : theyAre(max(0, table.win), "They win", "wins") }
    /// Median time from their flash being in view to a circle on it, measured on this phone in this match.
    var speed: String? { guard !quick.isEmpty else { return nil }; let s = quick.sorted(); return String(format: "Circle after %.2f s, middle of %d", s[s.count / 2] / 1000, s.count) }

    /// A text file with every shot and everything the recogniser was given. No pictures and no names.
    func log() -> URL? {
        let c = radar.count, info = UIDevice.current
        struct Head: Codable { var app = 1, build = Game.build, phone = "", ios = "", players = 0, slot = 0, frames = 0, quick: [Double] = [], torch: [Double] = [], clock: [Double] = [], delay: [Double] = [], shots: [Shot] = [] }
        var model = utsname(); uname(&model)
        let phone = withUnsafeBytes(of: &model.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let head = Head(phone: phone, ios: info.systemVersion, players: seats.count, slot: slot, frames: c.frames, quick: quick.map { $0.rounded() }, torch: torch.took.map { ($0 * 10).rounded() / 10 }, clock: link?.clock ?? [], delay: radar.ownDelay.map { [$0.off, $0.on] } ?? [], shots: shots)
        guard let d = try? JSONEncoder().encode(head) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("wink-duel-log.txt")
        do { try (String(decoding: d, as: UTF8.self) + "\n" + radar.recording()).write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
    }
}

/// The accuracy test: tells you what to do for each shot, so hits and misses can be counted.
final class Accuracy {
    private let plan = [2, 5, 10].map { m in (m, (Array(repeating: true, count: 20) + Array(repeating: false, count: 20)).shuffled()) }
    private var d = 0, i = 0, hold = true, since = 0.0, done: [(m: Int, aim: Bool, hit: Bool)] = []
    private let say: (String) -> Void
    init(_ say: @escaping (String) -> Void) { self.say = say }
    func ask() {
        if d > 2 { return say(plan.map { m, _ in let a = done.filter { $0.m == m && $0.aim }, b = done.filter { $0.m == m && !$0.aim }; return "\(m) m: \(a.filter(\.hit).count)/\(a.count) hits, \(b.filter(\.hit).count)/\(b.count) false" }.joined(separator: "\n") + "\nTest done.") }
        say(hold ? "Stand \(plan[d].0) metres apart, then tap" : "\(plan[d].0) m, shot \(i + 1) of 40: \(plan[d].1[i] ? "HIT them" : "MISS, aim beside them")")
    }
    func ready() -> Bool { if d > 2 { return false }; if hold { hold = false; since = clockMs(); ask(); return false }; return clockMs() - since > 400 }
    func shot(_ hit: Bool, _ e: inout Game.Shot) {
        guard d <= 2 else { return }
        let aim = plan[d].1[i]; e.metres = plan[d].0; e.asked = aim ? "hit" : "miss"; done.append((plan[d].0, aim, hit)); i += 1
        if i >= 40 { i = 0; d += 1; hold = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.ask() }
    }
}
