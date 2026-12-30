import SwiftUI

extension Color {
    static let copy = Color(red: 0.42, green: 0.78, blue: 1)          // the Copycat, the same blue as its circle
    static let ink = Color(red: 0.945, green: 0.945, blue: 0.953), dim = Color(red: 0.635, green: 0.64, blue: 0.663), hot = Color(red: 1, green: 0.26, blue: 0.27), edge = Color.white.opacity(0.25), life = Color(red: 0.33, green: 0.88, blue: 0.5), bang = Color(red: 1, green: 0.8, blue: 0.25)
}
extension Font { static func mono(_ size: CGFloat, _ weight: String = "Regular") -> Font { .custom("WinkMono-\(weight)", fixedSize: size) } }

struct Root: View {
    @ObservedObject var game: Game
    @StateObject private var finder = Finder()
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if game.screen == .game { Play(game: game).onAppear { finder.stop() } } else { Home(game: game, finder: finder) }
        }
        .font(.mono(13)).foregroundStyle(Color.ink).tint(.hot)
        .onAppear {
            #if targetEnvironment(simulator)
            Rehearsal.begin(game, finder)
            #endif
        }
    }
}

/// One row of a menu: a white key, then what it does. main: the big red one.
struct Key: View {
    let icon: String, text: String
    var main = false, lines = 1
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            // The one thing to do next is red and in the middle. Everything else is a dark row.
            if main {
                HStack(spacing: 12) { Image(systemName: icon).font(.system(size: 17, weight: .black)); Text(text.uppercased()).font(.mono(19, "Bold")).multilineTextAlignment(.center).lineLimit(lines).minimumScaleFactor(0.6) }.foregroundStyle(.black).padding(.horizontal, 12)
            } else {
                HStack(spacing: 14) {
                    Image(systemName: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(.black).frame(width: 28, height: 28).background(Color.ink, in: RoundedRectangle(cornerRadius: 2))
                    Text(text.uppercased()).font(.mono(15, "SemiBold")).multilineTextAlignment(.leading).lineLimit(lines).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }.padding(.horizontal, 12)
            }
        }.buttonStyle(KeyStyle(main: main))
    }
}
struct KeyStyle: ButtonStyle {
    let main: Bool
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.frame(maxWidth: .infinity, minHeight: main ? 60 : 54).background(main ? (c.isPressed ? Color.ink : .hot) : c.isPressed ? Color.hot : Color(red: 0.04, green: 0.04, blue: 0.047).opacity(0.78))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(main || c.isPressed ? Color.clear : Color.edge)).clipShape(RoundedRectangle(cornerRadius: 3)).contentShape(Rectangle()).opacity(enabled ? 1 : 0.45)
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
    @State private var safety = false
    @State private var share: URL?
    @State private var lab = false
    @State private var sounds = false
    @State private var classes = false
    @FocusState private var typing: Bool
    var body: some View {
        ZStack {
            Scene().ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                Rec(unit: game.name).padding(.top, 8)
                Spacer(minLength: 8)
                Text("WINK DUEL").font(.mono(46, "Bold")).tracking(-1.3).leaning().shadow(color: .black, radius: 14).padding(.leading, 8).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                if game.screen == .seek { Bar(text: "Join a duel") }
                if !game.message.isEmpty { Text(game.message).lineSpacing(5).padding(.leading, 12).padding(.vertical, 3).frame(maxWidth: .infinity, alignment: .leading).background(LinearGradient(colors: [.black.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing)).overlay(alignment: .leading) { Rectangle().fill(Color.hot).frame(width: 3) } }
                if game.screen == .seek { seek } else { menu }
            }.padding(.horizontal, 20).padding(.bottom, 12).frame(maxWidth: 540)
        }.onTapGesture { typing = false }.sheet(item: $share) { u in ShareSheet(url: u) }.fullScreenCover(isPresented: $lab) { LabView(game: game) { lab = false } }.fullScreenCover(isPresented: $sounds) { SoundsView(game: game) { sounds = false } }.fullScreenCover(isPresented: $classes) { ClassesView(game: game) { classes = false } }.fullScreenCover(isPresented: $safety) { SafetyView { safety = false } }
        #if targetEnvironment(simulator)
        .task { if Rehearsal.value("-page") != nil, !Rehearsal.labShown { Rehearsal.labShown = true; let s = Rehearsal.value("-page") == "Sounds"; if s { sounds = true; try? await Task.sleep(for: .seconds(1.5)); await Rehearsal.trySounds(game) } else if Rehearsal.value("-page") == "Classes" { classes = true } else { lab = true }; while !Rehearsal.go { try? await Task.sleep(for: .seconds(0.2)) }; lab = false; sounds = false; classes = false } }
        #endif
    }
    private var seek: some View {
        VStack(alignment: .leading, spacing: 9) {
            if finder.blocked { Text("The app may not look for other phones yet. Allow it in iPhone Settings, Apps, Wink Duel, Local Network.").lineSpacing(5) } else if finder.duels.isEmpty {
                HStack(alignment: .top, spacing: 12) { ProgressView().tint(.ink); Text("Looking for a duel nearby. The other phone taps Start a duel. Keep Wi-Fi and Bluetooth on. You don’t need internet.").lineSpacing(5) }
            }
            ForEach(finder.duels) { d in Key(icon: "arrow.right", text: d.name.isEmpty ? "A duel" : d.name, main: true) { game.start(join: d) }.disabled(game.busy) }
            Key(icon: "chevron.left", text: "Back") { game.cancel(); finder.stop() }
        }.frame(minHeight: 216, alignment: .top)
    }
    private var menu: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 11) {
                    Badge(kind: Kind.of(game.kind))
                    VStack(alignment: .leading, spacing: 1) {
                        TextField("", text: Binding(get: { game.name }, set: { game.name = String($0.prefix(10)) }), prompt: Text("YOUR NAME").foregroundStyle(Color.dim)).font(.mono(18, "Bold")).textInputAutocapitalization(.characters).autocorrectionDisabled().focused($typing).submitLabel(.done).frame(minHeight: 28).accessibilityLabel("Your name")
                        Text("\(game.kills) \(game.kills == 1 ? "kill" : "kills") so far").font(.mono(12)).foregroundStyle(Color.dim)
                    }
                    Button { typing = false; classes = true } label: { HStack(spacing: 5) { Text("Details"); Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)) }.font(.mono(13, "SemiBold")).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("About the classes")
                }
                Stats(kind: Kind.of(game.kind))
                KindPicker(game: game)
            }.plate()
            if game.refused, let u = URL(string: UIApplication.openSettingsURLString) { Key(icon: "gearshape.fill", text: "Open iPhone Settings") { UIApplication.shared.open(u) } }
            Key(icon: "play.fill", text: "Start a duel", main: true) { typing = false; game.start(host: true) }
            Key(icon: "arrow.right", text: "Join a duel") { typing = false; game.message = ""; game.screen = .seek; finder.start() }
            HStack(spacing: 8) {
                Tile(icon: "scope", text: "Practise") { typing = false; game.start() }.accessibilityLabel("Practise alone")
                let n = Lab.words(game.lab).count
                Tile(icon: "slider.horizontal.3", text: n == 0 ? "Lab" : "Lab (\(n))") { typing = false; lab = true }.accessibilityLabel("Lab, \(n) changed")
                if !Sounds.slots.isEmpty { Tile(icon: "speaker.wave.2.fill", text: "Sounds") { typing = false; sounds = true } }
                if let u = game.saved { Tile(icon: "square.and.arrow.up", text: "Log") { share = u }.accessibilityLabel("Share the last match log") }
                Tile(icon: "exclamationmark.triangle", text: "Safety") { typing = false; safety = true }
            }
            Text("This game uses flashing lights. If they can affect you, read Safety first.").font(.mono(12)).foregroundStyle(Color.white.opacity(0.85)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }.disabled(game.busy)
    }
}

struct SafetyView: View {
    let close: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("SAFETY").font(.mono(24, "Bold")).leaning().padding(.leading, 5); Spacer(); Button("Done", action: close).font(.mono(16, "SemiBold")).frame(minWidth: 64, minHeight: 44) }.padding(.horizontal, 20).padding(.top, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Each phone flashes just under 3 times a second. With three or four players the flashes add up to many more in the room, most of all in the dark: then keep the room lights on. Don’t play if flashing lights can affect you or anyone near you.")
                    Text("Stay at least a metre apart, and don’t stare into a flash up close.")
                    Text("A flashbang turns your screen white once, for a second. Reduce Motion makes it softer, and the Lab can switch it off. One idea in the Lab keeps it white, without blinking, until you hold the phone up: 6 seconds at most.")
                    Text("With the Monster switched on, something can appear and scream at you. Stand still when it comes. Leave it off for anyone who is easily frightened or has a weak heart.")
                    Text("Watch your step, and grip the phone when you shake it.")
                }.lineSpacing(5).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 20).padding(.vertical, 16).frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
            }
        }
        .font(.mono(14)).foregroundStyle(Color.ink).background(Color(red: 0.03, green: 0.03, blue: 0.036).ignoresSafeArea()).preferredColorScheme(.dark)
    }
}

struct Play: View {
    @ObservedObject var game: Game
    @State private var share: URL?
    @State private var lab = false
    @State private var sounds = false
    @State private var classes = false
    @State private var asking = false
    @State private var awake = false
    @State private var patient = false
    var body: some View {
        ZStack {
            FieldView(game: game).ignoresSafeArea()
            Hud(game: game).allowsHitTesting(false)
            if game.classes, game.held, game.fighting {
                MoveButton(game: game).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(.leading, 20).padding(.bottom, 74)
            } else if game.held, game.fighting {
                Button { game.useBang() } label: {
                    Group { if game.cat { PhoneSign(low: game.low45) } else { Image(systemName: "bolt.fill").font(.system(size: 25, weight: .bold)) } }.foregroundStyle(game.cat ? Color.copy : .bang).frame(width: 62, height: 62).background(.black.opacity(0.4), in: Circle()).overlay(Circle().strokeBorder(game.cat ? Color.copy : .bang, lineWidth: 2.5)).contentShape(Circle())
                }.buttonStyle(.plain).opacity(game.ready ? 1 : 0.45).allowsHitTesting(game.ready).accessibilityLabel(game.cat ? "Use the Copycat" : "Use the flashbang")
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(.leading, 20).padding(.bottom, 74)
            }
            if !game.practice, game.table.ph == .lobby { lobby }
            if !game.practice, game.table.ph == .end, !game.falling { result }
            VStack(spacing: 0) {
                // One stray touch must not end it for everyone, in the middle of a match or when someone wants another one.
                Button { cross() } label: { symbol("xmark") }.accessibilityLabel("Leave the duel")
                if game.practice { Button { lab = true } label: { symbol("slider.horizontal.3") }.accessibilityLabel("Lab"); if !Sounds.slots.isEmpty { Button { sounds = true } label: { symbol("speaker.wave.2") }.accessibilityLabel("Sounds") } }
                if game.practice || ended && !game.falling { Button { classes = true } label: { symbol("person.crop.square") }.accessibilityLabel("Classes") }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.trailing, 10).padding(.top, 4)
        }
        .sheet(item: $share) { u in ShareSheet(url: u) }
        .fullScreenCover(isPresented: $lab) { LabView(game: game) { lab = false } }
        .fullScreenCover(isPresented: $sounds) { SoundsView(game: game) { sounds = false } }
        .fullScreenCover(isPresented: $classes) { ClassesView(game: game) { classes = false } }
        .onChange(of: game.table.ph) { _, p in if p == .count { lab = false; sounds = false; classes = false; share = nil }; if p == .end && !game.falling || p == .count { asking = false } }          // nobody misses the start
        .confirmationDialog(ended ? "End the duel?" : "Leave the match?", isPresented: $asking, titleVisibility: .visible) {
            Button(ended ? "End the duel for everyone" : host ? "End the match for everyone" : "Leave the match", role: .destructive) { game.leave() }
            if !ended { Button("Look and feel") { lab = true } }
            Button(ended ? "Stay" : "Keep playing", role: .cancel) {}
        } message: { Text(!ended ? "The match goes on while this is open." : eager.isEmpty ? "The others are still in." : eager) }
        #if targetEnvironment(simulator)
        .onChange(of: asking) { _, a in Rehearsal.asks = a }
        .onReceive(NotificationCenter.default.publisher(for: Rehearsal.press)) { n in switch n.object as? String { case "x": cross(); case "stay": asking = false; case "lab": lab = true; case "classes": classes = true; default: lab = false; classes = false } }
        #endif
    }
    private var ended: Bool { game.table.ph == .end }
    /// Who already wants another round.
    private var eager: String { let s = game.others.filter { $0.value.again == game.table.rd }.keys.sorted(); return s.isEmpty ? "" : s.count > 1 ? game.list(s) + " want another round." : game.nameOf(s[0]) == "Them" ? "They want another round." : game.nameOf(s[0]) + " wants another round." }
    /// The X. It asks where leaving ends something for others, once.
    private func cross() { if game.practice || game.table.ph == .lobby || ended && (!host || game.others.isEmpty) { game.leave() } else { asking = true } }
    private func symbol(_ n: String) -> some View { Image(systemName: n).font(.system(size: 17, weight: .medium)).shadow(color: .black, radius: 2).frame(width: 48, height: 48).contentShape(Rectangle()) }
    private func panel<V: View>(_ v: V, full: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) { v }.padding(.horizontal, 24).padding(.top, 56).padding(.bottom, 16).frame(maxWidth: 540).frame(maxWidth: .infinity, maxHeight: full ? .infinity : nil, alignment: .bottom)
            .background { Group { if full { Color(red: 0.016, green: 0.016, blue: 0.02).opacity(0.84) } else { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.9), location: 0.25)], startPoint: .top, endPoint: .bottom) } }.ignoresSafeArea() }
            .frame(maxHeight: .infinity, alignment: .bottom)
    }
    private var host: Bool { game.link?.host == true }
    private var battery: Int? { let d = UIDevice.current; d.isBatteryMonitoringEnabled = true; let v = Int((d.batteryLevel * 100).rounded()); return d.batteryState == .unplugged && v > 0 && v < 26 ? v : nil }
    private var crew: String { "\(game.seats.count) players in: " + game.seats.map { game.titled($0, "you") }.joined(separator: ", ") + "." }
    private var lobby: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rec(unit: game.name).padding(.trailing, 46)
            Bar(text: game.others.isEmpty ? "Waiting for your friend" : game.classes ? "Who you are up against" : "Duel")
            ViewThatFits(in: .vertical) { people; ScrollView { people }.scrollIndicators(.visible) }.frame(maxHeight: .infinity, alignment: .top)
            // Said, never forbidden: without any Wi-Fi network the phones still find each other.
            if host, let u = game.unheard { Text(u + (game.link?.hadWifi == true && game.link?.wifi == false ? " This phone’s Wi-Fi is off." : "") + " Wait a moment, or start anyway.").foregroundStyle(Color.hot).lineSpacing(5) }
            length
            if host { Key(icon: "play.fill", text: "Start", main: true) { game.begin() }.disabled(game.others.isEmpty) } else { Text("Waiting for the host to start. You can still change your class.").foregroundStyle(Color.dim).lineSpacing(5).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
        }.padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 12).frame(maxWidth: 540).frame(maxWidth: .infinity, maxHeight: .infinity).background { LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .black.opacity(0.82), location: 0.3)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
    }
    /// Everyone who is in, on every phone.
    private var people: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !game.table.note.isEmpty { Text(game.table.note) }
            if game.classes { Roster(game: game) } else if !game.others.isEmpty { Text(crew).lineSpacing(5) }
            if host, game.others.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("On the other iPhone: open Wink Duel and tap Join a duel. Your name shows up there. Keep Wi-Fi and Bluetooth on. You don’t need internet.").lineSpacing(5)
                    if game.hidden { Text("Other phones can’t find this duel yet. Turn Wi-Fi on, and allow Local Network in iPhone Settings, Apps, Wink Duel.").foregroundStyle(Color.hot).lineSpacing(5) }
                }.fixedSize(horizontal: false, vertical: true).plate()
            } else if game.others.count < 3 { Text("Room for \(3 - game.others.count) more").font(.mono(12)).foregroundStyle(Color.dim).frame(maxWidth: .infinity, minHeight: 38).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.edge, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))) }
            if let b = battery { Text("This phone’s battery is at \(b)%. At 20 and 10% the iPhone shows a warning on top of the match.").foregroundStyle(Color.dim).lineSpacing(5).fixedSize(horizontal: false, vertical: true) }
        }
    }
    /// The choices most people want at hand. Everything else is in the Lab.
    private var length: some View {
        VStack(alignment: .leading, spacing: 8) {
            let c = Lab.words(game.table.rules.lab)
            if !c.isEmpty { Text("Changed: " + c.joined(separator: ". ")).font(.mono(12)).foregroundStyle(Color.dim).lineSpacing(3).lineLimit(2) }
            HStack(spacing: 0) {
                ForEach([(1, "First to 3"), (4, "2 minutes")], id: \.0) { n, t in
                    let on = game.pick(.end) == n
                    Button { game.lab[Opt.end.rawValue] = n } label: { Text(t.uppercased()).font(.mono(13, "SemiBold")).foregroundStyle(on ? Color.black : .ink).frame(maxWidth: .infinity, minHeight: 44).background(on ? Color.ink : .clear).contentShape(Rectangle()) }
                        .buttonStyle(.plain).disabled(!host).accessibilityAddTraits(on ? .isSelected : [])
                }
            }.overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.edge)).clipShape(RoundedRectangle(cornerRadius: 3))
            HStack(spacing: 8) {
                let haunted = game.pick(.monster) > 0
                Tile(icon: "eye.fill", text: haunted ? "Monster on" : "Monster", on: haunted) { game.lab[Opt.monster.rawValue] = haunted ? 0 : 1 }.disabled(!host).accessibilityValue(haunted ? "On" : "Off")
                Tile(icon: "slider.horizontal.3", text: "Lab") { lab = true }
                if !Sounds.slots.isEmpty { Tile(icon: "speaker.wave.2.fill", text: "Sounds") { sounds = true } }
                if game.classes { Tile(icon: "person.text.rectangle", text: "Classes") { classes = true } }
            }
        }
    }
    private func numbers(_ a: String, _ b: String, _ font: Font, _ colour: Color) -> some View {
        HStack(spacing: 0) { ForEach(Array([a, b].enumerated()), id: \.0) { _, t in Text(t).font(font).foregroundStyle(colour).frame(width: 58, alignment: .trailing) } }
    }
    private var result: some View {
        panel(Group {
            Bar(text: "Result")
            Text(game.winner.uppercased()).font(.mono(38, "Bold")).tracking(-1).leaning().padding(.leading, 7).lineLimit(1).minimumScaleFactor(0.5)
            HStack { Spacer(); numbers("KILLS", "HITS", .mono(10.5, "SemiBold"), .dim) }.padding(.horizontal, 12)
            ForEach(Array(game.rows.enumerated()), id: \.1.id) { i, r in
                HStack {
                    VStack(alignment: .leading, spacing: 4) { Text(r.name).font(.mono(15, "SemiBold")).lineLimit(1).minimumScaleFactor(0.7); if !r.title.isEmpty { Text(r.title).font(.mono(11)).foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true) } }
                    Spacer(minLength: 6)
                    numbers("\(r.ko)", "\(r.hit)", .mono(18, "Bold"), .ink)
                }.accessibilityElement(children: .ignore).accessibilityLabel("\(r.name): \(r.ko) kills, \(r.hit) hits").padding(.horizontal, 12).padding(.vertical, 10).background(Color(red: 0.04, green: 0.04, blue: 0.047)).overlay(Rectangle().strokeBorder(i == 0 ? Color.ink : .edge, lineWidth: i == 0 ? 2 : 1))
            }
            if let s = game.speed { Text(s).font(.mono(12)).foregroundStyle(Color.dim) }
            if let s = game.steadiness { Text(s).font(.mono(12)).foregroundStyle(Color.dim) }
            if game.over.isEmpty { if let u = game.unheard { Text(u + " It keeps its place.").foregroundStyle(Color.hot).lineSpacing(5) } else if game.quiet { Text(game.away ? "The host can’t be reached. Still trying. Tap X to stop." : "Connection lost. Reconnecting…").foregroundStyle(Color.hot).lineSpacing(5) } }
            if !game.over.isEmpty { Text(game.over).foregroundStyle(Color.hot); Key(icon: "chevron.left", text: "Back to the menu", main: true) { game.leave() } }
            else if host, game.others.isEmpty { Text("Everyone else left."); Key(icon: "chevron.left", text: "Back to the lobby", main: true) { game.again() } }
            else if let c = game.call { Key(icon: "play.fill", text: c, main: true, lines: 2) { game.again() } }
            else if host, game.waiting, patient, game.deserted { Key(icon: "chevron.left", text: "Back to the lobby", main: true) { game.again() } }
            else if host, game.waiting, patient { Key(icon: "play.fill", text: "Start without " + missing, main: true, lines: 2) { game.begin() } }
            else { Key(icon: "arrow.clockwise", text: game.waiting ? "Waiting for " + missing : "Play again", main: true, lines: 2) { game.again() }.disabled(game.waiting) }
            if game.classes, game.over.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    let rest = game.others.keys.sorted()
                    Text("Next round" + (rest.isEmpty ? "" : ": " + rest.map { "\(game.nameOf($0) == "Them" ? "they play" : game.nameOf($0)) \(game.wants($0).name)" }.joined(separator: ", "))).font(.mono(12)).foregroundStyle(Color.dim).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    KindPicker(game: game)
                }
            }
            HStack(spacing: 9) {
                Key(icon: "slider.horizontal.3", text: "Lab") { lab = true }
                Key(icon: "square.and.arrow.up", text: "Log") { share = game.saved }.disabled(game.saved == nil).accessibilityLabel("Share the match log")
            }
        }, full: true)
        // A thumb that is still tapping to fire must not choose anything here.
        .allowsHitTesting(awake).task { awake = false; patient = false; try? await Task.sleep(for: .seconds(0.8)); awake = true }
        .task(id: game.waiting) { patient = false; if game.waiting { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { patient = true } } }
    }
    /// Who hasn't chosen to play again yet.
    private var missing: String { let m = game.others.filter { $0.value.again != game.table.rd || game.silent.contains($0.key) }.keys.sorted(); if m.count > 1, game.on(.more) { return game.list(m) }; return m.count == 1 && game.nameOf(m[0]) != "Them" ? game.nameOf(m[0]) : "the others" }
}
/// A small phone that stands or lies like yours, with an arrow the way it points.
struct PhoneSign: View {
    let low: Bool
    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "chevron.up").opacity(low ? 0 : 1)
            RoundedRectangle(cornerRadius: 3).strokeBorder(lineWidth: 2.5).frame(width: 13, height: 22).rotationEffect(.degrees(low ? 90 : 0)).frame(height: 22)
            Image(systemName: "chevron.down").opacity(low ? 1 : 0)
        }.font(.system(size: 10, weight: .black)).frame(width: 40, height: 50)
    }
}
/// A number that went up jumps once, very short. Nothing moves with Reduce Motion, or when it goes down.
struct Pop: ViewModifier {
    let on: Int
    @State private var big = false
    @Environment(\.accessibilityReduceMotion) private var calm
    func body(content: Content) -> some View { content.scaleEffect(big ? 1.2 : 1).onChange(of: on) { was, now in if now > was, !calm { big = true; withAnimation(.easeOut(duration: 0.12)) { big = false } } } }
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
    private var on: Bool { !game.falling && (game.practice || game.table.ph == .play || game.table.ph == .count) }
    private var out: Bool { game.red }
    /// Large text, if chosen in the Lab.
    private var k: CGFloat { game.on(.text) ? 1.35 : 1 }
    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 10) {
                if on, !game.practice, !game.law.range { score }
                if game.left >= 0 { Text(String(format: "%d:%02d", game.left / 60, game.left % 60)).font(.mono(24, "Bold")).foregroundStyle(game.left <= 10 && !out ? Color.hot : .ink).accessibilityLabel("\(game.left) seconds left") }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(.top, 12)
            if on, !out {
                HStack(alignment: .bottom) { life; Spacer(); ammo }.frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 16)
                if let t = game.tag { Text(t.text).font(.mono(15 * k, "SemiBold")).padding(.horizontal, 8).padding(.vertical, 4).background(t.good ? Color(red: 0.06, green: 0.29, blue: 0.14).opacity(0.8) : Color(red: 0.35, green: 0.06, blue: 0.07).opacity(0.8)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(t.good ? Color.life.opacity(0.6) : Color.hot.opacity(0.6))).id(t.id).transition(.opacity).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(.leading, game.held ? 72 : 0).padding(.bottom, 74 + 12 * k) }
            }
            if game.blind, on, !out {
                VStack(spacing: 14) {
                    Text(game.waitsUp ? "PHONE UP" : game.whiteWord).font(.mono(34 * k, "Bold")).leaning()
                    if game.waitsUp { Image(systemName: "arrow.up").font(.system(size: 44, weight: .bold)) }
                }.foregroundStyle(.black).shadow(color: .white, radius: 3)
            }
            if let s = game.sign, on, !out { fizzing(s).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 176 + 24 * k) }
            let alone = game.link?.host == true && !game.silent.isEmpty && game.others.keys.allSatisfy { game.silent.contains($0) }
            if game.quiet || alone, !game.practice, game.table.ph != .end || game.falling { Text((game.link?.wifi == false && game.link?.hadWifi == true ? "YOUR WI-FI IS OFF. " : game.away ? "THE HOST CAN’T BE REACHED. " : "CONNECTION LOST. ") + (game.away ? "STILL TRYING. TAP X TO STOP." : "RECONNECTING…")).multilineTextAlignment(.center).lineSpacing(4).font(.mono(15 * k, "Bold")).padding(10).background(.black.opacity(0.75)).foregroundStyle(Color.hot).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 120) }
            if on { Text(game.say).font(.mono(16 * k, "SemiBold")).multilineTextAlignment(.center).lineSpacing(5).padding(.horizontal, 10).padding(.vertical, 5).background(.black.opacity(game.say.isEmpty || out ? 0 : 0.55), in: RoundedRectangle(cornerRadius: 3)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.horizontal, 6).padding(.bottom, 116 + 24 * k) }
            // "Last fall": whoever fell sees only red. Everyone else keeps the room, and a few small words.
            if game.falling { if !out { Text(game.winner.uppercased()).font(.mono(22 * k, "Bold")).padding(.horizontal, 12).padding(.vertical, 6).background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 3)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 116) } }
            else if out { if !game.hush { revive } } else if !game.big.isEmpty, on { Text(game.big).font(.mono(120, "Bold")).leaning() }
        }
        .padding(.horizontal, 24).shadow(color: out ? .clear : .black, radius: 2).shadow(color: out ? .clear : .black.opacity(0.6), radius: 4)
        .animation(.easeOut(duration: 0.15), value: game.tag)
    }
    /// A Copycat fizzes: the ring runs out, and the small phone in it is held like yours. At the end it stays for a moment as it was then.
    private func fizzing(_ s: Game.Sign) -> some View {
        ZStack {
            Circle().fill(.black.opacity(0.5))
            if s.low == nil {
                TimelineView(.animation) { _ in Circle().trim(from: 0, to: max(0, min(1, (s.end - clockMs()) / Game.fuse))).stroke(Color.copy, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90)) }
            } else { Circle().stroke(Color.ink, lineWidth: 5) }
            PhoneSign(low: s.low ?? game.low45).foregroundStyle(s.low == nil ? Color.copy : .ink).scaleEffect(1.25)
        }.frame(width: 84, height: 84).accessibilityElement(children: .ignore).accessibilityLabel((s.low ?? game.low45) ? "Phone down" : "Phone up")
    }
    /// Out: the ring fills as you shake. Full means you can't get up any faster.
    private var revive: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle().stroke(.black.opacity(0.28), lineWidth: 16)
                Circle().trim(from: 0, to: game.shaken).stroke(Color.white, style: StrokeStyle(lineWidth: 16, lineCap: .round)).rotationEffect(.degrees(-90)).animation(.easeOut(duration: 0.15), value: game.shaken)
                Text(game.big).font(.mono(96, "Bold")).leaning()
            }.frame(width: 236, height: 236)
            Text(game.pick(.up) == 3 ? "WAIT" : game.shaken >= 1 ? "FASTEST" : ["SHAKE", "TAP", "SHAKE OR TAP"][game.pick(.up)]).font(.mono(20, "Bold")).tracking(3)
        }.accessibilityElement(children: .ignore).accessibilityLabel("You are out. Up in \(game.big) seconds. Shaken \(Int(game.shaken * 100)) percent.")
    }
    private var score: some View {
        HStack(alignment: .top, spacing: 18) {
            ForEach([game.slot] + game.seats.filter { $0 != game.slot }, id: \.self) { s in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) { if game.classes { Image(systemName: game.kindOf(s).icon).font(.system(size: 11 * k, weight: .bold)) }; Text((s == game.slot ? "You" : game.nameOf(s)).uppercased()).font(.mono(13 * k, "SemiBold")) }
                    if game.silent.contains(s), !game.quiet { Text("RECONNECTING").font(.mono(12 * k, "Bold")).foregroundStyle(Color.hot) } else if let t = game.others[s]?.trouble, t > 0, s != game.slot { Text(t == 1 ? "NO FLASH" : "AWAY").font(.mono(12 * k, "Bold")).foregroundStyle(Color.hot) }
                    if game.law.minutes > 0 { Text("\(game.table.ko[s])").font(.mono(20 * k, "Bold")) } else { HStack(spacing: 4) { ForEach(0..<game.law.kos, id: \.self) { i in Rectangle().strokeBorder(i < game.table.ko[s] ? (out ? Color.ink : .hot) : .ink, lineWidth: 1.5).background(i < game.table.ko[s] ? (out ? Color.ink : .hot) : .clear).frame(width: 8, height: 8) } } }
                }.accessibilityElement(children: .ignore).accessibilityLabel("\(s == game.slot ? "You" : game.nameOf(s)), \(game.table.ko[s]) knockouts")
            }
        }
    }
    private var life: some View {
        VStack(alignment: .leading, spacing: 7) {
            if game.me.ward > 0 { Text("SHIELD \(game.me.ward)").font(.mono(16 * k, "Bold")).foregroundStyle(Color.copy).modifier(Pop(on: game.me.ward)) }
            Text("LIFE \(game.me.life)").font(.mono(19 * k, "Bold")).padding(.horizontal, game.low ? 7 : 0).padding(.vertical, game.low ? 2 : 0).background(game.low ? Color(red: 0.55, green: 0.04, blue: 0.06).opacity(0.9) : .clear, in: RoundedRectangle(cornerRadius: 3)).modifier(Pop(on: game.me.life))
            HStack(spacing: 4) { ForEach(0..<4, id: \.self) { i in Rectangle().fill(game.me.life * 4 > i * game.fullLife(game.slot) ? (game.low ? Color.hot : .ink) : .white.opacity(0.27)).frame(width: 24, height: 7) } }
        }
    }
    private var ammo: some View {
        VStack(alignment: .trailing, spacing: 7) {
            Text(game.law.bullets == 0 ? "ENDLESS" : "\(game.ammo)/\(game.full)").font(.mono(19 * k, "SemiBold")).modifier(Pop(on: game.ammo))
            if game.law.bullets > 0 { 
                // A big magazine is thinner bars, not a longer row.
                let many = game.full > 14
                HStack(spacing: many ? 1.5 : 3) { ForEach(0..<game.full, id: \.self) { i in Rectangle().fill(Color.ink.opacity(i < game.ammo ? 1 : 0.25)).frame(width: many ? max(1.5, min(3, 120 / Double(game.full) - 1.5)) : 3, height: 16) } }
            }
        }.accessibilityElement(children: .ignore).accessibilityLabel(game.law.bullets == 0 ? "Endless bullets" : "\(game.ammo) bullets")
    }
}
