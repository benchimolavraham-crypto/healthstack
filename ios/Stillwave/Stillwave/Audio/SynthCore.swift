import AVFoundation

/// Real-time synthesiser for binaural tones, coloured noise and a soft bell.
///
/// Everything inside `render` runs on the Core Audio I/O thread, so it follows the
/// usual real-time rules: no allocation, no locks, no Objective-C messaging and no
/// access to main-actor state. Parameters are exchanged through a small block of
/// raw `Float` memory (aligned 32-bit stores are atomic on Apple silicon) and are
/// smoothed per sample, so every change, including fades, is click-free.
final class SynthCore: @unchecked Sendable {

    enum Param: Int, CaseIterable {
        case master   // overall bed gain (fades, pause, stop) – fast smoothing
        case tone     // binaural tone level 0…1
        case carrier  // carrier frequency in Hz
        case beat     // interaural frequency difference in Hz
        case white    // white noise level 0…1
        case pink     // pink noise level 0…1
        case brown    // brown noise level 0…1
        case duck     // multiplier applied while the guide voice speaks
        case bell     // bell level (independent of `master` so a closing bell can ring after the fade)
    }

    let sampleRate: Double

    private let paramCount = Param.allCases.count
    private let targets: UnsafeMutablePointer<Float>
    private let current: UnsafeMutablePointer<Float>
    private let bellRequests: UnsafeMutablePointer<Int>

    // Render-thread state.
    private var bellHandled = 0
    private var phaseL = 0.0
    private var phaseR = 0.0
    private var rngState: UInt32 = 0x9E37_79B9
    private var pinkL = PinkFilter()
    private var pinkR = PinkFilter()
    private var brownL: Float = 0
    private var brownR: Float = 0

    private let slowCoeff: Float
    private let fastCoeff: Float

    // Bell: four inharmonic partials with independent exponential decays.
    private static let bellPartialCount = 4
    private let bellFreq: UnsafeMutablePointer<Double>
    private let bellPhase: UnsafeMutablePointer<Double>
    private let bellEnv: UnsafeMutablePointer<Float>
    private let bellAmp: UnsafeMutablePointer<Float>
    private let bellDecay: UnsafeMutablePointer<Float>
    private var bellActive = false
    private var bellSamples = 0

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        let n = Param.allCases.count
        targets = .allocate(capacity: n)
        targets.initialize(repeating: 0, count: n)
        current = .allocate(capacity: n)
        current.initialize(repeating: 0, count: n)
        bellRequests = .allocate(capacity: 1)
        bellRequests.initialize(to: 0)

        slowCoeff = Float(1 - exp(-1 / (0.25 * sampleRate)))
        fastCoeff = Float(1 - exp(-1 / (0.06 * sampleRate)))

        let k = Self.bellPartialCount
        bellFreq = .allocate(capacity: k)
        bellPhase = .allocate(capacity: k)
        bellEnv = .allocate(capacity: k)
        bellAmp = .allocate(capacity: k)
        bellDecay = .allocate(capacity: k)
        let base = 330.0
        let ratios: [Double] = [1.0, 2.01, 2.76, 4.17]
        let amps: [Float] = [1.0, 0.45, 0.30, 0.12]
        let taus: [Double] = [5.0, 3.2, 2.2, 1.2]
        for i in 0..<k {
            bellFreq[i] = base * ratios[i]
            bellPhase[i] = 0
            bellEnv[i] = 0
            bellAmp[i] = amps[i]
            bellDecay[i] = Float(exp(-1 / (taus[i] * sampleRate)))
        }

        // Start oscillators at sensible values so smoothing never sweeps up from 0 Hz.
        setImmediately(.carrier, 200)
        setImmediately(.beat, 6)
        setImmediately(.duck, 1)
        setImmediately(.bell, 0.6)
    }

    deinit {
        targets.deallocate()
        current.deallocate()
        bellRequests.deallocate()
        bellFreq.deallocate()
        bellPhase.deallocate()
        bellEnv.deallocate()
        bellAmp.deallocate()
        bellDecay.deallocate()
    }

    // MARK: Control (any thread)

    func setTarget(_ param: Param, _ value: Float) {
        targets[param.rawValue] = value.isFinite ? value : 0
    }

    private func setImmediately(_ param: Param, _ value: Float) {
        targets[param.rawValue] = value
        current[param.rawValue] = value
    }

    func ringBell() {
        bellRequests.pointee &+= 1
    }

    func makeSourceNode(format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { [unowned self] _, _, frameCount, audioBufferList in
            self.render(frameCount: frameCount, audioBufferList: audioBufferList)
        }
    }

    // MARK: Render (audio thread)

    private func render(frameCount: AVAudioFrameCount,
                        audioBufferList: UnsafeMutablePointer<AudioBufferList>) -> OSStatus {
        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        guard buffers.count > 0, let leftRaw = buffers[0].mData else { return noErr }
        let left = leftRaw.assumingMemoryBound(to: Float.self)
        let right: UnsafeMutablePointer<Float>? = buffers.count > 1
            ? buffers[1].mData?.assumingMemoryBound(to: Float.self)
            : nil

        let requests = bellRequests.pointee
        if requests != bellHandled {
            bellHandled = requests
            startBell()
        }

        let twoPi = 2.0 * Double.pi
        let invSR = 1.0 / sampleRate
        let frames = Int(frameCount)

        let iMaster = Param.master.rawValue
        let iTone = Param.tone.rawValue
        let iCarrier = Param.carrier.rawValue
        let iBeat = Param.beat.rawValue
        let iWhite = Param.white.rawValue
        let iPink = Param.pink.rawValue
        let iBrown = Param.brown.rawValue
        let iDuck = Param.duck.rawValue
        let iBell = Param.bell.rawValue

        for frame in 0..<frames {
            current[iMaster] += (targets[iMaster] - current[iMaster]) * fastCoeff
            for p in 1..<paramCount {
                current[p] += (targets[p] - current[p]) * slowCoeff
            }

            // Binaural pair: each ear receives a pure tone; the "beat" is the difference.
            let carrier = Double(current[iCarrier])
            let beat = Double(current[iBeat])
            phaseL += twoPi * (carrier - beat * 0.5) * invSR
            phaseR += twoPi * (carrier + beat * 0.5) * invSR
            if phaseL >= twoPi { phaseL -= twoPi }
            if phaseR >= twoPi { phaseR -= twoPi }
            let toneGain = current[iTone] * 0.16
            var l = Float(sin(phaseL)) * toneGain
            var r = Float(sin(phaseR)) * toneGain

            // Decorrelated left/right noise gives a wide, natural stereo image.
            let wL = nextWhite()
            let wR = nextWhite()
            let pL = pinkL.process(wL)
            let pR = pinkR.process(wR)
            brownL = (brownL + 0.02 * wL) / 1.02
            brownR = (brownR + 0.02 * wR) / 1.02

            let white = current[iWhite] * 0.10
            let pink = current[iPink] * 0.30
            let brown = current[iBrown] * 0.30 * 3.5
            l += wL * white + pL * pink + brownL * brown
            r += wR * white + pR * pink + brownR * brown

            let bedGain = current[iDuck] * current[iMaster]
            l *= bedGain
            r *= bedGain

            if bellActive {
                let b = bellSample(twoPi: twoPi, invSR: invSR) * current[iBell]
                l += b
                r += b
            }

            l = min(max(l, -1), 1)
            r = min(max(r, -1), 1)
            if let right {
                left[frame] = l
                right[frame] = r
            } else {
                left[frame] = (l + r) * 0.5
            }
        }
        return noErr
    }

    @inline(__always)
    private func nextWhite() -> Float {
        // xorshift32: fast, allocation-free and good enough for audio noise.
        rngState ^= rngState << 13
        rngState ^= rngState >> 17
        rngState ^= rngState << 5
        return Float(rngState) * (2.0 / 4_294_967_295.0) - 1.0
    }

    private func startBell() {
        bellActive = true
        bellSamples = 0
        for i in 0..<Self.bellPartialCount {
            bellPhase[i] = 0
            bellEnv[i] = bellAmp[i]
        }
    }

    @inline(__always)
    private func bellSample(twoPi: Double, invSR: Double) -> Float {
        var s: Float = 0
        for i in 0..<Self.bellPartialCount {
            bellPhase[i] += twoPi * bellFreq[i] * invSR
            if bellPhase[i] >= twoPi { bellPhase[i] -= twoPi }
            s += Float(sin(bellPhase[i])) * bellEnv[i]
            bellEnv[i] *= bellDecay[i]
        }
        let attackSamples = Float(sampleRate * 0.005)
        let attack = min(1, Float(bellSamples) / attackSamples)
        bellSamples += 1
        if bellSamples > Int(sampleRate * 10) { bellActive = false }
        return s * attack * 0.2
    }
}

/// Paul Kellet's refined pink-noise filter (−3 dB/octave, accurate to ±0.05 dB above 9.2 Hz at 44.1 kHz).
struct PinkFilter {
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0, b3: Float = 0
    private var b4: Float = 0, b5: Float = 0, b6: Float = 0

    @inline(__always)
    mutating func process(_ white: Float) -> Float {
        b0 = 0.99886 * b0 + white * 0.0555179
        b1 = 0.99332 * b1 + white * 0.0750759
        b2 = 0.96900 * b2 + white * 0.1538520
        b3 = 0.86650 * b3 + white * 0.3104856
        b4 = 0.55000 * b4 + white * 0.5329522
        b5 = -0.7616 * b5 - white * 0.0168980
        let out = b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362
        b6 = white * 0.115926
        return out * 0.11
    }
}
