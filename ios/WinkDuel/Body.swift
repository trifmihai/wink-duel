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
/// Soldier, Tank or Assassin with one tap.
struct KindPicker: View {
    @ObservedObject var game: Game
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Kind.all) { k in
                let on = game.kind == k.id
                Button { game.choose(k.id) } label: { HStack(spacing: 6) { Image(systemName: k.icon).font(.system(size: 12, weight: .bold)); Text(k.name.uppercased()).font(.mono(12.5, "SemiBold")).lineLimit(1).minimumScaleFactor(0.75) }.foregroundStyle(on ? Color.black : .ink).padding(.horizontal, 3).frame(maxWidth: .infinity, minHeight: 46).background(on ? Color.ink : .clear).contentShape(Rectangle()) }
                    .buttonStyle(.plain).disabled(!k.open(game.kills)).accessibilityLabel("Play as \(k.name)").accessibilityAddTraits(on ? .isSelected : [])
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
/// A small square key with a picture and one word.
struct Tile: View {
    let icon: String, text: String
    var on = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) { Image(systemName: icon).font(.system(size: 16, weight: .semibold)).frame(height: 18); Text(text.uppercased()).font(.mono(11, "SemiBold")).lineLimit(1).minimumScaleFactor(0.7) }.foregroundStyle(on ? Color.black : .ink).padding(.horizontal, 2).frame(maxWidth: .infinity, minHeight: 56)
        }.buttonStyle(TileStyle(on: on))
    }
}
struct TileStyle: ButtonStyle {
    let on: Bool
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View { c.label.background(c.isPressed ? Color.hot : on ? Color.ink : Color(red: 0.04, green: 0.04, blue: 0.047).opacity(0.78)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(on ? Color.ink : .edge)).clipShape(RoundedRectangle(cornerRadius: 3)).contentShape(Rectangle()).opacity(enabled ? 1 : 0.5) }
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
                let k = Kind.of(game.kind)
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
        let k = game.kindOf(s), hits = Kind.of(game.kind).hits(k), name = game.nameOf(s)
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
