import Foundation
import Network
import QuartzCore

/// What a phone tells the others about its player. Only running totals and current values, so a lost message is repaired by the next one.
struct Player: Codable, Equatable {
    /// Which class this player plays, until when its Shield or Hide lasts, on the host's clock (0: neither), and what is left of the shield. See Classes.swift.
    var kind = 0, moveTo = 0.0, ward = 0
    var name = "", rd = -1, life = 100, dead = 0.0, prot = 0.0, again = 0
    /// A new number each time someone joins, so that a returning player starts from nothing on every phone.
    var id = 0
    /// 0 all well, 1 the flash is off, 2 away from the app.
    var trouble = 0
    var dmg = [0, 0, 0, 0], kod = [0, 0, 0, 0], near = [0, 0, 0, 0]
    var shot = 0, hit = 0, spare = 0, dry = 0, rel = 0, pick = 0, shake = 0, got = 0, claimN = 0, claimMs = 0.0
    /// How many flashbangs this player set off.
    var bang = 0
    /// The Lab's idea "Copycat": how many this player used, when the newest one decides, on the host's clock (0: it was put out), and how they held their phone at that moment: 0 not known yet, 1 up, 2 down.
    var cat = 0, catAt = 0.0, catLow = 0
    /// How often each player's Copycat found this one holding the phone the same way.
    var same = [0, 0, 0, 0]

    /// Never trust numbers from another phone.
    func clean() -> Player {
        var p = self
        func n(_ v: Int) -> Int { min(100_000, max(-1, v)) }
        func four(_ a: [Int]) -> [Int] { (0..<4).map { $0 < a.count ? max(0, n(a[$0])) : 0 } }
        p.trouble = min(2, max(0, trouble)); p.name = Player.tidy(name); p.rd = n(rd); p.life = min(200, max(0, life)); p.kind = min(Kind.all.count - 1, max(0, kind)); if !p.moveTo.isFinite { p.moveTo = 0 }; p.ward = min(Kind.ward, max(0, ward)); p.again = n(again)
        p.dmg = four(dmg); p.kod = four(kod); p.near = four(near); p.same = four(same); p.cat = max(0, n(cat)); p.catLow = min(2, max(0, catLow)); if !p.catAt.isFinite { p.catAt = 0 }
        p.shot = n(shot); p.hit = n(hit); p.spare = n(spare); p.dry = n(dry); p.rel = n(rel); p.pick = n(pick); p.shake = n(shake); p.got = n(got); p.claimN = n(claimN); p.bang = n(bang)
        return p
    }
    /// Shots that hit nobody. A shot at the life circle is neither a hit nor a miss.
    var miss: Int { max(0, shot - hit - spare) }
    static func tidy(_ s: String) -> String { String(s.filter { $0.isLetter || $0.isNumber || " ._-".contains($0) }.prefix(10)).trimmingCharacters(in: .whitespaces) }
}
/// The host's choices, see Lab.swift. Only what differs from normal is stored.
struct Rules: Codable, Equatable {
    var lab: [String: Int] = [:]
    func pick(_ o: Opt) -> Int { lab[o.rawValue] ?? o.normal }
    func clean() -> Rules { Rules(lab: Lab.shared(lab)) }
    /// One of these two is 0: a match ends after some knockouts or after some minutes.
    var kos: Int { [1, 3, 5, 0, 0, 0, 0][pick(.end)] }
    var minutes: Int { [0, 0, 0, 1, 2, 3, 5][pick(.end)] }
    var damage: Int { [100, 50, 34, 25][pick(.hits)] }
    /// 0: endless.
    var bullets: Int { [6, 10, 20, 0][pick(.bullets)] }
    var out: Double { [5000, 8000, 12000][pick(.out)] }
    var safe: Double { [0, 2000, 4000, 5000][pick(.safe)] }
    var gap: Double { [0, 150, 330, 500][pick(.rate)] }
    var start: Double { [3600, 10600, 20600][pick(.start)] }
    var size: Double { [0.75, 1, 1.3, 1.607][pick(.size)] }
    var reach: Double { [1, 1.35, 1.8][pick(.help)] }
    var range: Bool { pick(.range) == 1 }
    /// Everyone plays a class, with its own life, damage and button.
    var classes: Bool { pick(.kinds) == 1 && !range }
    /// With classes: everyone fires as fast as they tap, and each class has its own number of bullets.
    var freely: Bool { classes && pick(.load) == 1 }
    /// Knockouts, or times knocked out, before you can find flashbangs. nil: never.
    var bangAfter: Int? { [nil, pick(.clear) == 1 ? 1 : 2, 0][pick(.bang)] }
    var blind: Double { [1000, 2000, 3000][pick(.blind)] }
}
/// What the host decides for everyone.
struct Table: Codable, Equatable {
    /// How many are in, and the how-manieth of them someone is. Everyone goes dark at their own moment by this.
    var count4: Int { max(2, seats.filter { $0 }.count) }
    func place(_ s: Int) -> Int { seats.prefix(max(0, s)).filter { $0 }.count }
    enum Phase: Int, Codable { case lobby, count, play, end }
    var ph = Phase.lobby, rd = 0, at = 0.0, win = -1, rules = Rules(), pickN = 0, pickWho = -1, ko = [0, 0, 0, 0], note = "", seats = [true, false, false, false]
    /// When firing stops, on the host's clock. 0: not known yet.
    var stop = 0.0
    /// The final numbers, written once by the host, so that every phone shows the same: [knockouts, hits, misses] for each player who took part.
    var stats: [[Int]] = [], titles: [String] = []
}
/// One change of a flash: number, moment on the host's clock, light on.
/// p 1: announced, it hasn't happened yet.
struct Change: Codable { var k: Int, t: Double, on: Bool, p: Int? = nil }
private struct Message: Codable {
    var v = Message.version, k = "", id: String? = nil, slot: Int? = nil, t: Double? = nil, h: Double? = nil
    var player: Player? = nil, table: Table? = nil, changes: [Change]? = nil, delay: [Double]? = nil
    /// Half of the key for measuring the distance to player `to`, see Distance.swift.
    var key: Data? = nil, to: Int? = nil
    static let version = 10
}
private struct Version: Decodable { var v: Int }

/// Connects 2 to 4 iPhones directly with each other, over Wi-Fi or without any network. The host's phone is the middle.
final class Link {
    struct Found: Identifiable, Equatable {
        let id: String, name: String; fileprivate let endpoint: NWEndpoint
        /// The name in the list is "name~phone~when it was opened".
        static func parts(_ s: String) -> (name: String, mark: String, opened: String) { let p = s.split(separator: "~", omittingEmptySubsequences: false).map(String.init); return (p[0], p.count > 1 ? p[1] : s, p.count > 2 ? String(p[2].prefix { $0.isLetter || $0.isNumber }) : "") }
    }
    static let service = "_winkduel._udp"
    let host: Bool
    private(set) var slot = 0
    // On the main queue:
    var onPlayer: ((Int, Player) -> Void)?, onGone: ((Int) -> Void)?, onTable: ((Table) -> Void)?, onJoined: (() -> Void)?, onEnd: ((String) -> Void)?
    /// Guest: nothing heard from the host for a moment. Host: other phones can't find this duel.
    var onQuiet: ((Bool) -> Void)?, onHidden: ((Bool) -> Void)?
    /// Guest: the host hasn't been heard for so long that it may have given up. This phone keeps trying.
    var onAway: ((Bool) -> Void)?
    /// Host: players whose phones haven't been heard for a moment.
    var onSilent: ((Set<Int>) -> Void)?
    /// Another player's half of the key for measuring the distance.
    var onKey: ((Int, Data) -> Void)?
    // On the link's own queue, straight away:
    var onChanges: ((Int, [Change], [Double]) -> Void)?

    private let queue = DispatchQueue(label: "link", qos: .userInteractive), me = String(UUID().uuidString.prefix(12))
    private var listener: NWListener?, announced = false, name = "", closed = false, timer: DispatchSourceTimer?, beat = 0
    private struct Guest { var slot: Int, line: NWConnection, heard: Double }
    private var guests: [String: Guest] = [:], seat: [String: Int] = [:]          // seat: where each phone sat, so that it gets the same place back
    private var door: NWEndpoint?, line: NWConnection?, heard = clockMs(), dialled = 0.0, joined = false
    private var mine = Player(), table: Table?, others: [Int: Player] = [:], recent: [Change] = [], coming: [Change] = [], delay: [Double] = []
    private var ranAt = clockMs(), wasQuiet = false, wasAway = false, wasSilent = Set<Int>(), scout: NWBrowser?
    /// Marks this phone in the list of duels, so that a duel it closed a moment ago isn't shown next to its new one. Says nothing about who you are.
    private static let mark: String = { let d = UserDefaults.standard; if let m = d.string(forKey: "mark") { return m }; let m = String(UUID().uuidString.prefix(6)); d.set(m, forKey: "mark"); return m }()
    private let opened = String(Int(Date().timeIntervalSince1970), radix: 36)
    #if targetEnvironment(simulator)
    var deaf = false                                                  // rehearsal: pretends the connection is broken
    #else
    private let deaf = false
    #endif
    private var reopened = 0.0, port: NWEndpoint.Port?
    /// Is this phone's Wi-Fi on and connected? Watched only to be able to say what is wrong.
    private(set) var wifi = true, hadWifi = false
    private let watch = NWPathMonitor(requiredInterfaceType: .wifi)
    private static let patience = 25000.0, stubborn = 300000.0
    private var pings: [(rtt: Double, off: Double)] = []
    private let lock = NSLock()
    private var off = 0.0

    init(host: Bool) { self.host = host }
    /// This phone's clock + offset = the host's clock.
    var offset: Double { lock.lock(); defer { lock.unlock() }; return off }
    var time: Double { clockMs() + offset }
    var clock: [Double] { queue.sync { pings.min { $0.rtt < $1.rtt }.map { [$0.rtt, $0.off] } ?? [] } }

    private static var ways: NWParameters {
        let p = NWParameters.udp
        p.includePeerToPeer = true                     // also works with no Wi-Fi network at all
        p.serviceClass = .interactiveVideo
        p.allowLocalEndpointReuse = true
        return p
    }

    // ---- host
    func open(name: String) {
        self.name = name.isEmpty ? "A duel" : name
        queue.async { self.listen(); self.keepUp() }
    }
    private func listen() {
        guard !closed else { return }
        #if targetEnvironment(simulator)
        let made = try? NWListener(using: Self.ways, on: 45871)
        #else
        // Opened again: behind the same door as before, so that the way the others remember still leads here.
        let made = port.flatMap { try? NWListener(using: Self.ways, on: $0) } ?? (try? NWListener(using: Self.ways))
        #endif
        guard let l = made else { DispatchQueue.main.async { self.onEnd?("This phone couldn't open a duel. Turn Wi-Fi on and try again.") }; return }
        l.service = NWListener.Service(name: "\(name)~\(Self.mark)~\(opened)", type: Self.service)
        announced = false
        l.serviceRegistrationUpdateHandler = { [weak self, weak l] c in guard let self, self.listener === l else { return }; if case .add = c { self.announced = true; DispatchQueue.main.async { self.onHidden?(false) } } else { self.announced = false } }
        l.newConnectionHandler = { [weak self] c in guard let self else { return }; c.start(queue: self.queue); self.hear(c) }
        l.stateUpdateHandler = { [weak self, weak l] s in
            guard let self, self.listener === l else { return }
            if case .ready = s { self.port = l?.port }
            if case .failed = s { self.port = nil; l?.cancel(); self.queue.asyncAfter(deadline: .now() + 0.5) { self.listen() } }
        }
        l.start(queue: queue); listener = l
    }

    // ---- guest
    func join(_ f: Found) { queue.async { self.door = f.endpoint; self.heard = clockMs(); self.dial(); self.keepUp() } }
    func joinHere() { queue.async { self.door = .hostPort(host: "127.0.0.1", port: 45871); self.heard = clockMs(); self.dial(); self.keepUp() } }
    private func dial() {
        guard !closed, let door else { return }
        line?.cancel(); dialled = clockMs()
        let c = NWConnection(to: door, using: Self.ways)
        line = c
        // The phone found a better way, or this one stopped working: use the new one at once instead of waiting for silence.
        c.betterPathUpdateHandler = { [weak self, weak c] better in guard let self, better, self.line === c, clockMs() - self.heard > 400, clockMs() - self.dialled > 2000 else { return }; self.dial() }
        c.viabilityUpdateHandler = { [weak self, weak c] ok in
            guard !ok else { return }
            self?.queue.asyncAfter(deadline: .now() + 0.6) { guard let self, self.line === c, clockMs() - self.heard > 550, clockMs() - self.dialled > 1500 else { return }; self.dial() }
        }
        c.start(queue: queue); hear(c)
        for i in 0..<10 { queue.asyncAfter(deadline: .now() + Double(i) * 0.09) { if self.line === c { self.ping() } } }
    }
    /// The connection broke and the old way back doesn't work: look for the same duel again.
    private func search() {
        guard scout == nil, case .service(let name, _, _, _)? = door else { return }
        let p = NWParameters.udp; p.includePeerToPeer = true
        let b = NWBrowser(for: .bonjour(type: Self.service, domain: nil), using: p), want = Found.parts(name)
        b.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self, let r = results.first(where: { if case .service(let n, _, _, _) = $0.endpoint { let f = Found.parts(n); return f.mark == want.mark && f.opened == want.opened }; return false }) else { return }
            self.door = r.endpoint; self.dial()
        }
        b.start(queue: queue); scout = b
    }
    private func ping() { send(Message(k: "p", t: clockMs()), line) }

    // ---- both
    private func hear(_ c: NWConnection) {
        c.receiveMessage { [weak self, weak c] data, _, _, error in
            guard let self, let c, !self.closed else { return }
            if self.deaf {} else if let data, data.count < 6000, let m = try? JSONDecoder().decode(Message.self, from: data), m.v == Message.version, m.k != "old" { self.got(m, c) } else if let data, data.count < 6000, let other = try? JSONDecoder().decode(Version.self, from: data) {
                // Another build of the game. Say so, instead of staying silent.
                if self.host { self.send(Message(k: "old"), c) } else if other.v != Message.version { self.end("The other phone has a different version of Wink Duel. Install the same one on both.") }
            }
            if error == nil { self.hear(c) }
        }
    }
    private func send(_ m: Message, _ c: NWConnection?) {
        guard !deaf, let c, let d = try? JSONEncoder().encode(m) else { return }
        c.send(content: d, completion: .contentProcessed { _ in })
    }
    private func tellAll(_ m: Message, but: Int = -1) { for g in guests.values where g.slot != but { send(m, g.line) } }

    private func got(_ m: Message, _ c: NWConnection) {
        host ? asHost(m, c) : asGuest(m, c)
    }
    private func asHost(_ m: Message, _ c: NWConnection) {
        if m.k == "p" { return send(Message(k: "q", t: m.t, h: clockMs()), c) }
        guard let id = m.id, id.count <= 12 else { return }
        if m.k == "bye" { seat[id] = nil; if let g = guests.removeValue(forKey: id) { left(g.slot) }; return }
        if guests[id] == nil {
            guard m.k == "s" else { return }
            // On the result a silent phone keeps its place. The same person with a restarted app, or someone new when all places are taken, gets that place.
            if table?.ph == .end {
                let gone = guests.filter { clockMs() - $0.value.heard > 8000 }, name = m.player?.clean().name ?? ""
                if let old = gone.first(where: { !name.isEmpty && others[$0.value.slot]?.name == name }) ?? (guests.count > 2 ? gone.min(by: { $0.value.heard < $1.value.heard }) : nil) { guests[old.key] = nil; old.value.line.cancel(); left(old.value.slot) }
            }
            let spare = (1...3).filter { s in !guests.values.contains { $0.slot == s } }
            guard let free = spare.first(where: { $0 == seat[id] }) ?? spare.first(where: { !seat.values.contains($0) }) ?? spare.first else { return send(Message(k: "full"), c) }
            guests[id] = Guest(slot: free, line: c, heard: clockMs()); if seat.count > 40 { seat = [:] }; seat = seat.filter { $0.value != free }; seat[id] = free
        }
        if guests[id]!.line !== c { guests[id]!.line.cancel(); guests[id]!.line = c }
        guests[id]!.heard = clockMs()
        let slot = guests[id]!.slot
        if m.k == "n", let key = m.key, key.count < 2000, let to = m.to { if to == 0 { DispatchQueue.main.async { self.onKey?(slot, key) } } else { for g in guests.values where g.slot == to { send(Message(k: "n", slot: slot, key: key), g.line) } }; return }
        if let ch = m.changes { pass(slot, ch, m.delay); tellAll(Message(k: "e", slot: slot, changes: Array(ch.prefix(8)), delay: m.delay), but: slot) }
        if let p = m.player?.clean() {
            let new = others[slot] != p; others[slot] = p
            if new { tellAll(Message(k: "o", slot: slot, player: p), but: slot) }
            DispatchQueue.main.async { self.onPlayer?(slot, p) }
            if m.k == "s", let table { send(Message(k: "w", slot: slot, table: table), c) }
        }
    }
    private func left(_ slot: Int) { others[slot] = nil; DispatchQueue.main.async { self.onGone?(slot) } }
    private func asGuest(_ m: Message, _ c: NWConnection) {
        guard c === line else { return }
        heard = clockMs(); if let s = scout { s.cancel(); scout = nil }
        switch m.k {
        case "q":
            guard let t = m.t, let h = m.h else { return }
            let now = clockMs(), rtt = now - t
            guard rtt >= 0, rtt < 3000 else { return }
            let new = (rtt: rtt, off: h + rtt / 2 - now)
            // A phone's clock stops while it sleeps. If this answer can't be true with the old clock, start measuring again.
            if pings.contains(where: { abs($0.off - new.off) > ($0.rtt + rtt) / 2 + 40 }) { pings = [] }
            pings = pings.suffix(23) + [new]
            let best = pings.min { $0.rtt < $1.rtt }!.off
            lock.lock(); off = best; lock.unlock()
        case "w":
            guard var t = m.table, let s = m.slot, (1...3).contains(s), t.ko.count == 4, t.seats.count == 4, abs(t.at) < 1e12, abs(t.stop) < 1e12, (-1...3).contains(t.win), (-2...3).contains(t.pickWho), t.stats.count <= 4, t.stats.allSatisfy({ $0.isEmpty || $0.count == 3 }) else { return }
            t.rules = t.rules.clean(); slot = s; table = t
            let first = !joined; joined = true
            DispatchQueue.main.async { if first { self.onJoined?() }; self.onTable?(t) }
        case "o":
            guard let s = m.slot, (0...3).contains(s), let p = m.player?.clean() else { return }
            others[s] = p; DispatchQueue.main.async { self.onPlayer?(s, p) }
        case "e": if let s = m.slot, let ch = m.changes { pass(s, ch, m.delay) }
        case "n": if let s = m.slot, (0...3).contains(s), s != slot, let key = m.key, key.count < 2000 { DispatchQueue.main.async { self.onKey?(s, key) } }
        case "full": end("That duel already has 4 players.")
        case "bye": end("The host ended the duel.")
        default: break
        }
    }
    private func pass(_ s: Int, _ ch: [Change], _ d: [Double]?) {
        guard (0...3).contains(s), s != slot else { return }
        onChanges?(s, ch.prefix(8).filter { $0.t.isFinite && $0.k >= 0 }, d ?? [])
    }
    private func end(_ why: String) { DispatchQueue.main.async { self.onEnd?(why) } }

    /// This phone's flash changed. Sent at once, together with the changes before it in case one got lost.
    func changed(_ k: Int, _ t: Double, _ on: Bool, _ own: (off: Double, on: Double)?) {
        let shared = t + offset
        queue.async {
            self.recent = self.recent.suffix(2) + [Change(k: k, t: shared, on: on)]
            self.delay = own.map { [$0.off, $0.on] } ?? []
            self.sendChanges()
        }
    }
    /// What this phone's flash will do next. Goes out with the next change.
    func planned(_ all: [(k: Int, t: Double, on: Bool)]) { let o = offset; queue.async { self.coming = all.prefix(5).map { Change(k: $0.k, t: $0.t + o, on: $0.on, p: 1) } } }
    private func sendChanges() {
        guard !recent.isEmpty else { return }
        let m = Message(k: "e", id: host ? nil : me, slot: slot, changes: recent + coming, delay: delay)
        host ? tellAll(m) : send(m, line)
    }
    func clearChanges() { queue.async { self.recent = []; self.coming = [] } }
    func tell(_ p: Player) {
        queue.async {
            let news = p.shot != self.mine.shot || p.dmg != self.mine.dmg || p.dead != self.mine.dead || p.bang != self.mine.bang || p.cat != self.mine.cat || p.catAt != self.mine.catAt || p.catLow != self.mine.catLow || p.same != self.mine.same
            self.mine = p; self.sendMine()
            // A lost message would tell someone a quarter of a second late that they were hit.
            if news { for wait in [0.04, 0.1] { self.queue.asyncAfter(deadline: .now() + wait) { if !self.closed { self.sendMine() } } } }
        }
    }
    private func sendMine() { host ? tellAll(Message(k: "o", slot: 0, player: mine)) : send(Message(k: "s", id: me, player: mine), line) }
    func pair(_ to: Int, _ key: Data) { queue.async { if self.host { for g in self.guests.values where g.slot == to { self.send(Message(k: "n", slot: 0, key: key), g.line) } } else { self.send(Message(k: "n", id: self.me, key: key, to: to), self.line) } } }
    func share(_ t: Table) { queue.async { self.table = t; for g in self.guests.values { self.send(Message(k: "w", slot: g.slot, table: t), g.line) } } }

    /// Four times a second: everything is repeated, silent phones are dropped, and lost lines are dialled again.
    private func keepUp() {
        guard timer == nil else { return }
        watch.pathUpdateHandler = { [weak self] p in let ok = p.status == .satisfied; DispatchQueue.main.async { self?.wifi = ok; if ok { self?.hadWifi = true } } }; watch.start(queue: queue)
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.05, repeating: 0.25)
        t.setEventHandler { [weak self] in self?.upkeep() }
        t.resume(); timer = t
    }
    private func upkeep() {
        guard !closed else { return }
        beat += 1
        // This phone itself was asleep, for example during a call: nobody else was silent. Carry on where it was.
        if clockMs() - ranAt > 1500 { heard = clockMs(); for id in guests.keys { guests[id]!.heard = clockMs() }; if !host { dial() } }
        ranAt = clockMs()
        sendMine(); sendChanges()
        if host {
            // Until the player allows local network access, a duel can't be seen by others. Try again until it can.
            if !announced, guests.isEmpty, beat % 14 == 0 { if beat >= 28 { DispatchQueue.main.async { self.onHidden?(true) } }; let old = listener; listener = nil; old?.cancel(); listen() }
            // In the middle of a match a player keeps their place for a while: their phone is trying to come back.
            // On the result they keep it until the host goes on: they may be sending the log, or answering a call.
            let now = clockMs(), keep: Double = table?.ph == .lobby ? 8000 : table?.ph == .end ? .infinity : Self.patience
            for (id, g) in guests where now - g.heard > keep { guests[id] = nil; g.line.cancel(); left(g.slot) }
            let silent = Set(guests.values.filter { now - $0.heard > 2000 }.map(\.slot))
            if silent != wasSilent { wasSilent = silent; DispatchQueue.main.async { self.onSilent?(silent) } }
            // Nobody can be heard any more: perhaps this phone changed networks. Open the door again, for the way they know.
            if !guests.isEmpty, guests.values.allSatisfy({ now - $0.heard > 4500 }), now - reopened > (guests.values.allSatisfy({ now - $0.heard > 60000 }) ? 30000 : 6000) { reopened = now; let old = listener; listener = nil; old?.cancel(); queue.asyncAfter(deadline: .now() + 0.4) { self.listen() } }
            for g in guests.values { if let table { send(Message(k: "w", slot: g.slot, table: table), g.line) }; for (s, p) in others where s != g.slot { send(Message(k: "o", slot: s, player: p), g.line) } }
        } else {
            if beat % 4 == 0 { ping() }
            let quiet = clockMs() - heard
            if joined, (quiet > 2000) != wasQuiet { wasQuiet = quiet > 2000; let q = wasQuiet; DispatchQueue.main.async { self.onQuiet?(q) } }
            // A little before the host gives this place up: from then on the flash has to be dark, see Game.
            let far = joined && quiet > Self.patience - 3000
            if far != wasAway { wasAway = far; DispatchQueue.main.async { self.onAway?(far) } }
            if far, beat % 80 == 0 { scout?.cancel(); scout = nil }          // look around afresh
            if quiet > 5000, joined { search() }
            // Once a match has begun, it keeps trying to get back in. Whoever holds this phone can stop that at any time.
            if quiet > (!joined ? 12000 : table?.ph == .lobby ? Self.patience : Self.stubborn) { end(joined ? "Lost the connection to the host." : "Couldn't reach that phone. Keep both phones close, with Wi-Fi and Bluetooth on, and the same build of Wink Duel on both."); heard = clockMs() } else if quiet > 1800, clockMs() - dialled > (quiet > 6000 ? 5000 : 2500) { dial() }          // later on more patiently: joining without a network takes a few seconds
        }
    }
    func close() {
        queue.async {
            guard !self.closed else { return }
            let bye = Message(k: "bye", id: self.host ? nil : self.me)
            // Said three times: a lost goodbye would leave a ghost in the others' match.
            for i in 0..<3 { self.queue.asyncAfter(deadline: .now() + Double(i) * 0.08) { self.host ? self.tellAll(bye) : self.send(bye, self.line) } }
            self.closed = true; self.watch.cancel(); self.timer?.cancel(); self.scout?.cancel()
            self.queue.asyncAfter(deadline: .now() + 0.4) { self.listener?.cancel(); self.line?.cancel(); for g in self.guests.values { g.line.cancel() } }
        }
    }
}

/// Lists the duels that phones nearby have opened.
final class Finder: ObservableObject {
    @Published var duels: [Link.Found] = []
    @Published var blocked = false
    private var browser: NWBrowser?
    func start() {
        guard browser == nil else { return }
        look()
    }
    private func look() {
        let p = NWParameters.udp; p.includePeerToPeer = true
        let b = NWBrowser(for: .bonjour(type: Link.service, domain: nil), using: p)
        b.browseResultsChangedHandler = { [weak self] results, _ in
            // One line for each phone: a duel it closed can stay visible for a while, so only its newest one counts.
            var newest: [String: (opened: String, found: Link.Found)] = [:]
            for r in results {
                guard case .service(let name, _, _, _) = r.endpoint else { continue }
                let p = Link.Found.parts(name)
                if let had = newest[p.mark], (had.opened.count, had.opened) >= (p.opened.count, p.opened) { continue }
                newest[p.mark] = (p.opened, Link.Found(id: p.mark, name: Player.tidy(p.name), endpoint: r.endpoint))
            }
            self?.duels = newest.values.map(\.found).sorted { $0.id < $1.id }
        }
        b.stateUpdateHandler = { [weak self] s in 
            guard let self else { return }
            switch s {
            case .ready: self.blocked = false
            case .waiting, .failed:                                  // not allowed yet, or no Wi-Fi: keep trying
                self.blocked = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak b] in if let b, self.browser === b, self.blocked { b.cancel(); self.look() } }
            default: break
            }
        }
        b.start(queue: .main); browser = b
    }
    func stop() { browser?.cancel(); browser = nil; duels = []; blocked = false }
}
