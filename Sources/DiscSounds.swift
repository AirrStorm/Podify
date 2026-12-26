import AVFoundation

/// Original square-wave music and effects, made by the app itself
final class DiscSounds {
    enum Effect { case move, turn, drop, clear, over }
    private var effects: [Effect: AVAudioPlayer] = [:]
    private var music: AVAudioPlayer?

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        try? AVAudioSession.sharedInstance().setActive(true)
        let list: [Effect: [(Double, Double)]] = [
            .move: [(330, 0.03)], .turn: [(494, 0.03), (740, 0.04)], .drop: [(196, 0.04), (98, 0.08)],
            .clear: [(523, 0.07), (659, 0.07), (784, 0.07), (1047, 0.16)], .over: [(392, 0.18), (311, 0.18), (262, 0.18), (196, 0.4)]]
        for (effect, notes) in list { effects[effect] = try? AVAudioPlayer(data: DiscSounds.wav(notes, volume: 0.22)) }
        // (pitch in Hz, length in beats); 0 is a rest
        let tune: [(Double, Double)] = [
            (294, 1), (440, 1), (392, 0.5), (349, 0.5), (392, 1), (440, 1), (587, 1), (523, 2),
            (466, 1), (587, 0.5), (523, 0.5), (466, 1), (440, 1), (392, 1), (349, 0.5), (330, 0.5), (294, 2),
            (349, 1), (440, 0.5), (523, 0.5), (698, 1), (659, 1), (587, 0.5), (523, 0.5), (440, 1), (392, 2),
            (466, 0.5), (440, 0.5), (392, 0.5), (349, 0.5), (330, 1), (440, 1), (294, 2), (0, 1)]
        music = try? AVAudioPlayer(data: DiscSounds.wav(tune.map { ($0.0, $0.1 * 0.19) }, volume: 0.1))
        music?.numberOfLoops = -1
    }
    func play(_ effect: Effect) { effects[effect]?.currentTime = 0; effects[effect]?.play() }
    /// The game's tune stays quiet if Spotify is already playing
    func startMusic() { if !AVAudioSession.sharedInstance().isOtherAudioPlaying { music?.play() } }
    func stopMusic() { music?.stop(); music?.currentTime = 0 }

    private static func wav(_ notes: [(Double, Double)], volume: Double) -> Data {
        let rate = 22050.0
        var samples: [UInt8] = []
        for (pitch, seconds) in notes {
            let count = Int(seconds * rate)
            for i in 0..<count {
                let fade = min(1.0, Double(count - i) / 300)
                let high = (Double(i) * pitch / rate).truncatingRemainder(dividingBy: 1) < 0.5
                let level: Double = pitch == 0 ? 0 : (high ? 1 : -1) * volume * fade
                samples.append(UInt8(128 + level * 127))
            }
        }
        func number(_ value: Int, _ bytes: Int) -> [UInt8] { (0..<bytes).map { UInt8((value >> ($0 * 8)) & 255) } }
        var file: [UInt8] = Array("RIFF".utf8)
        file += number(36 + samples.count, 4)
        file += Array("WAVEfmt ".utf8)
        file += number(16, 4) + number(1, 2) + number(1, 2)
        file += number(Int(rate), 4) + number(Int(rate), 4)
        file += number(1, 2) + number(8, 2)
        file += Array("data".utf8)
        file += number(samples.count, 4)
        file += samples
        return Data(file)
    }
}
