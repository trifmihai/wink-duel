import SwiftUI

extension Color {
    static let ink = Color(red: 0.945, green: 0.945, blue: 0.953), dim = Color(red: 0.635, green: 0.64, blue: 0.663), hot = Color(red: 1, green: 0.26, blue: 0.27), edge = Color.white.opacity(0.25), life = Color(red: 0.33, green: 0.88, blue: 0.5)
}
extension Font { static func mono(_ size: CGFloat, _ weight: String = "Regular") -> Font { .custom("WinkMono-\(weight)", fixedSize: size) } }

struct Root: View {
    @ObservedObject var game: Game
    @StateObject private var finder = Finder()
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if game.screen == .game { Play(game: game) } else { Home(game: game, finder: finder) }
        }
        .font(.mono(13)).foregroundStyle(Color.ink).tint(.hot)
        .onAppear {
            #if targetEnvironment(simulator)
            Rehearsal.begin(game, finder)
            #endif
        }
    }
}

/// One row of the screen's menu: a white key, then what it does.
struct Key: View {
    let icon: String, text: String
    var main = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(.black).frame(width: 28, height: 28).background(Color.ink, in: RoundedRectangle(cornerRadius: 2))
                Text(text.uppercased()).font(.mono(15, "SemiBold")).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }.padding(.horizontal, 12)
        }.buttonStyle(KeyStyle(main: main))
    }
}
struct KeyStyle: ButtonStyle {
    let main: Bool
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.frame(maxWidth: .infinity, minHeight: 54).background(c.isPressed ? Color.hot : Color(red: 0.04, green: 0.04, blue: 0.047).opacity(0.72))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(c.isPressed ? Color.hot : main ? Color.ink : Color.edge, lineWidth: main ? 2 : 1)).clipShape(RoundedRectangle(cornerRadius: 3)).contentShape(Rectangle()).opacity(enabled ? 1 : 0.45)
    }
}
struct Bar: View {
    let text: String
    var body: some View { HStack(spacing: 16) { Text(text.uppercased()).font(.mono(14, "SemiBold")).fixedSize(); Rectangle().fill(LinearGradient(colors: [.hot, .hot, .hot.opacity(0)], startPoint: .leading, endPoint: .trailing)).frame(height: 2) }.foregroundStyle(Color.hot) }
}
extension View {
    /// The leaning capitals of the title.
    func leaning() -> some View { transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.176, d: 1, tx: 0, ty: 0)) }
}

struct Home: View {
    @ObservedObject var game: Game
    @ObservedObject var finder: Finder
    @State private var tab = 0
    @State private var share: URL?
    @FocusState private var typing: Bool
    var body: some View {
        ZStack {
            Scene().ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                Bar(text: game.screen == .seek ? "Join a duel" : "Main menu").padding(.top, 14)
                Text("WINK DUEL").font(.mono(42, "Bold")).tracking(-1.2).leaning().shadow(color: .black, radius: 14).padding(.leading, 8).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                Text("2 to 4 iPhones, in real life. Build \(Game.build)").font(.mono(11.5)).foregroundStyle(Color(white: 0.82)).padding(.horizontal, 8).padding(.vertical, 4).background(.black.opacity(0.5)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.edge))
                Spacer(minLength: 20)
                if !game.message.isEmpty { Text(game.message).lineSpacing(5).padding(.leading, 12).padding(.vertical, 3).frame(maxWidth: .infinity, alignment: .leading).background(LinearGradient(colors: [.black.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing)).overlay(alignment: .leading) { Rectangle().fill(Color.hot).frame(width: 3) } }
                if game.screen == .seek { seek } else { menu }
            }.padding(.horizontal, 24).padding(.bottom, 14).frame(maxWidth: 540)
        }.onTapGesture { typing = false }.sheet(item: $share) { u in ShareSheet(url: u) }
    }
    private var seek: some View {
        VStack(alignment: .leading, spacing: 9) {
            if finder.blocked { Text("The app may not look for other phones yet. Allow it in iPhone Settings, Apps, Wink Duel, Local Network.").lineSpacing(5) } else if finder.duels.isEmpty {
                HStack(alignment: .top, spacing: 12) { ProgressView().tint(.ink); Text("Looking for a duel nearby. The other phone taps Start a duel. Keep Wi-Fi and Bluetooth on. You don’t need internet.").lineSpacing(5) }
            }
            ForEach(finder.duels) { d in Key(icon: "arrow.right", text: d.name.isEmpty ? "A duel" : d.name, main: true) { game.start(join: d) }.disabled(game.busy) }
            Key(icon: "chevron.left", text: "Back") { game.link == nil ? close() : game.leave(); finder.stop() }
        }.frame(minHeight: 216, alignment: .top)
    }
    private func close() { game.message = ""; game.screen = .home }
    private var menu: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 22) {
                ForEach(Array(["Duel", "Options", "Safety"].enumerated()), id: \.0) { i, t in
                    Button { tab = i; typing = false } label: { Text(t.uppercased()).font(.mono(15, "SemiBold")).foregroundStyle(tab == i ? Color.hot : .ink).frame(minHeight: 44).overlay(alignment: .bottom) { Rectangle().fill(tab == i ? Color.hot : .clear).frame(height: 3) } }.accessibilityAddTraits(tab == i ? .isSelected : [])
                }
            }
            Group { if tab == 0 { duel } else if tab == 1 { options } else { safety } }.frame(minHeight: 262, alignment: .top)
        }
    }
    private var duel: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack { Text("Your name").foregroundStyle(Color.dim); TextField("", text: Binding(get: { game.name }, set: { game.name = String($0.prefix(10)) }), prompt: Text("Optional").foregroundStyle(Color.dim)).multilineTextAlignment(.trailing).font(.mono(16, "SemiBold")).textInputAutocapitalization(.characters).autocorrectionDisabled().focused($typing).submitLabel(.done) }
                .frame(minHeight: 46).overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.2)).frame(height: 1) }
            Key(icon: "plus", text: "Start a duel", main: true) { typing = false; game.start(host: true) }
            Key(icon: "arrow.right", text: "Join a duel") { typing = false; game.message = ""; game.screen = .seek; finder.start() }
            Key(icon: "scope", text: "Practise alone") { typing = false; game.start() }
            if let u = game.saved { Key(icon: "square.and.arrow.up", text: "Share the last match log") { share = u } }
            Text("This game uses flashing lights. If they can affect you, read Safety first.").font(.mono(12)).foregroundStyle(Color.white.opacity(0.85)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }.disabled(game.busy)
    }
    private func option(_ t: String, _ v: Binding<Bool>) -> some View {
        Button { v.wrappedValue.toggle() } label: {
            HStack(spacing: 12) { ZStack { RoundedRectangle(cornerRadius: 2).strokeBorder(Color.ink, lineWidth: 2); if v.wrappedValue { Rectangle().fill(Color.hot).frame(width: 10, height: 10) } }.frame(width: 20, height: 20); Text(t); Spacer(minLength: 0) }.frame(minHeight: 40).contentShape(Rectangle())
        }.buttonStyle(.plain).overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.12)).frame(height: 1) }.accessibilityValue(v.wrappedValue ? "On" : "Off")
    }
    private var options: some View {
        VStack(alignment: .leading, spacing: 0) {
            option("Arrow to reload and life", $game.rules.arrow); option("2 seconds safe after reviving", $game.rules.prot); option("Heartbeat and heavy breathing", $game.rules.heart); option("Silly titles at the end", $game.rules.titles); option("Accuracy test, no damage", $game.rules.range)
            option("Brighter flash, for sunlight", $game.bright); option("Voice when you die", $game.voice)
            Text("Whoever starts the duel sets these for everyone, except the last two.").font(.mono(11.5)).foregroundStyle(Color.dim).lineSpacing(4).padding(.top, 8)
        }
    }
    private var safety: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Each phone flashes just under 3 times a second, and several phones together flash more. Don’t play if flashing lights can affect you or anyone near you. Keep the room lights on.")
            Text("Stay at least a metre apart, and don’t stare into a flash up close.")
            Text("Watch your step, and grip the phone when you shake it.")
        }.lineSpacing(5).fixedSize(horizontal: false, vertical: true)
    }
}

struct Play: View {
    @ObservedObject var game: Game
    @State private var share: URL?
    var body: some View {
        ZStack {
            FieldView(game: game).ignoresSafeArea()
            Hud(game: game).allowsHitTesting(false)
            if !game.practice, game.table.ph == .lobby { lobby }
            if !game.practice, game.table.ph == .end { result }
            Button { game.leave() } label: { Image(systemName: "xmark").font(.system(size: 17, weight: .medium)).shadow(color: .black, radius: 2).frame(width: 48, height: 48) }
                .accessibilityLabel("Leave the duel").frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.trailing, 10).padding(.top, 4)
        }
        .sheet(item: $share) { u in ShareSheet(url: u) }
    }
    private func panel<V: View>(_ v: V, full: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) { v }.padding(.horizontal, 24).padding(.top, 56).padding(.bottom, 16).frame(maxWidth: 540).frame(maxWidth: .infinity, maxHeight: full ? .infinity : nil, alignment: .bottom)
            .background { Group { if full { Color(red: 0.016, green: 0.016, blue: 0.02).opacity(0.84) } else { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.9), location: 0.25)], startPoint: .top, endPoint: .bottom) } }.ignoresSafeArea() }
            .frame(maxHeight: .infinity, alignment: .bottom)
    }
    private var host: Bool { game.link?.host == true }
    private var crew: String { "\(game.seats.count) players in: " + game.seats.map { $0 == game.slot ? "you" : game.nameOf($0) }.joined(separator: ", ") + "." }
    private var lobby: some View {
        panel(Group {
            Bar(text: "Duel")
            if !game.table.note.isEmpty { Text(game.table.note) }
            if host, game.others.isEmpty {
                Text("Waiting for your friend").font(.mono(22, "Bold"))
                Text("On the other iPhone: open Wink Duel and tap Join a duel. Your name shows up there. Keep Wi-Fi and Bluetooth on. You don’t need internet.").lineSpacing(5)
            } else { Text(crew + (host ? game.others.count < 3 ? " Room for \(3 - game.others.count) more." : "" : " Waiting for the host to start.")).lineSpacing(5) }
            length
            if host { Key(icon: "play.fill", text: "Start", main: true) { game.begin() }.disabled(game.others.isEmpty) }
        }, full: false)
    }
    /// First to 3 knockouts, or 2 minutes. The host picks, everyone sees it.
    private var length: some View {
        HStack(spacing: 0) {
            ForEach([(0, "First to \(Game.kos)"), (2, "2 minutes")], id: \.0) { m, t in
                let on = (host ? game.rules.minutes : game.table.rules.minutes) == m
                Button { game.length(m) } label: { Text(t.uppercased()).font(.mono(13, "SemiBold")).foregroundStyle(on ? Color.black : .ink).frame(maxWidth: .infinity, minHeight: 44).background(on ? Color.ink : .clear).contentShape(Rectangle()) }
                    .buttonStyle(.plain).disabled(!host).accessibilityAddTraits(on ? .isSelected : [])
            }
        }.overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.edge)).clipShape(RoundedRectangle(cornerRadius: 3)).accessibilityLabel("Match length")
    }
    private func numbers(_ a: String, _ b: String, _ c: String, _ font: Font, _ colour: Color) -> some View {
        HStack(spacing: 0) { ForEach(Array([a, b, c].enumerated()), id: \.0) { _, t in Text(t).font(font).foregroundStyle(colour).frame(width: 58, alignment: .trailing) } }
    }
    private var result: some View {
        panel(Group {
            Bar(text: "Result")
            Text(game.winner.uppercased()).font(.mono(38, "Bold")).tracking(-1).leaning().padding(.leading, 7).lineLimit(1).minimumScaleFactor(0.5)
            HStack { Spacer(); numbers("KILLS", "HITS", "MISSES", .mono(10.5, "SemiBold"), .dim) }.padding(.horizontal, 12)
            ForEach(Array(game.rows.enumerated()), id: \.1.id) { i, r in
                HStack {
                    VStack(alignment: .leading, spacing: 4) { Text(r.name).font(.mono(15, "SemiBold")).lineLimit(1).minimumScaleFactor(0.7); if !r.title.isEmpty { Text(r.title).font(.mono(11)).foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true) } }
                    Spacer(minLength: 6)
                    numbers("\(r.ko)", "\(r.hit)", "\(r.miss)", .mono(18, "Bold"), .ink)
                }.accessibilityElement(children: .ignore).accessibilityLabel("\(r.name): \(r.ko) kills, \(r.hit) hits, \(r.miss) misses").padding(.horizontal, 12).padding(.vertical, 10).background(Color(red: 0.04, green: 0.04, blue: 0.047)).overlay(Rectangle().strokeBorder(i == 0 ? Color.ink : .edge, lineWidth: i == 0 ? 2 : 1))
            }
            if let s = game.speed { Text(s).font(.mono(11.5)).foregroundStyle(Color.dim) }
            Key(icon: "arrow.clockwise", text: game.waiting ? "Waiting for the others…" : "Play again", main: true) { game.again() }.disabled(game.waiting)
            Key(icon: "square.and.arrow.up", text: "Share the match log") { share = game.log() }
        }, full: true)
    }
}
extension URL: @retroactive Identifiable { public var id: String { absoluteString } }
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ v: UIActivityViewController, context: Context) {}
}

/// Everything written over the picture during a match.
struct Hud: View {
    @ObservedObject var game: Game
    private static let stamp: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f }()
    private var on: Bool { game.practice || game.table.ph == .play || game.table.ph == .count }
    private var out: Bool { game.me.dead > 0 && game.table.ph == .play }
    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 10) {
                TimelineView(.periodic(from: .now, by: 1)) { t in Text("\(Self.stamp.string(from: t.date))\nBODY \(game.slot + 1)  \(game.name)").font(.mono(10.5)).lineSpacing(3).opacity(0.85) }.accessibilityHidden(true)
                if on, !game.practice, !game.table.rules.range { score }
                if game.left >= 0 { Text(String(format: "%d:%02d", game.left / 60, game.left % 60)).font(.mono(24, "Bold")).foregroundStyle(game.left <= 10 && !out ? Color.hot : .ink).accessibilityLabel("\(game.left) seconds left") }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(.top, 12)
            if on, !out {
                HStack(alignment: .bottom) { life; Spacer(); ammo }.frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 16)
                if let t = game.tag { Text(t.text).font(.mono(11.5)).padding(.horizontal, 8).padding(.vertical, 4).background(t.good ? Color(red: 0.06, green: 0.29, blue: 0.14).opacity(0.8) : Color(red: 0.35, green: 0.06, blue: 0.07).opacity(0.8)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(t.good ? Color.life.opacity(0.6) : Color.hot.opacity(0.6))).id(t.id).transition(.opacity).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(.bottom, 74) }
            }
            if on { Text(game.say).font(.mono(13.5, "SemiBold")).multilineTextAlignment(.center).lineSpacing(5).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.horizontal, 6).padding(.bottom, 112) }
            if out { revive } else if !game.big.isEmpty, on { Text(game.big).font(.mono(120, "Bold")).leaning() }
        }
        .padding(.horizontal, 24).shadow(color: out ? .clear : .black, radius: 2).shadow(color: out ? .clear : .black.opacity(0.6), radius: 4)
        .animation(.easeOut(duration: 0.15), value: game.tag)
    }
    /// Out: the ring fills as you shake. Full means you can't get up any faster.
    private var revive: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle().stroke(.black.opacity(0.28), lineWidth: 16)
                Circle().trim(from: 0, to: game.shaken).stroke(Color.white, style: StrokeStyle(lineWidth: 16, lineCap: .round)).rotationEffect(.degrees(-90)).animation(.easeOut(duration: 0.15), value: game.shaken)
                Text(game.big).font(.mono(96, "Bold")).leaning()
            }.frame(width: 236, height: 236)
            Text(game.shaken < 1 ? "SHAKE" : "FASTEST").font(.mono(20, "Bold")).tracking(3)
        }.accessibilityElement(children: .ignore).accessibilityLabel("You are out. Up in \(game.big) seconds. Shaken \(Int(game.shaken * 100)) percent.")
    }
    private var score: some View {
        HStack(alignment: .top, spacing: 18) {
            ForEach([game.slot] + game.seats.filter { $0 != game.slot }, id: \.self) { s in
                VStack(alignment: .leading, spacing: 4) {
                    Text((s == game.slot ? "You" : game.nameOf(s)).uppercased()).font(.mono(11.5, "SemiBold"))
                    if game.table.rules.minutes > 0 { Text("\(game.table.ko[s])").font(.mono(17, "Bold")) } else { HStack(spacing: 4) { ForEach(0..<Game.kos, id: \.self) { i in Rectangle().strokeBorder(i < game.table.ko[s] ? (out ? Color.ink : .hot) : .ink, lineWidth: 1.5).background(i < game.table.ko[s] ? (out ? Color.ink : .hot) : .clear).frame(width: 8, height: 8) } } }
                }.accessibilityElement(children: .ignore).accessibilityLabel("\(s == game.slot ? "You" : game.nameOf(s)), \(game.table.ko[s]) knockouts")
            }
        }
    }
    private var life: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("LIFE \(game.me.life)").font(.mono(14, "Bold")).foregroundStyle(game.low ? Color.hot : .ink)
            HStack(spacing: 4) { ForEach(0..<4, id: \.self) { i in Rectangle().fill(game.me.life > i * 25 ? (game.low ? Color.hot : .ink) : .white.opacity(0.27)).frame(width: 24, height: 7) } }
        }
    }
    private var ammo: some View {
        VStack(alignment: .trailing, spacing: 7) {
            Text("[\(game.ammo)/\(Game.bullets)]").font(.mono(14, "SemiBold"))
            HStack(spacing: 3) { ForEach(0..<Game.bullets, id: \.self) { i in Rectangle().fill(Color.ink.opacity(i < game.ammo ? 1 : 0.25)).frame(width: 3, height: 16) } }
        }.accessibilityElement(children: .ignore).accessibilityLabel("\(game.ammo) bullets")
    }
}
