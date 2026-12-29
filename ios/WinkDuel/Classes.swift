import SwiftUI

/// The classes. Every number about them is in this file and nowhere else.
/// A class is chosen before a match. Each phone only says which one it plays; everyone knows the numbers from here.
struct Kind: Identifiable {
    enum Move { case flashbang, shield, hide }
    let id: Int, name: String, icon: String
    /// life: at the start. damage: what one hit takes. gap: ms between two shots. kills: how many it needs before it opens. bullets: only if the Lab says "Tap freely, own bullets".
    let life: Int, damage: Int, gap: Double, kills: Int, bullets: Int
    let move: Move, moveName: String, moveIcon: String, does: String

    static let all = [
        Kind(id: 0, name: "Soldier", icon: "star.fill", life: 100, damage: 17, gap: 500, kills: 0, bullets: 12, move: .flashbang, moveName: "Flashbang", moveIcon: "bolt.fill", does: "Everyone else sees white for a moment and can’t fire."),
        Kind(id: 1, name: "Tank", icon: "shield.fill", life: 120, damage: 13, gap: 500, kills: 25, bullets: 14, move: .shield, moveName: "Shield", moveIcon: "shield.fill", does: "40 extra life in front of yours, for 4 seconds or until it breaks. You can still fire. A flashbang goes through it."),
        Kind(id: 2, name: "Assassin", icon: "eye.slash.fill", life: 80, damage: 28, gap: 667, kills: 75, bullets: 7, move: .hide, moveName: "Hide", moveIcon: "eye.slash.fill", does: "Your flash goes dark for 3 seconds, so nobody gets a circle on you. You can’t fire meanwhile. Your first shot afterwards counts double."),
    ]
    static func of(_ n: Int) -> Kind { all[min(all.count - 1, max(0, n))] }
    /// What a shield takes before it breaks. The rest of that hit goes to your life.
    static let ward = 40
    /// ms: how long Hide and Shield last.
    static let lasts = 3000.0, wardLasts = 4000.0
    /// ms: until the first circle with your ability comes, and from using one (or missing it) to the next. You have to find it and shoot it, like the flashbang.
    static let first = 8000.0...15000.0, every = 30000.0...45000.0
    /// ms between two shots at most when everyone taps freely: a fast thumb helps, but doesn't decide.
    static let quickest = 250.0
    /// This is the version for trying them out: the kills are shown, and nothing is locked.
    static let allOpen = true
    func open(_ kills: Int) -> Bool { Kind.allOpen || kills >= self.kills }
    var speed: String { String(format: gap == 500 ? "%.0f a second" : "%.1f a second", 1000 / gap) }
}

/// The menu with the classes: from the main menu, the lobby, practice and the result.
struct ClassesView: View {
    @ObservedObject var game: Game
    let close: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            // "One more?" also reaches whoever is in here.
            if let c = game.call { Key(icon: "play.fill", text: c, main: true, lines: 2) { game.again(); close() }.padding(.horizontal, 20).padding(.top, 10) }
            HStack { Text("CLASSES").font(.mono(24, "Bold")).leaning().padding(.leading, 5); Spacer(); Button("Done", action: close).font(.mono(16, "SemiBold")).frame(minWidth: 64, minHeight: 44) }.padding(.horizontal, 20).padding(.top, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Your kills: \(game.kills)").font(.mono(18, "Bold"))
                        Text("Only kills in matches against other people count. This is a test version: every class is open already. You don’t start with your ability: shoot its circle in the room to take it.").foregroundStyle(Color.dim).lineSpacing(4)
                        if !game.classes { Text("Classes are switched off in the Lab, page New.").foregroundStyle(Color.hot).lineSpacing(4) }
                    }.fixedSize(horizontal: false, vertical: true)
                    ForEach(Kind.all) { k in card(k) }
                }.padding(.horizontal, 20).padding(.vertical, 14).frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
            }
        }
        .font(.mono(13)).foregroundStyle(Color.ink).background(Color(red: 0.03, green: 0.03, blue: 0.036).ignoresSafeArea()).preferredColorScheme(.dark)
    }
    private func card(_ k: Kind) -> some View {
        let mine = game.kind == k.id, open = k.open(game.kills)
        return Button { game.choose(k.id) } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: k.icon).font(.system(size: 18, weight: .bold)).frame(width: 28)
                    Text(k.name.uppercased()).font(.mono(19, "Bold"))
                    Spacer(minLength: 4)
                    Text(k.kills == 0 ? "FROM THE START" : "\(k.kills) KILLS").font(.mono(12, "SemiBold")).foregroundStyle(k.kills == 0 ? Color.dim : .bang)
                }
                stat("Life", "\(k.life)", Double(k.life) / 120)
                stat("Damage", "\(k.damage) a hit", Double(k.damage) / 28)
                if game.law.freely { stat("Bullets", "\(k.bullets)", Double(k.bullets) / 14) } else { stat("Fires", k.speed, 500 / k.gap) }
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: k.moveIcon).font(.system(size: 14, weight: .bold)).foregroundStyle(Color.bang).frame(width: 28, height: 18)
                    Text("\(Text(k.moveName + ".").font(.mono(13, "SemiBold"))) \(k.does)").lineSpacing(4).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                if mine { Text("YOU PLAY THIS ONE").font(.mono(12, "SemiBold")).foregroundStyle(Color.hot) }
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Color(red: 0.055, green: 0.055, blue: 0.065)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(mine ? Color.ink : .edge, lineWidth: mine ? 2 : 1)).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!open).opacity(open ? 1 : 0.5).accessibilityAddTraits(mine ? .isSelected : [])
    }
    private func stat(_ name: String, _ value: String, _ part: Double) -> some View {
        HStack(spacing: 10) {
            Text(name).foregroundStyle(Color.dim).frame(width: 58, alignment: .leading)
            GeometryReader { g in ZStack(alignment: .leading) { Rectangle().fill(.white.opacity(0.14)); Rectangle().fill(Color.ink).frame(width: g.size.width * min(1, part)) } }.frame(height: 7)
            Text(value).font(.mono(13, "SemiBold")).frame(width: 104, alignment: .trailing)
        }.accessibilityElement(children: .combine)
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
