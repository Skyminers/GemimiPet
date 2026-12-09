import AVFoundation
import Foundation

public enum SoundEffectKind {
    case meow
    case purr
    case hiss
    case coin
    case levelUp
    case pop
    case boing
    case squish
    case typePop
    case typeSpace
    case typeEnter
    case cozySip
    case unlockCard
    case agyComplete
    case agyAlert
    case gitCommitChord
    case backgroundLaunch
    case wellnessChime
}

@MainActor
public final class CuteSoundSynthesizer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format: AVAudioFormat
    private var isAttached = false
    private var isReady = false
    private var melodyDegree: Int = 2
    public private(set) var lastSelfPlaybackAt: CFAbsoluteTime = 0

    /// Two-octave D Major Pentatonic scale (`D5, E5, F#5, A5, B5, D6, E6, F#6, A6`) — every note interval is consonant!
    nonisolated public static let pentatonicScaleHz: [Double] = [
        587.33, 659.25, 739.99, 880.00, 987.77,
        1174.66, 1318.51, 1479.98, 1760.00
    ]

    public init() {
        self.format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    }

    private func setupEngine() {
        let hwFormat = engine.outputNode.inputFormat(forBus: 0)
        guard hwFormat.channelCount > 0, hwFormat.sampleRate > 0 else {
            isReady = false
            return
        }
        if !isAttached {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            engine.mainMixerNode.outputVolume = 0.32
            isAttached = true
        }
        do {
            try engine.start()
            player.play()
            isReady = true
        } catch {
            isReady = false
        }
    }

    public func play(
        _ kind: SoundEffectKind,
        muted: Bool,
        typingSoundEnabled: Bool = true,
        typingTheme: TypingSoundTheme? = nil,
        keyPitchHint: Double? = nil
    ) {
        guard !muted else { return }
        let resolvedTheme: TypingSoundTheme = typingTheme ?? (typingSoundEnabled ? .creamyThock : .off)
        let isTypingSound = (kind == .typePop || kind == .typeSpace || kind == .typeEnter)
        if isTypingSound && resolvedTheme == .off { return }
        if !isReady {
            setupEngine()
            guard isReady else { return }
        }
        if !engine.isRunning {
            try? engine.start()
            player.play()
        }

        let buffer = synthesizeBuffer(for: kind, typingTheme: resolvedTheme, keyPitchHint: keyPitchHint)
        if let buffer {
            lastSelfPlaybackAt = CFAbsoluteTimeGetCurrent()
            player.scheduleBuffer(buffer, completionHandler: nil)
        }
    }

    /// Pure PCM synthesis entry point (callable directly in unit tests even on headless CI runners without audio hardware).
    public func synthesizeBuffer(
        for kind: SoundEffectKind,
        typingTheme: TypingSoundTheme = .creamyThock,
        keyPitchHint: Double? = nil
    ) -> AVAudioPCMBuffer? {
        switch kind {
        case .meow:
            return makePitchGlide(startFreq: 520, midFreq: 710, endFreq: 470, duration: 0.24, gain: 0.30)
        case .purr:
            return makePurrTrill(duration: 0.30, gain: 0.24)
        case .hiss:
            return makeWhiteNoiseBurst(duration: 0.18, gain: 0.20)
        case .coin:
            return makeSoftHarmonicBell(freqs: [783.99, 1174.66], duration: 0.22, gain: 0.24)
        case .levelUp, .unlockCard:
            return makeSoftHarmonicBell(freqs: [587.33, 880.0, 1174.66], duration: 0.28, gain: 0.25)
        case .pop:
            return makeCreamyKeyThock(baseFreq: 195, duration: 0.045, gain: 0.22)
        case .boing:
            return makePitchGlide(startFreq: 280, midFreq: 480, endFreq: 370, duration: 0.18, gain: 0.24)
        case .squish:
            return makePitchGlide(startFreq: 340, midFreq: 210, endFreq: 290, duration: 0.14, gain: 0.24)
        case .typePop:
            if typingTheme == .starlightMusicBox {
                let scale = Self.pentatonicScaleHz
                let targetIdx: Int
                if let hint = keyPitchHint {
                    let mapped = Int((min(max(hint, 0.0), 1.0) * Double(scale.count - 1)).rounded())
                    // Smooth melodic contour: blend physical left->right column pitch with gentle stepwise voice-leading!
                    let delta = max(-2, min(2, mapped - melodyDegree))
                    melodyDegree = max(0, min(scale.count - 1, melodyDegree + (delta == 0 ? (Bool.random() ? 1 : -1) : delta)))
                    targetIdx = melodyDegree
                } else {
                    let step = [-1, 1, 1, 2, -2].randomElement() ?? 1
                    melodyDegree = max(0, min(scale.count - 1, melodyDegree + step))
                    targetIdx = melodyDegree
                }
                return makeCelestaMusicBoxNote(freq: scale[targetIdx], duration: 0.22, gain: 0.20)
            } else {
                let jitter = Double.random(in: -16...18)
                return makeCreamyKeyThock(baseFreq: 162 + jitter, duration: 0.042, gain: 0.24)
            }
        case .typeSpace:
            if typingTheme == .starlightMusicBox {
                // Warm D4 + A4 open-fifth music-box bass cushion
                return makeSoftHarmonicBell(freqs: [293.66, 440.00], duration: 0.24, gain: 0.19, stagger: 0.018)
            } else {
                return makeCreamyKeyThock(baseFreq: 118 + Double.random(in: -6...6), duration: 0.054, gain: 0.28)
            }
        case .typeEnter:
            if typingTheme == .starlightMusicBox {
                // Resolving Dadd9/Dmaj crystalline arpeggio finishing a line of code
                melodyDegree = 0
                return makeSoftHarmonicBell(freqs: [587.33, 739.99, 880.00, 1174.66], duration: 0.32, gain: 0.22, stagger: 0.028)
            } else {
                return makeCreamyKeyThock(baseFreq: 132 + Double.random(in: -6...6), duration: 0.050, gain: 0.27)
            }
        case .cozySip:
            return makeSoftHarmonicBell(freqs: [523.25, 659.25, 783.99], duration: 0.32, gain: 0.20)
        case .agyComplete:
            return makeSoftHarmonicBell(freqs: [587.33, 739.99, 880.00, 1318.51], duration: 0.42, gain: 0.24)
        case .agyAlert:
            return makeSoftHarmonicBell(freqs: [587.33, 440.00], duration: 0.26, gain: 0.22)
        case .gitCommitChord:
            return makeSoftHarmonicBell(freqs: [587.33, 739.99, 880.00, 1108.73, 1479.98], duration: 0.46, gain: 0.25, stagger: 0.036)
        case .backgroundLaunch:
            // Airy rising fifth-octave radar ping (`E5 -> B5 -> E6`) signaling background task lift-off!
            return makeSoftHarmonicBell(freqs: [659.25, 987.77, 1318.51], duration: 0.36, gain: 0.23, stagger: 0.042)
        case .wellnessChime:
            // Warm, unmistakably noticeable two-phrase wellness bell (`D5 -> F#5 -> A5 -> D6 -> A5 -> F#5`) for Pomodoro & Eye-Care breaks!
            return makeSoftHarmonicBell(freqs: [587.33, 739.99, 880.00, 1174.66, 880.00, 1174.66], duration: 0.56, gain: 0.28, stagger: 0.085)
        }
    }

    private func makePitchGlide(startFreq: Double, midFreq: Double, endFreq: Double, duration: Double, gain: Float) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var phase = 0.0
        let total = Double(frameCount)
        for i in 0..<Int(frameCount) {
            let t = Double(i) / total
            let freq: Double
            if t < 0.45 {
                let k = t / 0.45
                freq = startFreq + (midFreq - startFreq) * k
            } else {
                let k = (t - 0.45) / 0.55
                freq = midFreq + (endFreq - midFreq) * k
            }
            phase += 2.0 * .pi * freq / sampleRate
            let env = sin(.pi * t)
            let sample = (sin(phase) * 0.8 + sin(phase * 2.0) * 0.2) * env
            channel[i] = Float(sample) * gain
        }
        return buffer
    }

    private func makeArpeggio(freqs: [Double], noteDuration: Double, gain: Float) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let framesPerNote = Int(sampleRate * noteDuration)
        let totalFrames = framesPerNote * freqs.count
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(totalFrames)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(totalFrames)

        var phase = 0.0
        for (noteIdx, freq) in freqs.enumerated() {
            let offset = noteIdx * framesPerNote
            for i in 0..<framesPerNote {
                let t = Double(i) / Double(framesPerNote)
                phase += 2.0 * .pi * freq / sampleRate
                let env = pow(1.0 - t, 1.4) * min(t * 14.0, 1.0)
                channel[offset + i] = Float(sin(phase) * env) * gain
            }
        }
        return buffer
    }

    private func makePurrTrill(duration: Double, gain: Float) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var phase = 0.0
        for i in 0..<Int(frameCount) {
            let t = Double(i) / Double(frameCount)
            let vibrato = sin(2.0 * .pi * 26.0 * (Double(i) / sampleRate))
            let freq = 230.0 + vibrato * 28.0
            phase += 2.0 * .pi * freq / sampleRate
            let env = sin(.pi * t) * (0.65 + 0.35 * vibrato)
            channel[i] = Float(sin(phase) * env) * gain
        }
        return buffer
    }

    /// Synthesizes a warm, low-passed mechanical keyboard PBT "Creamy Thock" (woody body + cushioned housing tap).
    private func makeCreamyKeyThock(baseFreq: Double, duration: Double, gain: Float) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var phase = 0.0
        var subPhase = 0.0
        var lpState: Float = 0.0
        for i in 0..<Int(frameCount) {
            let t = Double(i) / Double(frameCount)
            // Fast pitch drop over first 12ms mimics physical keycap & plate resonant thud
            let pitchDrop = baseFreq * (1.0 + 0.85 * exp(-t * 16.0))
            phase += 2.0 * .pi * pitchDrop / sampleRate
            subPhase += 2.0 * .pi * (pitchDrop * 0.5) / sampleRate

            let bodyEnv = exp(-t * 7.5) * min(1.0, t * 45.0)
            let body = (sin(phase) * 0.72 + sin(subPhase) * 0.28) * bodyEnv

            // Cushioned POM stem impact transient (first ~4ms, heavily low-passed so it feels velvety, never clicky)
            let clickEnv = exp(-t * 28.0)
            let rawNoise = Float.random(in: -1.0...1.0)
            lpState = lpState * 0.76 + rawNoise * 0.24
            let cushionedTap = Double(lpState) * clickEnv * 0.55

            channel[i] = Float(body + cushionedTap) * gain
        }
        return buffer
    }

    /// Synthesizes a crystal Studio-Ghibli-style music-box / celesta note (warm fundamental + octave bell + silver tine attack).
    private func makeCelestaMusicBoxNote(freq: Double, duration: Double, gain: Float) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var p1 = 0.0
        var p2 = 0.0
        var pTine = 0.0
        for i in 0..<Int(frameCount) {
            let localT = Double(i) / sampleRate
            let attack = min(1.0, localT / 0.0045)
            let bodyDecay = exp(-localT * 10.5)
            let tineDecay = exp(-localT * 46.0)

            p1 += 2.0 * .pi * freq / sampleRate
            p2 += 2.0 * .pi * (freq * 2.0) / sampleRate
            pTine += 2.0 * .pi * (freq * 4.015) / sampleRate

            let sample = (sin(p1) * 0.78 + sin(p2) * 0.16) * bodyDecay + sin(pTine) * 0.09 * tineDecay
            channel[i] = Float(sample * attack) * gain
        }
        return buffer
    }

    /// Synthesizes a warm glass/celesta harmonic chord arpeggio with gentle exponential tail (soothing, zero ear fatigue).
    private func makeSoftHarmonicBell(freqs: [Double], duration: Double, gain: Float, stagger: Double = 0.055) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let totalDuration = duration + Double(max(0, freqs.count - 1)) * stagger
        let totalFrames = Int(sampleRate * totalDuration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(totalFrames)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(totalFrames)

        for (idx, freq) in freqs.enumerated() {
            let startFrame = Int(Double(idx) * stagger * sampleRate)
            var phase = 0.0
            var overtonePhase = 0.0
            for i in startFrame..<totalFrames {
                let localT = Double(i - startFrame) / sampleRate
                let attack = min(1.0, localT / 0.008)
                let decay = exp(-localT * 6.2)
                phase += 2.0 * .pi * freq / sampleRate
                overtonePhase += 2.0 * .pi * (freq * 2.0) / sampleRate
                let sample = (sin(phase) * 0.86 + sin(overtonePhase) * 0.14) * attack * decay
                channel[i] += Float(sample) * (gain / Float(max(1, freqs.count)) * 1.65)
            }
        }
        return buffer
    }

    private func makeWhiteNoiseBurst(duration: Double, gain: Float) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var prev: Float = 0
        for i in 0..<Int(frameCount) {
            let t = Double(i) / Double(frameCount)
            let env = Float(pow(1.0 - t, 1.5) * min(t * 20.0, 1.0))
            let raw = Float.random(in: -1.0...1.0)
            // High-pass filtered crisp cat hiss
            let highPassed = raw - prev * 0.72
            prev = raw
            channel[i] = highPassed * env * gain
        }
        return buffer
    }
}
