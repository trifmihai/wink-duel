import SwiftUI

/// Which sounds there are to pick from. The list comes with the app, next to the sound files: sounds/options.json. The first of each is the normal one.
enum Sounds {
    typealias Picks = [String: String]
    struct Choice: Codable, Identifiable { let id: String, name: String, files: [String] }
    struct Slot: Identifiable { let id: String, title: String, note: String }
    enum Part: String, CaseIterable, Identifiable { case gun = "Guns", people = "People", other = "Abilities", match = "In a match"; var id: String { rawValue }
        var slots: [Slot] {
            switch self {
            case .match: return []
            case .gun: return [Slot(id: "sniper", title: "The Assassin’s shot", note: ""), Slot(id: "heavy", title: "The Tank’s shot", note: ""), Slot(id: "shot", title: "The Soldier’s shot", note: ""), Slot(id: "far", title: "Their shot", note: "When another player fires. A Tank and an Assassin sound like their own gun, from further away."), Slot(id: "reload", title: "Reload", note: ""), Slot(id: "empty", title: "No bullets left", note: ""), Slot(id: "casing", title: "Bullet case falls", note: "Quiet in the game, after every shot."), Slot(id: "whiz", title: "A shot just misses you", note: "")]
            case .people: return [Slot(id: "hit", title: "You hit someone", note: ""), Slot(id: "theirs", title: "Their voice when you kill them", note: ""), Slot(id: "knockout", title: "You kill someone", note: "Together with their voice."), Slot(id: "hurt", title: "You get hit", note: ""), Slot(id: "pain", title: "Your voice when hit", note: "Together with the hit."), Slot(id: "down", title: "You die", note: ""), Slot(id: "death", title: "Your voice when you die", note: "Together with the fall."), Slot(id: "revive", title: "You get up again", note: ""), Slot(id: "hard", title: "Heavy breathing", note: "Quiet in the game, when your life is low.")]
            case .other: return [Slot(id: "cloak", title: "The Assassin goes dark", note: ""), Slot(id: "ward", title: "The Tank’s shield goes up", note: ""), Slot(id: "block", title: "A hit on the shield", note: ""), Slot(id: "shatter", title: "The shield breaks", note: ""), Slot(id: "flashbang", title: "Flashbang", note: ""), Slot(id: "ringing", title: "Ears ringing after it", note: "Quiet in the game."), Slot(id: "crack", title: "Glass cracks", note: "Together with a hit."), Slot(id: "heart", title: "Heartbeat", note: ""), Slot(id: "pickup", title: "Life picked up", note: "")]
            }
        }
    }
    static let choices: [String: [Choice]] = {
        guard let u = Bundle.main.url(forResource: "options", withExtension: "json", subdirectory: "sounds"), let d = try? Data(contentsOf: u) else { return [:] }
        return (try? JSONDecoder().decode([String: [Choice]].self, from: d)) ?? [:]
    }()
    /// Only moments with something to choose.
    static func filled(_ p: Part) -> [Slot] { p.slots.filter { (choices[$0.id]?.count ?? 0) > 1 } }
    static let slots: [Slot] = Part.allCases.flatMap { filled($0) }
    static func choice(_ slot: String, _ p: Picks) -> Choice? { let c = choices[slot]; return c?.first { $0.id == p[slot] } ?? c?.first }
    /// Nothing is played: "None", or this app has no sound for it.
    static func silent(_ slot: String, _ p: Picks) -> Bool { choice(slot, p)?.files.isEmpty ?? true }
    static func load() -> Picks { (UserDefaults.standard.dictionary(forKey: "sounds") as? Picks ?? [:]).filter { k, v in choices[k]?.contains { $0.id == v } ?? false } }
    static func save(_ p: Picks) { UserDefaults.standard.set(p, forKey: "sounds") }
    /// Every choice in words, to send to whoever makes the next version.
    static func list(_ p: Picks) -> String { "Wink Duel build \(Game.build), my sounds:\n" + slots.map { s in "\(s.title): \(choice(s.id, p)?.name ?? "-") [\(s.id)=\(choice(s.id, p)?.id ?? "-")]" }.joined(separator: "\n") }

    /// Several sounds together, exactly as in a match.
    static let moments: [(name: String, parts: [(String, Float, Double)])] = [
        ("You fire", [("shot", 1, 0), ("kick", 1, 0), ("casing", 1, 0.45)]),
        ("You hit", [("shot", 1, 0), ("kick", 1, 0), ("hit", 1, 0.07), ("casing", 1, 0.45)]),
        ("You kill", [("shot", 1, 0), ("kick", 1, 0), ("hit", 1, 0.07), ("knockout", 1, 0.12), ("theirs", 1, 0.2), ("kick", 0.8, 0.42)]),
        ("You get hit", [("far", 1, 0), ("hurt", 1, 0.06), ("crack", 1, 0.09), ("pain", 1, 0.15), ("kick", 1, 0.06), ("buzz", 1, 0.11)]),
        ("You die", [("far", 1, 0), ("down", 1, 0.06), ("death", 1, 0.12), ("pulse", 0.7, 0.41)]),
        ("Assassin", [("cloak", 1, 0), ("sniper", 1, 1.9), ("kick", 1, 1.9), ("hit", 1, 1.97)]),
        ("Tank", [("ward", 1, 0), ("block", 1, 1.2), ("heavy", 1, 1.7), ("heavy", 1, 1.85), ("heavy", 1, 2), ("shatter", 1, 2.6)]),
        ("Flashbang", [("flashbang", 1, 0), ("ringing", 1, 0.12)]),
    ]
}

/// Tap a sound to hear it and pick it. From the menu, the lobby and practice.
struct SoundsView: View {
    @ObservedObject var game: Game
    let close: () -> Void
    @State private var part = Sounds.Part.gun
    @State private var sure = false
    private let grid = [GridItem(.adaptive(minimum: 104), spacing: 6)]
    var body: some View {
        VStack(spacing: 0) {
            Top(text: "Sounds", close: close)
            HStack(spacing: 16) {
                ForEach(Sounds.Part.allCases) { p in
                    Button { part = p } label: { Text(p.rawValue.uppercased()).font(.mono(13, "SemiBold")).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(part == p ? Color.hot : .ink).frame(minHeight: 44).overlay(alignment: .bottom) { Rectangle().fill(part == p ? Color.hot : .clear).frame(height: 3) } }.buttonStyle(.plain).accessibilityAddTraits(part == p ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }.padding(.horizontal, 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(part == .match ? "Hear your picks together, the way a match plays them." : "Tap a sound to hear it and use it, on this phone.").foregroundStyle(Color.dim).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                    if part == .match { together }
                    ForEach(Sounds.filled(part)) { s in row(s) }
                }.padding(.horizontal, 20).padding(.vertical, 16).frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
            }.id(part)
            keep
        }
        .font(.mono(14)).foregroundStyle(Color.ink).background(Color(red: 0.03, green: 0.03, blue: 0.036).ignoresSafeArea()).preferredColorScheme(.dark)
        .onAppear { game.listen(true) }.onDisappear { game.listen(false) }
    }
    private func row(_ s: Sounds.Slot) -> some View {
        let all = Sounds.choices[s.id] ?? [], now = Sounds.choice(s.id, game.picks)?.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack { Text(s.title); Spacer(minLength: 8); if now != all.first?.id { Text("CHANGED").font(.mono(11, "SemiBold")).foregroundStyle(Color.hot) } }
            LazyVGrid(columns: grid, alignment: .leading, spacing: 6) {
                ForEach(all) { c in key(c.name, on: now == c.id) { game.pick(s.id, c.id) }.accessibilityLabel("\(s.title): \(c.name)").accessibilityAddTraits(now == c.id ? .isSelected : []) }
            }
            if !s.note.isEmpty { Text(s.note).font(.mono(12)).foregroundStyle(Color.dim).lineSpacing(4).fixedSize(horizontal: false, vertical: true) }
        }
    }
    private func key(_ t: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(t).font(.mono(13, "SemiBold")).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(on ? Color.black : .ink).background(on ? Color.ink : .clear).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(on ? Color.ink : .edge)).clipShape(RoundedRectangle(cornerRadius: 3)).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
    /// How the picks sound together.
    private var together: some View {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 2), spacing: 6) {
                ForEach(Array(Sounds.moments.enumerated()), id: \.offset) { _, m in key(m.name, on: false) { game.sound.hush(); for p in m.parts { game.sound.play(p.0, p.1, after: p.2) } } }
            }
    }
    /// Always in reach: the list to send, and the way back.
    private var keep: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ShareLink(item: Sounds.list(game.picks)) { Text("Send my picks").font(.mono(13, "SemiBold")).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 44).background(Color.ink, in: RoundedRectangle(cornerRadius: 3)) }.buttonStyle(.plain)
                key("Back to normal", on: false) { sure = true }.confirmationDialog("Put every sound back to normal?", isPresented: $sure, titleVisibility: .visible) { Button("Back to normal", role: .destructive) { game.normalSounds() }; Button("Keep my picks", role: .cancel) {} }.disabled(game.picks.isEmpty).opacity(game.picks.isEmpty ? 0.45 : 1)
            }
        }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 8).frame(maxWidth: 560).frame(maxWidth: .infinity).background(Color(red: 0.06, green: 0.06, blue: 0.07).ignoresSafeArea()).overlay(alignment: .top) { Rectangle().fill(Color.edge).frame(height: 1) }
    }
}
