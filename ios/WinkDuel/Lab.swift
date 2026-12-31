import SwiftUI

/// Everything about the game that can be switched, for trying out different ways of doing it. The first version of each choice is what the game normally does.
enum Opt: String, CaseIterable, Identifiable {
    // the match: the host decides for everyone
    case kinds, load, loud, clear, cat, more, fall, last, revenge, steal, sense, finale          // ideas: all off unless you want them. The page "New"
    case end, hits, bullets, reload, rate, size, help, middle, out, up, safe, life, bang, blind, monster, heal, prize, start, secret, arrow, titles, range
    // seeing each other: only this phone
    case proof, early, flash, sun, day, speed, smooth, mirror, eyes, record
    // look and feel: only this phone
    case pace, hold, ring, dot, hit, miss, recoil, view, night, hurt, dead, text, touch, voice, heart
    var id: String { rawValue }

    enum Group: String, CaseIterable, Identifiable { case match = "Match", seeing = "Seeing", feel = "Look and feel", new = "New"; var id: String { rawValue } }
    /// What belongs together on a page. Only one part is open at a time, so there are never more than a few things to choose from.
    struct Part: Identifiable { let title: String, note: String, icon: String, opts: [Opt]; var id: String { title } }
    static func parts(_ g: Group) -> [Part] {
        switch g {
        case .match: return [
            Part(title: "The match", note: "How it ends, how it starts, your last matches.", icon: "flag.checkered", opts: [.end, .start, .titles]),
            Part(title: "Shooting", note: "Bullets, reloading, how exact you have to be.", icon: "scope", opts: [.hits, .bullets, .reload, .rate, .size, .help, .middle, .range]),
            Part(title: "Life and knockouts", note: "How long you’re out, what a knockout gives.", icon: "heart.fill", opts: [.out, .up, .safe, .heal, .prize, .secret]),
            Part(title: "Things in the room", note: "Life circles, flashbangs, the monster.", icon: "circle.dashed", opts: [.life, .bang, .blind, .monster, .arrow])]
        case .seeing: return [
            Part(title: "Finding players", note: "How fast and how sure circles appear.", icon: "viewfinder", opts: [.proof, .early, .smooth, .day, .sun, .speed]),
            Part(title: "Your flash", note: "How bright it is, and mirrors.", icon: "flashlight.on.fill", opts: [.flash, .mirror]),
            Part(title: "For testing", note: "What the game sees, more in the match log.", icon: "waveform.path.ecg", opts: [.eyes, .record])]
        case .feel: return [
            Part(title: "On the screen", note: "Circle, aim mark, camera picture, text.", icon: "iphone", opts: [.ring, .dot, .view, .night, .text]),
            Part(title: "Hits", note: "What you see when you hit, miss or get hit.", icon: "burst.fill", opts: [.hit, .miss, .hurt, .dead]),
            Part(title: "Sound and vibration", note: "Shaking, voice, heartbeat.", icon: "speaker.wave.2.fill", opts: [.recoil, .touch, .voice, .heart]),
            Part(title: "Firing and practice", note: "Hold to fire, how the target moves.", icon: "hand.tap.fill", opts: [.hold, .pace])]
        case .new: return [
            Part(title: Lab.developer ? "Classes and reload" : "Classes", note: "Soldier, Tank, Assassin." + (Lab.developer ? " Three ways to reload." : ""), icon: "person.3.fill", opts: Lab.developer ? [.kinds, .load] : [.kinds]),
            Part(title: "Abilities", note: "A harder flashbang, the Copycat.", icon: "bolt.fill", opts: [.clear, .cat]),
            Part(title: "Shooting", note: "Three rules for bold shots.", icon: "scope", opts: [.last, .revenge, .steal]),
            Part(title: "How it ends", note: "One more, last fall, the last 30 seconds.", icon: "flag.checkered", opts: [.more, .fall, .finale]),
            Part(title: "Hear and feel", note: "Loud means close, a soft tick.", icon: "ear.fill", opts: [.loud, .sense])]
        }
    }
    struct Info { let title: String, names: [String], normal: Int; var note = "" }
    var group: Group {
        switch self {
        case .end, .hits, .bullets, .reload, .rate, .size, .help, .middle, .out, .up, .safe, .life, .bang, .blind, .monster, .heal, .prize, .start, .secret, .arrow, .titles, .range: return .match
        case .kinds, .load, .loud, .clear, .cat, .more, .fall, .last, .revenge, .steal, .sense, .finale: return .new
        case .proof, .early, .flash, .sun, .day, .speed, .smooth, .mirror, .eyes, .record: return .seeing
        default: return .feel
        }
    }
    /// The host's choice counts for everyone.
    var shared: Bool { group == .match || group == .new && self != .sense }
    var normal: Int { info.normal }
    /// Only on or off: a checkbox.
    var box: Bool { info.names == Opt.offOn }
    static let offOn = ["Off", "On"]

    var info: Info {
        func box(_ t: String, _ on: Bool, _ note: String = "") -> Info { Info(title: t, names: Opt.offOn, normal: on ? 1 : 0, note: note) }
        switch self {
        case .kinds: return box("Classes", true, "Everyone picks Soldier, Tank or Assassin before the match. Every tap fires; each has its own life, damage, bullets and ability. Shoot the ability’s circle to take it, then use its button. While this is on, “Hits to knock someone out”, the number of “Bullets”, “Flashbangs” and “Copycat” do nothing. Off: the game as in build 26.")
        case .load: return Info(title: "Reload version", names: ["Ring", "Instant", "Text box"], normal: 0, note: "To compare while testing. With “Instant” the Soldier has 10 bullets instead of 15 and the Assassin 38 life instead of 55, so that the classes stay even.")
        case .loud: return box("Loud means close", false, "When someone fires, you hear how near they are: loud and sharp in your room, softer from the next one, faint and dull from far away. Fun because every shot gives away where you are. The iPhones measure it by radio: 11 or later on both sides, but not SE or 16e. When they can’t, shots sound as always.")
        case .clear: return box("Flashbang: the white only clears while you hold your phone up", false, "Fun because hiding your light no longer saves you. After 6 seconds it clears in any case. Flashbangs also come after 1 kill or death, not 2.")
        case .cat: return box("Copycat", false, "A blue circle comes in the first 20 seconds. Shoot it, then press its button whenever you like. Every phone fizzes for 1.5 seconds. Whoever then holds their phone like you is hit: pointed ahead goes white, pointed at the floor loses 50 life, but never the last 25. Fun because you have to guess their arm, and they yours.")
        case .more: return box("One more? Ask everyone once", true, "When someone taps Play again, every other phone ticks once and its key says who wants another round. Fun because the next one starts while everyone is still laughing. Doing nothing means no.")
        case .fall: return box("Last fall", false, "After the deciding knockout: 4 seconds of red for whoever fell, and a clear view of it for everyone else. Then the result. Fun because the end is a moment, not a list. Only when the match ends by kills.")
        case .last: return box("The last bullet counts double", false, "Fun because an almost empty gun becomes a choice: reload now, or risk the big one.")
        case .revenge: return box("Revenge: the first hit on whoever knocked you out counts double", false, "Fun because being knocked out gives you someone to hunt.")
        case .steal: return box("Every hit gives you 10 life", false, "Fun because attacking is the way out when you’re nearly out.")
        case .sense: return box("Feel a soft tick when your aim is on someone", false, "Fun because you can look at the room instead of the screen. Only this phone.")
        case .finale: return box("Last 30 seconds: one hit knocks out", false, "Fun because nobody is safe until the end. Only when the match ends by time.")
        case .end: return Info(title: "The match ends", names: ["First to 1", "First to 3", "First to 5", "1 minute", "2 minutes", "3 minutes", "5 minutes"], normal: 1)
        case .hits: return Info(title: "Hits to knock someone out", names: ["1", "2", "3", "4"], normal: 3)
        case .bullets: return Info(title: "Bullets", names: ["6", "10", "20", "Endless"], normal: 2)
        case .reload: return Info(title: "Reload", names: ["Circle above you", "Point at the floor", "By itself, 3 s"], normal: 0, note: "The circle is always straight above you: raise the phone. The floor also works when you still have bullets.")
        case .rate: return Info(title: "Fastest fire", names: ["As you tap", "7 a second", "3 a second", "2 a second"], normal: 0)
        case .size: return Info(title: "Size of the hit circle", names: ["Small", "Normal", "Large", "Largest"], normal: 1, note: "Largest is what the game had before build 13.")
        case .help: return Info(title: "Shots just beside the circle", names: ["Miss", "Count if close", "Count if near"], normal: 0)
        case .middle: return box("The middle of the circle counts double", false)
        case .out: return Info(title: "Knocked out for", names: ["5 s", "8 s", "12 s"], normal: 1, note: "Getting up faster saves up to half.")
        case .up: return Info(title: "Get up faster by", names: ["Shaking", "Tapping", "Both", "Just wait"], normal: 0)
        case .safe: return Info(title: "Safe after getting up", names: ["No", "2 s", "4 s", "Until you fire"], normal: 1, note: "Until you fire: at most 5 seconds.")
        case .life: return Info(title: "Life circles", names: ["Never", "Sometimes", "Often"], normal: 1)
        case .bang: return Info(title: "Flashbangs", names: ["Never", "After 2 kills or deaths", "From the start"], normal: 1, note: "Shoot the lightning circle to take one. Its button, bottom left, sets it off when you want: everyone else’s screen goes white and they can’t fire. It is one single flash, softer when Reduce Motion is on.")
        case .blind: return Info(title: "A flashbang blinds for", names: ["1 s", "2 s", "3 s"], normal: 0)
        case .monster: return Info(title: "Monster", names: ["Off", "A different one every time", "Screams", "Stands still", "Only in your flash", "Crawls", "Behind you"], normal: 0, note: "When no opponent is near, something may be in the room, and some of them scream. Sometimes nothing comes. It can’t hurt you and gives no points. Shoot it to make it go, which costs the bullet, or look away. It is gone the moment a player could be in view.")
        case .heal: return box("Life slowly returns if nobody hits you", false)
        case .prize: return Info(title: "A knockout gives you", names: ["Nothing", "25 life", "Full bullets"], normal: 0)
        case .start: return Info(title: "Time to spread out first", names: ["3 s", "10 s", "20 s"], normal: 0)
        case .secret: return box("Hide how much life others have", false)
        case .arrow: return box("Arrow to reload and life", true)
        case .titles: return box("Silly titles at the end", true)
        case .range: return box("Accuracy test, no damage", false)

        case .proof: return Info(title: "Proof before a circle shows", names: ["Quick", "Normal", "Careful"], normal: 1, note: "Quick: sooner, more wrong circles. Careful: about twice as slow, far fewer wrong circles.")
        case .early: return Info(title: "A circle that isn’t proven yet", names: ["Dashed", "Same as proven", "Hidden"], normal: 0)
        case .flash: return Info(title: "Brightness of your flash", names: ["Dim", "Normal", "Bright", "Full"], normal: 1, note: "Normal gets brighter by itself where there is daylight. The rhythm never changes: at most 3 flashes a second.")
        case .sun: return Info(title: "Camera facing bright light", names: ["Darkens itself", "Never darkens", "Always dark"], normal: 0)
        case .day: return Info(title: "Finding players in daylight", names: ["By itself", "Always", "Never"], normal: 0, note: "By itself: a third way of looking, only while the camera measures daylight. In the dark nothing changes. Never: as in build 21.")
        case .speed: return Info(title: "Pictures a second", names: ["30", "60", "120"], normal: 1, note: "In simulation 120 finds players a little sooner and 30 much later. 120 makes the phone warmer. Used from the next match on.")
        case .smooth: return Info(title: "How the circle moves", names: ["Straight to the light", "Normal", "Smoother"], normal: 1)
        case .mirror: return box("Shots at a reflection count", true)
        case .eyes: return box("Show what the game sees", false, "Small grey marks on every light, and live numbers. Only for testing.")
        case .record: return box("Save the brightness around the lights", false, "Only for testing, only by day. Adds small, coarse patches of brightness to the match log: no pictures, no sound. It stays on this phone unless you share the log.")

        case .pace: return Info(title: "Practice: how fast the target moves", names: ["Still", "Slow", "Normal", "Fast", "Very fast"], normal: 2, note: "Only when you practise alone. It counts at once, also in the middle of practice.")
        case .hold: return box("Hold your finger down to keep firing", false)
        case .ring: return Info(title: "Circle", names: ["Glowing", "Thin", "Corners"], normal: 0)
        case .dot: return Info(title: "Aim mark", names: ["Dot", "Big dot", "Cross", "None"], normal: 0)
        case .hit: return Info(title: "When you hit", names: ["Fill and number", "Only number", "Only cross"], normal: 0)
        case .miss: return Info(title: "When you miss", names: ["Mark and shake", "Only shake", "Nothing"], normal: 0)
        case .recoil: return Info(title: "Picture shakes", names: ["Not", "Half", "Fully"], normal: 2)
        case .view: return Info(title: "Camera picture", names: ["Gritty", "Light", "Clear"], normal: 0)
        case .night: return box("Brighten the picture in the dark", true, "Only what you see. It doesn’t change how players are found.")
        case .hurt: return Info(title: "When you’re hit", names: ["Cracks and red", "Only red", "Only cracks"], normal: 0)
        case .dead: return Info(title: "While you’re out", names: ["Solid red", "Dark red camera"], normal: 0, note: "With dark red, your face no longer lights up for the others.")
        case .text: return Info(title: "Text during a match", names: ["Normal", "Large"], normal: 0)
        case .touch: return Info(title: "Vibration", names: ["Off", "Only when it matters", "Light", "Full"], normal: 3)
        case .voice: return Info(title: "Voice", names: ["Off", "When you die", "More"], normal: 1)
        case .heart: return box("Heartbeat and heavy breathing", true)
        }
    }
}

enum Lab {
    /// The choices that are only for making the game: the reload version, the licence and the match diary. Testers don't get them. Build with SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEVELOPER to have them back.
    #if DEVELOPER
    static let developer = true
    #else
    static let developer = false
    #endif
    typealias Picks = [String: Int]
    /// Only choices that exist and differ from normal. Also for what another phone sends.
    static func clean(_ p: Picks) -> Picks { p.filter { k, v in Opt(rawValue: k).map { v >= 0 && v < $0.info.names.count && v != $0.normal } ?? false } }
    static func load() -> Picks { var p = clean(UserDefaults.standard.dictionary(forKey: "lab") as? Picks ?? [:]); p[Opt.range.rawValue] = nil; if !developer { p[Opt.load.rawValue] = nil }; return p }
    static func save(_ p: Picks) { UserDefaults.standard.set(clean(p), forKey: "lab") }
    static func shared(_ p: Picks) -> Picks { clean(p).filter { Opt(rawValue: $0.key)?.shared == true } }
    /// What differs from normal, in words.
    static func words(_ p: Picks) -> [String] { let c = clean(p); return Opt.allCases.compactMap { o in c[o.rawValue].map { "\(o.info.title): \(o.info.names[$0].lowercased())" } } }

    static let presets: [(name: String, note: String, picks: [Opt: Int])] = [
        ("Normal", "The game as it is meant now.", [:]),
        ("Quick", "2 hits, up in 5 seconds, first to 5.", [.end: 2, .hits: 1, .out: 0]),
        ("Tense", "6 bullets, slow fire, hidden life, 2 hits.", [.hits: 1, .bullets: 0, .rate: 2, .secret: 1, .reload: 1, .safe: 3]),
        ("Garden", "Time to spread out, 3 minutes, bright flash.", [.end: 5, .start: 2, .flash: 2, .life: 2]),
        ("Clear view", "No shaking, no dirt, no cracks, large text.", [.recoil: 0, .view: 2, .hurt: 1, .text: 1]),
        ("Only sure circles", "Careful proof, unproven circles hidden.", [.proof: 2, .early: 2]),
    ]
    static func picks(_ p: [Opt: Int]) -> Picks { Dictionary(uniqueKeysWithValues: p.map { ($0.key.rawValue, $0.value) }) }

    /// One finished match, to compare settings with each other.
    struct Match: Codable, Identifiable { var id = UUID(), at = Date(), changes: [String] = [], shots = 0, hits = 0, circle = -1.0, result = "" }
    static func matches() -> [Match] { UserDefaults.standard.data(forKey: "matches").flatMap { try? JSONDecoder().decode([Match].self, from: $0) } ?? [] }
    static func add(_ m: Match) { if let d = try? JSONEncoder().encode(Array(([m] + matches()).prefix(12))) { UserDefaults.standard.set(d, forKey: "matches") } }
}

/// The screen with all choices. From the menu, the lobby, the result, practice, and in the middle of a match.
struct LabView: View {
    @ObservedObject var game: Game
    let close: () -> Void
    @State private var group = Opt.Group.match
    @State private var tried: Try?
    @State private var open: String?          // the part that is unfolded
    /// A guest sees the host's choices, and nobody changes the rules in the middle of a match.
    private var locked: Bool { !game.mayChangeRules }
    var body: some View {
        VStack(spacing: 0) {
            // "One more?" also reaches whoever is in here.
            if let c = game.call { Key(icon: "play.fill", text: c, main: true, lines: 2) { game.again(); close() }.padding(.horizontal, 20).padding(.top, 10) }
            Top(text: "Lab", close: close)
            HStack(spacing: 16) {
                ForEach(Opt.Group.allCases) { g in
                    Button { group = g; open = nil } label: { Text(g.rawValue.uppercased()).font(.mono(13, "SemiBold")).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(group == g ? Color.hot : .ink).frame(minHeight: 44).overlay(alignment: .bottom) { Rectangle().fill(group == g ? Color.hot : .clear).frame(height: 3) } }.accessibilityAddTraits(group == g ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }.padding(.horizontal, 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    if group == .match { top } else if group == .new { Text(locked ? "The host chooses these for everyone, except the soft tick." : "Ideas to try. In this test version Classes and “One more?” are on, everything else is off until you want it.").foregroundStyle(Color.dim) } else { EmptyView() }
                    ForEach(Opt.parts(group)) { p in fold(p.title, p.note, p.icon, p.opts.filter { game.pick($0) != $0.normal }.count) { ForEach(p.opts) { o in row(o) }; if group == .match, p.opts.contains(.end) { history } } }
                }.padding(.horizontal, 20).padding(.vertical, 16).frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
            }.id(group)
            if let tried { TryView(t: tried) { self.tried = nil } }
        }
        .onAppear { game.listen(true) }.onDisappear { game.listen(false) }
        .font(.mono(14)).foregroundStyle(Color.ink).background(Color(red: 0.03, green: 0.03, blue: 0.036).ignoresSafeArea()).preferredColorScheme(.dark)
        #if targetEnvironment(simulator)
        .onAppear { if let g = Opt.Group.allCases.first(where: { $0.rawValue == Rehearsal.value("-page") }) { group = g; open = Opt.parts(g).first?.title }; if let q = Rehearsal.value("-try")?.split(separator: "="), q.count == 2, let o = Opt(rawValue: String(q[0])), let v = Int(q[1]) { group = o.group; open = Opt.parts(o.group).first { $0.opts.contains(o) }?.title; choose(o, v) } }
        #endif
    }
    /// Picks it, and shows, plays and shakes at once what that changes.
    private func choose(_ o: Opt, _ v: Int) { let was = game.pick(o); game.lab[o.rawValue] = v; tried = Try(o: o, was: was == v ? o.normal : was, now: v); game.demo(o, v) }
    @ViewBuilder private var top: some View {
        if locked {
            Text(game.link?.host == false ? "The host chose these for everyone. “Seeing” and “Look and feel” are yours, and work at once." : "The match can be changed again when this one is over. “Seeing” and “Look and feel” work at once.").foregroundStyle(Color.dim).lineSpacing(4)
        } else {
            fold("Ready-made rules", "Normal, Quick, Tense, Garden and more.", "square.stack.fill", 0) {
                ForEach(Array(Lab.presets.enumerated()), id: \.0) { _, p in
                    let on = Lab.clean(game.lab) == Lab.clean(Lab.picks(p.picks))
                    Button { game.lab = Lab.picks(p.picks) } label: {
                        HStack(spacing: 12) { mark(on, round: true); VStack(alignment: .leading, spacing: 3) { Text(p.name).font(.mono(15, "SemiBold")); Text(p.note).font(.mono(12)).foregroundStyle(Color.dim) }; Spacer(minLength: 0) }.frame(minHeight: 48).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
                Text("This replaces everything on all pages. Then change what you like.").font(.mono(12)).foregroundStyle(Color.dim).lineSpacing(4)
            }
        }
    }
    /// A part of the page: its name and what is in it. A tap unfolds it and folds the one that was open.
    private func fold<C: View>(_ title: String, _ note: String, _ icon: String, _ n: Int, @ViewBuilder _ inside: () -> C) -> some View {
        let on = open == title
        return VStack(alignment: .leading, spacing: 0) {
            Button { open = on ? nil : title } label: {
                HStack(spacing: 13) {
                    Image(systemName: icon).font(.system(size: 15, weight: .bold)).foregroundStyle(.black).frame(width: 32, height: 32).background(Color.ink, in: RoundedRectangle(cornerRadius: 2))
                    VStack(alignment: .leading, spacing: 3) { Text(title.uppercased()).font(.mono(15, "SemiBold")).lineLimit(1).minimumScaleFactor(0.7); Text(note).font(.mono(12)).foregroundStyle(Color.dim).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                    Spacer(minLength: 0)
                    if n > 0 { Text("\(n) CHANGED").font(.mono(11, "SemiBold")).foregroundStyle(Color.hot).fixedSize() }
                    Image(systemName: on ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.dim)
                }.padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: 52).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityValue(on ? "Open" : "Closed")
            if on { VStack(alignment: .leading, spacing: 20) { inside() }.padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 16) }
        }.background(.white.opacity(0.03)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(on ? Color.ink.opacity(0.7) : Color.edge))
    }
    private func mark(_ on: Bool, round: Bool = false) -> some View {
        ZStack { RoundedRectangle(cornerRadius: round ? 10 : 2).strokeBorder(Color.ink, lineWidth: 2); if on { RoundedRectangle(cornerRadius: round ? 5 : 0).fill(Color.hot).frame(width: 10, height: 10) } }.frame(width: 20, height: 20)
    }
    private func row(_ o: Opt) -> some View {
        let i = o.info, v = game.pick(o), off = o.shared && locked
        return VStack(alignment: .leading, spacing: 8) {
            if o.box {
                Button { choose(o, 1 - v) } label: { HStack(spacing: 12) { mark(v == 1); Text(i.title); Spacer(minLength: 0); if v != i.normal { changed } }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityValue(v == 1 ? "On" : "Off")
            } else {
                HStack { Text(i.title); Spacer(minLength: 8); if v != i.normal { changed } }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(Array(i.names.enumerated()), id: \.0) { n, name in
                        Button { choose(o, n) } label: { Text(name).font(.mono(13, "SemiBold")).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(v == n ? Color.black : .ink).background(v == n ? Color.ink : .clear).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.edge)).clipShape(RoundedRectangle(cornerRadius: 3)).contentShape(Rectangle()) }
                            .buttonStyle(.plain).accessibilityLabel("\(i.title): \(name)").accessibilityAddTraits(v == n ? .isSelected : [])
                    }
                }
            }
            if !i.note.isEmpty { Text(i.note).font(.mono(12)).foregroundStyle(Color.dim).lineSpacing(4).fixedSize(horizontal: false, vertical: true) }
        }.disabled(off).opacity(off ? 0.5 : 1)
    }
    private var changed: some View { Text("CHANGED").font(.mono(11, "SemiBold")).foregroundStyle(Color.hot) }
    @ViewBuilder private var history: some View {
        let all = Lab.matches()
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("YOUR LAST MATCHES ON THIS PHONE").font(.mono(12, "SemiBold")).foregroundStyle(Color.dim)
                ForEach(all) { m in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(m.at.formatted(date: .omitted, time: .shortened))  \(m.result)").font(.mono(13, "SemiBold"))
                        Text("\(m.hits) of \(m.shots) shots hit" + (m.circle >= 0 ? String(format: ", circle after %.2f s", m.circle / 1000) : "")).font(.mono(13))
                        Text(m.changes.isEmpty ? "Everything normal" : m.changes.joined(separator: ". ")).font(.mono(12)).foregroundStyle(Color.dim).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}
