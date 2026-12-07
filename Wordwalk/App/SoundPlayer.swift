import AVFoundation
import os

/// The four UI sounds (SPEC §14), made by `scripts/make_sounds.py` and bundled.
enum UISound: String, CaseIterable {
    case correct
    case wrong
    case unit
    case chest
}

/// Plays UI sounds at the volume from Settings. Players are made on first use (the files are tiny).
@MainActor
final class SoundPlayer {
    private var players: [UISound: AVAudioPlayer] = [:]
    private let logger = Logger(subsystem: "app.wordwalk", category: "sound")

    func play(_ sound: UISound, volume: Double) {
        guard let player = player(for: sound) else { return }
        player.volume = Float(min(max(volume, 0), 1))
        player.currentTime = 0
        player.play()
    }

    private func player(for sound: UISound) -> AVAudioPlayer? {
        if let player = players[sound] { return player }
        guard let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "wav") else {
            logger.error("Missing sound \(sound.rawValue, privacy: .public)")
            return nil
        }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.prepareToPlay()
            players[sound] = player
            return player
        } catch {
            logger.error(
                "Sound \(sound.rawValue, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}
