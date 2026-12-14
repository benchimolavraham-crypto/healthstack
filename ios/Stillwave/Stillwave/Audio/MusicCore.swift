import AVFoundation

/// Music style offered in a session. Generated live; there are no music files.
enum MusicStyle: String, CaseIterable, Identifiable, Codable {
    case off, ambient, bowls, melodic, trance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .ambient: return "Ambient"
        case .bowls: return "Bowls"
        case .melodic: return "Melodic"
        case .trance: return "Trance drum"
        }
    }

    var shortTitle: String { self == .trance ? "Drum" : title }

    var detail: String {
        switch self {
        case .off: return "No music."
        case .ambient: return "Slow, evolving chords with no beat. The sound most often found in sleep-music research: soft, slow, instrumental, predictable."
        case .bowls: return "A low drone with singing-bowl tones struck every so often. Good for open, spacious meditation."
        case .melodic: return "Warm chords with a sparse, gentle melody. Pleasant and consonant, without surprises."
        case .trance: return "A steady frame-drum pulse around 4 beats per second over a drone, similar to the drumming used in research on rhythm-induced trance. Absorbing, not sleepy: best for meditation, not for sleep."
        }
    }

    var engineValue: Int32 {
        switch self {
        case .off: return 0
        case .ambient: return 1
        case .bowls: return 2
        case .melodic: return 3
        case .trance: return 4
        }
    }
}

/// Real-time generative music: pads that drift through a small set of consonant chords,
/// sparse FM "kalimba" notes, struck singing bowls, a drone, and an optional frame-drum
/// pulse. Everything runs on the audio thread with fixed-size voice pools: no allocation,
/// no locks. A reverb (AVAudioUnitReverb) is added downstream by SoundEngine.
final class MusicCore: @unchecked Sendable {

    // MARK: Control block (written by the main thread, read by the render thread)

    private let level: UnsafeMutablePointer<Float>       // [target level 0…1, breath 0…1 or -1 = off]
    private let control: UnsafeMutablePointer<Int32>     // [style, rootMidi, calm(0/1), exhale counter]

    func setLevel(_ value: Float) { level.pointee = value.isFinite ? max(0, min(1, value)) : 0 }
    func setStyle(_ style: MusicStyle) { control[0] = style.engineValue }

    /// Ties the music to the session's breathing guide: the whole mix swells a little with
    /// each inhale, and chord changes wait for the start of an exhale. `level` is the
    /// breath envelope (0 = empty, 1 = full); `exhaleCount` increments at each exhale.
    func setBreath(level breath: Float, exhaleCount: Int32) {
        level[1] = breath.isFinite ? max(0, min(1, breath)) : -1
        control[3] = exhaleCount
    }

    func clearBreath() { level[1] = -1 }
    /// Root note (MIDI) and whether to use the calmer, darker sleep variant.
    func setKey(rootMidi: Int32, calm: Bool) {
        control[1] = rootMidi
        control[2] = calm ? 1 : 0
    }

    // MARK: Render state

    let sampleRate: Double
    private var currentLevel: Float = 0
    private let levelCoeff: Float
    private var activeStyle: Int32 = 0
    private var rng: UInt32 = 0x1234_5678
    private var sampleClock: Int = 0
    private var busLFOPhase: Double = 0
    private var breathSmoothed: Float = 0.5
    private let breathCoeff: Float
    private var chordExhaleSeen: Int32 = 0
    private var chordsStarted = 0

    // Wavetables (one cycle, with a guard sample for interpolation).
    private static let tableSize = 4096
    private let sineTable: UnsafeMutablePointer<Float>
    private let warmTable: UnsafeMutablePointer<Float>
    private let softTable: UnsafeMutablePointer<Float>

    // Pads
    private struct Pad {
        var active = false
        var freq = 0.0
        var p0 = 0.0, p1 = 0.0, p2 = 0.0
        var amp: Float = 0
        var target: Float = 0
        var gainL: Float = 0.7, gainR: Float = 0.7
        var bright = false
    }
    private static let padCount = 14
    private let pads: UnsafeMutablePointer<Pad>
    private let attackCoeff: Float
    private let releaseCoeff: Float
    private var nextChordAt = 0
    private var chordIndex = 0

    // Plucks (FM)
    private struct Pluck {
        var active = false
        var freq = 0.0
        var pc = 0.0, pm = 0.0
        var amp: Float = 0
        var index: Float = 0
        var age = 0
        var gainL: Float = 0.7, gainR: Float = 0.7
    }
    private static let pluckCount = 6
    private let plucks: UnsafeMutablePointer<Pluck>
    private let pluckAmpDecay: Float
    private let pluckIndexDecay: Float
    private var nextPluckAt = 0
    private var melodyStep = 2

    // Singing bowls
    private struct Bowl {
        var active = false
        var freq = 0.0
        var ph0 = 0.0, ph1 = 0.0, ph2 = 0.0, ph3 = 0.0
        var e0: Float = 0, e1: Float = 0, e2: Float = 0, e3: Float = 0
        var lfo = 0.0
        var age = 0
    }
    private static let bowlCount = 3
    private let bowls: UnsafeMutablePointer<Bowl>
    private let bowlDecay: (Float, Float, Float, Float)
    private var nextBowlAt = 0

    // Drone
    private var droneP0 = 0.0, droneP1 = 0.0
    private var droneAmp: Float = 0
    private var droneLFO = 0.0

    // Drum
    private var nextDrumAt = 0
    private var drumBeat = 0
    private var drumPhase = 0.0
    private var drumFreq = 0.0
    private var drumAmp: Float = 0
    private var drumNoise: Float = 0
    private var drumNoiseLP: Float = 0
    private let drumAmpDecay: Float
    private let drumNoiseDecay: Float
    private let drumPitchCoeff: Double

    // Harmony: chords as semitone offsets from the root (a major-key palette of lush,
    // consonant voicings) and which chords may follow which.
    private static let chords: [[Int]] = [
        [0, 7, 14, 16],    // I add9
        [-3, 4, 7, 12],    // vi7
        [5, 9, 12, 16],    // IV maj7
        [2, 9, 12, 17],    // ii7
        [7, 12, 14, 19],   // V sus
        [4, 11, 14, 19],   // iii7
    ]
    private static let transitions: [[Int]] = [
        [2, 1, 3, 5],  // from I
        [2, 3, 0],     // from vi
        [0, 1, 4, 3],  // from IV
        [4, 2, 0],     // from ii
        [0, 1],        // from V
        [1, 2],        // from iii
    ]
    private static let pentatonic: [Int] = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21]
    private let chordTable: UnsafeMutablePointer<Int32>        // 6 × 4
    private let transitionTable: UnsafeMutablePointer<Int32>   // 6 × 4 (-1 = none)
    private let transitionCounts: UnsafeMutablePointer<Int32>
    private let scaleTable: UnsafeMutablePointer<Int32>

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        level = .allocate(capacity: 2)
        level.initialize(repeating: 0, count: 2)
        level[1] = -1
        control = .allocate(capacity: 4)
        control.initialize(repeating: 0, count: 4)
        control[1] = 50

        levelCoeff = Float(1 - exp(-1 / (0.12 * sampleRate)))
        breathCoeff = Float(1 - exp(-1 / (0.25 * sampleRate)))
        attackCoeff = Float(1 - exp(-1 / (2.2 * sampleRate)))
        releaseCoeff = Float(1 - exp(-1 / (3.0 * sampleRate)))
        pluckAmpDecay = Float(exp(-1 / (2.4 * sampleRate)))
        pluckIndexDecay = Float(exp(-1 / (0.35 * sampleRate)))
        bowlDecay = (Float(exp(-1 / (11.0 * sampleRate))), Float(exp(-1 / (7.0 * sampleRate))),
                     Float(exp(-1 / (4.0 * sampleRate))), Float(exp(-1 / (2.2 * sampleRate))))
        drumAmpDecay = Float(exp(-1 / (0.20 * sampleRate)))
        drumNoiseDecay = Float(exp(-1 / (0.012 * sampleRate)))
        drumPitchCoeff = 1 - exp(-1 / (0.035 * sampleRate))

        let n = Self.tableSize
        sineTable = .allocate(capacity: n + 1)
        warmTable = .allocate(capacity: n + 1)
        softTable = .allocate(capacity: n + 1)
        for i in 0...n {
            let x = 2 * Double.pi * Double(i) / Double(n)
            sineTable[i] = Float(sin(x))
            warmTable[i] = Float((sin(x) + 0.18 * sin(2 * x) + 0.06 * sin(3 * x)) / 1.2)
            softTable[i] = Float((sin(x) + 0.42 * sin(2 * x) + 0.2 * sin(3 * x) + 0.09 * sin(4 * x) + 0.04 * sin(5 * x)) / 1.5)
        }

        pads = .allocate(capacity: Self.padCount)
        pads.initialize(repeating: Pad(), count: Self.padCount)
        plucks = .allocate(capacity: Self.pluckCount)
        plucks.initialize(repeating: Pluck(), count: Self.pluckCount)
        bowls = .allocate(capacity: Self.bowlCount)
        bowls.initialize(repeating: Bowl(), count: Self.bowlCount)

        chordTable = .allocate(capacity: 24)
        transitionTable = .allocate(capacity: 24)
        transitionCounts = .allocate(capacity: 6)
        for c in 0..<6 {
            for k in 0..<4 {
                chordTable[c * 4 + k] = Int32(Self.chords[c][k])
                transitionTable[c * 4 + k] = k < Self.transitions[c].count ? Int32(Self.transitions[c][k]) : -1
            }
            transitionCounts[c] = Int32(Self.transitions[c].count)
        }
        scaleTable = .allocate(capacity: Self.pentatonic.count)
        for (i, v) in Self.pentatonic.enumerated() { scaleTable[i] = Int32(v) }
    }

    deinit {
        level.deallocate(); control.deallocate()
        sineTable.deallocate(); warmTable.deallocate(); softTable.deallocate()
        pads.deallocate(); plucks.deallocate(); bowls.deallocate()
        chordTable.deallocate(); transitionTable.deallocate(); transitionCounts.deallocate(); scaleTable.deallocate()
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

    @inline(__always) private func seconds(_ s: Double) -> Int { Int(s * sampleRate) }

    @inline(__always) private func lookup(_ table: UnsafeMutablePointer<Float>, _ phase: Double) -> Float {
        let position = (phase - floor(phase)) * Double(Self.tableSize)
        let i = Int(position)
        let frac = Float(position - Double(i))
        return table[i] + (table[i + 1] - table[i]) * frac
    }

    @inline(__always) private func midiToHz(_ midi: Double) -> Double {
        440 * pow(2, (midi - 69) / 12)
    }

    private func resetForStyle(_ style: Int32) {
        for i in 0..<Self.padCount { pads[i].target = 0 }
        activeStyle = style
        chordsStarted = 0
        let now = sampleClock
        nextChordAt = now + seconds(0.2)
        nextPluckAt = now + seconds(6)
        nextBowlAt = now + seconds(1)
        nextDrumAt = now + seconds(1.5)
        drumBeat = 0
    }

    // MARK: Event scheduling

    private func startChord(calm: Bool) {
        // Release the current chord (crossfade).
        for i in 0..<Self.padCount where pads[i].active { pads[i].target = 0 }

        let count = Int(transitionCounts[chordIndex])
        let pick = Int(random() * Float(count)) % max(1, count)
        let next = Int(transitionTable[chordIndex * 4 + pick])
        if next >= 0 { chordIndex = next }

        let root = Double(control[1])
        let bright = !calm && activeStyle != 2
        let noteGain: Float = calm ? 0.055 : 0.06
        for k in 0..<4 {
            let midi = root + Double(chordTable[chordIndex * 4 + k])
            allocatePad(freq: midiToHz(midi), gain: noteGain, pan: Float(k) / 3 * 1.0 - 0.5, bright: bright)
        }
        // Soft bass note an octave below the chord's lowest tone.
        let bass = root + Double(chordTable[chordIndex * 4]) - 12
        allocatePad(freq: midiToHz(bass), gain: noteGain * 0.9, pan: 0, bright: false)

        let base = calm ? 22.0 : 15.0
        nextChordAt = sampleClock + seconds(base + Double(random()) * 6)
    }

    private func allocatePad(freq: Double, gain: Float, pan: Float, bright: Bool) {
        var slot = -1
        for i in 0..<Self.padCount where !pads[i].active { slot = i; break }
        if slot < 0 {
            // Steal the quietest releasing voice.
            var quietest: Float = .greatestFiniteMagnitude
            for i in 0..<Self.padCount where pads[i].target == 0 && pads[i].amp < quietest {
                quietest = pads[i].amp
                slot = i
            }
        }
        guard slot >= 0 else { return }
        let p = max(-0.8, min(0.8, pan))
        pads[slot] = Pad(active: true, freq: freq,
                         p0: Double(random()), p1: Double(random()), p2: Double(random()),
                         amp: 0, target: gain,
                         gainL: sqrt((1 - p) / 2) * 1.41, gainR: sqrt((1 + p) / 2) * 1.41,
                         bright: bright)
    }

    private func startPluck(calm: Bool) {
        var slot = 0
        var quietest: Float = .greatestFiniteMagnitude
        for i in 0..<Self.pluckCount {
            if !plucks[i].active { slot = i; break }
            if plucks[i].amp < quietest { quietest = plucks[i].amp; slot = i }
        }
        // Mostly stepwise melodic motion within the pentatonic scale.
        let r = random()
        let move = r < 0.35 ? -1 : (r < 0.7 ? 1 : (r < 0.85 ? 2 : -2))
        melodyStep = max(1, min(Self.pentatonic.count - 2, melodyStep + move))
        let midi = Double(control[1]) + 12 + Double(scaleTable[melodyStep])
        let pan = (random() - 0.5) * 0.9
        plucks[slot] = Pluck(active: true, freq: midiToHz(midi), pc: 0, pm: 0,
                             amp: (calm ? 0.05 : 0.07) * (0.8 + 0.4 * random()), index: 1.6, age: 0,
                             gainL: sqrt((1 - pan) / 2) * 1.41, gainR: sqrt((1 + pan) / 2) * 1.41)

        let low: Double
        let high: Double
        if activeStyle == 3 {          // melodic
            low = calm ? 4 : 2.2
            high = calm ? 9 : 6
        } else {                       // ambient: sparse
            low = calm ? 14 : 8
            high = calm ? 30 : 20
        }
        nextPluckAt = sampleClock + seconds(low + Double(random()) * (high - low))
    }

    private func strikeBowl() {
        var slot = 0
        var oldest = -1
        for i in 0..<Self.bowlCount {
            if !bowls[i].active { slot = i; oldest = -1; break }
            if bowls[i].age > oldest { oldest = bowls[i].age; slot = i }
        }
        let pick: Double
        switch Int(random() * 4) % 4 {
        case 0: pick = 0
        case 1: pick = 7
        case 2: pick = 12
        default: pick = -5
        }
        let midi = Double(control[1]) + pick
        let strength: Float = 0.09 * (0.75 + 0.5 * random())
        bowls[slot] = Bowl(active: true, freq: midiToHz(midi),
                           ph0: 0, ph1: 0, ph2: 0, ph3: 0,
                           e0: strength, e1: strength * 0.55, e2: strength * 0.3, e3: strength * 0.12,
                           lfo: Double(random()), age: 0)
        nextBowlAt = sampleClock + seconds(12 + Double(random()) * 16)
    }

    private func hitDrum() {
        let accent = drumBeat % 4 == 0
        drumBeat += 1
        drumFreq = 118
        drumPhase = 0
        drumAmp = 0.6 * (accent ? 0.30 : 0.22) * (0.92 + 0.16 * random())
        drumNoise = accent ? 0.06 : 0.042
        // ~3.9 beats per second with tiny human timing variation.
        let period = 1.0 / 3.9 + Double(random() - 0.5) * 0.008
        nextDrumAt = sampleClock + seconds(period)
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

        let requestedStyle = control[0]
        if requestedStyle != activeStyle { resetForStyle(requestedStyle) }
        let style = activeStyle
        let calm = control[2] == 1
        let targetLevel = level[0]
        let breathTarget = level[1]

        // Fast path: silent and nothing ringing.
        if style == 0 && currentLevel < 0.0001 && targetLevel < 0.0001 {
            for i in 0..<frames { left[i] = 0; right?[i] = 0 }
            sampleClock += frames
            return noErr
        }

        let usesPads = style == 1 || style == 3 || style == 4
        let usesPlucks = style == 1 || style == 3
        let usesBowls = style == 2
        let usesDrone = style == 2 || style == 4 || (style == 1 && calm)
        let usesDrum = style == 4
        let invSR = 1.0 / sampleRate
        let root = Double(control[1])
        let droneF0 = midiToHz(root - 12)
        let droneF1 = midiToHz(root - 5)
        let droneTarget: Float = usesDrone ? (style == 1 ? 0.025 : 0.045) : 0
        let bowlRatios = (1.0, 2.71, 5.15, 8.3)

        for frame in 0..<frames {
            // Scheduler
            if usesPads && sampleClock >= nextChordAt {
                // With a breath guide, change chords as an exhale begins (or give up waiting
                // after 20 s so a long hold can't freeze the harmony).
                let exhaleNow = control[3]
                if chordsStarted == 0 || breathTarget < 0 || exhaleNow != chordExhaleSeen
                    || sampleClock >= nextChordAt + seconds(20) {
                    chordExhaleSeen = exhaleNow
                    chordsStarted += 1
                    startChord(calm: calm)
                }
            }
            if usesPlucks && sampleClock >= nextPluckAt { startPluck(calm: calm) }
            if usesBowls && sampleClock >= nextBowlAt { strikeBowl() }
            if usesDrum && sampleClock >= nextDrumAt { hitDrum() }
            if !usesPads && frame == 0 {
                for i in 0..<Self.padCount where pads[i].active { pads[i].target = 0 }
            }

            currentLevel += (targetLevel - currentLevel) * levelCoeff
            var l: Float = 0
            var r: Float = 0

            // Pads: three slightly detuned oscillators per note for a slow chorus.
            for i in 0..<Self.padCount where pads[i].active {
                var v = pads[i]
                let coeff = v.target > v.amp ? attackCoeff : releaseCoeff
                v.amp += (v.target - v.amp) * coeff
                if v.target == 0 && v.amp < 0.00005 {
                    v.active = false
                    pads[i] = v
                    continue
                }
                let inc = v.freq * invSR
                v.p0 += inc * 0.9965; v.p1 += inc; v.p2 += inc * 1.0035
                if v.p0 > 1 { v.p0 -= 1 }
                if v.p1 > 1 { v.p1 -= 1 }
                if v.p2 > 1 { v.p2 -= 1 }
                let table = v.bright ? softTable : warmTable
                let s = (lookup(table, v.p0) + lookup(table, v.p1) + lookup(table, v.p2)) * 0.33 * v.amp
                l += s * v.gainL
                r += s * v.gainR
                pads[i] = v
            }

            // Plucks: two-operator FM with a decaying index (soft, kalimba / e-piano-like).
            for i in 0..<Self.pluckCount where plucks[i].active {
                var v = plucks[i]
                let inc = v.freq * invSR
                v.pm += inc
                v.pc += inc
                if v.pm > 1 { v.pm -= 1 }
                if v.pc > 1 { v.pc -= 1 }
                let modulator = lookup(sineTable, v.pm) * v.index
                let attack = min(1, Float(v.age) / Float(sampleRate * 0.004))
                let s = lookup(sineTable, v.pc + Double(modulator) * 0.159) * v.amp * attack
                v.amp *= pluckAmpDecay
                v.index *= pluckIndexDecay
                v.age += 1
                if v.amp < 0.00005 { v.active = false }
                l += s * v.gainL
                r += s * v.gainR
                plucks[i] = v
            }

            // Singing bowls: inharmonic partials with slow beating.
            for i in 0..<Self.bowlCount where bowls[i].active {
                var b = bowls[i]
                let base = b.freq * invSR
                b.ph0 += base * bowlRatios.0
                b.ph1 += base * bowlRatios.1
                b.ph2 += base * bowlRatios.2
                b.ph3 += base * bowlRatios.3
                b.lfo += 0.9 * invSR
                let wobble = 1 - 0.22 * (0.5 + 0.5 * lookup(sineTable, b.lfo))
                let attack = min(1, Float(b.age) / Float(sampleRate * 0.01))
                let s = (lookup(sineTable, b.ph0) * b.e0 + lookup(sineTable, b.ph1) * b.e1 * wobble
                         + lookup(sineTable, b.ph2) * b.e2 + lookup(sineTable, b.ph3) * b.e3) * attack
                b.e0 *= bowlDecay.0; b.e1 *= bowlDecay.1; b.e2 *= bowlDecay.2; b.e3 *= bowlDecay.3
                b.age += 1
                if b.e0 < 0.00005 { b.active = false }
                // Keep phases small for precision.
                if b.ph0 > 1 { b.ph0 -= floor(b.ph0) }
                if b.ph1 > 1 { b.ph1 -= floor(b.ph1) }
                if b.ph2 > 1 { b.ph2 -= floor(b.ph2) }
                if b.ph3 > 1 { b.ph3 -= floor(b.ph3) }
                l += s * 0.85
                r += s * 0.85
                bowls[i] = b
            }

            // Drone: root and fifth below, with a very slow swell.
            droneAmp += (droneTarget - droneAmp) * releaseCoeff
            if droneAmp > 0.00005 {
                droneP0 += droneF0 * invSR
                droneP1 += droneF1 * invSR
                droneLFO += 0.04 * invSR
                if droneP0 > 1 { droneP0 -= 1 }
                if droneP1 > 1 { droneP1 -= 1 }
                if droneLFO > 1 { droneLFO -= 1 }
                let swell = 0.8 + 0.2 * lookup(sineTable, droneLFO)
                let s = (lookup(warmTable, droneP0) + 0.6 * lookup(warmTable, droneP1)) * droneAmp * swell
                l += s
                r += s
            }

            // Frame drum: pitch-swept sine body plus a short filtered noise "skin".
            if drumAmp > 0.00005 {
                drumFreq += (52 - drumFreq) * drumPitchCoeff
                drumPhase += drumFreq * invSR
                if drumPhase > 1 { drumPhase -= 1 }
                let white = random() * 2 - 1
                drumNoiseLP += (white - drumNoiseLP) * 0.25
                let s = lookup(sineTable, drumPhase) * drumAmp + drumNoiseLP * drumNoise
                drumAmp *= drumAmpDecay
                drumNoise *= drumNoiseDecay
                l += s
                r += s
            }

            // The whole bus breathes: with the user's breath guide when there is one
            // (about ±1 dB), otherwise one slow swell every ~20 s.
            let swell: Float
            if breathTarget >= 0 {
                breathSmoothed += (breathTarget - breathSmoothed) * breathCoeff
                swell = 0.88 + 0.12 * breathSmoothed
            } else {
                busLFOPhase += 0.05 * invSR
                if busLFOPhase > 1 { busLFOPhase -= 1 }
                swell = 0.92 + 0.08 * lookup(sineTable, busLFOPhase)
            }
            let bus = 2.2 * currentLevel * swell

            l = max(-1, min(1, l * bus))
            r = max(-1, min(1, r * bus))
            if let right {
                left[frame] = l
                right[frame] = r
            } else {
                left[frame] = (l + r) * 0.5
            }
            sampleClock += 1
        }
        return noErr
    }
}
