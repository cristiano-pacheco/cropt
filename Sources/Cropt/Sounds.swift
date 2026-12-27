import AppKit
import CroptCore

/// Plays sounds that come with macOS. Cropt brings none of its own.
@MainActor
final class Sounds: SoundPlaying {
  private let capture = NSSound(named: "Pop")

  func playCaptureSound() {
    // Starts again for Captures in quick succession.
    capture?.stop()
    capture?.play()
  }
}
