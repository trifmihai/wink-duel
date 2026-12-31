import SwiftUI

/// The classes. Every number about them is in this file and nowhere else.
/// They come from simulated matches (tests/duel.c), 20,000 for each pairing, tap speed and aim: every pairing wins 44 to 55 of 100. They belong together: one point of damage more, or 0.03 s of `cool`, and it is 65 to 35. So run that again before you change one.
/// A class is chosen before a match. Each phone only says which one it plays; everyone knows the numbers from here.
struct Kind: Identifiable {
    enum Move { case flashbang, shield, hide }
    let id: Int, name: String, icon: String
    /// life: at the start. damage: what one hit takes. kills: how many it needs before it opens. bullets: until it has to reload. Every tap fires, there is no limit on speed.
    var life: Int, damage: Int, kills: Int, bullets: Int
    /// ms: how much longer reloading takes than raising the phone.
    var load: Double
    /// A shot that follows the last one at once does only `least` of its damage (0 to 1), and all of it after `cool` ms. Every tap still fires. 0: every hit is the same.
    var cool = 0.0, least = 1.0
    let move: Move, moveName: String, moveIcon: String, does: String
    /// Its gun, see Sound.swift, and what helps against it, for the others.
    let gun: String
    var beat: String
    /// What it is like, in a few words.
    let role: String

    static let all = [
        Kind(id: 0, name: "Soldier", icon: "star.fill", life: 156, damage: 19, kills: 0, bullets: 15, load: 2600, cool: 330, least: 0.33, move: .flashbang, moveName: "Flashbang", moveIcon: "bolt.fill", does: "Everyone else sees white for a moment and can’t fire.", gun: "shot", beat: "It can blind you. Hit it before it finds its flashbang.", role: "The classic one. Good at everything."),
        Kind(id: 1, name: "Tank", icon: "shield.fill", life: 240, damage: 10, kills: 25, bullets: 49, load: 4800, cool: 300, least: 0.04, move: .shield, moveName: "Shield", moveIcon: "shield.fill", does: "50 extra life in front of yours, for 3.5 seconds or until it breaks. You can still fire. A flashbang goes through it.", gun: "heavy", beat: "It outlasts you, but reloads slowly. Attack while it loads.", role: "Hard to bring down. Deals little damage."),
        Kind(id: 2, name: "Assassin", icon: "eye.slash.fill", life: 55, damage: 110, kills: 75, bullets: 3, load: 2200, move: .hide, moveName: "Hide", moveIcon: "eye.slash.fill", does: "Your flash goes dark for 3 seconds, so nobody gets a circle on you. A shot ends it at once. Wait until it’s over, and your next shot counts double.", gun: "sniper", beat: "Three shots, then it has to reload. Count them, then attack.", role: "Three sniper shots. Breaks fast."),
    ]
    /// The same three for the reload version "Instant" (Opt.load). Without the wait the Tank would win only 20 of 100 against the Assassin, so four numbers differ: these also come from tests/duel.c.
    static let quick: [Kind] = {
        var a = all
        for i in a.indices { a[i].load = 0 }
        a[0].bullets = 10; a[0].least = 0.45; a[1].least = 0.12; a[2].life = 38
        a[1].beat = "It outlasts you, but each hit is soft. Keep your aim on it."; a[2].beat = "It breaks fast. Hit it before it hits you."
        return a
    }()
    /// What a hit takes, `since` ms after the shot before it. Always a whole number, and never nothing.
    func bite(_ since: Double) -> Int { cool > 0 ? max(1, Int((Double(damage) * min(1, least + (1 - least) * max(0, since) / cool)).rounded())) : damage }
    static func of(_ n: Int, _ instant: Bool = false) -> Kind { (instant ? quick : all)[min(all.count - 1, max(0, n))] }
    /// What a shield takes before it breaks. The rest of that hit goes to your life.
    static let ward = 50
    /// ms: how long Hide and Shield last.
    static let lasts = 3000.0, wardLasts = 3500.0
    /// ms: until the first circle with your ability comes, and from using one (or missing it) to the next. You have to find it and shoot it, like the flashbang.
    static let first = 8000.0...15000.0, every = 30000.0...45000.0
    /// Earned with kills. The licence opens all of them as well, see Game.opens.
    func open(_ kills: Int) -> Bool { kills >= self.kills }
    /// How many hits of this class knock the other one out.
    func hits(_ other: Kind) -> Int { (other.life + damage - 1) / damage }
}

/// Who you are: your name and your class. From the main menu, and from the match setup to compare the classes.
struct ClassesView: View {
    @ObservedObject var game: Game
    let close: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            // "One more?" also reaches whoever is in here.
            if let c = game.call { Key(icon: "play.fill", text: c, main: true, lines: 2) { game.again(); close() }.padding(.horizontal, 20).padding(.top, 10) }
            Top(text: game.link == nil && !game.practice ? "You" : "Classes", close: close)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        if game.link == nil, !game.practice {
                            Text("NAME, SHOWN TO THE OTHERS").font(.mono(12, "SemiBold")).foregroundStyle(Color.dim)
                            TextField("", text: Binding(get: { game.name }, set: { game.name = String($0.prefix(10)) }), prompt: Text("YOUR NAME").foregroundStyle(Color.dim)).font(.mono(18, "Bold")).textInputAutocapitalization(.characters).autocorrectionDisabled().submitLabel(.done).padding(.horizontal, 12).frame(minHeight: 48).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.edge)).accessibilityLabel("Your name").padding(.bottom, 8)
                        }
                        Text("CLASS, TAP ONE TO PLAY IT").font(.mono(12, "SemiBold")).foregroundStyle(Color.dim)
                        Text("You have \(game.kills) \(game.kills == 1 ? "kill" : "kills"). \(game.pass == .open ? "In this test version every class is open." : game.pass == .bought ? "The full game is yours, so every class is open." : "Kills open classes. No class is stronger than another.")").foregroundStyle(Color.dim).lineSpacing(4)
                        if !game.classes { Text("Classes are switched off in the Lab, page New.").foregroundStyle(Color.hot).lineSpacing(4) }
                    }.fixedSize(horizontal: false, vertical: true)
                    ForEach(game.kinds) { k in card(k) }
                    if game.pass == .none {
                        VStack(alignment: .leading, spacing: 8) { Text("FULL GAME").font(.mono(15, "Bold")); Text("One payment, no subscription. Opens every class at once and removes all ads. It isn’t on sale in this test version.").foregroundStyle(Color.dim).lineSpacing(4).fixedSize(horizontal: false, vertical: true) }.plate().accessibilityElement(children: .combine)
                    }
                }.padding(.horizontal, 20).padding(.vertical, 14).frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
            }
        }
        .font(.mono(13)).foregroundStyle(Color.ink).background(Color(red: 0.03, green: 0.03, blue: 0.036).ignoresSafeArea()).preferredColorScheme(.dark)
    }
    private func card(_ k: Kind) -> some View {
        let mine = game.kind == k.id, open = game.opens(k)
        return Button { game.choose(k.id) } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Badge(kind: k, lit: mine, size: 36)
                    VStack(alignment: .leading, spacing: 3) { Text(k.name.uppercased()).font(.mono(19, "Bold")); Text(k.role).font(.mono(12)).foregroundStyle(Color.dim).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                    Spacer(minLength: 4)
                    Text(k.kills == 0 ? "FROM THE START" : !open ? "\(k.kills - game.kills) MORE" : "\(k.kills) KILLS").font(.mono(12, "SemiBold")).foregroundStyle(k.kills == 0 ? Color.dim : .bang)
                }
                Stats(kind: k)
                // The details only of the one you play: three times all of it is too much to read.
                if mine {
                Text("Hits it needs to knock someone out").font(.mono(11)).foregroundStyle(Color.dim)
                HStack(spacing: 0) {
                    ForEach(game.kinds) { o in HStack(spacing: 6) { Image(systemName: o.icon).font(.system(size: 11, weight: .bold)); Text("\(k.hits(o)) hits").font(.mono(13, "SemiBold")) }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .ignore).accessibilityLabel("\(k.hits(o)) hits for a \(o.name)") }
                }.padding(.vertical, 2)
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: k.moveIcon).font(.system(size: 14, weight: .bold)).foregroundStyle(Color.bang).frame(width: 28, height: 18)
                    Text("\(Text(k.moveName + ".").font(.mono(13, "SemiBold"))) \(k.does) Shoot its circle in the room to get it.").lineSpacing(4).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                if k.cool > 0 { HStack(alignment: .top, spacing: 12) { Image(systemName: "circle.dotted").font(.system(size: 14, weight: .bold)).foregroundStyle(Color.bang).frame(width: 28, height: 18); Text("\(Text("Every tap fires.").font(.mono(13, "SemiBold"))) Fast shots hit softer, \(k.bite(1000 / 9)) instead of \(k.damage). The small ring around your aim shows how hard the next one hits.").lineSpacing(4).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) } }
                Text("YOU PLAY THIS ONE").font(.mono(12, "SemiBold")).foregroundStyle(Color.hot)
                }
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Color(red: 0.055, green: 0.055, blue: 0.065)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(mine ? Color.ink : .edge, lineWidth: mine ? 2 : 1)).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!open).opacity(open ? 1 : 0.5).accessibilityAddTraits(mine ? .isSelected : [])
    }
}

/// The button of your class, bottom left once you have found your ability.
struct MoveButton: View {
    @ObservedObject var game: Game
    var body: some View {
        let k = Kind.of(game.me.kind)
        Button { game.useBang() } label: {
            ZStack {
                Circle().fill(.black.opacity(0.4))
                Circle().strokeBorder(Color.bang, lineWidth: 2.5)
                Image(systemName: k.moveIcon).font(.system(size: 24, weight: .bold)).foregroundStyle(Color.bang)
            }.frame(width: 62, height: 62).contentShape(Circle())
        }.buttonStyle(.plain).opacity(game.ready ? 1 : 0.45).allowsHitTesting(game.ready)
            .accessibilityLabel("Use \(k.moveName)")
    }
}
