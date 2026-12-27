import Foundation

/// Decides what exported files are called.
@MainActor
struct ExportNames {
  private let settings: AppSettings
  private let clock: any Timekeeping
  private let prompt: any NameAsking

  init(settings: AppSettings, clock: any Timekeeping, prompt: any NameAsking) {
    self.settings = settings
    self.clock = clock
    self.prompt = prompt
  }

  /// The name for a file with `info`: the one the user gave, or the pattern filled in.
  func fileName(for info: CaptureInfo) -> FileName {
    let pixelsPerPoint =
      info.pixelsPerPoint * settings.exportOptions.scale(for: info.pixelsPerPoint)
    let hasSuffix = settings[.addsRetinaSuffix] && pixelsPerPoint == 2
    return FileName(
      info.name
        ?? FileName.fill(
          settings[.fileNamePattern], date: info.takenAt, timeZone: clock.timeZone),
      suffix: hasSuffix ? "@2x" : "", fileExtension: settings[.imageFormat].fileExtension)
  }

  /// The name of a Capture taken now on a Retina display.
  var example: FileName {
    fileName(for: CaptureInfo(takenAt: clock.now, pixelsPerPoint: 2))
  }

  /// Asks the user for the name of a new Capture, if the user wants that. Returns `nil` for the
  /// usual name.
  func askForName(of info: CaptureInfo) async -> String? {
    guard settings[.asksForName] else { return nil }
    let suggestion = fileName(for: info).base
    guard let answer = await prompt.askForName(suggesting: suggestion), answer != suggestion else {
      return nil
    }
    let name = withoutImageExtension(answer.trimmingCharacters(in: .whitespacesAndNewlines))
    return name.isEmpty ? nil : name
  }

  /// `A.png` typed by the user means `A`: Cropt adds the extension of the format in Settings.
  private func withoutImageExtension(_ name: String) -> String {
    guard let dot = name.lastIndex(of: "."), dot != name.startIndex,
      ["png", "jpg", "jpeg"].contains(name[name.index(after: dot)...].lowercased())
    else { return name }
    return String(name[..<dot])
  }
}
