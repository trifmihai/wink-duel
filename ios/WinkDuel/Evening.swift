import Foundation

// What happens around the matches: when a break may come, what this phone's player did well, and whether people play again.
// Nothing in this file needs a screen, a phone or a connection, so tests/evening.swift can check all of it on any computer.

/// Decides whether an ad may come after a match. It counts minutes played, not matches: many matches last under a minute.
struct PlayClock: Codable, Equatable {
    /// Seconds of play for one ad, matches before the very first one, seconds a match has to last, and when it no longer has to.
    static let every = 180.0, free = 2, short = 60.0, late = 300.0
    private(set) var bank = 0.0, matches = 0
    init(bank: Double = 0, matches: Int = 0) { self.bank = bank; self.matches = matches }
    /// A match is over. True: an ad may come now. Never two, whatever the match was like.
    mutating func played(_ seconds: Double) -> Bool {
        guard seconds.isFinite, seconds > 0 else { return false }
        matches += 1; bank = min(600, bank + min(seconds, 600))
        return matches > PlayClock.free && bank >= PlayClock.every && (seconds >= PlayClock.short || bank >= PlayClock.late)
    }
    /// An ad was seen. What was played beyond it counts for the next one, but never enough for another one at once.
    mutating func shown() { bank = min(PlayClock.every - 1, max(0, bank - PlayClock.every)) }
}

/// One finished match, kept only on this phone. No names, no places, and nothing that tells who the others were.
struct Entry: Codable, Equatable {
    enum End: Int, Codable { case lost, won, draw }
    var at: Date, seconds: Double, players: Int, kind: Int, end: End
    /// Knockouts: yours, and the most anybody else had.
    var mine: Int, best: Int
    /// An ad was allowed at this result, whether or not anybody played on. Compare these results with the others: only then does it show if ads make people stop.
    var due = false
    /// What became of it: 0 it never came, 1 it was on the screen, 2 it was closed. theirs: somebody else had one, and this phone waited.
    var ad = 0, theirs = false
    /// The next match began in the same duel, and how many seconds after the result.
    var again = false, wait = 0.0
    /// This phone was the first one to ask for another match.
    var first = false
    var build = ""
}
enum Diary {
    static let most = 500, key = "diary"
    static func load(_ d: UserDefaults = .standard) -> [Entry] { d.data(forKey: key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? [] }
    static func save(_ e: [Entry], _ d: UserDefaults = .standard) { if let x = try? JSONEncoder().encode(Array(e.suffix(most))) { d.set(x, forKey: key) } }
    /// The two numbers that say whether the game is worth playing again: another match on the same evening, and another day.
    static func sum(_ e: [Entry], _ c: Calendar = .current) -> (matches: Int, again: Int, days: Int) { (e.count, e.filter(\.again).count, Set(e.map { c.startOfDay(for: $0.at) }).count) }
    static func words(_ e: [Entry]) -> String {
        guard !e.isEmpty else { return "No matches yet." }
        let s = sum(e)
        return "\(s.matches) \(s.matches == 1 ? "match" : "matches") on \(s.days) \(s.days == 1 ? "day" : "days"). Played on after \(s.again) of \(s.matches) results."
    }
    /// A table for a spreadsheet.
    static func table(_ e: [Entry]) -> String {
        let f = ISO8601DateFormatter()
        return (["time,seconds,players,class,result,kills,best_other,ad_due,ad,ad_theirs,played_on,wait_seconds,asked_first,build"] + e.map { x in
            [f.string(from: x.at), "\(Int(x.seconds.rounded()))", "\(x.players)", "\(x.kind)", "\(x.end)", "\(x.mine)", "\(x.best)", x.due ? "1" : "0", "\(x.ad)", x.theirs ? "1" : "0", x.again ? "1" : "0", x.again ? "\(Int(x.wait.rounded()))" : "", x.first ? "1" : "0", x.build].joined(separator: ",")
        }).joined(separator: "\n") + "\n"
    }
}

/// One true sentence about what you did, for everyone and most of all for whoever lost. It never calls a match close that wasn't.
enum Moment {
    /// The most hits in a row. nil in the list: a shot that neither hit nor missed, for example at a life circle.
    static func run(_ shots: [Bool?]) -> Int { var n = 0, top = 0; for s in shots { if let s { n = s ? n + 1 : 0; top = max(top, n) } }; return top }
    /// run: your longest one in this match. record: the longest one before it. left: how much of their life the winner still had, 0 to 1, if you lost by knockouts. role: " as Tank", because the longest run and the last match are counted for each class.
    static func say(run: Int, record: Int, hits: Int, misses: Int, before: Double?, left: Double?, winner: String, role: String) -> String? {
        if let left, left > 0, left <= 0.34 { return "\(winner) had only \(max(1, Int((left * 100).rounded())))% life left at the end." }
        if run >= 4, run > record { return "\(run) hits in a row. Your longest run so far\(role)." }
        let shots = hits + misses, rate = shots > 0 ? Double(hits) / Double(shots) : 0
        if shots >= 10, let before, rate >= before + 0.05 { return "\(Int((rate * 100).rounded()))% of your shots hit. Last time\(role): \(Int((before * 100).rounded()))%." }
        if run >= 3 { return "\(run) hits in a row." }
        if hits > 0 { return "\(hits) \(hits == 1 ? "hit" : "hits") landed." }
        return nil
    }
}

/// Who has won how often since these phones found each other. Gone as soon as the duel is left. Players are told apart by their names, so somebody who drops out and comes back keeps their wins.
struct Tonight: Equatable {
    private(set) var wins: [String: Int] = [:], matches = 0
    mutating func add(winner: String?) { matches += 1; if let winner { wins[winner, default: 0] += 1 } }
    /// "Tonight: you 2, Sam 1." Only from the second match on, because the first one says nothing new.
    func words(_ who: [(key: String, name: String)]) -> String? { matches < 2 ? nil : "Tonight: " + who.map { "\($0.name) \(wins[$0.key] ?? 0)" }.joined(separator: ", ") + "." }
}

/// The score against one friend that lasts from one day to the next. Only matches of two, only on this phone, and only for somebody with a name. It is never in the diary or in a log.
struct Rival: Codable, Equatable {
    var mine = 0, theirs = 0
    static let key = "rivals", most = 200
    static func id(_ name: String) -> String { name.trimmingCharacters(in: .whitespaces).lowercased() }
    static func load(_ d: UserDefaults = .standard) -> [String: Rival] { d.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Rival].self, from: $0) } ?? [:] }
    static func add(_ name: String, won: Bool, _ d: UserDefaults = .standard) {
        let n = id(name); guard !n.isEmpty else { return }
        var all = load(d); guard all[n] != nil || all.count < most else { return }
        var r = all[n] ?? Rival(); if won { r.mine += 1 } else { r.theirs += 1 }; all[n] = r
        if let x = try? JSONEncoder().encode(all) { d.set(x, forKey: key) }
    }
    /// "You and Sam so far: 7 to 5."
    static func words(_ name: String, _ d: UserDefaults = .standard) -> String? { load(d)[id(name)].map { "You and \(name) so far: \($0.mine) to \($0.theirs)." } }
}
