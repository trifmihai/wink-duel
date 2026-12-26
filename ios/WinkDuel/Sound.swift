import AVFoundation

/// The same sounds as the web game, calculated by next/sound.js and turned into files by sounds.js when the app is built.
/// They are played the way a chest camera would hear them: through one overloaded microphone that goes dull for a moment after a hit.
final class Sound {
    enum Mood { case off, calm, hard, down }
    private static let level: [String: Float] = ["shot": 1, "far": 0.5, "casing": 0.13, "hit": 0.6, "hurt": 1, "empty": 0.5, "reload": 0.6, "heart": 0.95, "knockout": 0.8, "down": 1, "pulse": 0.9, "buzz": 0.7, "kick": 0.85, "whiz": 0.55, "crack": 0.5, "revive": 0.5, "pickup": 0.45, "tick": 0.35, "cloth": 0.16, "air": 0.1, "calm": 0.05, "hard": 0.2, "flashbang": 1, "ringing": 0.3, "pain": 0.9, "death": 1, "theirs": 0.7]
    private static let inside: Set<String> = ["hurt", "pulse", "buzz", "kick", "crack", "down", "heart", "revive", "flashbang", "ringing", "pain", "death"]     // felt in your own body, so never dulled
    private static let vary: [String: Double] = ["shot": 0.05, "far": 0.08, "casing": 0.14, "cloth": 0.3, "hit": 0.08, "whiz": 0.2, "crack": 0.12, "kick": 0.06, "pain": 0.05, "death": 0.04, "theirs": 0.05]
    private let engine = AVAudioEngine(), world = AVAudioMixerNode(), body = AVAudioMixerNode(), dull = AVAudioUnitEQ(numberOfBands: 1)
    private let squash = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_DynamicsProcessor, componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
    private var outer: [AVAudioPlayerNode] = [], inner: [AVAudioPlayerNode] = [], turn = [0, 0]
    private var beds: [String: (player: AVAudioPlayerNode, speed: AVAudioUnitVarispeed, goal: Float)] = [:]
    private var store: [String: [AVAudioPCMBuffer]] = [:]
    private let queue = DispatchQueue(label: "sound", qos: .userInteractive)
    private var built = false, running = false, mood = Mood.off, pace: Float = 0, timer: DispatchSourceTimer?
    private var ears: (from: Float, start: Double, length: Double)?
    private(set) var problem = ""
    private var ear: AVAudioPlayerNode?                               // only for trying out sounds in the menu
    private var picked = Sounds.load()
    private let speaker = AVSpeechSynthesizer()

    func prepare() { queue.async { self.build() } }
    func start() { queue.async { self.build(); self.wake(); self.running = true } }
    func stop() { queue.async { self.running = false; self.setMood(.off); self.queue.asyncAfter(deadline: .now() + 1.5) { if !self.running { self.engine.pause() } } } }

    private func build() {
        guard !built else { return }
        built = true
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!, wide = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        for name in Self.level.keys { store[name] = read(name, format) }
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
        ear = voice(body)
        for name in ["air", "calm", "hard"] {
            let p = AVAudioPlayerNode(), s = AVAudioUnitVarispeed()
            engine.attach(p); engine.attach(s); engine.connect(p, to: s, format: format); engine.connect(s, to: world, format: format); p.volume = 0
            beds[name] = (p, s, 0)
        }
        for name in [Notification.Name.AVAudioEngineConfigurationChange, AVAudioSession.interruptionNotification, AVAudioSession.mediaServicesWereResetNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in self?.queue.async { if self?.running == true { self?.wake() } } }
        }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: 0.03); t.setEventHandler { [weak self] in self?.tick() }; t.resume(); timer = t
    }
    /// The sound picked for this moment of the game. It can have several recordings: every time another one is played.
    private func read(_ name: String, _ format: AVAudioFormat) -> [AVAudioPCMBuffer] {
        let files = Sounds.choice(name, picked)?.files ?? [name], v = Self.vary[name] ?? 0.025
        return files.flatMap { f -> [AVAudioPCMBuffer] in
            guard let url = Bundle.main.url(forResource: f, withExtension: "wav", subdirectory: "sounds"), let file = try? AVAudioFile(forReading: url), let read = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)), (try? file.read(into: read)) != nil else { problem = "missing \(f)"; return [] }
            return ["air", "calm", "hard", "flashbang", "ringing"].contains(name) ? [read] : [1, 1 - v, 1 - v / 2, 1 + v / 2, 1 + v].compactMap { Self.stretch(read, $0, format) }
        }
    }
    /// Another sound for one moment of the game, from now on.
    func choose(_ name: String, _ picks: Sounds.Picks) {
        queue.async {
            self.build(); self.picked = picks
            self.store[name] = self.read(name, AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!)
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
    func hush() { queue.async { self.ear?.stop() } }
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
        try? session.setCategory(.playback)                      // sound stays on when the silent switch is set
        try? session.setPreferredIOBufferDuration(0.005)
        try? session.setActive(true)
        if !engine.isRunning { do { engine.prepare(); try engine.start() } catch { problem = "\(error)"; return } }
        for p in outer + inner where !p.isPlaying { p.play() }
        for (name, bed) in beds where !bed.player.isPlaying { if let b = store[name]?.first { bed.player.scheduleBuffer(b, at: nil, options: [.loops, .interrupts]); bed.player.play() } }
    }

    /// The iPhone's own voice. It plays like every other sound here, so also when the silent switch is set. Call it on the main queue.
    func speak(_ text: String) {
        let s = AVSpeechUtterance(string: text)
        s.voice = AVSpeechSynthesisVoice(language: "en-US"); s.rate = 0.42; s.pitchMultiplier = 0.7; s.volume = text == " " ? 0 : 1
        speaker.stopSpeaking(at: .immediate); speaker.speak(s)
    }
    /// after: seconds. side: -1 left to 1 right.
    func play(_ name: String, _ gain: Float = 1, after: Double = 0, side: Float = 0) {
        queue.asyncAfter(deadline: .now() + after) {
            guard self.running, self.engine.isRunning, let b = self.store[name]?.randomElement() else { return }
            let own = Self.inside.contains(name), list = own ? self.inner : self.outer, i = own ? 1 : 0
            self.turn[i] = (self.turn[i] + 1) % list.count
            let p = list[self.turn[i]]
            p.volume = (Self.level[name] ?? 0.5) * gain; p.pan = side
            p.scheduleBuffer(b, at: nil, options: .interrupts)
            if !p.isPlaying { p.play() }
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
        for b in beds.values where abs(b.player.volume - b.goal) > 0.0005 { b.player.volume += (b.goal - b.player.volume) * 0.09 }
        if let e = ears { let k = min(1, (CACurrentMediaTime() - e.start) / e.length); dull.bands[0].frequency = e.from * pow(16000 / e.from, Float(k)); if k >= 1 { ears = nil } }
    }
}
