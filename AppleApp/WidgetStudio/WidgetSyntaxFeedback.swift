import AVFoundation
import UIKit

/// Centralized, preference-aware editor feedback.
///
/// Haptics use UIKit generators. Short audio cues are synthesized locally and
/// played through the ambient audio session, respecting the device's silent
/// switch and current system volume. No private system sound identifiers or
/// bundled audio assets are required.
@MainActor
enum WidgetSyntaxFeedback {
    private static let soundsKey = "widgetsyntax.feedback.sounds"
    private static let hapticsKey = "widgetsyntax.feedback.haptics"
    private static var audioPlayer: AVAudioPlayer?

    static var soundsEnabled: Bool {
        UserDefaults.standard.object(forKey: soundsKey) as? Bool ?? true
    }

    static var hapticsEnabled: Bool {
        UserDefaults.standard.object(forKey: hapticsKey) as? Bool ?? true
    }

    static func selection() {
        guard hapticsEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func lightImpact() {
        if hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        playCue(frequency: 740, volume: 0.10)
    }

    static func success() {
        if hapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        playCue(frequency: 880, volume: 0.18)
    }

    static func warning() {
        if hapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        playCue(frequency: 660, volume: 0.18)
    }

    static func destructive() {
        if hapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        playCue(frequency: 440, volume: 0.18)
    }

    private static func playCue(frequency: Double, volume: Float) {
        guard soundsEnabled else { return }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [])
            try session.setActive(true)

            let player = try AVAudioPlayer(data: makeWaveform(frequency: frequency))
            player.volume = volume
            player.prepareToPlay()
            audioPlayer = player
            player.play()
        } catch {
            // Audio feedback is non-critical; the visual and haptic feedback
            // remain available if audio playback is unavailable.
        }
    }

    private static func makeWaveform(frequency: Double) -> Data {
        let sampleRate = 44_100
        let duration = 0.075
        let sampleCount = Int(Double(sampleRate) * duration)
        var samples = Data()
        samples.reserveCapacity(sampleCount * MemoryLayout<Int16>.size)

        for index in 0..<sampleCount {
            let time = Double(index) / Double(sampleRate)
            let attack = min(time / 0.006, 1)
            let release = min((duration - time) / 0.018, 1)
            let envelope = max(0, min(attack, release))
            let wave = sin(2 * Double.pi * frequency * time) * envelope * 0.22
            let sample = Int16(wave * Double(Int16.max))
            let bits = UInt16(bitPattern: sample)
            samples.append(UInt8(bits & 0x00FF))
            samples.append(UInt8((bits >> 8) & 0x00FF))
        }

        var data = Data()
        data.append(contentsOf: Array("RIFF".utf8))
        appendLittleEndian(UInt32(36 + samples.count), to: &data)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        appendLittleEndian(UInt32(16), to: &data)
        appendLittleEndian(UInt16(1), to: &data)
        appendLittleEndian(UInt16(1), to: &data)
        appendLittleEndian(UInt32(sampleRate), to: &data)
        appendLittleEndian(UInt32(sampleRate * 2), to: &data)
        appendLittleEndian(UInt16(2), to: &data)
        appendLittleEndian(UInt16(16), to: &data)
        data.append(contentsOf: Array("data".utf8))
        appendLittleEndian(UInt32(samples.count), to: &data)
        data.append(samples)
        return data
    }

    private static func appendLittleEndian<T: FixedWidthInteger>(
        _ value: T,
        to data: inout Data
    ) {
        var littleEndian = value.littleEndian
        withUnsafeBytes(of: &littleEndian) { data.append(contentsOf: $0) }
    }
}
