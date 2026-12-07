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
}

@MainActor
public final class CuteSoundSynthesizer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format: AVAudioFormat
    private var isAttached = false
    private var isReady = false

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

    public func play(_ kind: SoundEffectKind, muted: Bool, typingSoundEnabled: Bool) {
        guard !muted else { return }
        if (kind == .typePop || kind == .typeSpace || kind == .typeEnter) && !typingSoundEnabled { return }
        if !isReady {
            setupEngine()
            guard isReady else { return }
        }
        if !engine.isRunning {
            try? engine.start()
            player.play()
        }

        let buffer: AVAudioPCMBuffer?
        switch kind {
        case .meow:
            buffer = makePitchGlide(startFreq: 520, midFreq: 710, endFreq: 470, duration: 0.24, gain: 0.30)
        case .purr:
            buffer = makePurrTrill(duration: 0.30, gain: 0.24)
        case .hiss:
            buffer = makeWhiteNoiseBurst(duration: 0.18, gain: 0.20)
        case .coin:
            buffer = makeSoftHarmonicBell(freqs: [783.99, 1174.66], duration: 0.22, gain: 0.24)
        case .levelUp, .unlockCard:
            buffer = makeSoftHarmonicBell(freqs: [587.33, 880.0, 1174.66], duration: 0.28, gain: 0.25)
        case .pop:
            buffer = makeCreamyKeyThock(baseFreq: 195, duration: 0.045, gain: 0.22)
        case .boing:
            buffer = makePitchGlide(startFreq: 280, midFreq: 480, endFreq: 370, duration: 0.18, gain: 0.24)
        case .squish:
            buffer = makePitchGlide(startFreq: 340, midFreq: 210, endFreq: 290, duration: 0.14, gain: 0.24)
        case .typePop:
            // ASMR Creamy PBT Mechanical Switch "Thock" (warm woody 145~185Hz body + cushioned transient, zero harsh beep!)
            let jitter = Double.random(in: -16...18)
            buffer = makeCreamyKeyThock(baseFreq: 162 + jitter, duration: 0.042, gain: 0.24)
        case .typeSpace:
            // Deeper, fuller stabilized Spacebar thock
            buffer = makeCreamyKeyThock(baseFreq: 118 + Double.random(in: -6...6), duration: 0.054, gain: 0.28)
        case .typeEnter:
            // Satisfying resonant Enter key thock
            buffer = makeCreamyKeyThock(baseFreq: 132 + Double.random(in: -6...6), duration: 0.050, gain: 0.27)
        case .cozySip:
            // Warm ceramic cup chime + cozy sigh harmonic
            buffer = makeSoftHarmonicBell(freqs: [523.25, 659.25, 783.99], duration: 0.32, gain: 0.20)
        case .agyComplete:
            // Warm crystal wind-chime ("Dmaj9: D5 -> F#5 -> A5 -> E6") with silky exponential decay
            buffer = makeSoftHarmonicBell(freqs: [587.33, 739.99, 880.00, 1318.51], duration: 0.42, gain: 0.24)
        case .agyAlert:
            // Soft muted marimba-like two-note nudge (non-startling!)
            buffer = makeSoftHarmonicBell(freqs: [587.33, 440.00], duration: 0.26, gain: 0.22)
        }

        if let buffer {
            player.scheduleBuffer(buffer, completionHandler: nil)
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

    /// Synthesizes a warm glass/celesta harmonic chord arpeggio with gentle exponential tail (soothing, zero ear fatigue).
    private func makeSoftHarmonicBell(freqs: [Double], duration: Double, gain: Float) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let stagger = 0.055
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
