// Checks Evening.swift. Run: swiftc -o /tmp/evening ios/WinkDuel/Evening.swift ios/tests/evening.swift -parse-as-library && /tmp/evening
import Foundation

@main struct Check {
    static var bad = 0
    static func ok(_ x: Bool, _ s: String) { print((x ? "ok    " : "FAIL  ") + s); if !x { bad += 1 } }
    static func main() {
        var c = PlayClock()
        ok(!c.played(300) && !c.played(300), "the first two matches ever never bring an ad, however long")
        ok(c.played(300), "the third one may")
        c.shown(); ok(c.bank < PlayClock.every, "after one ad there is never enough left for a second one at once")
        c = PlayClock(matches: 9); ok(!c.played(150), "2.5 minutes alone: not yet"); ok(c.played(60), "but with the next minute")
        c = PlayClock(matches: 9); ok(c.played(300), "5 minutes: one ad"); c.shown(); ok(c.bank == 120 && c.played(61), "and the 2 minutes that were left count for the next one")
        c = PlayClock(matches: 9); var ads = [Int](); for i in 1...12 { if c.played(40) { ads.append(i); c.shown() } }
        ok(ads.first == 8 && ads.count == 2, "matches of 40 seconds: the first ad waits until 5 minutes were played, not after every match: \(ads)")
        c = PlayClock(matches: 9); ok(!c.played(.nan) && !c.played(-5) && !c.played(0) && c.matches == 9, "nonsense counts as nothing")
        c = PlayClock(bank: 170, matches: 9); ok(!c.played(20), "a very short match waits for the next one")
        c = PlayClock(matches: 9); var n = 0, total = 0.0; for i in 0..<1000 { let s = Double(35 + (i * 37) % 220); total += s; if c.played(s) { n += 1; c.shown() } }
        ok(Double(n) <= total / PlayClock.every, "never more than one ad for 3 minutes of play: \(n) in \(Int(total / 60)) minutes")

        ok(Moment.run([true, true, nil, true, false, true]) == 3 && Moment.run([]) == 0, "a shot that is neither doesn't end a run, a miss does")
        func say(_ run: Int = 0, _ record: Int = 0, _ h: Int = 0, _ m: Int = 0, _ b: Double? = nil, _ l: Double? = nil) -> String? { Moment.say(run: run, record: record, hits: h, misses: m, before: b, left: l, winner: "Sam", role: " as Tank") }
        ok(say(5, 3, 9, 9, 0.1, 0.2) == "Sam had only 20% life left at the end.", "a close loss is said first")
        ok(say(5, 3, 9, 9, nil, 0.9) == "5 hits in a row. Your longest run so far as Tank.", "a loss that wasn't close is never called close")
        ok(say(3, 9, 5, 5, 0.3) == "50% of your shots hit. Last time as Tank: 30%.", "better than last time"); ok(say(1, 9, 5, 5, 0.6) == "5 hits landed.", "worse than last time isn't rubbed in")
        ok(say() == nil, "without a hit: nothing, rather than something made up")

        var t = Tonight(); t.add(winner: "me"); ok(t.words([("me", "you")]) == nil, "nothing after the first match")
        t.add(winner: "sam"); t.add(winner: nil); t.add(winner: "me"); ok(t.words([("me", "you"), ("sam", "Sam")]) == "Tonight: you 2, Sam 1.", "the score of the evening, a draw counts for nobody")

        let d = UserDefaults(suiteName: "evening-test")!; d.removePersistentDomain(forName: "evening-test")
        var u = Calendar(identifier: .gregorian); u.timeZone = TimeZone(identifier: "UTC")!
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        var e = (0..<3).map { Entry(at: day.addingTimeInterval(Double($0) * 86400), seconds: 90, players: 2, kind: 0, end: .won, mine: 3, best: 1) }; e[0].again = true; e[0].wait = 12
        Diary.save(e, d); ok(Diary.load(d) == e, "the diary comes back as it was"); let s = Diary.sum(e, u); ok(s.matches == 3 && s.again == 1 && s.days == 3, "3 matches, played on once, 3 days")
        ok(Diary.table(e).split(separator: "\n").count == 4 && Diary.table(e).contains(",90,2,0,won,3,1,0,0,0,1,12,0,"), "the table")
        Diary.save(Array(repeating: e[0], count: 700), d); ok(Diary.load(d).count == Diary.most, "it never grows beyond \(Diary.most) matches")
        d.set(Data("x".utf8), forKey: Diary.key); ok(Diary.load(d).isEmpty, "a broken diary is an empty one"); d.removePersistentDomain(forName: "evening-test")
        Rival.add("Sam", won: true, d); Rival.add("SAM ", won: false, d); Rival.add("sam", won: true, d); Rival.add("  ", won: true, d)
        ok(Rival.words("Sam", d) == "You and Sam so far: 2 to 1." && Rival.load(d).count == 1 && Rival.words("Bo", d) == nil, "the score against a friend lasts, and nobody without a name gets one"); d.removePersistentDomain(forName: "evening-test")
        print(bad == 0 ? "all fine" : "\(bad) wrong"); exit(bad == 0 ? 0 : 1)
    }
}
