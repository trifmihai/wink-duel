import AVFoundation

/// The same sounds as the web game, calculated by next/sound.js and turned into files by sounds.js when the app is built.
/// They are played the way a chest camera would hear them: through one overloaded microphone that goes dull for a moment after a hit.
final class Sound {
    enum Mood { case off, calm, hard, down }
    private static let level: [String: Float] = ["shot": 1, "far": 0.5, "casing": 0.13, "hit": 1, "hurt": 1, "empty": 0.5, "reload": 0.8, "heart": 0.6, "knockout": 0.8, "down": 1, "pulse": 0.9, "buzz": 0.7, "kick": 0.85, "whiz": 0.55, "crack": 0.5, "revive": 0.5, "pickup": 0.45, "tick": 0.35, "cloth": 0.16, "air": 0.1, "calm": 0.05, "hard": 0.2, "flashbang": 1, "ringing": 0.3, "pain": 0.9, "death": 1, "theirs": 0.7, "scream": 0.6, "roar": 0.75, "shriek": 0.55, "breath": 0.7, "skitter": 0.8, "creak": 0.4, "near": 1, "away": 0.18, "fizz": 0.8, "sniper": 1, "heavy": 1, "cloak": 0.9, "ward": 0.9, "block": 0.8, "shatter": 0.9, "lock": 0.9, "magazine": 0.8, "feed": 0.35]          // the six before the last three are the monsters. None is louder than your own fall
    private static let inside: Set<String> = ["lock", "magazine", "feed", "cloak", "ward", "block", "shatter", "fizz", "hurt", "pulse", "buzz", "kick", "crack", "down", "heart", "revive", "flashbang", "ringing", "pain", "death"]     // felt in your own body, so never dulled
    private static let vary: [String: Double] = ["sniper": 0.03, "heavy": 0.06, "block": 0.12, "shot": 0.05, "far": 0.08, "casing": 0.14, "cloth": 0.3, "hit": 0.08, "whiz": 0.2, "crack": 0.12, "kick": 0.06, "pain": 0.05, "death": 0.04, "theirs": 0.05, "scream": 0.06, "roar": 0.06, "shriek": 0.07, "breath": 0.08, "skitter": 0.08, "creak": 0.12]
    /// Every class has its own gun, and you hear whose it is: "far-2" is the Assassin's rifle from somewhere else.
    static let guns = ["shot", "heavy", "sniper"]
    private static let others = ["far", "near", "away"].flatMap { d in (1..<guns.count).map { "\(d)-\($0)" } }
    private static func kind(_ name: String) -> (way: String, gun: String?) { let p = name.split(separator: "-"); return (String(p[0]), p.count > 1 ? guns[Int(p[1])!] : nil) }
    private static let monsters: Set<String> = ["scream", "roar", "shriek", "breath", "skitter", "creak"]
    private var engine = AVAudioEngine(), world = AVAudioMixerNode(), body = AVAudioMixerNode(), dull = AVAudioUnitEQ(numberOfBands: 1), squash = Sound.squasher()
    private static func squasher() -> AVAudioUnitEffect { AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_DynamicsProcessor, componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)) }
    private var outer: [AVAudioPlayerNode] = [], inner: [AVAudioPlayerNode] = [], turn = [0, 0]
    private var beds: [String: (player: AVAudioPlayerNode, speed: AVAudioUnitVarispeed, goal: Float)] = [:]
    private var store: [String: [AVAudioPCMBuffer]] = [:]
    private let queue = DispatchQueue(label: "sound", qos: .userInteractive)
    private var built = false, running = false, mood = Mood.off, pace: Float = 0, timer: DispatchSourceTimer?
    // Where the sound comes out: the iPhone itself, or headphones that were connected a moment ago.
    private var fitted = "", checked = 0.0, asked = 0.0, movedAt = 0.0, called = false, onPhone = true
    private var moves = 0, slowest = 0.0                          // how often the sound moved to another device, and the longest silence that gave, in ms
    private var outlet = ""                                       // the kind of device and its delay, for the match log. Never its name.
    var report: (outlet: String, moves: Int, slowest: Double) { queue.sync { (outlet, moves, slowest.rounded()) } }
    /// The sound now comes out of something else: its name, and whether it is headphones. Called on the main queue.
    var onMove: ((String, Bool) -> Void)?
    private var ears: (from: Float, start: Double, length: Double)?
    private(set) var problem = ""
    /// Which files each class’s gun and ability really plays, for the match log: the recordings only exist in the finished app, so this is the proof that a phone uses them.
    private var playing: [String: [String]] = [:]
    var guns: String { queue.sync { ["shot", "heavy", "sniper", "cloak", "ward"].map { "\($0)=\((playing[$0] ?? []).joined(separator: "+"))" }.joined(separator: " ") } }
    private var ear: AVAudioPlayerNode?                               // only for trying out sounds in the menu
    private var wick: AVAudioPlayerNode?                              // only for the Copycat's fizz, so that no shot can take its voice away
    private var picked = Sounds.load()
    private let speaker = AVSpeechSynthesizer()

    func prepare() { queue.async { self.build() } }
    func start() { queue.async { self.called = false; self.build(); self.wake(); self.running = true } }
    func stop() { queue.async { self.running = false; self.setMood(.off); self.queue.asyncAfter(deadline: .now() + 1.5) { if !self.running { self.engine.pause() } } } }

    private func build() {
        guard !built else { return }
        built = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)                      // sound stays on when the silent switch is set, and goes to headphones by itself
        try? session.setPreferredIOBufferDuration(0.005)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!, wide = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        if store.isEmpty { for name in Self.level.keys + Self.others { store[name] = read(name, format) } }
        for n in [world, body, dull, squash] as [AVAudioNode] { engine.attach(n) }
        dull.bands[0].filterType = .lowPass; dull.bands[0].frequency = 16000; dull.bands[0].bypass = false
        engine.connect(world, to: dull, format: wide)
        engine.connect(dull, to: body, format: wide)
        engine.connect(body, to: squash, format: wide)
        engine.connect(squash, to: engine.mainMixerNode, format: wide)
        // Loud shots push everything else down for a moment.
        for (p, v) in [(kDynamicsProcessorParam_Threshold, -16), (kDynamicsProcessorParam_HeadRoom, 5), (kDynamicsProcessorParam_AttackTime, 0.002), (kDynamicsProcessorParam_ReleaseTime, 0.2), (kDynamicsProcessorParam_OverallGain, 5)] as [(AudioUnitParameterID, Float)] {
            AudioUnitSetParameter(squash.audioUnit, p, kAudioUnitScope_Global, 0, v, 0)
        }
        func voice(_ to: AVAudioNode) -> AVAudioPlayerNode { let p = AVAudioPlayerNode(); engine.attach(p); engine.connect(p, to: to, format: format); return p }
        outer = (0..<14).map { _ in voice(world) }
        inner = (0..<8).map { _ in voice(body) }
        ear = voice(body); wick = voice(body)
        for name in ["air", "calm", "hard"] {
            let p = AVAudioPlayerNode(), s = AVAudioUnitVarispeed()
            engine.attach(p); engine.attach(s); engine.connect(p, to: s, format: format); engine.connect(s, to: world, format: format); p.volume = 0
            beds[name] = (p, s, 0)
        }
        goals()
        guard timer == nil else { return }
        let centre = NotificationCenter.default
        // Headphones come and go in steps: iOS stops the engine, picks the new device, and may change its sample rate a moment later.
        for name in [Notification.Name.AVAudioEngineConfigurationChange, AVAudioSession.routeChangeNotification] {
            centre.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                guard let self else { return }
                self.queue.async { self.refit() }
                for wait in [0.12, 0.35, 1] { self.queue.asyncAfter(deadline: .now() + wait) { self.refit() } }
            }
        }
        centre.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] n in
            let began = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            // Headphones that were taken away also count as an interruption, and that one never ends: carry on with the speaker at once.
            let gone = (n.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt) == AVAudioSession.InterruptionReason.routeDisconnected.rawValue
            self?.queue.async { if began, !gone { self?.movedAt = 0 }; self?.called = began && !gone; if !began || gone { self?.refit() } }
        }
        // iOS restarted its sound system: everything made before is dead.
        centre.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async {
                guard let self else { return }
                self.engine = AVAudioEngine(); self.world = AVAudioMixerNode(); self.body = AVAudioMixerNode(); self.dull = AVAudioUnitEQ(numberOfBands: 1); self.squash = Self.squasher()
                self.beds = [:]; self.fitted = ""; self.built = false; self.build(); if self.running { self.wake() }
            }
        }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: 0.03); t.setEventHandler { [weak self] in self?.tick() }; t.resume(); timer = t
    }
    /// The sound picked for this moment of the game. It can have several recordings: every time another one is played.
    private func read(_ name: String, _ format: AVAudioFormat) -> [AVAudioPCMBuffer] {
        // "Loud means close" plays the same two sounds in another way: someone in your room like a gun beside you, a little deeper than yours, and someone far away through walls.
        let (way, gun) = Self.kind(name), base = gun ?? (name == "near" ? "shot" : name == "away" ? "far" : name)
        let files = Sounds.choice(base, picked)?.files ?? [base], v = Self.vary[base] ?? 0.025, rates: [Double] = gun == nil ? [1, 1 - v, 1 - v / 2, 1 + v / 2, 1 + v] : [1 - v, 1 + v]
        if name == base { playing[name] = [] }
        return files.flatMap { f -> [AVAudioPCMBuffer] in
            guard let url = Bundle.main.url(forResource: f, withExtension: "wav", subdirectory: "sounds") ?? Bundle.main.url(forResource: f, withExtension: "wav"), let file = try? AVAudioFile(forReading: url), let read = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)), (try? file.read(into: read)) != nil else { problem = "missing \(f)"; return [] }
            if name == base { playing[name]?.append(f) }
            let k = Self.monsters.contains(name) ? file.processingFormat.sampleRate / format.sampleRate : way == "near" ? 0.86 : 1          // these are files with 48,000 values a second
            return ["air", "calm", "hard", "flashbang", "ringing", "fizz"].contains(name) ? [read] : rates.compactMap { Self.stretch(read, $0 * k, format) }.map { way == "away" ? Self.walls($0) : way == "far" && gun != nil ? Self.walls($0, 0.24) : $0 }
        }
    }
    /// Another sound for one moment of the game, from now on.
    func choose(_ name: String, _ picks: Sounds.Picks) {
        queue.async {
            self.build(); self.picked = picks
            let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
            self.store[name] = self.read(name, format)
            if name == "shot" { self.store["near"] = self.read("near", format) }; if name == "far" { self.store["away"] = self.read("away", format) }; for o in Self.others where Self.kind(o).gun == name { self.store[o] = self.read(o, format) }
            if let bed = self.beds[name] { bed.player.stop(); if self.engine.isRunning { self.wake() } }
        }
    }
    /// For the menu: plays the picked sound by itself, loud enough to judge it, and cuts off the one before.
    func hear(_ name: String) {
        queue.async {
            guard let ear = self.ear, self.engine.isRunning else { return }
            ear.stop()
            guard let b = self.store[name]?.randomElement() else { return }
            ear.volume = max(0.5, Self.level[name] ?? 0.5); ear.scheduleBuffer(b, at: nil); ear.play()
        }
    }
    private weak var cry: AVAudioPlayerNode?
    private var holdTo = 0.0
    /// Your breath and the air of the room stop for a moment. 0: they are back.
    func hold(_ s: Double) { queue.async { self.holdTo = CACurrentMediaTime() + s } }
    /// The monster is gone: its scream breaks off within 40 ms.
    func cut() { queue.async { guard let p = self.cry else { return }; self.cry = nil; let v = p.volume; for i in 1...4 { self.queue.asyncAfter(deadline: .now() + Double(i) * 0.01) { p.volume = v * (1 - Float(i) / 4); if i == 4 { p.stop(); if p.engine === self.engine, self.engine.isRunning { p.play() } } } } } }
    func hush() { queue.async { self.ear?.stop(); self.wick?.stop() } }
    /// What walls leave of a sound: nothing sharp. As loud as before at its loudest, so that `level` alone says how soft it is.
    private static func walls(_ a: AVAudioPCMBuffer, _ k: Float = 0.075) -> AVAudioPCMBuffer {
        guard let d = a.floatChannelData?[0] else { return a }
        let n = Int(a.frameLength); var p = (Float(0), Float(0), Float(0)), had: Float = 0, has: Float = 0          // about 550 Hz, three times over
        for i in 0..<n { had = max(had, abs(d[i])); p.0 += k * (d[i] - p.0); p.1 += k * (p.0 - p.1); p.2 += k * (p.1 - p.2); d[i] = p.2; has = max(has, abs(p.2)) }
        if has > 0 { let g = min(4, had / has); for i in 0..<n { d[i] *= g } }
        return a
    }
    /// The Copycat's fizz, 1.5 seconds. 0 puts it out.
    func fizz(_ gain: Float) {
        queue.async {
            guard let w = self.wick else { return }
            w.stop()
            guard gain > 0, self.running, self.engine.isRunning, let b = self.store["fizz"]?.first else { return }
            w.volume = (Self.level["fizz"] ?? 0.5) * gain; w.scheduleBuffer(b, at: nil); w.play()
        }
    }
    /// Played a little faster or slower, so that no two shots sound the same.
    private static func stretch(_ a: AVAudioPCMBuffer, _ rate: Double, _ format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let n = Int(Double(a.frameLength) / rate)
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(n)), let s = a.floatChannelData?[0], let d = out.floatChannelData?[0] else { return nil }
        out.frameLength = AVAudioFrameCount(n)
        let top = Int(a.frameLength) - 1
        for i in 0..<n { let x = Double(i) * rate, j = min(top, Int(x)), f = Float(x - Double(j)); d[i] = s[j] * (1 - f) + s[min(top, j + 1)] * f }
        return out
    }
    private func wake() {
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(true)
        let way = Self.way(session)
        if way.key != fitted || !engine.isRunning { fit(way) }
        if !engine.isRunning { do { engine.prepare(); try engine.start(); problem = "" } catch { problem = "\(error)"; return } }
        for p in outer + inner where !p.isPlaying { p.play() }
        for (name, bed) in beds where !bed.player.isPlaying { if let b = store[name]?.first { bed.player.scheduleBuffer(b, at: nil, options: [.loops, .interrupts]); bed.player.play() } }
    }
    private static func way(_ session: AVAudioSession) -> (key: String, rate: Double, name: String, kind: AVAudioSession.Port) {
        let out = session.currentRoute.outputs.first
        return ("\(out?.uid ?? "") \(session.sampleRate)", session.sampleRate, out?.portName ?? "", out?.portType ?? .builtInSpeaker)
    }
    /// Connects the game to the device the sound now goes to. Every player starts afresh: after such a change they say they are playing, but nothing is heard.
    private func fit(_ way: (key: String, rate: Double, name: String, kind: AVAudioSession.Port)) {
        engine.stop()
        for p in outer + inner + beds.values.map({ $0.player }) { p.stop() }
        ear?.stop(); wick?.stop()
        let format = engine.outputNode.outputFormat(forBus: 0)
        if format.sampleRate > 0, format.channelCount > 0, let f = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: min(2, format.channelCount)) { engine.connect(engine.mainMixerNode, to: engine.outputNode, format: f) }
        let before = fitted; fitted = way.key
        let own = [AVAudioSession.Port.builtInSpeaker, .builtInReceiver].contains(way.kind); onPhone = own
        outlet = "\(way.kind.rawValue) \(Int(AVAudioSession.sharedInstance().outputLatency * 1000)) ms"
        guard !before.isEmpty, before.split(separator: " ").first != way.key.split(separator: " ").first else { return }
        DispatchQueue.main.async { [onMove] in onMove?(way.name, !own) }
    }
    /// Headphones were connected or taken away, or the engine stopped: carry on with the device there is now.
    private func refit() {
        guard running, !called, built else { return }
        let way = Self.way(AVAudioSession.sharedInstance())
        guard way.key != fitted || !engine.isRunning else { return }          // already right: a second start would only cut the sound again
        if movedAt == 0 { movedAt = CACurrentMediaTime(); moves += 1 }
        wake()
        if engine.isRunning { slowest = max(slowest, (CACurrentMediaTime() - movedAt) * 1000); movedAt = 0 }
    }

    /// The iPhone's own voice. It plays like every other sound here, so also when the silent switch is set. Call it on the main queue.
    func speak(_ text: String) {
        let s = AVSpeechUtterance(string: text)
        s.voice = AVSpeechSynthesisVoice(language: "en-US"); s.rate = 0.42; s.pitchMultiplier = 0.7; s.volume = text == " " ? 0 : 1
        speaker.stopSpeaking(at: .immediate); speaker.speak(s)
    }
    /// after: seconds. side: -1 left to 1 right.
    func play(_ name: String, _ gain: Float = 1, after: Double = 0, side: Float = 0) {
        let due = CACurrentMediaTime() + after
        queue.asyncAfter(deadline: .now() + after) {
            guard CACurrentMediaTime() - due < 0.12, self.running, self.engine.isRunning, let b = self.store[name]?.randomElement() else { return }
            let monster = Self.monsters.contains(name); if monster { self.cry = nil }
            let own = Self.inside.contains(name), way = Self.kind(name).way, list = own ? self.inner : self.outer, i = own ? 1 : 0
            self.turn[i] = (self.turn[i] + 1) % list.count
            let p = list[self.turn[i]]
            p.volume = (Self.level[way] ?? 0.5) * gain * ((way == "far" || way == "away") && self.onPhone ? 1.5 : 1); p.pan = side          // the phone's own speaker hardly plays the deep part of a shot far away
            p.scheduleBuffer(b, at: nil, options: .interrupts)
            if !p.isPlaying { p.play() }
            if monster { self.cry = p } else if self.cry === p { self.cry = nil }          // that voice belongs to another sound now
        }
    }
    /// Ears: everything goes dull at once and clears over some seconds. 0 seconds: it stays that way.
    func muffle(_ hz: Float, _ seconds: Double = 0) { queue.async { self.ears = seconds > 0 ? (hz, CACurrentMediaTime(), seconds) : nil; self.dull.bands[0].frequency = hz } }
    /// Breathe faster: 0 calm to 1 fighting for your life.
    func setPace(_ x: Float) { queue.async { self.pace = x; self.goals() } }
    /// The quiet layer underneath: room air and your own breathing.
    func setMood(_ m: Mood) { queue.async { if m != self.mood { self.mood = m; self.goals() } } }
    private func goals() {
        beds["air"]?.goal = mood == .off ? 0 : 0.1
        beds["calm"]?.goal = mood == .calm ? 0.05 * (1 + pace * 2) : 0
        beds["hard"]?.goal = mood == .hard ? 0.2 : mood == .down ? 0.3 : 0
        beds["calm"]?.speed.rate = 1 + pace * 0.55; beds["hard"]?.speed.rate = 0.9 + pace * 0.3
    }
    private func tick() {
        // Whatever stopped the sound, and whether or not iOS said so: a quarter of a second later it is back.
        let now = CACurrentMediaTime()
        // iOS doesn't always say when an interruption is over. Once a second: may we play again? During a call the answer is no.
        if running, called, now - asked > 1 { asked = now; if (try? AVAudioSession.sharedInstance().setActive(true)) != nil { called = false } }
        if running, now - checked > 0.25 { checked = now; refit() }
        for b in beds.values { let goal = now < holdTo ? 0 : b.goal; if abs(b.player.volume - goal) > 0.0005 { b.player.volume += (goal - b.player.volume) * 0.09 } }
        if let e = ears { let k = min(1, (CACurrentMediaTime() - e.start) / e.length); dull.bands[0].frequency = e.from * pow(16000 / e.from, Float(k)); if k >= 1 { ears = nil } }
    }
    #if targetEnvironment(simulator)
    /// For the automatic checks: stops the engine the way iOS does when headphones connect, then measures how long it takes until something is heard again. In ms, -1 for never.
    func pullPlug(_ done: @escaping (Double) -> Void) {
        queue.async {
            let from = CACurrentMediaTime(); var heard = -1.0
            self.engine.stop(); self.fitted = "other 1"
            NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: self.engine)
            self.queue.async {
                // iOS hands over the sound in long pieces, some 0.4 s at once. When a sound was heard is written in the piece, not when the piece arrives.
                self.engine.mainMixerNode.installTap(onBus: 0, bufferSize: 512, format: nil) { b, when in
                    guard heard < 0, when.isHostTimeValid, let d = b.floatChannelData?[0], let i = (0..<Int(b.frameLength)).first(where: { abs(d[$0]) > 0.02 }) else { return }
                    heard = (AVAudioTime.seconds(forHostTime: when.hostTime) + Double(i) / b.format.sampleRate - from) * 1000
                }
                for i in 0..<12 { self.play("shot", after: Double(i) * 0.05) }
            }
            self.queue.asyncAfter(deadline: .now() + 2) { self.engine.mainMixerNode.removeTap(onBus: 0); let h = heard; DispatchQueue.main.async { done(h) } }
        }
    }
    #endif
}
