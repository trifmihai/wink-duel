import SwiftUI
import UIKit

/// The match. The numbers below are the normal game, Lab.swift has everything that can be switched. Everything here runs on the main queue.
final class Game: ObservableObject {
    // ---- rules
    static let bullets = 20, lifeGain = 25
    static let out = 8000.0, shakeCut = 250.0, tapCut = 150.0, safe = 2000.0
    static let aim = Double(BC_AIM)                                  // radius of the circle around a player who isn't close / short side of the picture
    static let sky = 2.1                                              // the reload and life circles are this much larger
    static let skyUp = 40.0, lifeAway = 45.0, lifeUp = 12.0, bangUp = 20.0         // degrees above the horizon, and how far you have to turn
    static let bangStays = 12000.0, bangFirst = 3500.0...8000.0, bangEvery = 45000.0...70000.0, bangRest = 10000.0
    static let here = 3.0, beyond = 7.0, catFloor = 25               // metres: up to there someone is in your room, from there on far away
    static let catFirst = 10000.0...20000.0, fuse = 1500.0, fair = 700.0, hang = -0.707, patience = 5000.0          // the Lab's ideas: when the first Copycat comes, how long it fizzes, the shortest warning that still counts, the phone 45 degrees below level, and how much longer than usual a white can wait for the phone to come up
    static let lifeStays = 9000.0, lifeEvery = 20000.0...34000.0, lifeOften = 9000.0...15000.0
    static let same = 30.0                                            // ms: fingers that land together are one tap. Two real taps are never that close
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    static let names = ["Host", "Two", "Three", "Four"]

    enum Screen { case home, seek, game }
    struct Tag: Identifiable, Equatable { let id = UUID(), text: String, good: Bool }          // a few words above your life, or above your bullets, for as long as they're new
    struct Row: Identifiable { let id: Int, name: String, title: String, ko: Int, hit: Int }
    @Published var screen = Screen.home
    @Published var message = ""
    @Published var busy = false
    @Published private(set) var refused = false                       // the camera isn't allowed
    @Published var table = Table()
    @Published var me = Player()
    @Published var others: [Int: Player] = [:]
    @Published var slot = 0
    @Published var ammo = Game.bullets
    @Published var say = ""
    @Published var big = ""
    @Published var tag: Tag?
    @Published var ammoTag: Tag?
    @Published var practice = false
    @Published var waiting = false
    @Published var shaken = 0.0                                       // 0 to 1: how much of the shaking that gets you up faster is done
    @Published var left = -1                                          // seconds left in a timed match, -1: no clock
    @Published var saved: URL?                                        // the last match's log
    /// This phone's own choices in the Lab. In a duel, the host's choices count for everything that is shared.
    @Published var lab = Lab.load() { didSet { if lab != oldValue { Lab.save(lab); chosen() } } }
    @Published var quiet = false                                      // nothing heard from the host for 2 seconds
    @Published private(set) var away = false                          // not heard for 25 seconds: this phone still tries to get back in
    @Published private(set) var falling = false                       // the Lab's "Last fall": the 4 seconds after the deciding knockout
    private var mayEnd = 0.0
    /// This knockout may be the deciding one: no ring to shake until the host has said so.
    var hush: Bool { clockMs() < mayEnd }
    private var fallTo = 0.0, fallRd = -1, calledRd = -1
    private(set) var calls = 0                                        // how often this phone was asked "One more?"
    @Published var silent = Set<Int>()                                // host: players who can't be heard at the moment
    @Published private(set) var held = false                          // you have a flashbang, to use whenever you like
    @Published private(set) var ready = false                         // its button listens: not in the first moment, when you are still tapping to fire
    private var heldAt = 0.0
    /// The Lab's idea "Copycat": what you hold is one, and not a flashbang. skyCat: the same for the circle in the room.
    @Published private(set) var cat = false
    private(set) var skyCat = false
    private var catNext = true                                        // which of the two comes next, once you have earned flashbangs
    /// Everyone sees the same small phone while it fizzes: up or down like theirs. low: how it was held at the end, once that is decided.
    struct Sign: Equatable { var end: Double, low: Bool? = nil }
    @Published private(set) var sign: Sign?
    @Published private(set) var low45 = false                         // this phone points at the floor
    /// The word over the white, and whether it waits for the phone to come up.
    @Published private(set) var whiteWord = "FLASHBANG"
    @Published private(set) var waitsUp = false
    @Published var blind = false                                      // a flashbang went off: you see nothing and can't fire
    @Published var hidden = false                                     // other phones can't find this duel
    @Published var over = ""                                          // why nobody can play again: the others are gone
    @Published var name = "" { didSet { UserDefaults.standard.set(name, forKey: "name") } }

    let camera = Camera(), torch = Torch(), radar = Radar(), lens = Lens(), sound = Sound(), haptics = Haptics(), distance = Distance()
    private(set) var link: Link?
    weak var field: Field?
    var playing: Bool { screen == .game && (table.ph == .play || practice) }
    /// Time is up, or someone has 3: nobody can fire any more, and the last hits are being counted.
    var stopped: Bool { table.stop > 0 && time >= table.stop }
    var fighting: Bool { playing && me.dead == 0 && !stopped }
    /// Everything that can keep a tap from firing. The tap, the screen and the automatic check all ask `stop`, so none of them can know a reason that the others don't.
    enum Stop: String, CaseIterable { case empty, loading, raised, blind, hot, out, count, over, slow, test
        /// These stay on the screen for as long as they last. The others show when you tap.
        var stays: Bool { [.empty, .loading, .hot].contains(self) }
    }
    /// Why a tap would fire nothing now. nil: it fires.
    var stop: Stop? {
        if table.ph == .count, !practice { return .count }
        if falling || !playing || stopped { return .over }
        if me.dead > 0 { return .out }
        if blind { return .blind }
        if me.trouble == 1 { return .hot }
        if loading { return .loading }
        if ammo <= 0 { return .empty }
        let t = clockMs()
        if t - loadedAt < 350, aimed(loadedSky, lastR * 1.4), !(circles + glass).contains(where: { $0.d < $0.r * law.reach }) { return .raised }          // the tap that was meant for the reload circle, with the phone still up there
        return t - firedAt < pace - 20 ? .slow : nil
    }
    /// The last tap that fired nothing, and why. The screen answers it at once.
    struct Refusal: Equatable { let stop: Stop, at: Double, n: Int }
    @Published private(set) var refusal: Refusal?
    private(set) var refusals = 0
    private var toLoad: [Double] = []          // for the log: ms from the last bullet until the reload began, each time
    private var stops: [String: Int] = [:]          // stops: how many taps each reason kept from firing, for the match log
    /// How much the screen says about an empty weapon, or one that is loading: 0 the ring around the dot, 1 the arrow as well, 2 words as well. It grows only while you keep tapping.
    /// Whoever empties a magazine is still tapping when the ring turns red, so words before `wordsAfter` would come up in every fight, for nobody.
    private(set) var hint = 0
    private var vain = 0, vainFrom = 0.0
    static let arrowTaps = 2, wordTaps = 5, wordsAfter = 1000.0
    /// In the recordings of build 30 people stood empty for 20 seconds and more, three times without a single tap in between. So the arrow also turns red by itself.
    static let arrowAfter = 6000.0
    private func unhint() { hint = 0; vain = 0; vainFrom = clockMs() }
    private func nudge(_ s: Stop) {
        vain += 1
        let to = vain >= Game.wordTaps && clockMs() - vainFrom >= Game.wordsAfter ? 2 : vain >= Game.arrowTaps ? 1 : 0
        if to > hint { hint = to; stops["\(s.rawValue): \(to == 2 ? "words" : "arrow")", default: 0] += 1 }
    }
    private func refuse(_ s: Stop) {
        refusals += 1; let r = Refusal(stop: s, at: clockMs(), n: refusals); refusal = r; stops[s.rawValue, default: 0] += 1
        forget(r); if s == .empty || s == .loading { nudge(s) }
        switch s {
        case .empty: me.dry += 1; sound.play("empty"); haptics.play(.dry)
        case .loading, .blind, .hot: sound.play("empty", 0.6); haptics.play(.dry, 0.6)
        case .out: haptics.play(.beat, 0.7); if (1...2).contains(pick(.up)) { faster(Game.tapCut) }          // while you're out, a tap is a heartbeat under your finger
        default: haptics.play(.tick, 0.4)
        }
    }
    private func forget(_ r: Refusal) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            #if targetEnvironment(simulator)
            if Rehearsal.waiting { return self.forget(r) }          // a picture of it is being taken
            #endif
            if self.refusal == r { self.refusal = nil }
        }
    }
    /// Whether the phone knows how it is held. Without that, a reload comes by itself.
    private var sensors: Bool {
        #if targetEnvironment(simulator)
        if Rehearsal.level { return true }
        #endif
        return radar.hasMotion
    }
    /// Where the reload circle hangs: straight above you.
    private var overhead: [Double]? {
        #if targetEnvironment(simulator)
        if Rehearsal.level { return [0, 2.5, 1] }          // held level, so the circle is out of sight above
        #endif
        return radar.above(Game.skyUp)
    }
    /// Two knockouts, or knocked out twice: from then on you find flashbangs.
    var armed: Bool { guard fighting, !law.range, let n = law.bangAfter else { return false }; return (practice ? downs : max(table.ko[slot], me.kod.reduce(0, +))) >= n }
    /// One more hit and you're out.
    var low: Bool { me.life <= (classes ? others.keys.map(harm).max() ?? 0 : law.damage) && me.life < fullLife(slot) && me.dead == 0 }

    // ---- classes, see Classes.swift
    /// The class you picked. It counts from the next match on, in practice at once.
    @Published private(set) var kind = min(Kind.all.count - 1, max(0, UserDefaults.standard.integer(forKey: "kind")))
    /// Everyone this phone's player ever knocked out in a match against other phones.
    @Published private(set) var kills = UserDefaults.standard.integer(forKey: "kills") { didSet { UserDefaults.standard.set(kills, forKey: "kills") } }
    private var ambush = false, sneaked = false          // ambush: your next shot counts double. sneaked: the newest shot did
    var classes: Bool { law.classes }
    /// The Lab's reload version without a wait. It has its own numbers, see Kind.quick.
    var instant: Bool { pick(.load) == 1 }
    var kinds: [Kind] { instant ? Kind.quick : Kind.all }
    func kindOf(_ s: Int) -> Kind { Kind.of(s == slot ? me.kind : others[s]?.kind ?? 0, instant) }
    /// What one hit by this player takes, and how much life they start with.
    func harm(_ s: Int) -> Int { classes ? kindOf(s).damage : law.damage }
    func fullLife(_ s: Int) -> Int { classes ? kindOf(s).life : 100 }
    /// What the newest shot takes, and how much of its strength the weapon has back by now, 0 to 1.
    @Published private(set) var bite = 0
    var strength: Double { let k = kindOf(slot); return classes && k.cool > 0 ? min(1, k.least + (1 - k.least) * (clockMs() - firedAt) / k.cool) : 1 }
    var pace: Double { law.gap }          // with classes too: every tap fires
    /// What your next bullet takes: more after hiding, or if the last one counts double, and as little as the one before while you fire fast. So the sign for "one more hit" never promises too much.
    var next: Int { (classes && kindOf(slot).cool > 0 && bite > 0 && clockMs() - firedAt < 700 ? bite : harm(slot)) * (ambush ? 2 : 1) * (ammo == 1 && on(.last) && law.bullets > 0 ? 2 : 1) }
    /// The class somebody plays in the next round.
    func wants(_ s: Int) -> Kind { let w = s == slot ? kind + 1 : others[s]?.want ?? 0; return w > 0 ? Kind.of(w - 1, instant) : kindOf(s) }
    /// Your Shield or Hide is on. A shot ends Hide.
    var moving: Bool { classes && me.moveTo > 0 }
    var dark: Bool { moving && kindOf(slot).move == .hide }
    private func moves(_ s: Int, _ m: Kind.Move) -> Bool { guard classes, let o = others[s], Kind.of(o.kind).move == m else { return false }; let left = o.moveTo - time; return left > 0 && left < Kind.wardLasts + 1000 }
    func shielded(_ s: Int) -> Bool { moves(s, .shield) && others[s]!.ward > 0 }
    func hiding(_ s: Int) -> Bool { moves(s, .hide) }
    /// "Sam", or "Sam (Tank)" when everyone plays a class.
    func titled(_ s: Int, _ you: String) -> String { let n = s == slot ? you : nameOf(s); return classes ? "\(n) (\(kindOf(s).name))" : n }
    func choose(_ k: Int) {
        guard opens(Kind.of(k)) else { return }
        kind = Kind.of(k).id; UserDefaults.standard.set(kind, forKey: "kind"); haptics.play(.tick)
        if practice { drop(); me.kind = kind; loadTo = 0; me.life = fullLife(slot) / 2; me.prot = 0; bangSky = nil; bangAt = 0; ammo = full } else if link != nil, table.ph == .lobby { me.kind = kind; publish() } else if link != nil, table.ph == .end { me.want = kind + 1; publish() }
    }
    /// Shield or Hide begins. It ends by itself, see pulse().
    private func move(_ m: Kind.Move) {
        drop(); bangAt = clockMs() + .random(in: Kind.every); rush(0.15)
        me.moveTo = time + (m == .shield ? Kind.wardLasts : Kind.lasts); used(m == .shield ? "shield" : "hide", by: slot)
        if m == .shield {
            me.ward = Kind.ward
            sound.play("ward"); haptics.play(.reload); show("Shield up: \(Kind.ward) extra, for \(Int(Kind.wardLasts / 1000)) seconds.", 2)
        } else {
            // Dark once, and lit again once: the same way as when you are knocked out and get up, so never more than 3 flashes in a second.
            torch.stop(); link?.clearChanges()
            sound.play("cloak"); haptics.play(.reload); show("Hidden. A shot gives you away.", 1.8)
        }
    }
    /// A shot out of the dark: the flash comes back at once, and it counts once. Only whoever waits until the end gets the double one.
    private func reveal() {
        me.moveTo = 0; flash(); if let i = uses.lastIndex(where: { $0.what == "hide" && $0.by == slot }) { tell(i, "fired") }
        sound.play("tick", 1.2); show("They can see you again.", 1.4)
    }
    private func moved() {
        let hid = dark; me.moveTo = 0; me.ward = 0
        guard fighting else { return }
        if hid { ambush = true; flash(); show(Game.double, 2) } else { show("Shield down.", 1.2) }
        sound.play("tick", 1.2); haptics.play(.tick); publish()
    }

    /// The whole screen is red. In "Last fall" it stays red until the result comes, except for the winner.
    var red: Bool { me.dead > 0 && (falling ? table.win != slot : table.ph == .play) }

    // ---- choices
    var law: Rules { Rules(lab: link != nil ? table.rules.lab : lab) }
    func pick(_ o: Opt) -> Int { (o.shared && link != nil ? table.rules.lab : lab)[o.rawValue] ?? o.normal }
    func on(_ o: Opt) -> Bool { pick(o) == 1 }
    var mayChangeRules: Bool { link == nil || (link?.host == true && (table.ph == .lobby || table.ph == .end)) }
    /// How full the weapon gets. Endless: always 1.
    var full: Int { law.bullets == 0 ? 1 : classes ? kindOf(slot).bullets : law.bullets }
    /// How much light the camera lets in at the moment, 1: all.
    var shade: Double { let s = pick(.sun); return s == 1 ? 1 : s == 2 ? Camera.dark : radar.opening }
    /// How bright this phone's flash is. In the dark always the same. In daylight it would drown, so there it is brighter, unless the phone is hot.
    /// Judged only while the flash is off, and changed only when it starts again: its own light must not decide about itself.
    private var power: Float {
        guard pick(.flash) == 1 else { return [0.1, Float(BC_LEVEL), 0.4, 0.9][pick(.flash)] }
        let heat = ProcessInfo.processInfo.thermalState, a = ambient.sorted()
        guard a.count > 2, heat == .nominal || heat == .fair else { return Float(BC_LEVEL) }
        let l = a[a.count / 2]; return l > 25 ? 0.35 : Float(BC_LEVEL)          // in simulation 0.5 was no better, only warmer
    }
    private var ambient: [Double] = []                                // the last measurements of the room's brightness
    /// Passes the choices on to the parts that need them, at once.
    private func chosen() {
        torch.setLevel(power)
        radar.strict(pick(.proof)); camera.sun = pick(.sun); camera.day = pick(.day); radar.save(on(.record)); camera.speed = [30, 60, 120][pick(.speed)]; haptics.level = pick(.touch)
        if practice { ammo = min(max(1, ammo), full); me.life = min(me.life, fullLife(slot)) }
        guard let link, link.host, table.ph == .lobby || table.ph == .end else { return }
        var t = table; t.rules = Rules(lab: Lab.shared(lab)); decide(t)
    }

    // ---- a circle on the screen, measured from its middle
    struct Circle { var light: Radar.Light, at: CGPoint, r: Double; var d: Double { hypot(at.x, at.y) } }
    private var grown: [Int: (k: Double, t: Double)] = [:]              // how much larger than normal each opponent's circle is, and since when
    private(set) var circles: [Circle] = []                          // recognised opponents, and in practice the target. Nothing else ever gets a circle
    private var glass: [Circle] = []                                 // an opponent's reflection, for example in a mirror, or a circle you chose not to see yet. A shot at it is a shot at them
    private var maybe: Circle?                                       // the light nearest your aim that could be an opponent. Never shown
    /// Practice: a flashing target of its own, somewhere in the room.
    struct Target { var h = 0.0, u = 0.0, real = false, born = 0.0, way = 0.0, seen = 0.0, at: CGPoint?, side = CGPoint.zero, lit = false }          // way: how far along its path it is, in seconds at normal speed
    private(set) var target: Target?
    private(set) var spots: [CGRect] = []                             // every bright spot, only for the view that shows what the game sees
    private var targetAt = 0.0, targets = 0, waitedFrom = 0.0          // waitedFrom: since when practice waits for the motion sensors
    struct Sky { var dir: [Double], born: Double, at: CGPoint? = nil, side = CGPoint.zero, spoken = true }          // spoken: announced with words and an arrow
    private(set) var reloadSky: Sky?, lifeSky: Sky?, bangSky: Sky?
    private var whiteTo = 0.0, whiteMost = 0.0, whiteAt = 0.0          // when the white ends, when it ends at the latest, and when that was last looked at
    private var landedAt = 0.0, bangAt = 0.0, raisedAt = 0.0, downs = 0, protectedAt = 0.0
    private(set) var blinds: [Double] = []                            // when this phone was blinded
    var adrenaline = 0.0                                              // 0 to 1: drives your heart, your breathing and how steady you hold the camera
    private var cut = 0.0, seenLife = 0, taken = [0, 0, 0, 0], fed: [String: Int] = [:], round = -1
    private var ticker: Timer?, beatAt = 0.0, clothAt = 0.0, paceAt = 0.0, seenAt = 0.0, hintAt = 0.0, sayTurn = 0
    private static let finaleFrom = 30000.0
    private var crowdAt = 0.0, senseAt = 0.0, sensed = false, grudge: Int?          // who knocked you out last
    private struct Late { var born: Double, at: Double, note: Int, who = -1, amount = 0, dir: [Double] = [], seen = 0.0 }          // amount: the life it takes. dir: where in the room the shot went. seen: when the picture was taken it was aimed at
    private var late: [Late] = []
    private var looked = 0.0, scale = 1.0, dot = CGPoint.zero            // when the newest picture was taken, screen points per picture point, and where in the picture the dot was
    private var faded: [(c: Circle, t: Double)] = []                 // the circles of the last 0.3 s: one that is gone in just this picture can still be shot at
    /// With three or more players a shot that waited only counts if the circle that proves it is still where the shot went, seen in the room. Otherwise it could be someone who has walked there since.
    private func there(_ l: Late, _ c: Circle) -> Bool {
        guard others.count > 1 else { return true }
        guard !l.dir.isEmpty, let p = radar.find(l.dir, at: looked).point else { return false }
        return hypot(p.x - c.light.x, p.y - c.light.y) < c.r / scale + 17 && radar.only(c.light, p, at: looked, since: l.seen)          // 17 picture points: one degree
    }
    struct Shot: Codable { var n: Int, at: Double, result: String, who: Int? = nil, off: Double? = nil, size: Double? = nil, far: Double? = nil, waited: Double? = nil, took: Int? = nil, metres: Int? = nil, asked: String? = nil }
    private(set) var shots: [Shot] = []
    /// A lost connection, for the log. who: the player who couldn't be heard. ms: until they were back, or until their place was given up.
    struct Drop: Codable { var at: Double, who: Int, phase: Int, ms: Double? = nil, gone = false }
    private(set) var drops: [Drop] = []
    private var logged = 0                                            // how many of them are in the last log
    private func gap(_ who: Int, _ out: Bool, gone: Bool = false) {
        if out { if drops.count < 200 { drops.append(Drop(at: (clockMs() - 2000).rounded(), who: who, phase: table.ph.rawValue)) } }
        else if let i = drops.lastIndex(where: { $0.who == who && $0.ms == nil }) { drops[i].ms = (clockMs() - drops[i].at).rounded(); drops[i].gone = gone }
    }
    private var flashFrom: [Int: Double] = [:], met: Set<Double> = []
    /// How long each circle took, from the moment the camera could first see that opponent flash. In ms.
    private(set) var quick: [Double] = []
    private var test: Accuracy?
    // host only
    private var kod = [Int](repeating: 0, count: 16), nextLife = 0.0, lifeEnd = 0.0, claimAt = 0.0
    private var ident = 0, known = [0, 0, 0, 0], late4 = Set<Int>(), firedAt = 0.0, hurtAt = 0.0, healAt = 0.0, floorAt = 0.0, called: [Int: String] = [:]
    /// The sounds picked in the Sounds menu.
    @Published private(set) var picks = Sounds.load()
    func pick(_ slot: String, _ id: String) { picks[slot] = id; Sounds.save(picks); sound.choose(slot, picks); sound.hear(slot) }
    func normalSounds() { let had = picks; picks = [:]; Sounds.save(picks); sound.hush(); for s in had.keys { sound.choose(s, picks) } }
    /// The Sounds menu needs sound also when no match is on.
    func listen(_ on: Bool) { if on { sound.start(); haptics.start() } else { sound.hush(); if screen != .game { sound.stop(); haptics.stop() } } }
    private(set) var changes: [String] = []                           // what differed from normal in the last match

    // ---- around the matches, see Evening.swift
    /// For trying it out: what this phone pretends about the licence. There is nothing to buy yet.
    enum Pass: Int, CaseIterable { case open, none, bought
        var name: String { ["All open", "Not bought", "Bought"][rawValue] }
        var says: String { ["Every class is open, and test ads come after matches.", "As a new player: classes open with kills, and test ads come after matches.", "Every class is open, and there are never any ads."][rawValue] }
    }
    @Published var pass = Lab.developer ? Pass(rawValue: UserDefaults.standard.integer(forKey: "pass")) ?? .open : Pass.open { didSet { UserDefaults.standard.set(pass.rawValue, forKey: "pass"); if !opens(Kind.of(kind)) { choose(0) } } }
    /// Whether this phone's player may play a class: bought, or earned with kills. What was earned stays, whatever happens to the licence.
    func opens(_ k: Kind) -> Bool { pass != .none || k.open(kills) }
    /// The class that opens next, and how many kills are missing.
    var ahead: (kind: Kind, kills: Int)? { pass != .none ? nil : Kind.all.filter { !opens($0) }.min { $0.kills < $1.kills }.map { ($0, $0.kills - kills) } }
    /// A break is on the screen of this phone. The match can't begin until it is over.
    @Published private(set) var ad = false
    /// One may come before the next match.
    private(set) var adDue = false
    private(set) var clock = UserDefaults.standard.data(forKey: "clock").flatMap { try? JSONDecoder().decode(PlayClock.self, from: $0) } ?? PlayClock() { didSet { if let d = try? JSONEncoder().encode(clock) { UserDefaults.standard.set(d, forKey: "clock") } } }
    @Published private(set) var tonight = Tonight()
    @Published private(set) var moment: String?
    @Published private(set) var diary = Diary.load()
    private var shotsFrom = 0, endedAt = 0.0, noted = -1          // noted: the round the newest line of the diary is about, -1: none in this duel
    /// Someone else is in, and has a break on the screen.
    func breaking(_ s: Int) -> Bool { others[s].map { $0.again == -1 && !silent.contains(s) } ?? false }
    /// "Tonight: you 2, Sam 1."
    var evening: String? {
        tonight.words(seats.map { (s: Int) -> (key: String, name: String) in
            if s == slot { return (key: tally(s), name: "you") }
            let n = nameOf(s); return (key: tally(s), name: n == "Them" ? "they" : n)
        })
    }
    /// What a player's wins are kept under: the name, or the place if there is none or two have the same.
    private func tally(_ s: Int) -> String {
        if s == slot { return "me" }
        let n = Rival.id(others[s]?.name ?? "")
        return n.isEmpty || others.values.filter({ Rival.id($0.name) == n }).count > 1 ? "place \(s)" : "name " + n
    }
    /// The only opponent, if they have a name.
    private var friend: String? { others.count == 1 ? others.values.first.map(\.name).flatMap { $0.isEmpty ? nil : $0 } : nil }
    /// "You and Sam so far: 7 to 5." In the lobby, and on the result once there is more than this evening.
    var metBefore: Bool { friend.flatMap { Rival.load()[Rival.id($0)] }.map { $0.mine + $0.theirs > 1 } ?? false }
    var rivalry: String? { friend.flatMap { Rival.words($0) } }
    /// The match is over and the numbers are final.
    private func finished(_ t: Table) {
        guard !t.rules.range else { return }
        let seconds = max(0, t.stop - t.at) / 1000, won = t.win == slot
        tonight.add(winner: t.win < 0 ? nil : tally(t.win))
        if t.win >= 0, seats.count == 2, let friend { Rival.add(friend, won: won) }
        let kinds: [String: Bool] = ["hit": true, "miss": false, "light not confirmed": false, "someone else after all": false]
        let told: [Bool?] = shots.dropFirst(shotsFrom).map { kinds[$0.result] }
        let run = Moment.run(told), d = UserDefaults.standard, best = "run\(kindOf(slot).id)", rate = "rate\(kindOf(slot).id)"
        let left: Double? = t.rules.kos > 0 && t.win >= 0 && !won ? others[t.win].map { Double($0.life) / Double(max(1, fullLife(t.win))) } : nil
        moment = Moment.say(run: run, record: d.integer(forKey: best), hits: me.hit, misses: me.miss, before: d.object(forKey: rate) as? Double, left: left, winner: t.win < 0 ? "" : nameOf(t.win) == "Them" ? "They" : nameOf(t.win), role: classes ? " as \(kindOf(slot).name)" : "")
        d.set(max(run, d.integer(forKey: best)), forKey: best); if me.hit + me.miss >= 10 { d.set(Double(me.hit) / Double(me.hit + me.miss), forKey: rate) }
        adDue = pass != .bought && clock.played(seconds)
        diary.append(Entry(at: Date(), seconds: seconds, players: t.stats.filter { $0.count == 3 }.count, kind: classes ? kindOf(slot).id : -1, end: t.win < 0 ? .draw : won ? .won : .lost, mine: t.ko[slot], best: t.ko.indices.filter { $0 != slot }.map { t.ko[$0] }.max() ?? 0, due: adDue, build: Game.build))
        noted = t.rd; endedAt = clockMs(); Diary.save(diary)
    }
    /// The next match begins: people played on.
    private func playedOn() {
        guard noted >= 0, noted == table.rd - 1, !diary.isEmpty else { return }
        diary[diary.count - 1].again = true; diary[diary.count - 1].wait = (clockMs() - endedAt) / 1000; noted = -1; Diary.save(diary)
    }
    private func mark(_ f: (inout Entry) -> Void) { guard noted == table.rd, !diary.isEmpty else { return }; f(&diary[diary.count - 1]); Diary.save(diary) }
    /// The break is over, and this phone is in for the next match.
    func adOver() {
        guard ad else { return }
        ad = false; mark { $0.ad = 2 }
        if link != nil, table.ph == .end { again() }
    }
    #if targetEnvironment(simulator)
    func wind(_ c: PlayClock) { clock = c }
    #endif

    init() {
        let d = UserDefaults.standard
        name = d.string(forKey: "name") ?? ""
        torch.lag = { [radar] in radar.ownDelay }
        camera.onPicture = { [radar, lens, weak camera = self.camera] p, t, f in if let camera, let l = camera.glance(t) { radar.light(t, l.cd, l.shutter, l.iso, camera.day) }; let opening = radar.picture(p, t, f); camera?.open(opening); lens.show(p, t, radar.newestBright) }
        torch.onChange = { [weak self] k, t, on in guard let self else { return }; self.radar.mine(k, t, on); self.link?.changed(k, t, on, self.radar.ownDelay) }
        torch.onPlan = { [weak self] all in self?.link?.planned(all) }
        torch.onTrouble = { [weak self] bad in DispatchQueue.main.async { self?.trouble(bad ? 1 : 0) } }
        distance.onKey = { [weak self] s, k in self?.link?.pair(s, k) }
        torch.offset = { [weak self] in self?.link?.offset ?? 0 }
        radar.onShake = { [weak self] in guard let self, self.me.dead > 0, self.table.ph == .play, !self.falling, self.pick(.up) % 2 == 0 else { return }; self.me.shake += 1; self.faster(Game.shakeCut); self.haptics.play(.tick) }
        sound.onMove = { [weak self] _, phones in if let self, self.screen == .game { self.badge(phones ? "Sound: headphones" : "Sound: this phone", true) } }
        chosen()
        sound.prepare()
    }
    /// Shaking or tapping while you're out: at most half the time is saved.
    private func faster(_ ms: Double) { let most = law.out / 2; cut = min(most, cut + ms); shaken = cut / most }
    private func trouble(_ n: Int) {
        guard screen == .game, link != nil, me.trouble != n else { return }
        me.trouble = n; if n == 1 { say = "" }; publish()          // the plate under the aim mark says it for as long as it lasts
    }
    /// A clean player, still the same person.
    private func fresh() -> Player { var p = Player(); p.name = name; p.id = ident; p.trouble = me.trouble; p.kind = kind; if classes { p.life = Kind.of(kind, instant).life }; return p }

    // ---- starting and leaving
    private var asked = 0                                              // which request to start is the newest: Back takes the last one back
    /// Back, while the camera is still starting: nothing may open by itself afterwards.
    func cancel() { asked += 1; busy = false; message = ""; if link == nil { camera.stop(); screen = .home } else { leave() } }
    func start(host: Bool = false, join: Link.Found? = nil, here: Bool = false) {
        guard !busy else { return }
        asked += 1; let mine = asked
        busy = true; message = "Starting the camera…"
        camera.start { [self] problem in
            guard mine == asked else { if !busy, screen != .game { camera.stop() }; return }
            guard problem == nil else {
                busy = false; refused = problem == .denied
                message = problem == .denied ? "The camera is off for this app. Allow it in iPhone Settings, Apps, Wink Duel." : "No camera found."
                return
            }
            torch.device = camera.device; refused = false
            name = Player.tidy(name)
            ident = .random(in: 1...99_999); known = [0, 0, 0, 0]; late4 = []; called = [:]; over = ""; quiet = false; away = false; falling = false; mayEnd = 0; fallRd = -1; calledRd = -1; calls = 0; drops = []; logged = 0; hidden = false; silent = []; blinds = []; downs = 0; firedAt = 0; me = Player(); me = fresh(); others = [:]; slot = 0; round = -1; shots = []; uses = []; watched = []; quick = []; waiting = false; tonight = Tonight(); moment = nil; noted = -1; ad = false; adDue = false; shotsFrom = 0
            if host || join != nil || here {
                practice = false
                let l = Link(host: host); link = l
                l.onPlayer = { [weak self, weak l] s, p in if let self, self.link === l { self.heard(s, p) } }
                l.onGone = { [weak self, weak l] s in if let self, self.link === l { self.gap(s, false, gone: true); self.others[s] = nil; self.radar.gone(s); self.referee() } }
                l.onTable = { [weak self, weak l] t in 
                    guard let self, self.link === l else { return }
                    // News can overtake each other on the way: what is older than what we know is dropped.
                    let had = self.table
                    guard t.rd > had.rd || t.rd == had.rd && (t.ph == .lobby || t.ph.rawValue >= had.ph.rawValue) else { return }
                    self.gap(0, false); self.sit(l?.slot ?? 0, t); self.onTable(t)
                }
                l.onEnd = { [weak self, weak l] why in
                    guard let self, self.link === l else { return }
                    if self.screen == .game, self.table.ph == .end { l?.close(); self.quiet = false; self.away = false; self.over = why; if self.drops.count > self.logged { self.write(why) } } else { self.leave(why) }          // let them read the result
                }
                l.onQuiet = { [weak self, weak l] q in if let self, self.link === l { self.quiet = q; self.gap(0, q) } }
                l.onAway = { [weak self, weak l] a in if let self, self.link === l {
                    // The others close ranks without this phone, and someone else flashes at its moments. So it stays dark until it is back.
                    self.away = a; if a { self.torch.stop(); l?.clearChanges() } else { self.flash() }
                } }
                l.onSilent = { [weak self, weak l] s in if let self, let l, self.link === l { for x in s.subtracting(self.silent) { self.gap(x, true) }; for x in self.silent.subtracting(s) { self.gap(x, false) }; self.silent = s; if !s.isEmpty, l.hadWifi, !l.wifi { self.show("This phone’s Wi-Fi is off or lost its network. The others can’t reach you.", 4) } } }
                l.onKey = { [weak self, weak l] s, k in if let self, self.link === l { self.distance.key(s, k) } }
                l.onHidden = { [weak self, weak l] h in if let self, self.link === l { self.hidden = h } }
                l.onJoined = { [weak self, weak l] in if let self, self.link === l { self.enter() } }
                l.onChanges = { [weak self, weak l] s, all, delay in
                    guard let self, let l else { return }
                    let off = l.offset
                    if delay.count == 2, delay.allSatisfy({ $0.isFinite && $0 > 0 && $0 < 200 }) { self.radar.delay(s, delay[0], delay[1]) }
                    for c in all { if c.p == 1 { self.radar.planned(s, c.k, c.t - off, c.on) } else { self.radar.changed(s, c.k, c.t - off, c.on) } }
                    if let first = all.first(where: { $0.p != 1 }) { let t = first.t - off; DispatchQueue.main.async { if self.flashFrom[s] == nil { self.flashFrom[s] = t } } }
                }
                if host { kod = .init(repeating: 0, count: 16); var t = Table(); t.rules = Rules(lab: Lab.shared(lab)); table = t; l.open(name: name); l.tell(me); l.share(t); enter() } else { message = "Connecting…"; l.tell(me); if let join { l.join(join) } else { l.joinHere() } }
            } else {
                practice = true; table = Table(); table.rd = 0; me.life = fullLife(slot) / 2; loadTo = 0; ammo = full
                radar.reset(players: 2, me: 0); seenLife = 0; targets = 0; target = nil; targetAt = 0; waitedFrom = 0; enter()
                show("Shoot the flashing target. Follow the arrow when you can’t see it.", 4)
            }
        }
    }
    /// The host gave this phone a place. After a lost connection it can be a different one: then start again as someone new there.
    private func sit(_ s: Int, _ t: Table) {
        if slot != 0, s != slot { ident = .random(in: 1...99_999); me.id = ident; if t.ph == .count || t.ph == .play { me.rd = -1 } }
        slot = s
    }
    private func enter() {
        busy = false; message = ""; screen = .game
        clearSky(); beastAt = 0; frights = 0; emptyFrom = clockMs(); blind = false; bangAt = 0; catNext = true; drop(); adrenaline = 0; late = []; met = []; loadTo = 0; ammo = full; shaken = 0; left = -1; if pick(.voice) > 0 { sound.speak(" ") }; seenAt = clockMs(); hintAt = seenAt; big = ""
        UIApplication.shared.isIdleTimerDisabled = true
        radar.start(); sound.start(); haptics.start(); sound.muffle(16000)
        ticker?.invalidate()
        let beat = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.pulse() }; RunLoop.main.add(beat, forMode: .common); ticker = beat          // also while someone scrolls through the Lab
    }
    func leave(_ why: String = "") {
        if screen == .game, !practice, table.ph == .play || table.ph == .end && drops.count > logged { write(why) }          // also without a shot: a match that nobody could play is the one to look into
        ticker?.invalidate(); ticker = nil
        link?.close(); link = nil; distance.stop(); ambient = []
        torch.stop(); camera.stop(); radar.stop(); haptics.stop(); sound.muffle(16000); sound.stop(); lens.show(nil, 0); lens.crack(0)
        field?.calmDown()
        UIApplication.shared.isIdleTimerDisabled = false
        ad = false; busy = false; practice = false; over = ""; quiet = false; away = false; falling = false; hidden = false; silent = []; blind = false; drop(); test = nil; table = Table(); me = Player(); others = [:]; say = ""; big = ""; tag = nil; circles = []; glass = []; maybe = nil; target = nil; left = -1; shaken = 0; clearSky()
        screen = .home; message = why
    }
    func awake(_ on: Bool) {
        guard screen == .game else { return }
        if on { camera.start { [weak self] _ in self?.torch.device = self?.camera.device }; sound.start(); haptics.start(); trouble(0); flash() } else { trouble(2); field?.normalBrightness(); torch.stop(); link?.clearChanges() }
    }

    private func clearSky() { snuff(); reloadSky = nil; lifeSky = nil; bangSky = nil; vanish() }

    // ---- names
    var seats: [Int] { (0..<4).filter { $0 == slot || others[$0] != nil } }
    func nameOf(_ s: Int) -> String { if let n = others[s]?.name ?? called[s], !n.isEmpty { return n }; return seats.count <= 2 ? "Them" : Game.names[s] }
    /// "Sam, Bo and Al"
    func list(_ s: [Int]) -> String { let n = s.map(nameOf); return n.count < 2 ? n.first ?? "" : n.dropLast().joined(separator: ", ") + " and " + n.last! }
    /// Host: whose phone can't be heard at this moment, in words.
    var unheard: String? {
        let s = silent.filter { others[$0] != nil }.sorted(); guard let f = s.first else { return nil }
        return (s.count > 1 ? "The phones of \(list(s))" : nameOf(f) == "Them" ? "Their phone" : nameOf(f) + "’s phone") + " can’t be heard right now."
    }
    /// The Lab's idea "One more?": someone tapped Play again and you haven't yet. The words on your key.
    var call: String? {
        guard table.ph == .end, !falling, !waiting, over.isEmpty, on(.more) else { return nil }
        let s = others.filter { $0.value.again == table.rd || $0.value.again == -1 }.keys.sorted(); guard !ad, let f = s.first else { return nil }
        return (s.count > 1 ? list(s) + " want" : nameOf(f) == "Them" ? "They want" : nameOf(f) + " wants") + " one more. I’m in"
    }
    private func theyAre(_ s: Int, _ them: String, _ named: String) -> String { let n = nameOf(s); return n == "Them" ? them : n + " " + named }
    private var rivals: [Int] { others.filter { $0.value.rd == table.rd && $0.value.dead == 0 }.map(\.key) }

    // ---- messages
    var demos = 0          // which try-out of the Lab is playing
    private static let double = "Your next shot counts double."
    private static let turn = "Turn until you see their flash."
    func show(_ s: String, _ seconds: Double = 1.6) { sayTurn += 1; let n = sayTurn; say = s; if seconds > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { if n == self.sayTurn { self.say = "" } } } }
    /// About your bullets: it stands above them, not above your life.
    private func ammoBadge(_ s: String, _ good: Bool) { let t = Tag(text: s, good: good); ammoTag = t; DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { if self.ammoTag == t { self.ammoTag = nil } } }
    private func badge(_ s: String, _ good: Bool) { let t = Tag(text: s, good: good); tag = t; DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { if self.tag == t { self.tag = nil } } }
    private func publish() { link?.tell(me); if link?.host == true { referee() } }
    private func rush(_ x: Double) { adrenaline = min(1, adrenaline + x) }
    private var time: Double { link?.time ?? clockMs() }

    // ---- the picture: called for every picture on the screen, with the moment it was taken
    func look(_ t: Double, width w: Double, height h: Double, place: (Double, Double) -> CGPoint) {
        let k = max(w / 720, h / 1280), r = aimRadius(w, h), o = place(0, 0); looked = t
        scale = max(0.1, (place(8, 0).x - o.x) / 8); dot = CGPoint(x: -o.x / scale, y: -o.y / scale)          // the picture sways a little under the dot
        // As large as a body at that distance, never smaller than the normal circle, and never so large that you can't miss. Only once it's proven who it is.
        func circle(_ l: Radar.Light, _ at: CGPoint) -> Circle { Circle(light: l, at: at, r: r * (l.who >= 0 && !l.mirrored ? grown[l.who]?.k ?? 1 : 1)) }
        func grow(_ l: Radar.Light) {
            let want: Double = l.state == 2 && !l.crowd && others.count < 2 ? bc_grow(distance.metres(l.who) ?? 0, l.r) : 1
            var k = 1.0, dt = 16.0
            if let g = grown[l.who], t - g.t < 1500 { k = g.k; dt = max(0, min(200, t - g.t)) }
            let part: Double = 1 - exp(-dt / (want > k ? 90 : 180))
            grown[l.who] = (k: k + (want - k) * part, t: t)          // there within a quarter of a second, back within half of one
        }
        if !practice { for l in radar.seen(at: t) where l.who >= 0 && !l.mirrored { grow(l) } }
        var all = practice ? [] : radar.seen(at: t).map { circle($0, place($0.x, $0.y)) }
        // Two circles never reach into each other: a shot between two people belongs to whoever is nearer, and it shows.
        for i in all.indices { for j in all.indices where j != i && all[i].light.who != all[j].light.who && all[j].light.who >= 0 {
            let a = all[i].at, b = all[j].at, most: Double = max(r, hypot(a.x - b.x, a.y - b.y) / 2)
            if all[i].r > most { all[i].r = most }
        } }
        if practice { practise(t, w, h, place); circles = target.flatMap { g in g.at.map { [circle(Radar.Light(x: 0, y: 0, r: 12, who: 1, state: 2, born: g.born, seen: t), $0)] } } ?? [] } else {
            let known = all.filter { c in c.light.who >= 0 && others[c.light.who].map { $0.dead == 0 && $0.rd == table.rd } == true && !hiding(c.light.who) }.sorted { $0.d < $1.d }
            let shy = pick(.early) == 2, mirrors = on(.mirror)
            circles = known.filter { !$0.light.mirrored && !(shy && $0.light.state < 2) }
            glass = known.filter { $0.light.mirrored ? mirrors : shy && $0.light.state < 2 }                       // no circle, but a shot at it can still count
            maybe = all.filter { $0.light.who < 0 && $0.d < w * 0.5 }.min { $0.d < $1.d }
            faded.removeAll { t - $0.t > 300 }; faded += circles.map { ($0, t) }
            if !circles.isEmpty { seenAt = clockMs(); if say == Game.turn { say = "" } }
            steady(known, t)
            // The Lab's idea "feel it when you're on them": one soft tick when a proven circle comes into your aim.
            let aim = fighting && !blind && circles.contains { $0.light.state == 2 && $0.d < $0.r * law.reach }
            if aim, !sensed, on(.sense), clockMs() - senseAt > 500 { senseAt = clockMs(); haptics.play(.tick, 0.5) }; sensed = aim
            for c in circles where !met.contains(c.light.born) { met.insert(c.light.born); if backAgain.contains(c.light.who) { continue }; if let from = flashFrom[c.light.who], table.ph == .play { let ms = t - max(from, c.light.born); if ms >= 0, ms < 5000 { quick.append(ms) } } }
        }
        func sky(_ s: inout Sky?) { guard s != nil else { return }; let f = radar.find(s!.dir, at: t); s!.at = f.point.map { place($0.x, $0.y) }; s!.side = f.side }
        if reloadSky != nil, let d = overhead { reloadSky!.dir = d }          // whichever way you face, it is straight above
        sky(&reloadSky); if loadedSky != nil { if !loading, clockMs() - loadedAt > 400 { loadedSky = nil } else { sky(&loadedSky) } }; sky(&lifeSky); sky(&bangSky); haunt(all, t, w, h)
        // Raise the phone and keep it there for a moment: that reloads, with or without a tap.
        // From half a magazine down its circle already waits there, without a word or an arrow: fill up now, or fight on with what you have.
        if reloadSky == nil, !loading, fighting, pick(.reload) == 0, law.bullets > 0, ammo > 0, ammo <= full / 2, let d = overhead { reloadSky = Sky(dir: d, born: clockMs(), spoken: false) } else if let s = reloadSky, !s.spoken, ammo > full / 2 { reloadSky = nil }
        if aimed(reloadSky, aimRadius(w, h) * 1.25), fighting, !blind { if raisedAt == 0 { raisedAt = clockMs() } else if clockMs() - raisedAt > 250 { raisedAt = 0; reload() } } else { raisedAt = 0 }
        spots = on(.eyes) ? radar.spots.map { s in let p = place(s.x, s.y); return CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14) } : []
        settle(all)
        #if targetEnvironment(simulator)
        Rehearsal.step(self)
        #endif
    }
    /// Moves the practice target slowly around the room. It flashes like a real opponent, less than 3 times a second.
    private func practise(_ t: Double, _ w: Double, _ h: Double, _ place: (Double, Double) -> CGPoint) {
        let now = clockMs()
        if target == nil {
            guard now > targetAt else { return }
            // The motion sensors answer a moment after the start. A target made before that has no place in the room: it would stay glued to the screen, and turning the phone could never bring it under the dot.
            if !radar.hasMotion, radar.canMove { if waitedFrom == 0 { waitedFrom = now }; if now - waitedFrom < 3000 { return } }
            var g = Target(born: now, seen: now)
            if let d = radar.direction(up: targets == 0 ? 0 : .random(in: -8...14), away: targets == 0 ? 10 : .random(in: 18...55)) { g.h = atan2(d[1], d[0]); g.u = asin(max(-1, min(1, d[2]))); g.real = true }
            targets += 1; others[1] = Player(); target = g
        }
        if target?.real == false, radar.hasMotion { target = nil; return }          // the sensors came later still: put it in the room after all
        guard var g = target else { return }
        let pace: Double = [0, 0.5, 1, 2.2, 4][pick(.pace)], gone: Double = min(100, max(0, now - g.seen)) / 1000
        g.way += gone * pace; g.seen = now          // added up, so that another speed never makes it jump
        let s = g.way
        g.lit = Int(now / BC_HALF) % 2 == 1
        if g.real {
            let a = g.h + 0.14 * sin(s * 0.8), u = g.u + 0.04 * sin(s * 1.3), f = radar.find([cos(u) * cos(a), cos(u) * sin(a), sin(u)], at: t)
            g.at = f.point.map { place($0.x, $0.y) }; g.side = f.side
        } else { g.at = CGPoint(x: sin(s * 0.7) * w * 0.26, y: cos(s * 0.45) * h * 0.1) }      // no motion sensors: it stays on the screen
        target = g
    }
    /// Counts circles that went away and came back within 4 seconds while you hardly turned: those were lost, not looked away from.
    private var ringAt: [Int: (t: Double, turned: Double, inside: Bool)] = [:], backAgain = Set<Int>(), turned = 0.0, stepAt = 0.0, there = 0.0, lost = 0.0, losses = 0
    private func steady(_ known: [Circle], _ t: Double) {
        let dt = min(100, max(0, t - stepAt)), spin = radar.turning; stepAt = t; turned += hypot(spin.0, spin.1) * dt / 1000; backAgain = []
        for c in known where !c.light.mirrored {
            let who = c.light.who
            if let was = ringAt[who] {
                let gap = t - was.t
                if gap < 150 { there += dt } else if gap < 4000 { backAgain.insert(who); if was.inside, turned - was.turned < 0.45 { lost += gap; losses += 1 } }
            }
            ringAt[who] = (t, turned, hypot(c.at.x, c.at.y) < 150)
        }
    }
    private func strike(_ amount: Int) {
        guard let life = others[1]?.life, life > 0 else { return }
        others[1]!.life = max(0, life - amount)
        guard life <= amount else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.sound.play("knockout"); self.sound.play("theirs", 1, after: 0.08); self.haptics.play(.knockout); self.field?.mark(1, true, 0) }
        downs += 1; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.target = nil; self.targetAt = clockMs() + 1100 }
    }
    private func aimed(_ s: Sky?, _ r: Double) -> Bool { s?.at.map { hypot($0.x, $0.y) < r * Game.sky } ?? false }
    func aimRadius(_ w: Double, _ h: Double) -> Double { Game.aim * law.size * 720 * max(w / 720, h / 1280) * Lens.zoom }

    // ---- tapping. True if something was fired or pressed.
    /// moved: how the shake of the picture has moved the circles on the screen. What you see under the dot is what counts.
    func tap(radius r: Double, moved: CGAffineTransform = .identity) {
        guard screen == .game, practice || table.ph == .count || table.ph == .play || falling, clockMs() - firedAt >= Game.same else { return }          // in the lobby and on the result there is nothing to fire at
        lastR = r
        let grab = fighting && aimed(lifeSky, r), bang = !grab && fighting && aimed(bangSky, r)
        // Every tap fires, except for a reason the screen shows. An empty weapon still takes what hangs in the room.
        if let s = stop, !([.empty, .raised].contains(s) && (grab || bang)) {
            if s == .empty, aimed(reloadSky, r * 1.4) { return reload() }
            return refuse(s)
        }
        if let test { if test.hold { _ = test.ready(); return }; if !late.isEmpty || !test.ready() { return refuse(.test) } }          // the first tap of each distance says that you stand there
        if ammo > 0, !grab, !bang, aimed(reloadSky, r * 1.25), !(circles + glass).contains(where: { $0.d < $0.r * law.reach }) { return reload() }          // a tap in the reload circle reloads, it doesn't cost a bullet
        let since = clockMs() - firedAt, one = classes ? kindOf(slot).bite(since) : law.damage          // what this shot takes, see Kind.cool
        firedAt = clockMs(); bite = one; if refusal != nil { refusal = nil }
        if dark { reveal() }
        var lastOne = false
        if !law.range, law.bullets > 0, ammo > 0 { ammo -= 1; lastOne = ammo == 0 && on(.last); if ammo == 0 { unhint() } }
        if me.prot > time, pick(.safe) == 3 { me.prot = 0 }
        sneaked = ambush && !grab && !bang; if sneaked { ambush = false; if say == Game.double { say = "" } }
        me.shot += 1; rush(0.05)
        sound.play(classes ? kindOf(slot).gun : "shot", 0.75 + 0.25 * Float(one) / Float(max(1, harm(slot)))); sound.play("kick"); sound.play("casing", 1, after: 0.36 + .random(in: 0...0.2), side: 0.35); haptics.play(classes ? [.shot, .heavy, .sniper][kindOf(slot).id] : .shot); field?.kick(.shot)
        let t = clockMs(), seen = circles + glass, zoomed = hypot(moved.a, moved.b)
        func off(_ c: Circle) -> Double { let p = c.at.applying(moved); return min(c.d / c.r, hypot(p.x, p.y) / (c.r * zoomed)) }          // 0 the middle of a circle, 1 its edge
        // First the circles you see, exactly as they are drawn at this moment, and of two the nearer one. Then where they really are, then a reflection. Only if there is none, the nearest one beside the dot.
        func shown(_ c: Circle) -> Double { let p = c.at.applying(moved); return Double(hypot(p.x, p.y)) / Double(zoomed) }
        func under(_ a: [Circle]) -> Circle? { a.filter { shown($0) < $0.r * law.reach }.min { shown($0) < shown($1) } ?? a.filter { off($0) < law.reach }.min { $0.d < $1.d } }
        let c: Circle? = under(circles) ?? under(glass) ?? seen.min { $0.d < $1.d }
        // Where in the picture the dot is while the picture shakes, as you see it. Both places have to agree before a shot counts with three or more players.
        let back = CGPoint.zero.applying(moved.inverted()), aim = CGPoint(x: dot.x + back.x / scale, y: dot.y + back.y / scale)
        var e = Shot(n: me.shot, at: t.rounded(), result: "miss")
        if grab {
            e.result = "life pickup"; me.spare += 1
            if practice { gain() } else { me.claimN = seenLife; me.claimMs = (t - lifeSky!.born).rounded(); lifeSky = nil }
        } else if bang { e.result = classes ? kindOf(slot).moveName.lowercased() : skyCat ? "copycat" : "flashbang"; me.spare += 1; pocket() } else if !practice, let c, off(c) < law.reach, !(radar.only(c.light, dot, at: looked, since: looked) && radar.only(c.light, aim, at: looked, since: looked)) {
                // Three or more players: another light, or another player, may be nearer to the dot. A shot must never count for the wrong one.
                e.result = "too close to tell"; me.spare += 1; refund(); if t - crowdAt > 2500 { crowdAt = t; show("Too close together.", 1.6) }
        } else if let c, off(c) < law.reach {
            let amount = one * (on(.middle) && off(c) < 0.35 ? 2 : 1) * (lastOne ? 2 : 1) * (sneaked ? 2 : 1); e.took = amount
            e.off = (off(c) * 100).rounded() / 100; e.size = c.light.r.rounded(); e.who = c.light.who; e.far = distance.metres(c.light.who).map { ($0 * 10).rounded() / 10 }
            if practice { e.result = "hit"; landed(1, amount); strike(amount) } else if (others[c.light.who]?.prot ?? 0) > time { e.result = "protected"; me.spare += 1; if sneaked { ambush = true }; if t - protectedAt > 2500 { protectedAt = t; show(theyAre(c.light.who, "They", "").trimmingCharacters(in: .whitespaces) + " just got up. Wait.", 1.8) } } else if c.light.state < 2, c.light.crowd {
                // Two players right beside each other and this circle not proven yet: nobody could tell afterwards which of them this shot was meant for.
                e.result = "too close to tell"; me.spare += 1; refund(); if t - crowdAt > 2500 { crowdAt = t; show("Too close together.", 1.6) }
            } else if c.light.state < 2 {
                e.result = "waiting"; late.append(Late(born: c.light.born, at: t, note: shots.count, who: c.light.who, amount: amount, dir: radar.direction(aim.x, aim.y, at: looked), seen: looked))        // not proven yet: their next flash decides
            } else { e.result = "hit"; landed(c.light.who, amount) }
        } else if let m = maybe, m.light.crowd, m.d < m.r * law.reach { e.result = "too close to tell"; me.spare += 1; refund() } else if let m = maybe, m.d < m.r * law.reach { e.result = "waiting"; late.append(Late(born: m.light.born, at: t, note: shots.count, who: m.light.hint, amount: one * (sneaked ? 2 : 1), dir: radar.direction(aim.x, aim.y, at: looked), seen: looked)) } else if !practice, let f = faded.last(where: { p in others[p.c.light.who].map { $0.dead == 0 && $0.rd == table.rd } == true && !hiding(p.c.light.who) && !p.c.light.crowd && p.c.d < p.c.r * law.reach }) { e.result = "waiting"; late.append(Late(born: f.c.light.born, at: t, note: shots.count, who: f.c.light.who, amount: one * (sneaked ? 2 : 1), dir: radar.direction(aim.x, aim.y, at: looked), seen: looked)) }      // it may be a player who hasn't flashed yet
        if e.result == "miss", let b = beast, b.shot == 0, b.over { e.result = "monster"; me.spare += 1; beast!.shot = t; screamed = 0; sound.cut() }          // it goes. No points, and no miss either
        if e.result == "miss", c == nil, !practice, fellAt.contains(where: { who, at in t - at < 1200 && ringAt[who].map { $0.inside && at - $0.t < 1500 } ?? false }) { e.result = "already out"; me.spare += 1 }
        if e.result == "miss" || e.result == "waiting", !practice, let c, c.d < c.r * 3.2 { me.near[c.light.who] += 1 }                   // close enough for them to hear it go past
        shots.append(e); if e.result != "waiting" { test?.shot(e.result == "hit", &shots[shots.count - 1]) }
        if e.result == "miss" { field?.miss(c.flatMap { $0.d < $0.r * 3.2 ? $0.light.who : nil }) }
        if ammo == 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { self.empty() } }
        publish()
    }
    /// Two players stand so close that nobody can tell whose shot it was: it costs nothing.
    private func refund() { if sneaked { ambush = true }; if !law.range, law.bullets > 0 { ammo = min(full, ammo + 1) } }
    /// Shots at a light that wasn't proven yet. If its next change proves it is a player, the shot counts after all.
    private func settle(_ all: [Circle]) {
        guard !late.isEmpty else { return }
        let t = clockMs()
        late.removeAll { l in
            func done(_ r: String) -> Bool { if l.note < shots.count { shots[l.note].result = r; shots[l.note].waited = (t - l.at).rounded(); test?.shot(r == "hit", &shots[l.note]) }; if r == "protected" || r == "too late" { me.spare += 1 } else if r != "hit", me.dead == 0, table.ph == .play, t - l.at < 450 || l.note == shots.count - 1 && t - landedAt > 1500 { field?.miss(nil) }; publish(); return true }          // later than that nobody knows which shot it belongs to, so only the last one still gets its answer: no shot may end in silence
            guard table.ph == .play else { return done("too late") }          // fired in time: it still counts when you go down or time runs out meanwhile
            if let c = all.first(where: { $0.light.born == l.born }) ?? all.first(where: { l.who >= 0 && $0.light.who == l.who && t - l.at < (others.count > 1 ? 600 : 700) }), c.light.state == 2, c.light.who >= 0, let o = others[c.light.who] {
                if l.who >= 0, l.who != c.light.who { return done("someone else after all") }
                if others.count > 1 && l.who < 0 || !there(l, c) { return done("someone else after all") }
                if o.dead > 0 || o.prot > time { return done("protected") }
                shots[l.note].who = c.light.who; shots[l.note].took = l.amount; landed(c.light.who, l.amount); return done("hit")
            }
            return t - l.at < (others.count > 1 ? 450 : 1300) ? false : done("light not confirmed")
        }
    }
    /// amount: the life it takes. What travels to the other phone is the sum of it.
    private func landed(_ who: Int, _ amount: Int) {
        var amount = amount
        if on(.revenge), grudge == who { grudge = nil; amount *= 2; badge("Revenge: double", true) }
        if on(.steal), me.life < fullLife(slot) { me.life = min(fullLife(slot), me.life + 10) }
        if on(.finale), !practice, table.stop > 0, table.stop - time < Game.finaleFrom { amount = max(amount, fullLife(who) + (shielded(who) ? Kind.ward : 0)) }
        me.hit += 1; rush(0.08); me.dmg[who] += amount; landedAt = clockMs()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) { self.sound.play(self.shielded(who) ? "block" : "hit", 1, after: 0.015); self.haptics.play(.hit); self.field?.mark(who, false, amount) }
    }
    /// When each opponent was last knocked out: the bullets already on their way then are neither hits nor misses.
    private var fellAt: [Int: Double] = [:]
    /// What to do about an empty weapon.
    var how: (text: String, icon: String?) { pick(.reload) == 1 && sensors ? ("POINT AT THE FLOOR", "chevron.down") : pick(.reload) == 2 || !sensors ? ("RELOADS BY ITSELF", nil) : ("RAISE YOUR PHONE", "chevron.up") }
    private func empty() {
        guard fighting, ammo == 0, reloadSky?.spoken != true else { return }
        sound.play("lock"); haptics.play(.empty); if pick(.voice) == 2 { sound.speak("Empty.") }
        if pick(.reload) == 1, sensors { return }
        guard pick(.reload) == 0, let d = overhead else {        // chosen, or no motion sensors
            let r = round
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if r == self.round, self.ammo == 0, self.fighting { self.reload() } }
            return
        }
        reloadSky = Sky(dir: d, born: clockMs())
    }
    /// A big magazine takes longer to fill (Classes.swift). The bullets go in one after the other, and until then you can't fire.
    @Published private(set) var loadTo = 0.0
    private var loadFrom = 0, fedAt = 0.0
    /// When the last reload was done, and where its circle hung.
    @Published private(set) var loadedAt = 0.0
    private var loadedSky: Sky?, lastR = 0.0
    var loading: Bool { loadTo > 0 }
    /// How much of the reload is done, 0 to 1, and how many seconds are left.
    var loadPart: Double { let all = kindOf(slot).load; return loading && all > 0 ? max(0, min(1, 1 - (loadTo - clockMs()) / all)) : 1 }
    var loadLeft: Double { max(0, loadTo - clockMs()) / 1000 }
    /// Seconds until Hide is over.
    var hiddenLeft: Double { max(0, me.moveTo - time) / 1000 }
    private func reload() {
        guard !loading else { return }
        if ammo == 0 { toLoad.append((clockMs() - vainFrom).rounded()) }
        unhint()
        let more = classes ? kindOf(slot).load : 0
        guard more > 0 else { return loaded(full - ammo) }
        loadFrom = ammo; loadTo = clockMs() + more; loadedSky = reloadSky; reloadSky = nil; sound.play("magazine"); haptics.play(.magazine)
    }
    private func fill() {
        guard loading else { return }
        guard fighting else { loadTo = 0; return }
        let rest = loadTo - clockMs(), n = full - loadFrom
        if rest <= 0 || kindOf(slot).load <= 0 { loadTo = 0; return loaded(n) }
        let now = loadFrom + Int(Double(n) * (1 - rest / kindOf(slot).load)); if now > ammo { ammo = min(full, now); if clockMs() - fedAt > 160 { fedAt = clockMs(); sound.play("feed"); haptics.play(.tick, 0.45) } }          // a big magazine: not every bullet, or it would be one long buzz
    }
    private func loaded(_ got: Int) { loadedAt = clockMs(); if reloadSky != nil { loadedSky = reloadSky }; kept(); ammo = full; reloadSky = nil; me.rel += 1; sound.play("reload"); haptics.play(Sounds.choice("reload", picks)?.id.contains("pistol-slide") == true ? .slide : .reload); ammoBadge("+\(got) bullets", true); unhint(); say = ""; publish() }
    private func kept() {
        #if targetEnvironment(simulator)
        lastSky = loadedSky
        #endif
    }
    private func gain() { lens.crack(-1); me.pick += 1; badge(me.life < fullLife(slot) ? "+\(min(Game.lifeGain, fullLife(slot) - me.life)) life" : "Yours. Life already full", true); me.life = min(fullLife(slot), me.life + Game.lifeGain); lifeSky = nil; sound.play("pickup"); haptics.play(.revive, 0.7); publish() }

    // ---- the monsters, only if the host switched them on
    /// Five of them, each frightening for another reason. None ever does anything to you, gets a circle, or stays when a player could be in view.
    /// The numbers are the Lab's choices. 1 there is "a different one every time".
    enum Fright: Int, CaseIterable { case screamer = 2, still, flash, crawler, behind }
    struct Beast {
        let kind: Fright, born: Double, flip: Bool, pace: Double, mute: Bool          // pace: slower or faster than the last one. mute: this time the worst part doesn't come
        var dir: [Double]?, shift = 0.0, at = CGPoint.zero, half = 0.0, shown = 0.0, picture = "figure", mirror = false, front = false, wide = 0.3
        var step = 0, since = 0.0, next = 0.0, last = 0.0, lit = false, worst = false, shot = 0.0          // worst: this is the moment it is all about
        /// Your aim is on it.
        var over: Bool { shown > 0.3 && abs(at.x) < half * wide && abs(at.y) < half }
        init(_ k: Fright, _ now: Double, sure: Bool) { kind = k; born = now; flip = .random(); pace = .random(in: 0.75...1.35); mute = !sure && Int.random(in: 0..<4) == 0; last = now }
    }
    private(set) var beast: Beast?
    private(set) var frights = 0
    private var beastAt = 0.0, emptyFrom = 0.0, screamed = 0.0, most = 0, later = "", laterAt = 0.0
    private static var deck: [Fright] = [], evening = 0                                // every monster comes once before any comes again. evening: matches with a monster since the app was opened
    static let beastFirst = 20000.0...45000.0, beastEvery = 30000.0...80000.0, beastRest = 20000.0
    /// The automatic check wants to see every one of them soon.
    private static var hasty: Bool {
        #if targetEnvironment(simulator)
        return Rehearsal.isOn
        #else
        return false
        #endif
    }
    private func vanish() {
        if beast != nil || screamed > 0 { sound.hold(0) }
        if Game.hasty, let b = beast, !b.worst { Game.deck.append(b.kind) }          // in the simulated match every one of them has to be seen once: it comes again
        beast = nil; laterAt = 0; if screamed > 0 { screamed = 0; sound.cut() }
    }          // also when only the end of its scream is left
    /// It went by itself.
    private func depart(_ now: Double) { beast = nil; beastAt = max(beastAt, now + (Game.hasty ? 2000 : Game.beastRest)) }
    private func cry(_ name: String, _ side: Double, _ now: Double) { sound.cut(); sound.play(name, 1, side: Float(max(-0.9, min(0.9, side)))); screamed = now }
    private func afterwards(_ name: String, _ now: Double) { later = name; laterAt = now + .random(in: 1500...4000) }
    /// Every picture, before it is drawn: any light that could be an opponent ends it at once.
    private func haunt(_ all: [Circle], _ t: Double, _ w: Double, _ h: Double) {
        guard pick(.monster) > 0 else { return vanish() }
        lens.haunt()
        let now = clockMs(), aimed: Bool = target?.at.map { abs($0.x) < h * 0.3 && abs($0.y) < h / 2 } ?? false, light: Bool = practice ? target != nil && aimed : !all.isEmpty
        if light { emptyFrom = now }; if screamed > 0, now - screamed > 2700 { screamed = 0 }
        let can = fighting && !blind && !light && me.prot < time && ammo > 0 && !low && reloadSky?.spoken != true && lifeSky == nil && bangSky == nil && !quiet && (left < 0 || left > 10)
        guard can, fizz.isEmpty else { if !playing { beastAt = 0; frights = 0 }; if !light, let b = beast, b.shot > 0 { return dress(b, now, t, w, h) }; return vanish() }
        if laterAt > 0, now > laterAt { laterAt = 0; cry(later, Bool.random() ? 0.9 : -0.9, now) }
        if beastAt == 0 {
            // The first match always has some. After that nobody can count on it: some matches have none.
            beastAt = now + (Game.hasty ? 1000 : .random(in: Game.beastFirst)); Game.evening += 1
            most = Game.hasty || practice ? 99 : Game.evening == 1 ? 3 : [0, 1, 1, 2, 2, 3].randomElement() ?? 1
        }
        if let b = beast { return dress(b, now, t, w, h) }
        let turn = radar.turning, heat = ProcessInfo.processInfo.thermalState
        guard now > beastAt, now - emptyFrom > 6000, now - hurtAt > 5000, now - firedAt > 2500, frights < most, hypot(turn.0, turn.1) < 1.2, heat == .nominal || heat == .fair, lens.haunted else { return }
        // A false alarm: the room goes silent, or a board creaks, and nothing comes.
        if !Game.hasty, frights > 0 || Game.evening > 1, Int.random(in: 0..<4) == 0 {
            beastAt = now + .random(in: 15000...40000); sound.hold(.random(in: 2...4))
            if Bool.random() { cry("creak", Bool.random() ? 0.9 : -0.9, now) }
            return
        }
        frights += 1; beastAt = now + (Game.hasty ? 2000 : .random(in: Game.beastEvery))
        var b = Beast(Fright(rawValue: pick(.monster)) ?? deal(), now, sure: Game.hasty)
        let up = lookUp
        b.shift = .random(in: -0.12...0.12)
        switch b.kind {
        case .still: b.dir = radar.direction(up: -3, away: .random(in: 35...65))          // beside you, out of view. It already stands there when you turn
        case .crawler: b.dir = radar.direction(up: max(-24, min(-8, up - 8)), away: .random(in: 9...12)); if b.dir == nil { b.shift /= 2 }
        case .behind: cry("breath", b.flip ? 0.9 : -0.9, now)
        default: b.dir = radar.direction(up: max(-6, min(6, up)), away: .random(in: 6...13))
        }
        if b.kind != .still, b.kind != .behind, Bool.random() { sound.hold(3) }          // only sometimes, or silence itself would give it away
        dress(b, now, t, w, h)
    }
    private var lookUp: Double { radar.tilt.map { asin(max(-1, min(1, $0))) * 180 / .pi } ?? 0 }
    private func deal() -> Fright {
        if Game.deck.isEmpty { Game.deck = Game.hasty ? [.still, .behind, .screamer, .crawler, .flash] : Fright.allCases.shuffled() }
        return Game.deck.removeLast()
    }
    /// Whether this phone's own flash was lit when the picture of `t` was taken.
    private func alight(_ t: Double) -> Bool {
        let at: Double = time - (clockMs() - t)
        guard link != nil else { return Int(at / BC_HALF) % 2 == 1 }
        let mine = Int32(table.place(slot)), n = Int32(table.count4)
        var k = max(0, Int(at / BC_HALF) - 3)
        while bc_when(mine, n, 0, k + 1) <= at { k += 1 }
        return k % 2 == 1
    }
    /// 0 to 1 and back: there within `rise` ms after `from`, and gone within `fall` ms before `to`.
    private func swell(_ now: Double, _ from: Double, _ to: Double, _ rise: Double, _ fall: Double) -> Double {
        let a: Double = max(0, min(1, (now - from) / rise)), z: Double = max(0, min(1, (to - now) / fall))
        return a * z
    }
    /// Its worst moment, always the same way: the sound and the face arrive in the same picture, with nothing just before them, because a small warning makes a fright smaller.
    private func burst(_ b: inout Beast, _ picture: String, _ name: String, _ size: Double, _ long: Double, _ now: Double, _ h: Double, _ calm: Bool) {
        if !b.worst { b.worst = true; b.since = now; cry(name, Double(b.at.x) / 200, now); adrenaline = min(1, adrenaline + 0.35) }
        let age: Double = now - b.since, come: Double = calm ? 1 : min(1, age / 140), ease: Double = 1 - (1 - come) * (1 - come)
        b.picture = picture; b.front = true; b.wide = 0.6
        b.half = h * size * (calm ? 0.8 : 0.78 + 0.22 * ease)
        b.shown = swell(now, b.since - (calm ? 0 : 300), b.since + long, calm ? 300 : 1, 120)
    }
    private func dress(_ was: Beast, _ now: Double, _ t: Double, _ w: Double, _ h: Double) {
        var b = was; let calm = UIAccessibility.isReduceMotionEnabled, age: Double = now - b.born
        if b.shot > 0 { if now - b.shot > 250 { depart(now); if b.mute { afterwards("breath", now) } } else { b.shown = was.shown > 0 ? 1 : 0; beast = b }; return }          // it falls apart where it was
        var inView = true
        if let d = b.dir {
            if let p = radar.find(d, at: t).point { b.at = Lens.bend(CGPoint(x: p.x * h / 1280, y: p.y * h / 1280), h) } else { inView = false }
        } else { b.at = CGPoint(x: b.shift * h, y: 0) }
        b.mirror = b.flip
        switch b.kind {
        case .screamer:
            // It stands somewhere for a moment. Then its face is right in front of you.
            guard inView else { return vanish() }
            let stands: Double = 900 * b.pace
            if age < stands || b.mute {
                b.picture = "figure"; b.half = h * 0.26; b.shown = swell(now, b.born, b.born + stands + (b.mute ? 700 : 80), 200, 80)
                if age > stands + 700 { return depart(now) }
            } else {
                burst(&b, "face", "scream", 0.2, 620, now, h, calm)
                if now - b.since > 620 { return depart(now) }
            }
        case .still:
            // Someone stands there with their back to you, and never moves while you look. Look away and back: now the head faces you, the body still doesn't. The next time nobody is there.
            #if targetEnvironment(simulator)
            if Rehearsal.isOn { inView = age.truncatingRemainder(dividingBy: 2000) < 1400 }          // no motion sensors there: as if somebody looked away
            #endif
            if inView { inView = abs(Double(b.at.x)) < w / 2 + h * 0.03 }
            b.picture = b.step == 0 ? "still" : "turned"; b.half = h * (b.step == 0 ? 0.19 : 0.26); b.shown = inView ? 1 : 0
            if inView {
                if b.since == 0 { b.since = now }
                b.last = now
                let stare: Double = now - b.since, patience: Double = 5000 * b.pace, left: Double = 1 - (stare - patience) / 3000
                b.worst = b.step == 1
                if b.worst, stare < 20 { adrenaline = min(1, adrenaline + 0.25) }
                b.shown = max(0, min(1, left))                  // whoever keeps staring sees it sink into the dark
                if b.shown == 0 { return depart(now) }
            } else {
                if b.since > 0, now - b.last > 350 {
                    if b.last - b.since > 400 { b.step += 1 }
                    b.since = 0
                    if b.step == 2 { depart(now); if !b.mute { afterwards("creak", now) }; return }
                }
                if age > 30000 { if b.step == 0 { frights -= 1 }; return depart(now) }          // you never turned that way
            }
        case .flash:
            // Only there while your own flash lights the room, closer every time. Then some seconds of nothing.
            let sizes = [0.09, 0.13, 0.19, 0.27], times = b.pace > 1 ? 4 : 3, lit = alight(t)
            if b.step < times {
                guard inView else { return vanish() }
                b.picture = "far"; b.half = h * sizes[b.step + 4 - times]
                if b.since == 0 { if lit, !b.lit, now > b.next { b.since = now } } else if calm ? now - b.since > 900 : !lit || now - b.since > 200 {
                    b.since = 0; b.step += 1; b.next = now + (b.step == times ? .random(in: 1300...2600) : .random(in: 550...1250))
                }
                b.shown = b.since == 0 ? 0 : calm ? swell(now, b.since, b.since + 900, 300, 300) : 1          // at most twice in a second
            } else if !b.worst, now < b.next { b.shown = 0 } else if b.mute { depart(now); return afterwards("breath", now) } else {
                if !b.worst { b.dir = radar.direction(up: lookUp, away: 2); b.at = .zero }          // wherever you look by now
                guard inView || !b.worst else { return vanish() }
                burst(&b, "near", "roar", 0.26, 760, now, h, calm)
                if now - b.since > 760 { return depart(now) }
            }
            b.lit = lit
        case .crawler:
            // On all fours at the end of the room. It comes in lunges, louder and larger, and slips out of the picture below you.
            let from: Double = 900 * b.pace, run: Double = age - from
            if b.step == 0 {
                guard inView else { return vanish() }
                let sizes = [0.055, 0.07, 0.092, 0.125, 0.17, 0.235], k = max(0, min(4, Int(run / 330)))
                let part: Double = run < 0 ? 0 : max(0, min(1, (run - Double(k) * 330) / 130))
                b.picture = "crawl"; b.wide = 0.9
                let grown: Double = sizes[k] + (sizes[k + 1] - sizes[k]) * part, slip: Double = calm ? 0 : max(0, run - 1650) / 160
                b.half = h * (calm ? 0.09 : grown)
                b.mirror = b.flip != (!calm && run > 0 && k % 2 == 1)                    // the other hand in front
                b.at.y += b.half * 0.35 + h * 0.6 * slip
                if run >= 0, b.since == 0 { b.since = now; cry("skitter", Double(b.at.x) / 200, now) }
                b.shown = calm ? swell(now, b.born, b.born + from + 1650, 300, 300) : swell(now, b.born, b.born + from + 1900, 300, 40)
                if run > 1810 { b.step = 1; b.shown = 0; b.next = now + .random(in: 650...1500); sound.cut(); if b.mute { depart(now); return afterwards("creak", now) } }
            } else if !b.worst, now < b.next { b.shown = 0 } else {
                if !b.worst { b.dir = radar.direction(up: lookUp, away: 2); b.at = .zero }
                guard inView || !b.worst else { return vanish() }
                burst(&b, "bite", "shriek", 0.24, 620, now, h, calm)
                let below: Double = calm ? 0 : 1 - min(1, (now - b.since) / 140)
                b.at.y += h * 0.12 * below          // up from below
                if now - b.since > 620 { return depart(now) }
            }
        case .behind:
            // First only breath, beside one ear. Then fingers around the edge of the picture on that side, and half a face. It is gone as soon as you turn. It never screams.
            let size: Double = h * 0.21, half: Double = size * 640 / 896, side: Double = b.flip ? 1 : -1, begins: Double = b.born + 2300 + 600 * b.pace
            if b.next == 0 { b.next = begins + 1300 + .random(in: 900...2200) }
            b.picture = "peek"; b.front = true; b.wide = 0.65; b.half = size
            var out: Double = max(0, min(1, (now - begins) / 1300)); out = out * out * (3 - 2 * out)
            if b.step == 0, now > b.next || out > 0.4 && abs(radar.turning.0) > 0.7 { b.step = 1; b.since = now }
            if b.step == 1 { out = min(out, max(0, 1 - (now - b.since) / 140)); if now - b.since > 160 { depart(now); if b.pace > 1.1 { afterwards("breath", now) }; return } }
            b.worst = out > 0.95
            b.shown = calm ? out : out > 0 ? 1 : 0
            let hidden: Double = calm ? 0 : (1 - out) * 2 * half, x: Double = side * (w / 2 - half + hidden)
            b.at = CGPoint(x: x, y: h * 0.02)
        }
        beast = b
    }

    // ---- the flashbang
    /// You shot the circle: the flashbang is yours. Nothing goes off until you press its button. You keep it when you are knocked out.
    private func pocket() {
        bangSky = nil; held = true; cat = skyCat; keepShut()
        if cat { sound.play("pickup"); haptics.play(.reload); badge("Copycat is yours", true); return show("Yours. Press the phone.", 2.5) }
        if classes { sound.play("pickup"); haptics.play(.reload); badge("\(kindOf(slot).moveName) is yours", true); return show("Yours. Its button is bottom left.", 2.5) }
        sound.play("pickup"); haptics.play(.reload); badge("Flashbang is yours", true); show("Yours. Press the lightning.", 2.5)
    }
    private func drop() { held = false; ready = false; cat = false; if me.moveTo != 0 { me.moveTo = 0; me.ward = 0 }; ambush = false }
    /// The button waits until your thumb has left that corner for a moment, so that fast tapping never sets it off.
    func keepShut() { heldAt = clockMs() }
    /// The button: everyone else sees white for a moment.
    func useBang() {
        guard held, ready, fighting else { return }
        if blind { return haptics.play(.dry, 0.6) }
        if me.trouble == 1 { haptics.play(.dry); return show("Your flash doesn’t light up, so you can’t use it. Let the phone cool down.", 3) }
        if !practice, !classes || kindOf(slot).move == .flashbang, !seats.contains(where: { s in s != slot && others[s].map { $0.dead == 0 && $0.prot <= time } ?? false }) { haptics.play(.dry); return show("Hits nobody now. You keep it.", 2.4) }
        if classes, kindOf(slot).move != .flashbang { if pick(.safe) == 3 { me.prot = 0 }; move(kindOf(slot).move); return publish() }
        let copy = cat; drop(); if me.prot > time, pick(.safe) == 3 { me.prot = 0 }
        if copy { light() } else { explode() }; publish()
    }
    private func explode() {
        bangAt = clockMs() + .random(in: classes ? Kind.every : Game.bangEvery); me.bang += 1; rush(0.2)
        haptics.play(.bang, 0.7); used("flashbang", by: slot)
        if practice { show("In a match, this happens to everyone else.", 3.5); return dazzled() }
        sound.play("flashbang", 0.55); badge("Flashbang", true); show("They’re blind. Go!", law.blind / 1000 + 0.6)
    }
    /// With the new moves on, more things can turn the screen white. While one white is still fading, another one never brings it back: that would look like blinking.
    private var fading: Bool { !blind && clockMs() - whiteTo < 600 && (on(.cat) || on(.clear)) }
    /// One flash, however many go off: a second one only makes it last longer.
    private func dazzled(_ word: String = "FLASHBANG") {
        if fading { return }
        let until = clockMs() + law.blind; blinds.append(clockMs().rounded()); blind = true; whiteWord = word; whiteTo = until; whiteMost = until + Game.patience; whiteAt = clockMs(); field?.dazzle(until)
        sound.play("flashbang"); sound.play("ringing", 1, after: 0.12); sound.muffle(260, law.blind / 1000 + 2.2); haptics.play(.bang); rush(0.5)
        clears(blinds.count)
    }
    private func clears(_ n: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, whiteTo - clockMs()) / 1000) {
            guard n == self.blinds.count, self.blind else { return }
            if self.whiteTo - clockMs() > 5 { self.clears(n) } else { self.blind = false; self.waitsUp = false }          // it had to wait for the phone to come up
        }
    }
    /// The Lab's idea "The white only clears while you hold your phone up": its time stands still while the phone points at the floor. One steady white, longer, and never a second one.
    private func hold(_ t: Double) {
        let past = min(300, max(0, t - whiteAt)); whiteAt = t
        guard blind, on(.clear), t < whiteTo else { if waitsUp { waitsUp = false }; return }
        let wait = low45 && whiteTo < whiteMost
        if wait { whiteTo = min(whiteMost, max(whiteTo + past, t + 300)); field?.dazzle(whiteTo) }          // always well ahead, or it would fade and come back
        if waitsUp != wait { waitsUp = wait }
    }

    // ---- the Lab's idea "Copycat"
    /// One that fizzes. n: the thrower's how-manieth. end: on this phone's clock. mine: how this phone was held at that moment, 0 not known yet, 1 up, 2 down. safe: it can't do anything to this player.
    private struct Fizz { var n: Int, end: Double, mine = 0, safe = false, use = -1 }
    private var fizz: [Int: Fizz] = [:], buzzed = 0
    /// How this phone is held. No motion sensors, no answer: then it counts as up.
    private var pose: Int { (radar.tilt ?? 0) < Game.hang ? 2 : 1 }
    /// You pressed. From now on it can't be taken back.
    private func light() {
        bangAt = clockMs() + .random(in: Game.bangEvery); me.cat += 1; me.catAt = time + Game.fuse; me.catLow = 0; rush(0.2)
        badge("Copycat", true); let i = used("copycat", by: slot)
        lit(slot, Fizz(n: me.cat, end: clockMs() + Game.fuse, use: i), 1)
    }
    private func lit(_ s: Int, _ f: Fizz, _ loud: Float) {
        fizz[s] = f; if sign.map({ $0.low != nil || $0.end > f.end }) ?? true { sign = Sign(end: f.end) }
        sound.fizz(loud); haptics.play(.fizz)
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, f.end - clockMs()) / 1000) { self.decided(s, f.n, f.end) }
    }
    /// The fizz is over: this is how you held your phone.
    private func decided(_ s: Int, _ n: Int, _ end: Double) {
        guard var f = fizz[s], f.n == n, f.end == end, f.mine == 0 else { return }
        let p = pose; f.mine = p; f.safe = !fighting || s != slot && time <= me.prot; fizz[s] = f
        if f.use >= 0, f.use < uses.count { uses[f.use].mine = p }
        if sign?.end == end { sign?.low = p == 2; DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if self.sign?.end == end { self.sign = self.nextSign } } }
        guard s == slot else { if let o = others[s] { copied(s, o) }; return }
        fizz[s] = nil
        guard fighting else { return tell(f.use, "over") }
        if practice { if p == 1 { dazzled("COPYCAT") } else { field?.kick(.hurt); sound.play("hurt"); haptics.play(.hurt) }; return show(p == 1 ? "In a match, this happens to everyone else who points ahead." : "In a match, this happens to everyone else who points at the floor.", 3.5) }
        me.catLow = p; sound.play(p == 1 ? "flashbang" : "hit", 0.55); haptics.play(.bang, 0.7); publish()
        let caught = me.cat, r = round
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {          // by then everyone's answer is here
            guard r == self.round, caught == self.me.cat, self.fighting, self.catHits == 0 else { return }
            self.show(self.others.count == 1 ? "They held it the other way." : "Nobody held it like you.", 2)
        }
        catHits = 0
    }
    private var catHits = 0
    /// The next fizz that isn't decided yet, if there is one.
    private var nextSign: Sign? { fizz.values.filter { $0.mine == 0 }.map(\.end).min().map { Sign(end: $0) } }
    /// News of another player's Copycat: it began to fizz, it was put out, or they held their phone like this.
    private func copied(_ s: Int, _ p: Player) {
        let key = "c\(s)"
        if p.cat > fed[key] ?? 0 {
            fed[key] = p.cat; let left = p.catAt - time
            // Nobody is hit without a warning: news that came too late counts for nothing.
            guard p.catAt > 0, p.catLow == 0, left > Game.fair, left < Game.fuse + 500 else { if left > -5000 { tell(used("copycat", by: s, at: p.catAt > 0 ? p.catAt - Game.fuse : nil), p.catAt > 0 ? "heard too late" : "put out") }; return }
            let i = used("copycat", by: s, at: p.catAt - Game.fuse)
            guard fighting else { return tell(i, "out") }
            lit(s, Fizz(n: p.cat, end: clockMs() + left, use: i), 0.5)
        }
        guard let f = fizz[s], f.n == p.cat else { return }
        if p.catAt == 0 { fizz[s] = nil; tell(f.use, "put out"); if fizz.isEmpty { sound.fizz(0) }; if sign?.low == nil { sign = nextSign }; return }          // they were knocked out first. Later than that it has been decided, for everyone alike
        guard p.catLow > 0, f.mine > 0 else { return }
        fizz[s] = nil; if f.use >= 0, f.use < uses.count { uses[f.use].theirs = p.catLow }
        guard !f.safe, fighting, clockMs() - f.end < 1000 else { return tell(f.use, "safe or out") }
        guard p.catLow == f.mine else { return tell(f.use, "other way") }
        if f.mine == 1, fading { return tell(f.use, "white was just over") }
        me.same[s] += 1
        if f.mine == 1 { tell(f.use, "white"); dazzled("COPYCAT"); show("Same as them.", law.blind / 1000 + 1); return publish() }
        if me.life > Game.catFloor { tell(f.use, "life"); let had = me.life; me.life = max(Game.catFloor, had - 50); badge("-\(had - me.life) life", false); sting(s) } else if law.bullets > 0 {
            tell(f.use, "bullets"); hurtAt = clockMs(); field?.kick(.near, from: side(s) ?? 0); sound.play("hurt"); haptics.play(.hurt); rush(0.3); if ammo > 0 { ammo = 0; unhint(); reloadSky = nil; ammoBadge("All bullets lost", false) }
            let r = round; DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if r == self.round { self.empty() } }          // after the words that say why
        } else { tell(f.use, "nothing left to take") }
        show("Same as them.", 1.6); publish()
    }
    /// Everything that fizzes is over: a new match, the result, or you are out.
    private func snuff() {
        if let f = fizz[slot], f.mine == 0, me.catAt > 0 { me.catAt = 0; tell(f.use, "put out") }
        for (s, f) in fizz where s != slot { tell(f.use, "out") }
        if !fizz.isEmpty { sound.fizz(0) }
        fizz = [:]; if sign != nil { sign = nil }
    }

    // ---- what happened after something new was used, for the log
    /// One flashbang, one Copycat, or a shot heard with "Loud means close", and what this phone's player did in the next 10 seconds. Every phone writes its own, so two logs together show both sides.
    /// at: on the host's clock. by: who used it. mine, theirs: 1 phone up, 2 phone down. life: before and after. tilt and far: once a second, how the phone points (-1 the floor, 1 the ceiling) and how many metres away the other one is. low, white: ms with the phone at the floor, and without seeing. out: ms until knocked out.
    struct Use: Codable { var what = "", at = 0.0, by = 0, end = "", mine = 0, theirs = 0, step = 0, metres: Double? = nil, life: [Int] = [], tilt: [Double] = [], far: [Double] = [], turned = 0.0, shots = 0, hits = 0, got = 0, reloads = 0, low = 0.0, white = 0.0, out: Double? = nil, long = 0.0 }
    private(set) var uses: [Use] = []
    private struct Watch { var i: Int, from: Double, next: Double, turned: Double, was: Player }
    private var watched: [Watch] = [], followAt = 0.0
    @discardableResult private func used(_ what: String, by s: Int, at: Double? = nil, step: Int = 0, metres: Double? = nil) -> Int {
        guard !practice, uses.count < 300 else { return -1 }
        uses.append(Use(what: what, at: (at ?? time).rounded(), by: s, step: step, metres: metres, life: [me.life]))
        watched.append(Watch(i: uses.count - 1, from: clockMs(), next: clockMs(), turned: turned, was: me)); return uses.count - 1
    }
    private func tell(_ i: Int, _ end: String) { if i >= 0, i < uses.count { uses[i].end = end } }
    /// Ten times a second.
    private func follow(_ t: Double) {
        let past = min(300, max(0, t - followAt)); followAt = t
        for j in watched.indices.reversed() {
            let w = watched[j]
            if low45, me.dead == 0 { uses[w.i].low += past }; if blind { uses[w.i].white += past }
            if me.dead > 0, uses[w.i].out == nil { uses[w.i].out = (t - w.from).rounded() }
            if t >= w.next {
                watched[j].next += 1000; uses[w.i].tilt.append(((radar.tilt ?? 0) * 100).rounded() / 100)
                let s = w.i < uses.count && uses[w.i].by != slot ? uses[w.i].by : others.keys.min() ?? 0
                uses[w.i].far.append(((distance.metres(s, age: 2500) ?? -1) * 10).rounded() / 10)
            }
            if t - w.from >= 10000 { sum(j, t) }
        }
    }
    private func sum(_ j: Int, _ t: Double) {
        let w = watched.remove(at: j)
        uses[w.i].turned = ((turned - w.turned) * 10).rounded() / 10; uses[w.i].shots = me.shot - w.was.shot; uses[w.i].hits = me.hit - w.was.hit; uses[w.i].got = me.got - w.was.got; uses[w.i].reloads = me.rel - w.was.rel
        uses[w.i].life.append(me.life); uses[w.i].low.round(); uses[w.i].white.round(); uses[w.i].long = (t - w.from).rounded()
    }

    #if targetEnvironment(simulator)
    /// For the automatic checks: something in your pocket, the next circle now, and the picture of a fizz that waits for its photograph.
    func give(_ copycat: Bool) { bangSky = nil; held = true; cat = copycat; ready = true }
    /// So many bullets left. The phone too hot for its flash, or not. A white that lasts.
    func leave(bullets n: Int) { ammo = n; unhint(); if n == 0 { empty() } }
    private var stoodAt = 0.0, lastSky: Sky?
    /// As if the reload had ended right now: a slow Mac needs longer than the short moment after it.
    func justLoaded() { if let s = lastSky { loadedSky = s }; loadedAt = clockMs() }
    func mend() { me.life = fullLife(slot); publish() }
    func heat(_ hot: Bool) { trouble(hot ? 1 : 0) }
    func whiten(_ s: Double) { dazzled(); whiteTo = clockMs() + s * 1000; whiteMost = whiteTo; field?.dazzle(whiteTo) }
    func hurry(_ s: Double = 0) { bangAt = clockMs() + s * 1000 }
    func pretend(_ low: Bool?) { sign = low.map { _ in Sign(end: clockMs() + 20000) } }
    #endif
    /// The Lab's idea "Loud means close": 1 in your room, 2 the next one, 3 far away, 0 not measured just now.
    private var steps: [Int: Int] = [:]
    private func nearby(_ s: Int) -> (step: Int, metres: Double?) {
        guard let m = distance.metres(s, age: 2500) else { return (0, nil) }
        let was = steps[s] ?? 0, a = Game.here + (was == 1 ? 0.4 : was > 1 ? -0.4 : 0), b = Game.beyond + (was == 3 ? -0.4 : was > 0 ? 0.4 : 0)          // it doesn't jump back and forth on the line
        let n = m < a ? 1 : m < b ? 2 : 3; steps[s] = n
        return (n, (m * 10).rounded() / 10)
    }
    /// Another player fired.
    private func report(_ s: Int, _ side: Float) {
        let gun = classes && kindOf(s).id > 0 ? "-\(kindOf(s).id)" : ""          // you hear which class it was
        guard on(.loud) else { return sound.play("far" + gun, 1, side: side) }
        let a = nearby(s)
        #if targetEnvironment(simulator)
        Rehearsal.heard.append(a.step)
        #endif
        sound.play(["far", "near", "far", "away"][a.step] + gun, a.step == 2 ? 0.55 : 1, side: side)          // each step at least 5 dB softer than the one before, and duller
        if !watched.contains(where: { uses[$0.i].what == "shot heard" }) { used("shot heard", by: s, step: a.step, metres: a.metres) }
    }
    private func arm(_ t: Double) {
        if held { if !ready, t - heldAt > 700 { ready = true }; bangSky = nil; return }          // one at a time
        let copies = on(.cat) && fighting && !law.range && !classes, every = classes ? Kind.every : Game.bangEvery
        guard classes ? fighting && !moving : armed || copies else { bangSky = nil; return }          // the wait goes on while you're out. It used to start again, and then the next one came within seconds
        if let s = bangSky { if t - s.born > Game.bangStays { bangSky = nil; bangAt = t + .random(in: every) / 2 }; return }
        if bangAt == 0 { bangAt = t + .random(in: copies ? Game.catFirst : classes && !practice ? Kind.first : Game.bangFirst) }
        if t > bangAt, !blind, ammo > 0 || reloadSky?.spoken != true, let d = spot(Game.bangUp, besides: lifeSky) { skyCat = copies && (catNext || !armed); catNext = !skyCat; bangSky = Sky(dir: d, born: t); sound.play("tick", 1.2); show((skyCat ? "Copycat" : classes ? kindOf(slot).moveName : "Flashbang") + "! Shoot it.", 2.5) }
    }
    /// A place in the room, not on top of the other circle.
    private func spot(_ up: Double, besides s: Sky?) -> [Double]? {
        var d = radar.direction(up: up, away: Game.lifeAway)
        for _ in 0..<8 { guard let a = d, let b = s?.dir, a[0] * b[0] + a[1] * b[1] + a[2] * b[2] > 0.85 else { break }; d = radar.direction(up: up, away: Game.lifeAway) }
        return d
    }

    // ---- life and revival
    /// How a hit feels that doesn't knock you out.
    private func sting(_ from: Int) {
        hurtAt = clockMs(); field?.kick(.hurt, from: side(from) ?? 0); rush(0.45); smart()
    }
    private func smart() { if pick(.hurt) != 1 { lens.crack(1); sound.play("crack", 1, after: 0.03) }; sound.play("hurt"); sound.play("pain", 1, after: 0.09); sound.play("kick"); sound.play("buzz", 1, after: 0.05); haptics.play(.hurt); sound.muffle(550, 1.8) }
    private func hurt(_ from: Int, _ amount: Int) {
        let n = nameOf(from), had = me.life, held = time < me.moveTo ? min(me.ward, amount) : 0
        me.got += max(1, min(amount, had + held) / max(1, harm(from)))
        // The shield takes it first. What it can't take goes to your life.
        if held > 0 {
            me.ward -= held; sound.play("block"); haptics.play(.near); badge("-\(held) shield" + (n == "Them" ? "" : ", " + n), false)
            if me.ward == 0 { me.moveTo = 0; if let i = uses.lastIndex(where: { $0.what == "shield" && $0.by == slot }) { tell(i, "broken") }; sound.play("shatter"); haptics.play(.hurt); show("Your shield broke.", 1.5) }
            if held == amount { return publish() }
        }
        hurtAt = clockMs(); me.life = max(0, had + held - amount); badge("-\(had - me.life) life" + (n == "Them" ? "" : ", " + n), false); field?.kick(.hurt, from: side(from) ?? 0, weight: Double(had - me.life) / 30); rush(0.45)
        if me.life > 0 {
            // A scratch from a gun that fires fast isn't a wound: no crack in the glass, and quieter.
            if classes, (had - me.life) * 14 < fullLife(slot) { sound.play("hurt", 0.55); haptics.play(.near) } else { smart() }
            return publish()
        }
        mayEnd = on(.fall) && law.kos > 0 && table.ko[from] + 1 >= law.kos ? clockMs() + 600 : 0
        grudge = from; me.kod[from] += 1; me.dead = time + law.out; cut = 0; shaken = 0
        if moving { me.moveTo = 0; me.ward = 0 }; ambush = false
        torch.stop(); link?.clearChanges(); if lifeSky != nil { seenLife = table.pickN - 1 }; clearSky(); blind = false
        if pick(.voice) > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + (Sounds.silent("death", picks) ? 0.45 : 1.7)) { if self.me.dead > 0, self.table.ph == .play { self.sound.speak("You died.") } } }
        sound.play("down"); sound.play("death", 1, after: 0.06); sound.play("pulse", 0.7, after: 0.35); haptics.play(.out); sound.muffle(420)
        show(theyAre(from, "They", "") .trimmingCharacters(in: .whitespaces) + " knocked you out." + [" Shake to get up faster.", " Tap to get up faster.", " Shake or tap to get up faster.", ""][pick(.up)], 0)
        publish()
    }
    private func revive() {
        lens.crack(0); adrenaline = 0.35; loadTo = 0; me.dead = 0; cut = 0; shaken = 0; me.life = fullLife(slot); ammo = full; bangAt = max(bangAt, clockMs() + Game.bangRest)
        me.prot = law.safe > 0 ? time + law.safe : 0; big = ""
        flash(); sound.play("revive"); haptics.play(.revive); sound.muffle(420, 1.6)
        show(me.prot == 0 ? "You’re up." : pick(.safe) == 3 ? "You’re up. Safe until you fire." : "You’re up. Safe for \(Int(law.safe / 1000)) seconds."); publish()
    }
    /// Keep flashing while you're in the match and on your feet.
    private func flash() { if link != nil, table.ph == .count || table.ph == .play, me.dead == 0, !falling, !away, !dark, me.rd == table.rd { torch.setLevel(power); torch.run(slot: table.place(slot), players: table.count4, start: 0) } }

    private func pulse() {                                     // ten times a second
        let t = clockMs()
        #if targetEnvironment(simulator)
        if falling, Rehearsal.frozen { fallTo += 100; Rehearsal.held += 100 }          // a picture is being taken
        if Rehearsal.story == "taps" {          // and there everything that ends by itself waits for its picture, however slow the Mac is
            let d = min(3000, t - stoodAt); stoodAt = t
            if Rehearsal.waiting { if loading { loadTo += d } else if t - d - loadedAt < 420 { loadedAt += d }; if me.moveTo > 0 { me.moveTo += d }; if me.dead > 0 { me.dead += d }; if blind { whiteTo += d; whiteMost += d; field?.dazzle(whiteTo) }; if falling { fallTo += d }; if table.ph == .count { table.at += d } }
        }
        #endif
        if falling, t >= fallTo, table.ph != .play || t > fallTo + 4000 { falling = false; if table.ph == .end { curtain() } }          // the numbers can be late
        if call != nil, calledRd != table.rd { calledRd = table.rd; calls += 1; sound.play("tick", 1.4); haptics.play(.tick) }          // once for each result, and never again
        if table.ph == .play, me.dead > 0, !falling { let left = me.dead - cut - time; if left <= 0 { revive() } else { let n = "\(Int((left / 1000).rounded(.up)))"; if big != n { big = n } } }
        if me.moveTo > 0, time >= me.moveTo { moved() }
        fill()
        // Your heart: from about 60 beats a minute to 150. You hear it once you're in trouble, and feel it when you're nearly out.
        if fighting, !practice, t - beatAt > 60000 / (60 + 90 * adrenaline) {
            beatAt = t
            if adrenaline > 0.3 { field?.beat(min(1, adrenaline * 1.1)) }
            if on(.heart), !low, adrenaline <= 0.5, table.ph == .play, (1...10).contains(left) || table.rules.kos > 1 && table.ko.contains(table.rules.kos - 1) { sound.play("heart", 0.65) }          // one more knockout decides, or the last seconds: you hear it, and nothing else changes
            if on(.heart), low || adrenaline > 0.35 { if low || adrenaline > 0.5 { sound.play("heart", low ? 1 : Float(0.55 * adrenaline)) }; haptics.play(.beat, low ? 1 : Float(adrenaline * 0.6)) }
        }
        if t - paceAt > 700 { paceAt = t; sound.setPace(Float(adrenaline)) }
        let clock = table.ph == .play && table.rules.minutes > 0 && table.stop > 0 ? max(0, Int(((table.stop - time) / 1000).rounded(.up))) : -1
        if clock != left { left = clock; if clock == 30, on(.finale) { show("Last 30 seconds: one hit knocks out.", 3); sound.play("tick", 1.4); haptics.play(.tick) }; if clock == 10, pick(.voice) == 2 { sound.speak("Ten seconds.") }; if clock == 0 { show("Time’s up.", 0); sound.play("knockout"); haptics.play(.knockout) } else if clock > 0, clock < 6 { sound.play("tick", 1.4); haptics.play(.tick) } }
        if table.ph == .count { let n = Int(((table.at - time) / 1000).rounded(.up)); if n > 0, n < 4, big != "\(n)" { big = "\(n)"; if n == 3 { say = "" }; sound.play("tick"); haptics.play(.tick) } else if n > 3, law.start > 4000 { let s = "Spread out. It starts in \(n) seconds."; if say != s { say = s } } }
        let floor = pose == 2; if floor != low45 { low45 = floor }
        hold(t); follow(t)
        if !fizz.isEmpty { buzzed += 1; if buzzed % 2 == 0, fizz.values.contains(where: { $0.mine == 0 }) { haptics.play(.fizz) }; for (s, f) in fizz where t - f.end > 1500 { fizz[s] = nil; tell(f.use, "no answer") } }
        extras(t)
        offer()
        arm(t)
        if hint == 0, fighting, !blind, law.bullets > 0, ammo <= 0, !loading, pick(.load) != 2, clockMs() - vainFrom > Game.arrowAfter { hint = 1; stops["empty: arrow, by itself", default: 0] += 1 }
        if t - healthAt > 1000 { healthAt = t; checkUp() }
        if practice, pick(.life) > 0, lifeSky == nil, t > Double(seenLife), t - seenAt > 9000 { seenLife = Int(t) + 22000; if let d = spot(Game.lifeUp, besides: bangSky) { lifeSky = Sky(dir: d, born: t) } }
        if let s = lifeSky, t - s.born > Game.lifeStays { lifeSky = nil }
        sound.setMood(!playing ? .off : me.dead > 0 ? .down : table.ph == .play && on(.heart) && (low || adrenaline > 0.72) ? .hard : .calm)
        let turn = radar.turning
        if playing, t - clothAt > 650, hypot(turn.0, turn.1) > 2.6 { clothAt = t; sound.play("cloth") }
        if table.ph == .play, me.dead == 0, test == nil, ammo > 0, !blind, !quiet, silent.isEmpty, lifeSky == nil, bangSky == nil, t - seenAt > 8000, t - hintAt > 14000, !facing { hintAt = t; show(Game.turn, 3) }
        if link?.host == true { referee() }
    }

    /// Something bright is near the middle: that may be their flash, so nobody is told to turn away from it.
    private var facing: Bool { let r = 0.25 * 720; return radar.spots.contains { hypot($0.x, $0.y) < r } }

    /// Once a second: how the phone is doing. Draws less finely before it gets slow, and writes it down for the log.
    private var healthAt = 0.0
    private func checkUp() {
        let r = lens.report(), i = ProcessInfo.processInfo, heat = i.thermalState
        lens.adapt(r.work, heat)
        if link != nil {
            if table.ph == .lobby || table.ph == .end || distance.worked > 0 { distance.meet(others.keys.sorted()) }          // iOS asks for permission the first time: never in the middle of a match
            if table.ph == .lobby || table.ph == .end || me.dead > 0, let b = camera.brightness { ambient = ambient.suffix(6) + [b] }
        }
        let seen = radar.count.frames; defer { framesAt = seen }
        radar.health([r.work, Double(r.drawn), Double(r.left), r.fine, Double(heat.rawValue), i.isLowPowerModeEnabled ? 1 : 0, Double(max(0, seen - framesAt)), Double(camera.lost), Double(UIDevice.current.batteryLevel), Double(power), camera.missed])
    }
    private var framesAt = 0
    /// Ways of playing that are switched on in the Lab.
    private func extras(_ t: Double) {
        guard fighting else { floorAt = 0; return }
        if on(.heal), me.life < fullLife(slot), t - hurtAt > 6000, t - healAt > 1000 { healAt = t; me.life = min(fullLife(slot), me.life + 5); if me.life % 25 == 0 { lens.crack(-1) }; publish() }
        if pick(.reload) == 1, law.bullets > 0, ammo < full, let up = radar.tilt, up < -0.7 { if floorAt == 0 { floorAt = t } else if t - floorAt > 500 { floorAt = 0; reload() } } else { floorAt = 0 }
    }

    // ---- the match
    private func newRound() {
        playedOn(); ad = false; adDue = false; shotsFrom = shots.count
        me = fresh(); me.rd = table.rd; round = table.rd; quick = []; ringAt = [:]; there = 0; lost = 0; losses = 0; fellAt = [:]; grudge = nil; hurtAt = 0; firedAt = 0; over = ""; falling = false; stops = [:]; toLoad = []; unhint()
        // Joining a match that is already going: hits from before were meant for someone else.
        late4 = table.ph == .play ? Set(0..<4) : []; if table.ph == .play { me.prot = time + Game.safe }
        radar.reset(players: max(2, table.seats.filter { $0 }.count), me: slot); flashFrom = [:]; met = []; late = []; lens.crack(0); adrenaline = 0; loadTo = 0; ammo = full; taken = [0, 0, 0, 0]; fed = [:]; clearSky(); bangAt = 0; catNext = true; drop(); blind = false; blinds = []; protectedAt = 0; uses = []; watched = []; steps = [:]; catHits = 0
        seenLife = table.pickN; seenAt = clockMs() + 4000; hintAt = seenAt; waiting = false; sound.muffle(16000)
        camera.start { _ in }                                             // takes over another number of pictures a second, if chosen
        test = law.range ? Accuracy { [weak self] s in self?.show(s, 0) } : nil
        flash(); publish()
    }
    private func heard(_ s: Int, _ p: Player) {
        let was = others[s]; others[s] = p; called[s] = p.name
        if p.again == -1, was?.again != -1, table.ph == .end { mark { $0.theirs = true } }
        if known[s] != p.id {                                             // someone new in this place: their totals start from nothing
            known[s] = p.id; taken[s] = 0; for k in ["s", "n", "k", "b", "c", "g"] { fed[k + "\(s)"] = nil }
            for a in 0..<4 { kod[s * 4 + a] = 0 }
            // A lost phone that comes back to another place still brings its old totals: they were counted there already.
            if table.ph == .play, p.rd == table.rd { taken[s] = p.dmg[slot]; fed["k\(s)"] = p.kod[slot]; fed["b\(s)"] = p.bang; fed["c\(s)"] = p.cat; fed["g\(s)"] = p.same[slot]; for a in 0..<4 { kod[s * 4 + a] = p.kod[a] } }
            if link?.host == true, table.ph == .play, table.ko[s] != 0 { var t = table; t.ko[s] = 0; decide(t) }
        }
        if screen == .game, let was, was.trouble != p.trouble, table.ph == .play || table.ph == .count { let n = nameOf(s) == "Them" ? "Their" : nameOf(s) + "’s"; if p.trouble == 1 { show("\(n) flash is off. They can’t fire until it works.", 3) } else if p.trouble == 2 { show(theyAre(s, "They left the app for a moment", "left the app for a moment"), 3) } }
        if p.dead > 0, was?.dead == 0 { fellAt[s] = clockMs() }
        if p.dead > 0 && was?.dead == 0 || p.rd != was?.rd { radar.gone(s); flashFrom[s] = nil }
        // They went dark on purpose, or put a shield up.
        if classes, table.ph == .play, p.rd == table.rd, p.moveTo > 0, was.map({ $0.moveTo == 0 || $0.moveTo + 1000 < p.moveTo }) ?? true, p.moveTo > time {
            let hid = Kind.of(p.kind).move == .hide; used(hid ? "hide" : "shield", by: s)
            if hid { radar.gone(s); flashFrom[s] = nil; ringAt[s] = nil }
            sound.play(hid ? "cloak" : "ward", 0.45, side: Float(side(s) ?? 0)); if fighting, !blind { show(hid ? theyAre(s, "They went dark", "went dark") : theyAre(s, "Their shield is up", "has the shield up"), 1.6) }
        }
        if classes, table.ph == .play, let was, was.rd == p.rd, was.ward > 0, p.ward == 0, p.dead == 0, was.moveTo - time > 200 { sound.play("shatter", 0.5, side: Float(side(s) ?? 0)); if fighting, !blind { show(theyAre(s, "Their shield broke", "lost the shield"), 1.4) } }
        if table.ph == .play, p.rd == table.rd, me.rd == table.rd { felt(s, p) }
        if link?.host == true { referee() }
    }
    /// Where an opponent is on the screen, -0.9 left to 0.9 right. nil: not in view, so nobody knows.
    private func side(_ s: Int) -> Double? { circles.first { $0.light.who == s }.map { max(-0.9, min(0.9, $0.light.x / 200)) } }
    /// What another player's news means for you.
    private func felt(_ s: Int, _ p: Player) {
        let n = p.dmg[slot]
        if late4.remove(s) != nil { taken[s] = n; fed["k\(s)"] = p.kod[slot]; fed["b\(s)"] = p.bang; fed["c\(s)"] = p.cat; fed["g\(s)"] = p.same[slot] }
        if p.bang > fed["b\(s)"] ?? 0, fighting {
            let i = used("flashbang", by: s); tell(i, time > me.prot ? "white" : "safe")
            if time > me.prot { dazzled(); show(theyAre(s, "They set off a flashbang", "set off a flashbang"), law.blind / 1000 + 1) } else { sound.play("flashbang", 0.3) }          // safe is safe
        }
        fed["b\(s)"] = max(fed["b\(s)"] ?? 0, p.bang)          // older news that arrives late must not count twice
        if time > me.prot, !law.range, me.dead == 0, !falling, n > taken[s] { hurt(s, n - taken[s]) }
        taken[s] = max(taken[s], n)
        copied(s, p)
        if p.same[slot] > fed["g\(s)"] ?? 0 { catHits += 1; fed["g\(s)"] = p.same[slot]; if fighting { show(me.catLow == 2 ? "Got them. Go!" : "They’re blind. Go!", 2); haptics.play(.hit) } }          // your Copycat found them the same way
        if let had = fed["s\(s)"], p.shot > had { let c = circles.first { $0.light.who == s }; report(s, Float(c.map { max(-0.8, min(0.8, $0.light.x / 360 * 0.8)) } ?? 0)) }      // you hear them fire
        fed["s\(s)"] = p.shot
        if let had = fed["n\(s)"], p.near[slot] > had, me.dead == 0 { sound.play("whiz", 1, after: 0.03, side: Float(side(s) ?? 0)); haptics.play(.near); field?.kick(.near, from: side(s) ?? 0); rush(0.14) }
        fed["n\(s)"] = p.near[slot]
        if p.kod[slot] > fed["k\(s)"] ?? 0 { kills += p.kod[slot] - (fed["k\(s)"] ?? 0); sound.play("knockout"); sound.play("theirs", 1, after: 0.08); sound.play("kick", 1, after: 0.06); sound.play("kick", 0.8, after: 0.3); haptics.play(.knockout); field?.mark(s, true, 0); prize(); if pick(.voice) == 2 { sound.speak(theyAre(s, "They’re out.", "is out.")) }; if me.dead > 0 { badge(theyAre(s, "They’re out", "is out"), true) } else { show(theyAre(s, "They’re out", "is out")) } }          // both down: your red screen keeps saying who got you
        fed["k\(s)"] = max(fed["k\(s)"] ?? 0, p.kod[slot])
    }
    private func prize() {
        guard me.dead == 0 else { return }
        if pick(.prize) == 1, me.life < fullLife(slot) { lens.crack(-1); me.life = min(fullLife(slot), me.life + Game.lifeGain); badge("+\(Game.lifeGain) life", true) }
        if pick(.prize) == 2, law.bullets > 0 { loadTo = 0; ammo = full; reloadSky = nil; ammoBadge("+\(full) bullets", true) }
        if pick(.prize) > 0 { publish() }
    }
    private func onTable(_ t: Table) {
        let before = table; if t != table { table = t }
        if t.seats != before.seats { radar.players(t.count4); if t.ph == before.ph, t.rd == before.rd { flash() } }          // someone came or left: everyone's moment moves up
        if link?.host == false { for s in 0..<4 where s != slot && !t.seats[s] && others[s] != nil { others[s] = nil; radar.gone(s) } }          // they left
        if (t.ph == .count || t.ph == .play), me.rd != t.rd { newRound() }
        if t.ph == .play {
            if before.ph != .play {
                big = ""; sound.play("tick", 1.4); haptics.play(.tick)
                if let test { test.ask() } else { show("Find their flash. Red circle: that’s them.", 3.5) }
                for (s, p) in others where p.rd == t.rd { felt(s, p) }
            }
            offer()
            fall(t)
            if t.pickWho == -2, lifeSky != nil { lifeSky = nil }
            if t.pickWho >= 0, fed["pick"] != t.pickN { fed["pick"] = t.pickN; lifeSky = nil; if t.pickWho == slot { if me.dead == 0 { gain() } } else { if me.dead == 0 { show(theyAre(t.pickWho, "They got the life", "got the life")) } } }
        }
        if t.ph == .lobby, before.ph != .lobby { if before.ph == .play { write(t.note) }; falling = false; torch.stop(); link?.clearChanges(); me = fresh(); over = ""; big = ""; loadTo = 0; ammo = full; clearSky(); drop(); blind = false; lens.crack(0); sound.muffle(16000); publish() }
        if t.ph == .end, before.ph != .end {
            fall(t); torch.stop(); link?.clearChanges(); if !falling { me.dead = 0 }; clearSky(); drop(); blind = false; big = ""; say = ""; sound.muffle(16000)
            guard me.rd == t.rd else { return }                               // you only just came in: this was not your match
            if !falling { curtain() }; finished(t); write()
            changes = Lab.words(Lab.shared(t.rules.lab)) + Lab.words(lab.filter { Opt(rawValue: $0.key)?.shared == false })
            let s = quick.sorted(); Lab.add(Lab.Match(changes: changes, shots: me.hit + me.miss, hits: me.hit, circle: s.isEmpty ? -1 : s[s.count / 2], result: winner))
        }
    }
    /// The result opens.
    private func curtain() { me.dead = 0; let good = table.win == slot || table.win < 0; sound.play(good ? "pickup" : "down"); haptics.play(good ? .knockout : .hurt) }
    /// The Lab's idea "Last fall": after a deciding knockout the loser sees only red for 4 seconds, and the others keep the room, before the result opens. A match that ends by the clock has none.
    private func fall(_ t: Table) {
        guard t.rules.pick(.fall) == 1, t.rules.kos > 0, !t.rules.range, t.stop > 0, t.win >= 0, me.rd == t.rd, fallRd != t.rd else { return }
        fallRd = t.rd; let rest = min(4000, t.stop + 4000 - time)
        guard rest > 500 else { return }
        falling = true; fallTo = clockMs() + rest
        torch.stop(); link?.clearChanges(); clearSky(); blind = false; lens.crack(0)
    }
    /// A life is up for grabs. Whoever is out when it comes sees it as soon as they are up again, if it is still there.
    private func offer() {
        guard link != nil, table.ph == .play, table.pickN > seenLife, table.pickWho == -1, me.dead == 0, !stopped, let d = spot(Game.lifeUp, besides: bangSky) else { return }
        seenLife = table.pickN; lifeSky = Sky(dir: d, born: clockMs()); sound.play("tick", 1.2); haptics.play(.tick); show(me.life < fullLife(slot) ? "Life! Shoot it first." : "Life! Shoot it before they do.", 2)
    }
    /// Host: nobody else can be heard any more.
    var deserted: Bool { others.keys.allSatisfy { silent.contains($0) } }
    func again() {
        if link?.host == true, others.isEmpty || deserted && waiting { var t = table; t.ph = .lobby; t.note = "Everyone else left."; waiting = false; return decide(t) }
        guard !ad else { return }
        if noted == table.rd, !diary.isEmpty, me.again == 0, !others.values.contains(where: { $0.again == table.rd || $0.again == -1 }) { diary[diary.count - 1].first = true }
        // Whoever has a break says so: the others are asked at once, and nothing begins without this phone.
        if adDue, !others.isEmpty { ad = true; adDue = false; clock.shown(); mark { $0.ad = 1 }; me.again = -1; return publish() }          // it counts from the moment it is on the screen, however it ends
        waiting = true; me.again = table.rd; publish()
    }

    // ---- host only: the referee
    func begin() {
        guard link?.host == true, others.count >= 1 else { return }
        var t = table; t.rules = Rules(lab: Lab.shared(lab)); t.ph = .count; t.rd += 1; t.at = time + t.rules.start; t.win = -1; t.pickN = 0; t.pickWho = -1; t.ko = [0, 0, 0, 0]; t.note = ""; t.stats = []; t.titles = []; t.stop = t.rules.minutes > 0 && !t.rules.range ? t.at + Double(t.rules.minutes) * 60000 : 0; t.seats = (0..<4).map { $0 == 0 || others[$0] != nil }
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
                if t.pickN > 0, t.pickWho == -1, now > lifeEnd { t.pickWho = -2 }          // nobody got it
                if t.rules.pick(.life) == 0 {} else if t.pickN == 0 || t.pickWho != -1 {
                    if nextLife == 0 { nextLife = now + .random(in: t.rules.pick(.life) == 2 ? Game.lifeOften : Game.lifeEvery) }
                    if now > nextLife, ids.contains(where: { all[$0]!.dead == 0 && all[$0]!.life < fullLife($0) }) { nextLife = 0; t.pickN += 1; t.pickWho = -1; lifeEnd = now + Game.lifeStays + 1500; claimAt = 0 }
                } else {                                      // everyone's reaction time counts, not how fast their connection is
                    let claims = ids.filter { all[$0]!.claimN == t.pickN }
                    if !claims.isEmpty { if claimAt == 0 { claimAt = now }; if now - claimAt > 400 || claims.count == ids.count { t.pickWho = claims.min { all[$0]!.claimMs < all[$1]!.claimMs }! } }
                }
            }
            if t.stop == 0, t.rules.kos > 0, let w = (0..<4).filter({ all[$0] != nil }).max(by: { t.ko[$0] < t.ko[$1] }), t.ko[w] >= t.rules.kos { t.stop = now; t.win = w }
            // Firing has stopped. The last hits get a moment to arrive, then the numbers are final.
            if t.stop > 0, now > t.stop + 1000 {
                t.ph = .end; t.stats = (0..<4).map { s in ids.contains(s) ? [t.ko[s], all[s]!.hit, all[s]!.miss] : [] }
                if t.rules.pick(.titles) == 1 { let names = Game.titles(all.filter { ids.contains($0.key) }); t.titles = (0..<4).map { names[$0] ?? "" } }
                if t.rules.minutes > 0, !t.rules.range { let best = Game.ranking(t.stats); t.win = best.count > 1 && t.stats[best[0]] == t.stats[best[1]] ? -1 : best.first ?? -1 }
            }
        }
        if t.ph != .lobby, t.ph != .end, others.isEmpty { t.ph = .lobby; t.note = "Everyone else left." }
        decide(t)
        if t.ph == .end, !others.isEmpty, silent.isEmpty, all.values.allSatisfy({ $0.again == t.rd }) { begin() }
    }

    // ---- the result
    var rows: [Row] {
        // Whoever got to the last knockout first has won, even if someone else got there in the second after it.
        let order = Game.ranking(table.stats)
        return (order.filter { $0 == table.win } + order.filter { $0 != table.win }).map { s in Row(id: s, name: titled(s, "You"), title: s < table.titles.count ? table.titles[s] : "", ko: table.stats[s][0], hit: table.stats[s][1]) }
    }
    /// Most knockouts first, then most hits, then fewest misses.
    static func ranking(_ stats: [[Int]]) -> [Int] { stats.indices.filter { stats[$0].count == 3 }.sorted { let a = stats[$0], b = stats[$1]; return (a[0], a[1], -a[2], -$0) > (b[0], b[1], -b[2], -$1) } }
    /// Each title goes to whoever did it most. Worked out the same way on every phone.
    static func titles(_ all: [Int: Player]) -> [Int: String] {
        let list: [(String, (Player) -> Double)] = [
            ("the Human Cocktail Shaker", { $0.shake > 9 ? Double($0.shake) / 8 : 0 }), ("Thief of Life", { $0.pick > 1 ? Double($0.pick) * 2 : 0 }), ("Dry Trigger Finger", { $0.dry > 3 ? Double($0.dry) / 2 : 0 }),
            ("Enemy of Lamps", { $0.shot > 9 && Double($0.hit) / Double($0.shot) < 0.3 ? 3 : 0 }), ("Sniper, Allegedly", { $0.shot > 5 && Double($0.hit) / Double($0.shot) > 0.7 ? 3 : 0 }), ("Ceiling Inspector", { $0.rel > 5 ? Double($0.rel) * 0.4 : 0 }), ("Walking Bullseye", { $0.got > 7 ? Double($0.got) / 4 : 0 })]
        let seats = all.keys.sorted()
        var got: [(v: Double, name: String, who: Int, n: Int)] = []
        for (name, f) in list { for s in seats { let v = f(all[s]!); if v > 0 { got.append((v, name, s, got.count)) } } }
        var out: [Int: String] = [:], used = Set<String>()
        for g in got.sorted(by: { ($0.v, -$0.n) > ($1.v, -$1.n) }) where out[g.who] == nil && !used.contains(g.name) { out[g.who] = g.name; used.insert(g.name) }
        var spare = ["Mostly Harmless", "Innocent Bystander", "Just Here for the Flash", "Pacifist"]
        for s in seats where out[s] == nil { out[s] = spare.removeFirst() }
        return out
    }
    var winner: String { table.win < 0 ? "Draw" : table.win == slot ? "You win" : theyAre(max(0, table.win), "They win", "wins") }
    /// Median time from their flash being in view to a circle on it, measured on this phone in this match.
    /// How much of the time a circle stayed, and how often it got lost with the player still in front of you.
    var steadiness: String? { there < 1500 ? nil : "Circle there \(Int((100 * there / (there + lost)).rounded()))% of the time, lost \(losses) \(losses == 1 ? "time" : "times")" }
    var births: Int { quick.count }
    var speed: String? { guard !quick.isEmpty else { return nil }; let s = quick.sorted(); return String(format: "Circle after %.2f s, middle of %d", s[s.count / 2] / 1000, s.count) }

    /// A text file with every shot and everything the recogniser was given. No pictures and no names.
    private func write(_ why: String = "") {
        saved = nil; logged = drops.count
        let c = radar.count, info = UIDevice.current, ears = sound.report
        for j in watched.indices.reversed() { sum(j, clockMs()) }
        struct Head: Codable { var app = 5, build = Game.build, there = 0.0, lost = 0.0, losses = 0, phone = "", ios = "", players = 0, slot = 0, frames = 0, quick: [Double] = [], torch: [Double] = [], clock: [Double] = [], delay: [Double] = [], darkest = 1.0, minutes = 0, lab: [String: Int] = [:], stats: [[Int]] = [], blinds: [Double] = [], room = 0.0, outlet = "", moves = 0, silence = 0.0, sounds: [String: String] = [:], why = "", drops: [Drop] = [], uses: [Use] = [], shots: [Shot] = [], kinds: [Int] = [], guns = "", stops: [String: Int] = [:], toLoad: [Double] = [] }
        var model = utsname(); uname(&model)
        let phone = withUnsafeBytes(of: &model.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let head = Head(there: there.rounded(), lost: lost.rounded(), losses: losses, phone: phone, ios: info.systemVersion, players: seats.count, slot: slot, frames: c.frames, quick: quick.map { $0.rounded() }, torch: torch.times.map { ($0 * 10).rounded() / 10 }, clock: link?.clock ?? [], delay: radar.ownDelay.map { [$0.off, $0.on] } ?? [], darkest: (radar.darkest * 100).rounded() / 100, minutes: table.rules.minutes, lab: Lab.shared(table.rules.lab).merging(lab.filter { Opt(rawValue: $0.key)?.shared == false }) { a, _ in a }, stats: table.stats, blinds: blinds, room: radar.daylight.rounded(), outlet: ears.outlet, moves: ears.moves, silence: ears.slowest, sounds: picks, why: why, drops: drops, uses: uses, shots: shots, kinds: classes ? (0..<4).map { seats.contains($0) ? kindOf($0).id : -1 } : [], guns: sound.guns, stops: stops, toLoad: toLoad)
        guard let d = try? JSONEncoder().encode(head) else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("wink-duel-log.txt")
        DispatchQueue.global(qos: .userInitiated).async { [radar] in
            let ok = (try? (String(decoding: d, as: UTF8.self) + "\n" + radar.recording()).write(to: url, atomically: true, encoding: .utf8)) != nil
            DispatchQueue.main.async { self.saved = ok ? url : nil }
        }
    }
}

/// The accuracy test: tells you what to do for each shot, so hits and misses can be counted.
final class Accuracy {
    private let plan = [2, 5, 10].map { m in (m, (Array(repeating: true, count: 20) + Array(repeating: false, count: 20)).shuffled()) }
    private(set) var hold = true
    private var d = 0, i = 0, since = 0.0, done: [(m: Int, aim: Bool, hit: Bool)] = []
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
