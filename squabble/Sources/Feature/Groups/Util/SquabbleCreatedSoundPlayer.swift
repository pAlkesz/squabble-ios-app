import AVFoundation

nonisolated protocol SquabbleCreatedSoundPlaying: Sendable {
    /// Loads the clip so the first `play` starts on time. Safe to call more than once.
    func prepare() async
    func play() async
}

/// The five-second sting when a squabble is created (it fades out on its own). Ambient, like the launch sounds: it
/// mixes with whatever is playing and stays quiet when the ringer switch is off. A singleton
/// so the clip keeps playing after the create sheet goes away.
actor SquabbleCreatedSoundPlayer: SquabbleCreatedSoundPlaying {
    private var player: AVAudioPlayer?

    init() {}

    func prepare() {
        guard player == nil else { return }
        guard let url = Bundle.main.url(forResource: "squabble-created", withExtension: "caf") else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.prepareToPlay()
            self.player = player
        } catch {
            AppLog.error(error, "Squabble created sound")
        }
    }

    func play() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, options: .mixWithOthers)
            try session.setActive(true)
        } catch {
            AppLog.error(error, "Squabble created sound: audio session")
        }
        prepare()
        guard let player else { return }
        player.currentTime = 0
        player.play()
    }
}
