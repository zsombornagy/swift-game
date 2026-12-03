import AVFoundation
import EmberwickCore

/// Plays what the synthesizer makes. As elsewhere, the main loop makes it a little ahead of time, which avoids a realtime
/// callback, and with it any state that two threads share.
@MainActor
final class Speaker {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Double(Synth.sampleRate), channels: 1)!
    private var synth = Synth()
    /// Up to where there is sound, in samples since the player started.
    private var queuedUntil = 0
    private var wanted = false
    /// Frames until the next try, when something like a call or new headphones has stopped the sound.
    private var patience = 0

    /// Frames in a row that came on time. The first ones take long, and sound that began with them would run dry.
    private var steady = 0
    private var lastPump = 0
    private var playing = false
    /// How loud it is, 0 to 1, and how much that grows with every sample.
    private var gain: Float = 0, rise: Float = 0

    private static let lead = Synth.sampleRate * 7 / 100

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    /// A silent game beats no game, so nothing here fails for good.
    func start() {
        wanted = true
        patience = 60
        let session = AVAudioSession.sharedInstance()
        // Goes along with the player's own music, and with the switch that silences the phone.
        try? session.setCategory(.ambient)
        try? session.setPreferredIOBufferDuration(0.01)
        try? session.setActive(true)
        // Its clock starts over.
        player.stop()
        queuedUntil = 0
        (steady, lastPump, playing) = (0, 0, false)
        guard (try? engine.start()) != nil, engine.isRunning else { return }
        player.play()
    }

    func stop() {
        wanted = false
        player.stop()
        engine.stop()
    }

    func pump(_ sounds: [Sound], mood: Mood) {
        guard wanted else { return }
        guard engine.isRunning else {
            patience -= 1
            if patience <= 0 { start() }
            return
        }
        guard let node = player.lastRenderTime, node.isSampleTimeValid, let time = player.playerTime(forNodeTime: node) else { return }
        let now = max(0, Int(Double(time.sampleTime) / time.sampleRate * Double(Synth.sampleRate)))
        if !playing {
            steady = now - lastPump < Synth.sampleRate / 20 ? steady + 1 : 0
            lastPump = now
            guard steady >= 20 else { return }
            playing = true
            queuedUntil = now + Synth.sampleRate / 50
            fadeIn(seconds: 0.8)
        }
        synth.setMood(mood)
        for s in sounds { synth.trigger(s) }
        // After a stall, pick up from a little after now instead of rushing to catch up, and without a click.
        if queuedUntil < now {
            queuedUntil = now + Synth.sampleRate / 50
            fadeIn(seconds: 0.03)
        }
        let need = now + Self.lead - queuedUntil
        // Not a tiny piece for every frame.
        guard need >= 256, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(need)), let out = buffer.floatChannelData else { return }
        let samples = synth.render(need)
        for i in 0..<need {
            out[0][i] = samples[i] * gain
            gain = min(1, gain + rise)
        }
        buffer.frameLength = AVAudioFrameCount(need)
        player.scheduleBuffer(buffer, at: AVAudioTime(sampleTime: AVAudioFramePosition(queuedUntil), atRate: format.sampleRate), options: [], completionHandler: nil)
        queuedUntil += need
    }

    private func fadeIn(seconds: Float) {
        gain = 0
        rise = 1 / (seconds * Float(Synth.sampleRate))
    }
}
