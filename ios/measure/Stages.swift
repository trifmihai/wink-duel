
// ---- added by measure/patch.py: every state of the app, with invented names
extension Game {
    func stageReset() {
        link = nil; screen = .home; message = ""; busy = false; refused = false; name = "ROWAN"; table = Table(); me = Player(); others = [:]; slot = 0; say = ""; big = ""; tag = nil; practice = false; waiting = false; shaken = 0; left = -1; saved = nil
        lab = [:]; quiet = false; away = false; falling = false; mayEnd = 0; silent = []; held = false; ready = true; cat = false; skyCat = false; sign = nil; low45 = false; whiteWord = "FLASHBANG"; waitsUp = false; blind = false; hidden = false; over = ""
        circles = []; reloadSky = nil; lifeSky = nil; bangSky = nil; target = nil; quick = []; there = 0; lost = 0; losses = 0; beast = nil; spots = []; called = [:]; ammo = 20; if !picks.isEmpty { normalSounds() }
    }
    private func seat(_ names: [String], host: Bool = true, _ ph: Table.Phase) {
        let l = Link(host: host); link = l; screen = .game; slot = host ? 0 : 1
        var all = [0, 1, 2, 3].map { $0 <= names.count }; if names.isEmpty { all = [true, false, false, false] }
        var t = Table(); t.ph = ph; t.rd = 1; t.seats = all; t.rules = Rules(lab: Lab.shared(lab)); table = t
        me.name = name; me.rd = 1; others = [:]
        for (i, s) in [0, 1, 2, 3].filter({ $0 != slot }).prefix(names.count).enumerated() { var p = Player(); p.name = names[i]; p.rd = 1; others[s] = p }
    }
    /// A two-player match under way, first to 3.
    private func match(_ names: [String] = ["Juniper"], _ picks: [Opt: Int] = [:], host: Bool = true) { lab = Lab.picks(picks); seat(names, host: host, .play); ammo = full; me.rd = 1 }
    private func ring(_ x: Double = 0, _ y: Double = 0, who: Int = 1, state: Int = 2, k: Double = 1) { let r = aimRadius(Double(UIScreen.main.bounds.width), Double(UIScreen.main.bounds.height)) * k; circles.append(Circle(light: Radar.Light(x: 0, y: 0, r: 12, who: who, state: state, born: 1, seen: 1), at: CGPoint(x: x, y: y), r: r)) }
    private func sky(_ x: Double, _ y: Double, _ age: Double = 0) -> Sky { Sky(dir: [0, 0, 1], born: clockMs() - age, at: CGPoint(x: x, y: y)) }
    private func result(_ names: [String], _ stats: [[Int]], _ win: Int, _ titles: [String], host: Bool = true, _ picks: [Opt: Int] = [:]) { lab = Lab.picks(picks); seat(names, host: host, .end); table.stats = stats; table.win = win; table.titles = titles; quick = [340, 420, 610]; there = 9000; lost = 400; losses = 2; saved = URL(fileURLWithPath: "/tmp/log.txt") }
    private var titles2: [String] { ["Sniper, Allegedly", "the Human Cocktail Shaker"] }

    var stages: [Pose] {
        var a: [Pose] = []
        func add(_ n: String, _ f: @escaping () -> Void) { a.append(Pose(name: n, set: f)) }
        let long = ["Maximilian", "Seraphinas", "Bartholome"], four = ["Juniper", "Wren", "Sol"]
        // the menu
        add("home-first") { self.name = "" }
        add("home") {}
        add("home-longest") { self.name = "MAXIMILIAN"; self.lab = Lab.picks([.hits: 1, .bullets: 0, .rate: 2]); self.saved = URL(fileURLWithPath: "/tmp/log.txt") }
        add("home-pressed") { Booth.pressed = true }
        add("home-starting") { self.busy = true; self.message = "Starting the camera…" }
        add("home-no-permission") { self.refused = true; self.message = "The camera is off for this app. Allow it in iPhone Settings, Apps, Wink Duel." }
        add("home-no-camera") { self.message = "No camera found." }
        add("home-no-duel") { self.message = "This phone couldn't open a duel. Turn Wi-Fi on and try again." }
        add("home-versions") { self.message = "The other phone has a different version of Wink Duel. Install the same one on both." }
        add("home-full") { self.message = "That duel already has 4 players." }
        add("home-ended") { self.message = "The host ended the duel." }
        add("home-safety") { Booth.tab = 1 }
        add("home-picture") { Booth.bare = true }
        add("seek-looking") { self.screen = .seek }
        add("seek-found") { self.screen = .seek; Booth.found(["Juniper", "Maximilian", ""]) }
        add("seek-connecting") { self.screen = .seek; Booth.found(["Juniper"]); self.busy = true; self.message = "Connecting…" }
        add("seek-blocked") { self.screen = .seek; Booth.finder.blocked = true }
        // the lobby
        add("lobby-waiting") { self.seat([], .lobby) }
        add("lobby-hidden") { self.seat([], .lobby); self.hidden = true }
        add("lobby-left") { self.seat([], .lobby); self.table.note = "Everyone else left." }
        add("lobby-two") { self.seat(["Juniper"], .lobby) }
        add("lobby-two-noname") { self.seat([""], .lobby) }
        add("lobby-three") { self.seat(["Juniper", "Wren"], .lobby) }
        add("lobby-four") { self.seat(long, .lobby) }
        add("lobby-guest") { self.seat(["Juniper"], host: false, .lobby) }
        add("lobby-time-monster-changed") { self.lab = Lab.picks([.end: 4, .monster: 1, .hits: 1, .bullets: 0, .rate: 2, .secret: 1]); self.seat(["Juniper"], .lobby) }
        add("lobby-battery") { self.seat(["Juniper"], .lobby); Booth.battery = 18 }
        add("lobby-unheard") { self.seat(["Juniper"], .lobby); self.silent = [1] }
        add("lobby-unheard-wifi") { self.seat(["Juniper", "Wren"], .lobby); self.silent = [1, 2]; self.link?.hadWifi = true; self.link?.wifi = false }
        add("lobby-pressed") { self.seat(["Juniper"], .lobby); Booth.pressed = true }
        // the count
        add("count-spread") { self.match([ "Juniper"], [.start: 1]); self.table.ph = .count; self.say = "Spread out. It starts in 10 seconds." }
        for n in ["3", "2", "1"] { add("count-\(n)") { self.match(); self.table.ph = .count; self.big = n } }
        // the match
        add("match-picture") { self.match(); Booth.bare = true }
        add("match-begin") { self.match(); self.say = "Find their flash. Red circle: that’s them." }
        add("match") { self.match(); self.table.ko = [1, 0, 0, 0]; self.ring(0, -10); self.ammo = 14; self.me.life = 75; self.others[1]?.life = 50 }
        add("match-noname") { self.match([""]); self.ring(60, -120) }
        add("match-off-aim") { self.match(); self.ring(90, -140) }
        add("match-unproven") { self.match(); self.ring(90, -140, state: 1) }
        add("match-protected") { self.match(); self.ring(0, -10); self.others[1]?.prot = 1e15; self.say = "Juniper just got up. Wait." }
        add("match-hit") { self.match(); self.ring(0, -10); self.ammo = 13; self.others[1]?.life = 75; Booth.strike = true; Booth.mark = 1 }
        add("match-knockout") { self.match(); self.table.ko = [2, 0, 0, 0]; Booth.mark = 2; self.say = "Juniper is out." }
        add("match-miss") { self.match(); Booth.miss = true; self.ring(110, -60) }
        add("match-three") { self.match(["Juniper", "Wren"]); self.table.ko = [1, 2, 0, 0]; self.ring(-80, -100); self.ring(90, 60, who: 2) }
        add("match-four-longest") { self.match(long); self.table.ko = [2, 1, 0, 1]; self.ring(-100, -160); self.ring(90, -60, who: 2); self.ring(-20, 130, who: 3) }
        add("match-guest") { self.match(["Juniper"], host: false); self.table.ko = [1, 0, 0, 0]; self.ring(60, -120, who: 0) }
        add("match-time") { self.match(["Juniper"], [.end: 4]); self.left = 83; self.table.ko = [3, 2, 0, 0]; self.ring(0, -10) }
        add("match-time-four") { self.match(four, [.end: 4]); self.left = 83; self.table.ko = [3, 2, 12, 1] }
        add("match-time-last-ten") { self.match(["Juniper"], [.end: 4]); self.left = 8 }
        add("match-time-up") { self.match(["Juniper"], [.end: 4]); self.left = 0; self.say = "Time’s up." }
        add("match-hurt") { self.match(); self.me.life = 75; Booth.hurt = 1; self.tag = Tag(text: "-25 life, Juniper", good: false) }
        add("match-low") { self.match(); self.me.life = 25; self.ring(60, -120) }
        add("match-tag-good") { self.match(); self.tag = Tag(text: "+25 life", good: true) }
        add("match-tag-with-button") { self.match(); self.held = true; self.tag = Tag(text: "Flashbang is yours", good: true); self.say = "Yours. Press the lightning."; self.ready = false }
        add("match-half-empty") { self.match(); self.ammo = 10; self.reloadSky = Sky(dir: [0, 0, 1], born: 0, at: CGPoint(x: 0, y: -260), spoken: false) }
        add("match-empty") { self.match(); self.ammo = 0; self.say = "Empty. Raise your phone."; self.reloadSky = Sky(dir: [0, 0, 1], born: 0, at: nil, side: CGPoint(x: 0, y: -1)) }
        add("match-reload") { self.match(); self.ammo = 0; self.say = "Empty. Raise your phone."; self.reloadSky = self.sky(0, -20) }
        add("match-reload-floor") { self.match(["Juniper"], [.reload: 1]); self.ammo = 0; self.say = "Empty. Point your phone at the floor for a moment." }
        add("match-reload-self") { self.match(["Juniper"], [.reload: 2]); self.ammo = 0; self.say = "Reloading…" }
        add("match-endless") { self.match(["Juniper"], [.bullets: 3]) }
        add("match-six-bullets") { self.match(["Juniper"], [.bullets: 0, .end: 2]); self.ammo = 4; self.table.ko = [4, 3, 0, 0] }
        add("match-first-to-one") { self.match(["Juniper"], [.bullets: 1, .end: 0]) }
        add("match-life") { self.match(); self.me.life = 50; self.lifeSky = self.sky(70, -120, 3000); self.say = "Life! Shoot it first." }
        add("match-life-arrow") { self.match(); self.lifeSky = Sky(dir: [0, 0, 1], born: clockMs(), at: nil, side: CGPoint(x: 1, y: 0.2)); self.say = "Life! Shoot it before they do." }
        add("match-flashbang-circle") { self.match(); self.bangSky = self.sky(-60, -120, 4000); self.say = "Flashbang! Shoot it." }
        add("match-flashbang-arrow") { self.match(); self.bangSky = Sky(dir: [0, 0, 1], born: clockMs(), at: nil, side: CGPoint(x: -1, y: -0.4)); self.say = "Flashbang! Shoot it." }
        add("match-flashbang-held") { self.match(); self.held = true; self.ring(60, -120) }
        add("match-flashbang-used") { self.match(); self.tag = Tag(text: "Flashbang", good: true); self.say = "They’re blind. Go!" }
        add("match-white") { self.match(); self.blind = true; self.say = "Juniper set off a flashbang" }
        add("match-white-phone-up") { self.match(["Juniper"], [.clear: 1]); self.blind = true; self.waitsUp = true; self.say = "Juniper set off a flashbang" }
        add("match-copycat-circle") { self.match(["Juniper"], [.cat: 1]); self.skyCat = true; self.bangSky = self.sky(-60, -120, 4000); self.say = "Copycat! Shoot it." }
        add("match-copycat-arrow") { self.match(["Juniper"], [.cat: 1]); self.skyCat = true; self.bangSky = Sky(dir: [0, 0, 1], born: clockMs(), at: nil, side: CGPoint(x: 0.3, y: 1)); self.say = "Copycat! Shoot it." }
        add("match-copycat-held-up") { self.match(["Juniper"], [.cat: 1]); self.held = true; self.cat = true }
        add("match-copycat-held-down") { self.match(["Juniper"], [.cat: 1]); self.held = true; self.cat = true; self.low45 = true }
        add("match-copycat-fizz-up") { self.match(["Juniper"], [.cat: 1]); self.sign = Sign(end: 1e15); self.tag = Tag(text: "Copycat", good: true) }
        add("match-copycat-fizz-down") { self.match(["Juniper"], [.cat: 1]); self.sign = Sign(end: 1e15); self.low45 = true; Booth.left = 0.25 }
        add("match-copycat-decided") { self.match(["Juniper"], [.cat: 1]); self.sign = Sign(end: 0, low: false); self.say = "They’re blind. Go!" }
        add("match-copycat-same") { self.match(["Juniper"], [.cat: 1]); self.me.life = 50; self.sign = Sign(end: 0, low: true); self.tag = Tag(text: "-50 life", good: false); self.say = "Same as them." }
        add("match-copycat-white") { self.match(["Juniper"], [.cat: 1]); self.blind = true; self.whiteWord = "COPYCAT"; self.say = "Same as them." }
        add("match-out") { self.match(); self.table.ko = [1, 1, 0, 0]; self.me.dead = 1e15; self.me.life = 0; self.big = "8"; self.say = "Juniper knocked you out. Shake to get up faster." }
        add("match-out-shaking") { self.match(); self.table.ko = [1, 1, 0, 0]; self.me.dead = 1e15; self.me.life = 0; self.big = "4"; self.shaken = 0.55; self.say = "Juniper knocked you out. Shake to get up faster." }
        add("match-out-fastest") { self.match(); self.me.dead = 1e15; self.me.life = 0; self.big = "1"; self.shaken = 1; self.say = "Juniper knocked you out. Shake to get up faster." }
        add("match-out-tap") { self.match(["Juniper"], [.up: 1]); self.me.dead = 1e15; self.me.life = 0; self.big = "7"; self.say = "Juniper knocked you out. Tap to get up faster." }
        add("match-out-both") { self.match(["Juniper"], [.up: 2]); self.me.dead = 1e15; self.me.life = 0; self.big = "12"; self.say = "Juniper knocked you out. Shake or tap to get up faster." }
        add("match-out-wait") { self.match(["Juniper"], [.up: 3]); self.me.dead = 1e15; self.me.life = 0; self.big = "7"; self.say = "Juniper knocked you out." }
        add("match-out-dark-red") { self.match(["Juniper"], [.dead: 1]); self.me.dead = 1e15; self.me.life = 0; self.big = "7"; self.say = "Juniper knocked you out. Shake to get up faster." }
        add("match-out-time") { self.match(["Juniper"], [.end: 4]); self.left = 41; self.me.dead = 1e15; self.me.life = 0; self.big = "7"; self.say = "Juniper knocked you out. Shake to get up faster." }
        add("match-safe") { self.match(); self.me.prot = 1e15; self.say = "You’re up. Safe for 2 seconds." }
        add("match-reconnecting") { self.match(); self.quiet = true }
        add("match-host-away") { self.match(["Juniper"], host: false); self.quiet = true; self.away = true }
        add("match-wifi-off") { self.match(); self.quiet = true; self.link?.hadWifi = true; self.link?.wifi = false }
        add("match-player-reconnecting") { self.match(four); self.silent = [2] }
        add("match-player-no-flash") { self.match(four); self.others[1]?.trouble = 1; self.others[3]?.trouble = 2; self.say = "Juniper’s flash is off. They can’t fire until it works." }
        add("match-own-flash-off") { self.match(); self.me.trouble = 1; self.say = "Your flash doesn’t light up. The phone may be too hot. You can’t fire until it works again." }
        add("match-headphones") { self.match(); self.tag = Tag(text: "Sound: headphones", good: true) }
        add("match-large-text") { self.match(["Juniper"], [.text: 1, .end: 4]); self.left = 83; self.me.life = 25; self.held = true; self.tag = Tag(text: "-25 life, Juniper", good: false); self.say = "Life! Shoot it before they do." }
        let looks: [(String, [Opt: Int])] = [("thin", [.ring: 1]), ("corners", [.ring: 2]), ("big-dot", [.dot: 1]), ("cross", [.dot: 2]), ("no-dot", [.dot: 3]), ("early-same", [.early: 1]), ("secret", [.secret: 1]), ("small", [.size: 0]), ("large", [.size: 2]), ("largest", [.size: 3]), ("view-light", [.view: 1]), ("view-clear", [.view: 2])]
        for (n, p) in looks { add("match-look-\(n)") { self.match(["Juniper"], p); self.ring(0, -10) } }
        add("match-look-corners-unproven") { self.match(["Juniper"], [.ring: 2]); self.ring(90, -140, state: 1) }
        add("match-what-the-game-sees") { self.match(["Juniper"], [.eyes: 1]); self.ring(0, -10); self.spots = [CGRect(x: -7, y: -17, width: 14, height: 14), CGRect(x: 93, y: -207, width: 14, height: 14)] }
        add("match-accuracy-test") { self.match(["Juniper"], [.range: 1]); self.say = "Stand 2 metres apart, then tap" }
        let beasts: [(String, Fright, String, Double, Double, Bool)] = [("screams", .screamer, "figure", 0.2, 0.3, false), ("face", .screamer, "face", 0.62, 0.3, false), ("still", .still, "still", 0.2, 0.3, false), ("flash", .flash, "far", 0.19, 0.3, false), ("crawls", .crawler, "crawl", 0.125, 0.9, false), ("behind", .behind, "peek", 0.21, 0.65, true)]
        for (n, k, p, h, w, f) in beasts {
            add("match-monster-\(n)") { self.match(["Juniper"], [.monster: 1]); var b = Beast(k, clockMs(), sure: true); let H = Double(UIScreen.main.bounds.height), W = Double(UIScreen.main.bounds.width); b.picture = p; b.half = H * h; b.shown = 1; b.wide = w; b.front = f; b.mirror = false; if f { b.at = CGPoint(x: W / 2 - H * 0.21 * 640 / 896, y: H * 0.02) }; self.beast = b }
        }
        add("match-last-fall-lost") { self.match(["Juniper"], [.fall: 1]); self.table.win = 1; self.table.ko = [1, 3, 0, 0]; self.falling = true; self.me.dead = 1e15; self.me.life = 0 }
        add("match-last-fall-won") { self.match(["Juniper"], [.fall: 1]); self.table.win = 0; self.table.ko = [3, 1, 0, 0]; self.falling = true }
        add("match-leave") { self.match(); Booth.asking = true }
        add("match-leave-guest") { self.match(["Juniper"], host: false); Booth.asking = true }
        // alone
        add("practice") { self.lab = [:]; self.screen = .game; self.practice = true; self.others[1] = Player(); self.target = Target(real: true, at: CGPoint(x: 0, y: -10), lit: true); self.ring(0, -10); self.say = "Shoot the flashing target. Follow the arrow when you can’t see it." }
        add("practice-arrow") { self.screen = .game; self.practice = true; self.others[1] = Player(); self.target = Target(real: true, at: nil, side: CGPoint(x: 1, y: -0.3)) }
        // the result
        add("result-won") { self.result(["Juniper"], [[3, 14, 9], [1, 6, 11]], 0, self.titles2) }
        add("result-lost") { self.result(["Juniper"], [[1, 6, 11], [3, 14, 9]], 1, self.titles2) }
        add("result-lost-noname") { self.result([""], [[1, 6, 11], [3, 14, 9]], 1, self.titles2) }
        add("result-draw") { self.result(["Juniper"], [[2, 8, 9], [2, 8, 9]], -1, self.titles2, [.end: 4]) }
        add("result-four-longest") { self.result(long, [[2, 11, 9], [3, 14, 9], [0, 3, 21], [12, 60, 80]], 3, ["Sniper, Allegedly", "the Human Cocktail Shaker", "Just Here for the Flash", "Dry Trigger Finger"], [.end: 4]) }
        add("result-guest") { self.result(["Juniper"], [[1, 6, 11], [3, 14, 9]], 1, self.titles2, host: false) }
        add("result-no-titles") { self.result(["Juniper"], [[3, 14, 9], [1, 6, 11]], 0, []); self.quick = []; self.there = 0; self.saved = nil }
        add("result-waiting") { self.result(["Juniper"], [[3, 14, 9], [1, 6, 11]], 0, self.titles2); self.waiting = true }
        add("result-start-without") { self.result(["Juniper", "Wren"], [[3, 14, 9], [1, 6, 11], [0, 2, 8]], 0, self.titles2 + ["Pacifist"]); self.waiting = true; self.others[1]?.again = 1; Booth.patient = true }
        add("result-one-more") { self.result(["Juniper"], [[3, 14, 9], [1, 6, 11]], 0, self.titles2, [.more: 1]); self.others[1]?.again = 1 }
        add("result-one-more-three") { self.result(long, [[2, 11, 9], [3, 14, 9], [0, 3, 21], [1, 6, 8]], 1, [], [.more: 1]); self.others[1]?.again = 1; self.others[2]?.again = 1; self.others[3]?.again = 1 }
        add("result-unheard") { self.result(["Juniper"], [[3, 14, 9], [1, 6, 11]], 0, self.titles2); self.silent = [1]; self.waiting = true; Booth.patient = true }
        add("result-quiet") { self.result(["Juniper"], [[1, 6, 11], [3, 14, 9]], 1, self.titles2, host: false); self.quiet = true }
        add("result-host-away") { self.result(["Juniper"], [[1, 6, 11], [3, 14, 9]], 1, self.titles2, host: false); self.quiet = true; self.away = true }
        add("result-host-ended") { self.result(["Juniper"], [[1, 6, 11], [3, 14, 9]], 1, self.titles2, host: false); self.over = "The host ended the duel." }
        add("result-everyone-left") { self.result([], [[3, 14, 9], [1, 6, 11]], 0, self.titles2) }
        add("result-end-duel") { self.result(["Juniper"], [[3, 14, 9], [1, 6, 11]], 0, self.titles2); self.others[1]?.again = 1; Booth.asking = true }
        // the Lab, its four pages
        func page(_ n: String, _ g: Opt.Group, _ f: @escaping () -> Void = {}) { a.append(Pose(name: "lab-" + n, wait: 0.9) { Booth.group = g; f() }) }
        page("match", .match); page("seeing", .seeing); page("feel", .feel); page("new", .new)
        page("match-changed", .match) { self.lab = Lab.picks([.end: 2, .hits: 1, .out: 0]); Lab.add(Lab.Match(at: Date(timeIntervalSince1970: 1767268800), changes: Lab.words(self.lab), shots: 41, hits: 14, circle: 420, result: "You win")); Lab.add(Lab.Match(at: Date(timeIntervalSince1970: 1767265200), shots: 27, hits: 6, result: "Juniper wins")) }
        page("match-guest", .match) { self.seat(["Juniper"], host: false, .lobby) }
        page("match-playing", .match) { self.match() }
        page("new-guest", .new) { self.seat(["Juniper"], host: false, .lobby) }
        page("one-more", .match) { self.result(["Juniper"], [[3, 14, 9], [1, 6, 11]], 0, self.titles2, [.more: 1]); self.others[1]?.again = 1 }
        for o in Opt.allCases { for v in o.info.names.indices where v != o.normal { page("try-\(o.rawValue)-\(v)", o.group) { self.lab[o.rawValue] = v; Booth.tried = Try(o: o, was: o.normal, now: v) } } }
        for p in Sounds.Part.allCases { a.append(Pose(name: "sounds-\(p.rawValue.lowercased())", wait: 0.9) { Booth.sounds = true; Booth.part = p }) }
        a.append(Pose(name: "sounds-changed", wait: 0.9) { Booth.sounds = true; if let c = Sounds.choices["shot"], c.count > 1 { self.pick("shot", c[1].id) } })
        return a
    }
}
