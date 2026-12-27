import Foundation

/// Decides what exported files are called.
@MainActor
struct ExportNames {
  let settings: AppSettings
  let clock: any Timekeeping
  let prompt: any NameAsking

  /// The name for a file with `info`: the one the user gave, or the pattern filled in.
  func fileName(for info: CaptureInfo) -> FileName {
    let hasSuffix =
      settings[.addsRetinaSuffix] && info.pixelsPerPoint == 2 && !settings[.scalesTo1x]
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
    guard settings[.asksForName],
      let answer = await prompt.askForName(suggesting: fileName(for: info).base)
    else { return nil }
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
