import AVFoundation

/// A repetitive pulse under the music. See SCIENCE.md §14 for the research behind each.
enum RhythmStyle: String, CaseIterable, Identifiable, Codable {
    case off, heartbeat, tribal, shamanic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .heartbeat: return "Heartbeat"
        case .tribal: return "Tribal"
        case .shamanic: return "Shamanic"
        }
    }

    var detail: String {
        switch self {
        case .off: return "No beat."
        case .heartbeat: return "A soft, deep lub-dub that slows from 62 to 52 beats a minute over the session. Slower music goes with slower breathing and heart rate."
        case .tribal: return "A slow two-drum groove at 66 beats a minute: steady and hypnotic, never busy."
        case .shamanic: return "A steady frame drum at about 4 beats a second, the rhythm used in research on drumming-induced trance. Absorbing rather than sleepy."
        }
    }

    var engineValue: Int32 {
        switch self {
        case .off: return 0
        case .heartbeat: return 1
        case .tribal: return 2
        case .shamanic: return 3
        }
    }
}

/// Wordless vocal layers that sing on each exhale.
enum ChantStyle: String, CaseIterable, Identifiable, Codable {
    case off, throat, choir

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .throat: return "Throat"
        case .choir: return "Choir"
        }
    }

    var detail: String {
        switch self {
        case .off: return "No chant."
        case .throat: return "A deep drone with a whistled overtone melody, inspired by Tuvan and Mongolian throat singing. It sings on each out-breath and rests every fourth breath."
        case .choir: return "Wordless women's voices, \"ah\" opening to \"oo\", singing slow phrases on each out-breath. No words, so it never competes with the guide."
        }
    }

    var engineValue: Int32 {
        switch self {
        case .off: return 0
        case .throat: return 1
        case .choir: return 2
        }
    }
}

/// Real-time rhythm and chant layers. Drums are pitch-swept sine bodies with a short noise
/// "skin"; voices are formant-shaped wavetables (built on the main thread whenever the key
/// changes) with vibrato, glides, a vowel morph and breath noise. Chant phrases start as
/// each exhale starts. Fixed voice pools; nothing allocates on the audio thread.
final class LayersCore: @unchecked Sendable {

    // MARK: Control block (main thread writes, audio thread reads)

    private enum F { static let rhythmLevel = 0, chantLevel = 1, breath = 2, bpm = 3, exhale = 4, count = 5 }
    private enum I { static let rhythm = 0, chant = 1, exhaleCount = 2, bank = 3, count = 4 }
    private let floats: UnsafeMutablePointer<Float>
    private let ints: UnsafeMutablePointer<Int32>

    func setStyles(rhythm: RhythmStyle, chant: ChantStyle) {
        ints[I.rhythm] = rhythm.engineValue
        ints[I.chant] = chant.engineValue
    }

    func setLevels(rhythm: Float, chant: Float) {
        floats[F.rhythmLevel] = rhythm.isFinite ? max(0, min(1, rhythm)) : 0
        floats[F.chantLevel] = chant.isFinite ? max(0, min(1, chant)) : 0
    }

    /// Heartbeat tempo in beats per minute (the session slows it over time).
    func setHeartbeat(bpm: Float) { floats[F.bpm] = max(40, min(90, bpm)) }

    /// The breath guide: `level` 0…1 (or nil for none), the exhale counter and the exhale length.
    func setBreath(level: Float?, exhaleCount: Int32, exhaleSeconds: Float) {
        floats[F.breath] = level.map { max(0, min(1, $0)) } ?? -1
        floats[F.exhale] = max(2, min(14, exhaleSeconds))
        ints[I.exhaleCount] = exhaleCount
    }

    // MARK: Wavetables

    private static let tableSize = 2048
    private static let tablesPerBank = 15
    // Index within a bank: 0-5 choir "ah" per scale degree, 6-11 choir "oo", 12 held fifth,
    // 13 throat "oh", 14 throat "ah".
    private static let choirDegrees: [Int] = [0, 3, 5, 7, 10, 12]     // minor pentatonic
    private let tables: UnsafeMutablePointer<Float>
    private let sineTable: UnsafeMutablePointer<Float>
    private var preparedRoot: Int32 = -1

    /// Builds the voice wavetables for a key. Main thread; cheap enough to call every tick
    /// (it returns at once unless the key changed). Writes the bank the audio thread isn't using.
    func prepare(rootMidi: Int32) {
        guard rootMidi != preparedRoot else { return }
        preparedRoot = rootMidi
        let bank = ints[I.bank] == 0 ? 1 : 0
        let root = Double(rootMidi)
        for (d, degree) in Self.choirDegrees.enumerated() {
            let f0 = Self.hz(root + 12 + Double(degree))
            build(bank: bank, index: d, f0: f0, vowel: Self.femaleAh, maxFreq: 5000)
            build(bank: bank, index: 6 + d, f0: f0, vowel: Self.femaleOo, maxFreq: 5000)
        }
        build(bank: bank, index: 12, f0: Self.hz(root + 7), vowel: Self.femaleOo, maxFreq: 5000)
        let throat = Self.hz(root - 12)
        build(bank: bank, index: 13, f0: throat, vowel: Self.maleOh, maxFreq: 3500, subharmonic: 0.35)
        build(bank: bank, index: 14, f0: throat, vowel: Self.maleAh, maxFreq: 3500, subharmonic: 0.35)
        throatF0 = throat
        ints[I.bank] = Int32(bank)
    }

    // Vowel formants (Hz, bandwidth Hz).
    private static let femaleAh: [(Double, Double)] = [(800, 80), (1150, 90), (2900, 120), (3900, 130)]
    private static let femaleOo: [(Double, Double)] = [(350, 60), (600, 70), (2700, 110), (3800, 130)]
    private static let maleOh: [(Double, Double)] = [(450, 70), (800, 80), (2830, 110), (3500, 130)]
    private static let maleAh: [(Double, Double)] = [(700, 80), (1220, 90), (2600, 110), (3300, 130)]

    private static func formantGain(_ f: Double, _ vowel: [(Double, Double)]) -> Double {
        var g = 1.0
        for (fc, bw) in vowel {
            let d: Double = fc * fc - f * f
            let damping: Double = bw * f
            g *= fc * fc / sqrt(d * d + damping * damping)
        }
        return g
    }

    private static func hz(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }

    /// One cycle of a sung vowel at `f0`. With a subharmonic, the cycle is two glottal
    /// periods long (period doubling, as in kargyraa-style singing) and plays at f0 / 2.
    private func build(bank: Int, index: Int, f0: Double, vowel: [(Double, Double)], maxFreq: Double,
                       subharmonic: Double = 0) {
        let n = Self.tableSize
        let base = subharmonic > 0 ? f0 / 2 : f0
        let count = Int(maxFreq / base)
        var amps = [Double](repeating: 0, count: count + 1)
        for m in 1...max(1, count) {
            let freq = Double(m) * base
            let harmonicOfF0 = subharmonic > 0 ? Double(m) / 2 : Double(m)
            let weight = subharmonic > 0 && m % 2 == 1 ? subharmonic : 1
            amps[m] = pow(max(harmonicOfF0, 0.5), -1.15) * weight * Self.formantGain(freq, vowel)
        }
        var cycle = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let x = 2 * Double.pi * Double(i) / Double(n)
            var s = 0.0
            for m in 1...max(1, count) where amps[m] > 1e-5 { s += amps[m] * sin(Double(m) * x) }
            cycle[i] = s
        }
        let peak = cycle.map { abs($0) }.max() ?? 1
        let offset = (bank * Self.tablesPerBank + index) * (n + 1)
        for i in 0..<n { tables[offset + i] = Float(cycle[i] / max(peak, 1e-9)) }
        tables[offset + n] = tables[offset]
    }

    // MARK: Voices

    private struct Thump {
        var active = false
        var phase = 0.0, freq = 0.0, low = 0.0
        var amp: Float = 0, ampDecay: Float = 0
        var noise: Float = 0, noiseDecay: Float = 0, noiseLP: Float = 0, lpCoeff: Float = 0.25
        var gainL: Float = 0.7, gainR: Float = 0.7
        var age = 0
    }
    private static let thumpCount = 6
    private let thumps: UnsafeMutablePointer<Thump>

    private struct Sung {
        var active = false
        var tableA = 0, tableB = 0, bank = 0
        var phase = 0.0, freq = 0.0, target = 0.0, glide = 0.0
        var vibPhase = 0.0, vibRate = 5.0, vibDepth = 0.006
        var wander = 0.0, wanderRate = 0.15
        var age = 0, length = 1, attack = 1, release = 1
        var gain: Float = 0, gainL: Float = 0.7, gainR: Float = 0.7
        var breath: Float = 0, y1: Float = 0, y2: Float = 0
    }
    private static let sungCount = 8
    private let sung: UnsafeMutablePointer<Sung>

    // Throat whistle: one loud, pure harmonic stepping through a melody.
    private var throatF0 = 73.0
    private var whistleActive = false
    private var whistlePhase = 0.0
    private var whistleHarmonic = 12.0
    private var whistleTarget = 12.0
    private var whistleAge = 0, whistleLength = 1
    private var whistleStepAt = 0, whistleStepEvery = 1
    private var whistlePos = 0
    private static let overtones: [Double] = [12, 14, 15, 16, 18, 16, 15, 14]

    // MARK: Scheduling state

    let sampleRate: Double
    private var clock = 0
    private var rng: UInt32 = 0x9E37_79B9
    private var rhythmLevel: Float = 0, chantLevel: Float = 0
    private let levelCoeff: Float
    private var activeRhythm: Int32 = 0
    private var nextHitAt = 0, pendingDubAt = -1, step = 0
    private var lastExhale: Int32 = 0
    private var phraseCount = 0
    private var nextOwnPhraseAt = 0
    // Choir phrase in progress.
    private var phraseNotesLeft = 0, nextNoteAt = 0, noteLength = 0, degree = 2, lastMidiDegree = 2
    private var noteIsFirst = false
    private var phraseLength = 0
    // Breath-noise resonator (about 1.8 kHz).
    private let bpA1: Float, bpA2: Float, bpGain: Float
    private let sweepCoeff: Double

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        floats = .allocate(capacity: F.count)
        floats.initialize(repeating: 0, count: F.count)
        floats[F.breath] = -1
        floats[F.bpm] = 62
        floats[F.exhale] = 6
        ints = .allocate(capacity: I.count)
        ints.initialize(repeating: 0, count: I.count)
        levelCoeff = Float(1 - exp(-1 / (0.15 * sampleRate)))
        sweepCoeff = exp(-1 / (0.03 * sampleRate))

        let n = Self.tableSize
        tables = .allocate(capacity: 2 * Self.tablesPerBank * (n + 1))
        tables.initialize(repeating: 0, count: 2 * Self.tablesPerBank * (n + 1))
        sineTable = .allocate(capacity: n + 1)
        for i in 0...n { sineTable[i] = Float(sin(2 * Double.pi * Double(i) / Double(n))) }
        thumps = .allocate(capacity: Self.thumpCount)
        thumps.initialize(repeating: Thump(), count: Self.thumpCount)
        sung = .allocate(capacity: Self.sungCount)
        sung.initialize(repeating: Sung(), count: Self.sungCount)

        let w = 2 * Double.pi * 1800 / sampleRate
        let r = exp(-Double.pi * 900 / sampleRate)
        bpA1 = Float(2 * r * cos(w))
        bpA2 = Float(-r * r)
        bpGain = Float(1 - r)
    }

    deinit {
        floats.deallocate(); ints.deallocate(); tables.deallocate(); sineTable.deallocate()
        thumps.deallocate(); sung.deallocate()
    }

    func makeSourceNode(format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { [unowned self] _, _, frameCount, audioBufferList in
            self.render(frameCount: frameCount, audioBufferList: audioBufferList)
        }
    }

    // MARK: Helpers (audio thread)

    @inline(__always) private func random() -> Float {
        rng ^= rng << 13
        rng ^= rng >> 17
        rng ^= rng << 5
        return Float(rng) / 4_294_967_295.0
    }

    @inline(__always) private func samples(_ s: Double) -> Int { Int(s * sampleRate) }

    @inline(__always) private func lookup(_ base: UnsafeMutablePointer<Float>, _ phase: Double) -> Float {
        let position = (phase - floor(phase)) * Double(Self.tableSize)
        let i = Int(position)
        let frac = Float(position - Double(i))
        return base[i] + (base[i + 1] - base[i]) * frac
    }

    @inline(__always) private func table(_ bank: Int, _ index: Int) -> UnsafeMutablePointer<Float> {
        tables + (bank * Self.tablesPerBank + index) * (Self.tableSize + 1)
    }

    @inline(__always) private func pan(_ p: Float) -> (Float, Float) {
        let x = max(-0.9, min(0.9, p))
        return (sqrt((1 - x) / 2) * 1.41, sqrt((1 + x) / 2) * 1.41)
    }

    // MARK: Drums

    private func hit(high: Double, low: Double, decay: Double, amp: Float, noise: Float = 0,
                     noiseDecay: Double = 0.01, cutoff: Float = 0.25, pan p: Float = 0) {
        var slot = 0
        var quietest: Float = .greatestFiniteMagnitude
        for i in 0..<Self.thumpCount {
            if !thumps[i].active { slot = i; break }
            if thumps[i].amp < quietest { quietest = thumps[i].amp; slot = i }
        }
        let (gl, gr) = pan(p)
        thumps[slot] = Thump(active: true, phase: 0, freq: high, low: low,
                             amp: amp, ampDecay: Float(exp(-1 / (decay * sampleRate))),
                             noise: noise, noiseDecay: Float(exp(-1 / (noiseDecay * sampleRate))),
                             noiseLP: 0, lpCoeff: cutoff, gainL: gl, gainR: gr, age: 0)
    }

    private func scheduleRhythm(_ kind: Int32) {
        switch kind {
        case 1:   // heartbeat: lub, then dub 0.3 s later
            hit(high: 75, low: 42, decay: 0.11, amp: 0.42)
            pendingDubAt = clock + samples(0.30)
            let bpm = Double(floats[F.bpm])
            nextHitAt = clock + samples(60 / bpm * (1 + Double(random() - 0.5) * 0.02))
        case 2:   // tribal: eighth notes at 66 bpm, light swing
            let pattern: Int
            switch step % 8 {
            case 0: pattern = 1
            case 3: pattern = 2
            case 4: pattern = 3
            case 6: pattern = 4
            case 7: pattern = 5
            default: pattern = 0
            }
            let vel = 0.9 + 0.2 * random()
            switch pattern {
            case 1: hit(high: 110, low: 58, decay: 0.24, amp: 0.40 * vel, noise: 0.10, pan: -0.1)
            case 3: hit(high: 110, low: 58, decay: 0.24, amp: 0.32 * vel, noise: 0.08, pan: -0.1)
            case 2: hit(high: 240, low: 170, decay: 0.09, amp: 0.11 * vel, noise: 0.15, noiseDecay: 0.02, cutoff: 0.45, pan: 0.25)
            case 4: hit(high: 240, low: 170, decay: 0.09, amp: 0.10 * vel, noise: 0.13, noiseDecay: 0.02, cutoff: 0.45, pan: 0.25)
            case 5: hit(high: 240, low: 170, decay: 0.09, amp: 0.056 * vel, noise: 0.08, noiseDecay: 0.02, cutoff: 0.45, pan: 0.25)
            default: break
            }
            step += 1
            let eighth = 60.0 / 66.0 / 2
            let swing = step % 2 == 1 ? eighth * 0.08 : -eighth * 0.08
            nextHitAt = clock + samples(eighth + swing)
        case 3:   // shamanic: ~3.9 per second, accent every 4
            let accent = step % 4 == 0
            step += 1
            hit(high: 118, low: 52, decay: 0.20, amp: (accent ? 0.20 : 0.14) * (0.92 + 0.16 * random()),
                noise: 0.06, noiseDecay: 0.012)
            nextHitAt = clock + samples(1 / 3.9 + Double(random() - 0.5) * 0.008)
        default:
            break
        }
    }

    // MARK: Chant

    private func allocateSung() -> Int {
        var slot = 0
        var oldest = -1
        for i in 0..<Self.sungCount {
            if !sung[i].active { return i }
            if sung[i].age > oldest { oldest = sung[i].age; slot = i }
        }
        return slot
    }

    private func sing(tableA: Int, tableB: Int, from: Double, to: Double, seconds: Double, gain: Float,
                      pan p: Float, vibrato: Double, breath: Float) {
        let slot = allocateSung()
        let (gl, gr) = pan(p)
        let length = max(samples(0.5), samples(seconds))
        sung[slot] = Sung(active: true, tableA: tableA, tableB: tableB, bank: Int(ints[I.bank]),
                          phase: Double(random()), freq: from, target: to,
                          glide: 1 - exp(-1 / (0.05 * seconds * sampleRate)),
                          vibPhase: Double(random()), vibRate: 5.0 + Double(random()) * 0.6, vibDepth: vibrato,
                          wander: Double(random()), wanderRate: 0.13 + Double(random()) * 0.1,
                          age: 0, length: length, attack: min(samples(0.9), length / 3),
                          release: min(samples(1.6), length / 2),
                          gain: gain, gainL: gl, gainR: gr, breath: breath, y1: 0, y2: 0)
    }

    private func startPhrase(kind: Int32, seconds: Double) {
        phraseCount += 1
        if phraseCount % 4 == 0 { return }       // rest every fourth breath
        if kind == 1 {
            // Throat: drone (period-doubled tables play at f0 / 2) plus the whistle.
            let f = throatF0 / 2
            sing(tableA: 13, tableB: 14, from: f, to: f, seconds: seconds * 0.98, gain: 0.16, pan: 0,
                 vibrato: 0.0015, breath: 0.02)
            whistleActive = true
            whistleAge = 0
            whistleLength = samples(seconds * 0.98)
            let steps = seconds >= 7 ? 3 : 2
            whistleStepEvery = max(1, whistleLength / steps)
            whistleStepAt = clock
            whistlePhase = 0
        } else if kind == 2 {
            let notes = seconds < 7 ? 2 : 3
            phraseNotesLeft = notes
            noteLength = samples(seconds * 0.95 / Double(notes))
            nextNoteAt = clock
            noteIsFirst = true
            phraseLength = samples(seconds * 0.95)
        }
    }

    private func startChoirNote() {
        let previous = lastMidiDegree
        let r = random()
        degree = max(0, min(Self.choirDegrees.count - 1, degree + (r < 0.45 ? -1 : (r < 0.8 ? 1 : 0))))
        if phraseNotesLeft == 1 {
            // Phrases settle on stable tones.
            switch Int(random() * 3) % 3 {
            case 0: degree = 0
            case 1: degree = 2
            default: degree = 3
            }
        }
        let root = Double(preparedRoot)
        let from = Self.hz(root + 12 + Double(Self.choirDegrees[previous]))
        let to = Self.hz(root + 12 + Double(Self.choirDegrees[degree]))
        let seconds = Double(noteLength) / sampleRate * 1.15
        sing(tableA: degree, tableB: 6 + degree, from: from, to: to, seconds: seconds, gain: 0.55 * 0.11,
             pan: -0.35, vibrato: 0.006, breath: 0.07)
        let detune = pow(2, 0.04 / 12)
        sing(tableA: degree, tableB: 6 + degree, from: from * detune, to: to * detune, seconds: seconds,
             gain: 0.45 * 0.11, pan: 0.35, vibrato: 0.006, breath: 0.07)
        if noteIsFirst {
            let f = Self.hz(root + 7)
            sing(tableA: 12, tableB: 12, from: f, to: f, seconds: Double(phraseLength) / sampleRate, gain: 0.05,
                 pan: 0, vibrato: 0.003, breath: 0.04)
            noteIsFirst = false
        }
        lastMidiDegree = degree
        phraseNotesLeft -= 1
        nextNoteAt = clock + noteLength
    }

    // MARK: Render

    private func render(frameCount: AVAudioFrameCount,
                        audioBufferList: UnsafeMutablePointer<AudioBufferList>) -> OSStatus {
        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        guard buffers.count > 0, let leftRaw = buffers[0].mData else { return noErr }
        let left = leftRaw.assumingMemoryBound(to: Float.self)
        let right: UnsafeMutablePointer<Float>? = buffers.count > 1
            ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil
        let frames = Int(frameCount)

        let rhythm = ints[I.rhythm]
        let chant = preparedRoot >= 0 ? ints[I.chant] : 0
        let rhythmTarget = rhythm == 0 ? 0 : floats[F.rhythmLevel]
        let chantTarget = chant == 0 ? 0 : floats[F.chantLevel]
        if rhythm != activeRhythm {
            activeRhythm = rhythm
            step = 0
            pendingDubAt = -1
            nextHitAt = clock + samples(0.8)
        }

        // Fast path: silent and nothing ringing.
        if rhythmTarget == 0 && chantTarget == 0 && rhythmLevel < 0.0001 && chantLevel < 0.0001 {
            for i in 0..<frames { left[i] = 0; right?[i] = 0 }
            clock += frames
            return noErr
        }

        // Chant phrases follow the breath guide's exhale; without one, every 10 s.
        let exhaleCount = ints[I.exhaleCount]
        let breathOn = floats[F.breath] >= 0
        if chant != 0 {
            if breathOn {
                if exhaleCount != lastExhale {
                    lastExhale = exhaleCount
                    startPhrase(kind: chant, seconds: Double(floats[F.exhale]))
                }
            } else if clock >= nextOwnPhraseAt {
                nextOwnPhraseAt = clock + samples(10)
                startPhrase(kind: chant, seconds: 6)
            }
        } else {
            lastExhale = exhaleCount
            phraseNotesLeft = 0
            whistleActive = false
        }

        let invSR = 1.0 / sampleRate
        for frame in 0..<frames {
            if rhythm != 0 && clock >= nextHitAt { scheduleRhythm(rhythm) }
            if pendingDubAt >= 0 && clock >= pendingDubAt {
                pendingDubAt = -1
                hit(high: 85, low: 50, decay: 0.08, amp: 0.26)
            }
            if chant == 2 && phraseNotesLeft > 0 && clock >= nextNoteAt { startChoirNote() }

            rhythmLevel += (rhythmTarget - rhythmLevel) * levelCoeff
            chantLevel += (chantTarget - chantLevel) * levelCoeff

            var dl: Float = 0, dr: Float = 0
            for i in 0..<Self.thumpCount where thumps[i].active {
                var t = thumps[i]
                t.freq = t.low + (t.freq - t.low) * sweepCoeff   // ~30 ms pitch sweep
                t.phase += t.freq * invSR
                if t.phase > 1 { t.phase -= 1 }
                var s = lookup(sineTable, t.phase) * t.amp
                if t.noise > 0.00005 {
                    let white = random() * 2 - 1
                    t.noiseLP += (white - t.noiseLP) * t.lpCoeff
                    s += t.noiseLP * t.noise
                    t.noise *= t.noiseDecay
                }
                let attack = min(1, Float(t.age) / Float(sampleRate * 0.002))
                s *= attack
                t.amp *= t.ampDecay
                t.age += 1
                if t.amp < 0.00005 && t.noise < 0.00005 { t.active = false }
                dl += s * t.gainL
                dr += s * t.gainR
                thumps[i] = t
            }

            var vl: Float = 0, vr: Float = 0
            for i in 0..<Self.sungCount where sung[i].active {
                var v = sung[i]
                v.freq += (v.target - v.freq) * v.glide
                let vibRamp = min(1, max(0, (Double(v.age) * invSR - 0.6) / 1.2))
                v.vibPhase += v.vibRate * invSR
                v.wander += v.wanderRate * invSR
                if v.vibPhase > 1 { v.vibPhase -= 1 }
                if v.wander > 1 { v.wander -= 1 }
                let vib: Double = 1 + v.vibDepth * vibRamp * Double(lookup(sineTable, v.vibPhase))
                let drift: Double = 1 + 0.002 * Double(lookup(sineTable, v.wander))
                let f: Double = v.freq * vib * drift
                v.phase += f * invSR
                if v.phase > 1 { v.phase -= 1 }
                let morph = Float(v.age) / Float(v.length)
                let a = lookup(table(v.bank, v.tableA), v.phase)
                let b = v.tableA == v.tableB ? a : lookup(table(v.bank, v.tableB), v.phase)
                var s = a + (b - a) * morph
                if v.breath > 0 {
                    let white = random() * 2 - 1
                    let y = bpGain * white + bpA1 * v.y1 + bpA2 * v.y2
                    v.y2 = v.y1
                    v.y1 = y
                    s += y * v.breath
                }
                let env = min(1, Float(v.age) / Float(v.attack)) * min(1, Float(v.length - v.age) / Float(v.release))
                s *= max(0, env) * v.gain
                v.age += 1
                if v.age >= v.length { v.active = false }
                vl += s * v.gainL
                vr += s * v.gainR
                sung[i] = v
            }

            if whistleActive {
                if clock >= whistleStepAt {
                    whistlePos = (whistlePos + (random() < 0.7 ? 1 : Self.overtones.count - 1)) % Self.overtones.count
                    whistleTarget = Self.overtones[whistlePos]
                    whistleStepAt = clock + whistleStepEvery
                }
                whistleHarmonic += (whistleTarget - whistleHarmonic) * 0.0004   // ~50 ms glide
                whistlePhase += throatF0 * whistleHarmonic * invSR
                if whistlePhase > 1 { whistlePhase -= floor(whistlePhase) }
                let t = Double(whistleAge) * invSR
                let remaining: Double = Double(whistleLength - whistleAge) * invSR
                let fadeIn: Double = min(1, max(0, (t - 1.0) / 1.2))
                let env: Double = fadeIn * min(1, max(0, remaining / 1.4))
                let s = lookup(sineTable, whistlePhase) * Float(env) * 0.07
                vl += s
                vr += s
                whistleAge += 1
                if whistleAge >= whistleLength { whistleActive = false }
            }

            // Bus gains match tools/music_layers.py at the default levels.
            let l = dl * 2.46 * rhythmLevel + vl * 1.54 * chantLevel
            let r = dr * 2.46 * rhythmLevel + vr * 1.54 * chantLevel
            if let right {
                left[frame] = max(-1, min(1, l))
                right[frame] = max(-1, min(1, r))
            } else {
                left[frame] = max(-1, min(1, (l + r) * 0.5))
            }
            clock += 1
        }
        return noErr
    }
}
