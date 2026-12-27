import CroptCore

/// Stands in for the speakers.
@MainActor
final class InMemorySounds: SoundPlaying {
  private(set) var timesPlayed = 0

  func playCaptureSound() {
    timesPlayed += 1
  }
}
