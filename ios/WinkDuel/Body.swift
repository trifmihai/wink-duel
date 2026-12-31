import SwiftUI
import UIKit

// The parts every menu is made of. They look like the picture of a body camera: a recording mark, the time, the corners of a viewfinder.

/// The writing along the top of a body camera's picture.
struct Rec: View {
    let unit: String
    private static let clock: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f }()
    private var power: String { let d = UIDevice.current; d.isBatteryMonitoringEnabled = true; return d.batteryLevel < 0 ? "" : "BAT \(Int((d.batteryLevel * 100).rounded()))%" }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { t in
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) { Circle().fill(Color.hot).frame(width: 8, height: 8); Text("REC").font(.mono(11.5, "Bold")).foregroundStyle(Color.hot); Text(Self.clock.string(from: t.date)) }
                    Text("BODY 1  \(unit.isEmpty ? "NO NAME" : unit)")
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 3) { Text("BUILD \(Game.build)"); Text(power) }
            }.font(.mono(11.5)).lineLimit(1).foregroundStyle(Color(white: 0.88)).shadow(color: .black, radius: 2).padding(.horizontal, 10).padding(.vertical, 9)
        }.overlay { Corners().stroke(Color.white.opacity(0.65), lineWidth: 2) }.accessibilityHidden(true)
    }
    /// The two upper corners of a viewfinder.
    private struct Corners: Shape {
        func path(in r: CGRect) -> Path { Path { p in let l = 18.0; p.move(to: CGPoint(x: r.minX, y: r.minY + l)); p.addLine(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX + l, y: r.minY)); p.move(to: CGPoint(x: r.maxX - l, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY + l)) } }
    }
}
/// The white square with a class in it.
struct Badge: View {
    let kind: Kind
    var lit = true, size: CGFloat = 44
    var body: some View { Image(systemName: kind.icon).font(.system(size: size * 0.48, weight: .bold)).foregroundStyle(lit ? Color.black : .ink).frame(width: size, height: size).background(lit ? Color.ink : .white.opacity(0.13), in: RoundedRectangle(cornerRadius: 3)).accessibilityHidden(true) }
}
/// The four corners of a viewfinder, around the few words that appear in the middle of a match.
struct Brackets: Shape {
    func path(in r: CGRect) -> Path { Path { p in let l = 9.0; for (x, y, a, b) in [(r.minX, r.minY, l, l), (r.maxX, r.minY, -l, l), (r.maxX, r.maxY, -l, -l), (r.minX, r.maxY, l, -l)] { p.move(to: CGPoint(x: x + a, y: y)); p.addLine(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x, y: y + b)) } } }
}
#if DEVELOPER
/// Only for developers: the three ways of reloading, to compare them. The host's choice counts for everyone, in practice it is your own.
struct LoadPicker: View {
    @ObservedObject var game: Game
    var body: some View {
        let v = game.pick(.load), free = game.mayChangeRules
        VStack(alignment: .leading, spacing: 9) {
            Head(text: "Developer: reload version")
            HStack(spacing: 0) {
                ForEach(Array(Opt.load.info.names.enumerated()), id: \.0) { n, t in
                    Button { game.lab[Opt.load.rawValue] = n; game.haptics.play(.tick) } label: { Text(t.uppercased()).font(.mono(12.5, "SemiBold")).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(v == n ? Color.black : .ink).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 46).background(v == n ? Color.ink : .clear).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel("Reload version: \(t)").accessibilityAddTraits(v == n ? .isSelected : [])
                }
            }.overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.edge)).clipShape(RoundedRectangle(cornerRadius: 3)).disabled(!free).opacity(free ? 1 : 0.6)
            Text(Opt.load.says(v)).font(.mono(12)).foregroundStyle(Color.dim).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }
}
/// Only for developers: what the game is like for a new player, and for someone who has bought it.
struct PassPicker: View {
    @ObservedObject var game: Game
    @State private var share: URL?
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Head(text: "Developer: licence and ads")
            HStack(spacing: 0) {
                ForEach(Game.Pass.allCases, id: \.self) { p in
                    let on = game.pass == p
                    Button { game.pass = p; game.haptics.play(.tick) } label: { Text(p.name.uppercased()).font(.mono(12.5, "SemiBold")).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(on ? Color.black : .ink).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 46).background(on ? Color.ink : .clear).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel("Licence: \(p.name)").accessibilityAddTraits(on ? .isSelected : [])
                }
            }.overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.edge)).clipShape(RoundedRectangle(cornerRadius: 3))
            Text(game.pass.says + " No real ad is loaded, and nothing can be bought yet.").font(.mono(12)).foregroundStyle(Color.dim).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            Row(icon: "square.and.arrow.up", title: "Share the match diary", note: Diary.words(game.diary)) {
                let u = FileManager.default.temporaryDirectory.appendingPathComponent("wink-duel-diary.csv")
                if (try? Diary.table(game.diary).write(to: u, atomically: true, encoding: .utf8)) != nil { share = u }
            }.disabled(game.diary.isEmpty)
        }.sheet(item: $share) { u in ShareSheet(url: u) }
    }
}
#endif
/// Where an ad will be. It is only a picture of one: it loads nothing, and it can be closed after 5 seconds. Nothing moves or flashes.
struct BreakView: View {
    @ObservedObject var game: Game
    static let wait = 5
    @State private var left = BreakView.wait
    var body: some View {
        ZStack {
            Color(red: 0.09, green: 0.1, blue: 0.13).ignoresSafeArea()
            VStack(spacing: 16) {
                Text("TEST AD").font(.mono(34, "Bold"))
                Text("A real ad would be here. It comes after about 3 minutes of play, and there is always a match between two of them.").multilineTextAlignment(.center).foregroundStyle(Color.dim).lineSpacing(5)
                Text("Your place in the next match is kept.").multilineTextAlignment(.center).lineSpacing(5)
            }.font(.mono(14)).padding(.horizontal, 32).frame(maxWidth: 480)
            Button { game.adOver() } label: { Text(left > 0 ? "\(left)" : "CLOSE").font(.mono(16, "Bold")).frame(minWidth: 76, minHeight: 48).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(left > 0 ? Color.edge : .ink, lineWidth: 2)).contentShape(Rectangle()) }
                .buttonStyle(.plain).disabled(left > 0).accessibilityLabel(left > 0 ? "You can close this in \(left) seconds" : "Close the ad")
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.trailing, 16).padding(.top, 10)
        }.foregroundStyle(Color.ink).task { while left > 0 { try? await Task.sleep(for: .seconds(1)); if Task.isCancelled { return }; left -= 1 } }
    }
}
/// Soldier, Tank or Assassin with one tap.
struct KindPicker: View {
    @ObservedObject var game: Game
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Kind.all) { k in
                let on = game.kind == k.id
                Button { game.choose(k.id) } label: { HStack(spacing: 6) { Image(systemName: k.icon).font(.system(size: 12, weight: .bold)); Text(k.name.uppercased()).font(.mono(12.5, "SemiBold")).lineLimit(1).minimumScaleFactor(0.75) }.foregroundStyle(on ? Color.black : .ink).padding(.horizontal, 3).frame(maxWidth: .infinity, minHeight: 46).background(on ? Color.ink : .clear).contentShape(Rectangle()) }
                    .buttonStyle(.plain).disabled(!game.opens(k)).opacity(game.opens(k) ? 1 : 0.4).accessibilityLabel("Play as \(k.name)").accessibilityAddTraits(on ? .isSelected : [])
            }
        }.overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.edge)).clipShape(RoundedRectangle(cornerRadius: 3))
    }
}
/// Life, damage and bullets of a class, measured against the class that has most of it.
struct Stats: View {
    let kind: Kind
    var body: some View {
        HStack(spacing: 14) {
            one("Life", kind.life, Kind.all.map(\.life).max()!); one("Damage", kind.damage, Kind.all.map(\.damage).max()!); one("Bullets", kind.bullets, Kind.all.map(\.bullets).max()!)
        }
    }
    private func one(_ name: String, _ n: Int, _ most: Int) -> some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline) { Text(name).font(.mono(11)).foregroundStyle(Color.dim); Spacer(minLength: 2); Text("\(n)").font(.mono(14, "Bold")) }
            GeometryReader { g in ZStack(alignment: .leading) { Rectangle().fill(.white.opacity(0.14)); Rectangle().fill(Color.ink).frame(width: g.size.width * Double(n) / Double(most)) } }.frame(height: 6)
        }.accessibilityElement(children: .ignore).accessibilityLabel("\(name) \(n)")
    }
}
/// The top of every page: what it is, and the way back, always in the same corner.
struct Top: View {
    let text: String, close: () -> Void
    var body: some View { HStack { Text(text.uppercased()).font(.mono(24, "Bold")).leaning().padding(.leading, 5).accessibilityAddTraits(.isHeader); Spacer(); Button("Done", action: close).font(.mono(16, "SemiBold")).frame(minWidth: 64, minHeight: 44) }.padding(.horizontal, 20).padding(.top, 10) }
}
/// One thing to do: a picture, what it is, and in small letters what happens when you tap it. main: the big red one, once on every screen.
struct Row: View {
    let icon: String, title: String, note: String
    var main = false, more = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                Image(systemName: icon).font(.system(size: main ? 19 : 15, weight: .bold)).foregroundStyle(.black).frame(width: 32, height: 32).background(main ? Color.clear : .ink, in: RoundedRectangle(cornerRadius: 2))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title.uppercased()).font(.mono(main ? 19 : 15, main ? "Bold" : "SemiBold")).lineLimit(1).minimumScaleFactor(0.7)
                    Text(note).font(.mono(12)).foregroundStyle(main ? Color.black.opacity(0.85) : .dim).multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if more, !main { Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.dim) }
            }.foregroundStyle(main ? Color.black : .ink).padding(.horizontal, 12).padding(.vertical, 8)
        }.buttonStyle(KeyStyle(main: main)).accessibilityElement(children: .combine)
    }
}
/// A small heading over things that belong together.
struct Head: View { let text: String; var body: some View { Text(text.uppercased()).font(.mono(12, "SemiBold")).foregroundStyle(Color.dim).accessibilityAddTraits(.isHeader) } }
/// The pages that open over the menus.
enum Page: String, Identifiable { case you, settings, setup, lab, sounds, classes, safety; var id: String { rawValue } }
struct PageView: View {
    @ObservedObject var game: Game
    let page: Page, close: () -> Void
    var body: some View {
        switch page {
        case .you, .classes: ClassesView(game: game, close: close)
        case .settings: SettingsView(game: game, close: close)
        case .setup: SetupView(game: game, close: close)
        case .lab: LabView(game: game, close: close)
        case .sounds: SoundsView(game: game, close: close)
        case .safety: SafetyView(close: close)
        }
    }
}
/// Everything that isn't playing, one step away from the main menu.
struct SettingsView: View {
    @ObservedObject var game: Game
    let close: () -> Void
    @State private var page: Page?
    @State private var share: URL?
    var body: some View {
        VStack(spacing: 0) {
            Top(text: "Settings", close: close)
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    let n = Lab.words(game.lab).count
                    Head(text: "The game")
                    if !Sounds.slots.isEmpty { Row(icon: "speaker.wave.2.fill", title: "Sounds", note: "Hear every gun and voice, and pick the one you like.") { page = .sounds } }
                    Row(icon: "slider.horizontal.3", title: "Lab", note: n == 0 ? "All rules, ideas to try, look and feel. Everything is normal." : "All rules, ideas to try, look and feel. \(n) changed.") { page = .lab }
                    #if DEVELOPER
                    LoadPicker(game: game).padding(.top, 14)
                    PassPicker(game: game).padding(.top, 14)
                    #endif
                    Head(text: "Good to know").padding(.top, 14)
                    Row(icon: "exclamationmark.triangle.fill", title: "Safety", note: "Flashing lights, distance, the monster.") { page = .safety }
                    if let u = game.saved { Row(icon: "square.and.arrow.up", title: "Share the last match log", note: "Numbers only, no pictures and no names.") { share = u } }
                }.padding(.horizontal, 20).padding(.vertical, 16).frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
            }
        }.font(.mono(13)).foregroundStyle(Color.ink).background(Color(red: 0.03, green: 0.03, blue: 0.036).ignoresSafeArea()).preferredColorScheme(.dark)
            .fullScreenCover(item: $page) { p in PageView(game: game, page: p) { page = nil } }.sheet(item: $share) { u in ShareSheet(url: u) }
    }
}
/// How the match goes: from the lobby and the result. In practice, how you practise.
struct SetupView: View {
    @ObservedObject var game: Game
    let close: () -> Void
    @State private var page: Page?
    private var mine: Bool { game.link?.host == true && game.mayChangeRules }
    var body: some View {
        VStack(spacing: 0) {
            if let c = game.call { Key(icon: "play.fill", text: c, main: true, lines: 2) { game.again(); close() }.padding(.horizontal, 20).padding(.top, 10) }          // "One more?" also reaches whoever is in here
            Top(text: game.practice ? "Practice" : "Setup", close: close)
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    if game.practice, game.classes { Head(text: "Your class"); KindPicker(game: game) } else if !game.practice {
                        Head(text: mine ? "How it ends, for everyone" : "The host chose this for everyone")
                        HStack(spacing: 0) {
                            ForEach([(1, "First to 3 kills"), (4, "2 minutes")], id: \.0) { n, t in
                                let on = game.pick(.end) == n
                                Button { game.lab[Opt.end.rawValue] = n } label: { Text(t.uppercased()).font(.mono(13, "SemiBold")).foregroundStyle(on ? Color.black : .ink).frame(maxWidth: .infinity, minHeight: 46).background(on ? Color.ink : .clear).contentShape(Rectangle()) }
                                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }.overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.edge)).clipShape(RoundedRectangle(cornerRadius: 3)).disabled(!mine).opacity(mine ? 1 : 0.6)
                        let haunted = game.pick(.monster) > 0
                        Row(icon: haunted ? "checkmark" : "eye.slash.fill", title: haunted ? "Monster: on" : "Monster: off", note: "Something may appear and scream when nobody is near. It can’t hurt you.", more: false) { game.lab[Opt.monster.rawValue] = haunted ? 0 : 1 }.disabled(!mine).accessibilityValue(haunted ? "On" : "Off")
                        let c = Lab.words(game.table.rules.lab)
                        if !c.isEmpty { Text("Changed: " + c.joined(separator: ". ")).font(.mono(12)).foregroundStyle(Color.dim).lineSpacing(3).fixedSize(horizontal: false, vertical: true) }
                    }
                    #if DEVELOPER
                    LoadPicker(game: game).padding(.top, 14)
                    #endif
                    Head(text: "More").padding(.top, 14)
                    if game.classes { Row(icon: "person.text.rectangle", title: "Compare the classes", note: "Life, damage, bullets and what each one can do.") { page = .classes } }
                    if !Sounds.slots.isEmpty { Row(icon: "speaker.wave.2.fill", title: "Sounds", note: "Only on this phone.") { page = .sounds } }
                    Row(icon: "slider.horizontal.3", title: "Lab", note: mine ? "All other rules, look and feel." : "Look and feel of this phone. The rules are the host’s.") { page = .lab }
                    if game.table.ph == .end, game.speed != nil || game.steadiness != nil {
                        Head(text: "Finding each other, last match").padding(.top, 14)
                        if let s = game.speed { Text(s).foregroundStyle(Color.dim) }
                        if let s = game.steadiness { Text(s).foregroundStyle(Color.dim) }
                    }
                }.padding(.horizontal, 20).padding(.vertical, 16).frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
            }
        }.font(.mono(13)).foregroundStyle(Color.ink).background(Color(red: 0.03, green: 0.03, blue: 0.036).ignoresSafeArea()).preferredColorScheme(.dark)
            .fullScreenCover(item: $page) { p in PageView(game: game, page: p) { page = nil } }
    }
}
extension View {
    /// A dark plate to read on. strong: the one that is about you.
    func plate(_ strong: Bool = false) -> some View { padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Color(red: 0.035, green: 0.035, blue: 0.042).opacity(0.88)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(strong ? Color.ink : .edge, lineWidth: strong ? 2 : 1)).clipShape(RoundedRectangle(cornerRadius: 3)) }
}
/// Everyone who is in, with their class and how to beat it. Every phone shows it, not only the host's.
struct Roster: View {
    @ObservedObject var game: Game
    var body: some View {
        VStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 10) {
                let k = Kind.of(game.kind, game.instant)
                HStack(spacing: 11) {
                    Badge(kind: k)
                    VStack(alignment: .leading, spacing: 3) { Text(game.name.isEmpty ? "YOU" : "\(game.name.uppercased()), YOU").font(.mono(16, "Bold")).lineLimit(1).minimumScaleFactor(0.7); Text("\(k.life) life, \(k.damage) damage, \(k.bullets) bullets").font(.mono(12)).foregroundStyle(Color.dim).lineLimit(1).minimumScaleFactor(0.7) }
                    Spacer(minLength: 0)
                }.accessibilityElement(children: .combine)
                KindPicker(game: game)
            }.plate(true)
            ForEach(game.seats.filter { $0 != game.slot }, id: \.self) { s in them(s) }
        }
    }
    private func them(_ s: Int) -> some View {
        let k = game.kindOf(s), hits = Kind.of(game.kind, game.instant).hits(k), name = game.nameOf(s)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 11) {
                Badge(kind: k, lit: false)
                VStack(alignment: .leading, spacing: 3) { Text((name == "Them" ? "Your opponent" : name).uppercased()).font(.mono(16, "Bold")).lineLimit(1).minimumScaleFactor(0.7); Text("\(k.name), \(k.life) life").font(.mono(12)).foregroundStyle(Color.dim) }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 3) { Text("\(hits)").font(.mono(20, "Bold")); Text("your hits").font(.mono(11)).foregroundStyle(Color.dim) }
            }
            HStack(alignment: .top, spacing: 8) { Rectangle().fill(Color.bang).frame(width: 2); Text(k.beat).font(.mono(12)).lineSpacing(3).fixedSize(horizontal: false, vertical: true) }.fixedSize(horizontal: false, vertical: true)
        }.plate().accessibilityElement(children: .ignore).accessibilityLabel("\(name == "Them" ? "Your opponent" : name), \(k.name). You need \(hits) hits. \(k.beat)")
    }
}
