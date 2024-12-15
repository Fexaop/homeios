import AVFoundation
import Foundation

/// Plays a looping silent sound so iOS keeps Lanyard (and the Go engine inside
/// it) running in the background while sharing. It mixes with other audio, so
/// music keeps playing. A call, Siri or an alarm can interrupt it; the next
/// tick, the interruption's end, or a media-services reset starts it again.
///
/// This is fine for an app you build and install yourself; App Store review
/// would reject it.
final class KeepAlive {
    private var player: AVAudioPlayer?
    private var observers: [NSObjectProtocol] = []
    private var active = false

    var isPlaying: Bool { player?.isPlaying == true }

    func start() {
        active = true
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            return
        }
        if player == nil {
            player = try? AVAudioPlayer(data: Self.silentWav(seconds: 1))
            player?.numberOfLoops = -1
            player?.volume = 0
        }
        if player?.isPlaying != true {
            _ = player?.play()
        }
        addObserversIfNeeded()
    }

    func stop() {
        active = false
        player?.stop()
        player = nil
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func addObserversIfNeeded() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: session, queue: .main
        ) { [weak self] note in
            guard let self = self, self.active else { return }
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .ended {
                self.start()
            }
        })
        let reset: (Notification) -> Void = { [weak self] _ in
            guard let self = self, self.active else { return }
            self.player = nil
            self.start()
        }
        observers.append(center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main, using: reset
        ))
        observers.append(center.addObserver(
            forName: AVAudioSession.mediaServicesWereLostNotification, object: nil, queue: .main, using: reset
        ))
    }

    /// An 8 kHz mono 8-bit PCM WAV of silence (128 is zero for unsigned 8-bit).
    private static func silentWav(seconds: Int) -> Data {
        let rate: UInt32 = 8000
        let samples = UInt32(seconds) * rate
        var data = Data()
        func append32(_ value: UInt32) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        func append16(_ value: UInt16) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append32(36 + samples)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append32(16)        // fmt chunk size
        append16(1)         // PCM
        append16(1)         // mono
        append32(rate)      // sample rate
        append32(rate)      // byte rate (8-bit mono)
        append16(1)         // block align
        append16(8)         // bits per sample
        data.append(contentsOf: Array("data".utf8))
        append32(samples)
        data.append(Data(repeating: 128, count: Int(samples)))
        return data
    }
}
