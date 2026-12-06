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
    case unlockCard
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
        if kind == .typePop && !typingSoundEnabled { return }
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
            buffer = makePitchGlide(startFreq: 560, midFreq: 780, endFreq: 490, duration: 0.24, gain: 0.38)
        case .purr:
            buffer = makePurrTrill(duration: 0.28, gain: 0.28)
        case .hiss:
            buffer = makeWhiteNoiseBurst(duration: 0.20, gain: 0.25)
        case .coin:
            buffer = makeArpeggio(freqs: [987.77, 1318.51], noteDuration: 0.075, gain: 0.34)
        case .levelUp, .unlockCard:
            buffer = makeArpeggio(freqs: [659.25, 880.0, 1046.50, 1318.51], noteDuration: 0.07, gain: 0.36)
        case .pop:
            buffer = makePitchGlide(startFreq: 420, midFreq: 690, endFreq: 760, duration: 0.08, gain: 0.30)
        case .boing:
            buffer = makePitchGlide(startFreq: 280, midFreq: 520, endFreq: 390, duration: 0.18, gain: 0.32)
        case .squish:
            buffer = makePitchGlide(startFreq: 360, midFreq: 210, endFreq: 310, duration: 0.14, gain: 0.32)
        case .typePop:
            let jitter = Double.random(in: -35...45)
            buffer = makePitchGlide(startFreq: 520 + jitter, midFreq: 680 + jitter, endFreq: 640 + jitter, duration: 0.035, gain: 0.14)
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
