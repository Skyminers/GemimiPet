import CoreAudio
import Foundation

/// Zero-permission ambient music detector using macOS public CoreAudio output-device running state.
/// Never touches any microphone or records audio — purely checks if external media is playing on the speakers/headphones.
@MainActor
public final class SystemMediaGrooveDetector {
    private var pollTimer: Timer?
    private var consecutiveActiveSamples: Int = 0
    private var consecutiveQuietSamples: Int = 0
    public private(set) var isGrooving: Bool = false

    public var selfLastPlaybackProvider: (() -> CFAbsoluteTime)?
    public var onGrooveChanged: ((Bool) -> Void)?

    public init() {}

    public func start() {
        stop()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.8, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollSystemOutputState()
            }
        }
    }

    public func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        if isGrooving {
            isGrooving = false
            consecutiveActiveSamples = 0
            consecutiveQuietSamples = 0
            onGrooveChanged?(false)
        }
    }

    private func pollSystemOutputState() {
        let selfElapsed: TimeInterval
        if let lastSelf = selfLastPlaybackProvider?(), lastSelf > 0 {
            selfElapsed = CFAbsoluteTimeGetCurrent() - lastSelf
        } else {
            selfElapsed = 999.0
        }
        let hwRunning = Self.isDefaultOutputDeviceRunning()
        _ = processExternalAudioRunningSample(hwRunning, selfSoundElapsed: selfElapsed)
    }

    /// Deterministic state-machine transition (2 consecutive active samples >= ~3.6s enters groove; self-sounds within 0.8s are ignored).
    @discardableResult
    public func processExternalAudioRunningSample(_ isRunning: Bool, selfSoundElapsed: TimeInterval) -> Bool {
        if selfSoundElapsed < 0.80 {
            return isGrooving
        }

        if isRunning {
            consecutiveActiveSamples += 1
            consecutiveQuietSamples = 0
            if !isGrooving && consecutiveActiveSamples >= 2 {
                isGrooving = true
                onGrooveChanged?(true)
            }
        } else {
            consecutiveQuietSamples += 1
            consecutiveActiveSamples = 0
            if isGrooving && consecutiveQuietSamples >= 2 {
                isGrooving = false
                onGrooveChanged?(false)
            }
        }
        return isGrooving
    }

    nonisolated public static func isDefaultOutputDeviceRunning() -> Bool {
        var defaultDevice = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let devStatus = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &defaultDevice
        )
        guard devStatus == noErr, defaultDevice != kAudioObjectUnknown else {
            return false
        }

        var isRunning: UInt32 = 0
        var runSize = UInt32(MemoryLayout<UInt32>.size)
        var runAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let runStatus = AudioObjectGetPropertyData(
            defaultDevice,
            &runAddress,
            0,
            nil,
            &runSize,
            &isRunning
        )
        return runStatus == noErr && isRunning != 0
    }
}
