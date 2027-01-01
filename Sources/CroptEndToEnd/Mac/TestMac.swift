import AppKit
import CroptCore

@testable import CroptApp

/// Stands in for the parts of macOS that belong to the user: the screen, the clipboard, the folders
/// and so on. A scenario looks at them to see what Cropt did, and changes them to see how Cropt
/// takes it.
@MainActor
final class TestMac {
  let screen: TestScreen
  let clipboard = TestClipboard()
  let folder: TestSaveFolder
  /// Where Cropt keeps its temporary files.
  let temporaryFolder: URL
  let imageFiles: TestImageFiles
  let settings = TestSettings()
  let clock = TestClock()
  let questions: TestQuestions
  let names = TestNamePrompt()
  let hotKeys = TestHotKeys()
  let menuBar = TestMenuBar()
  let sounds = TestSounds()
  let loginItem = TestLoginItem()
  let drops: TestDrops
  let promises = TestPromises()
  let menus = TestMenus()

  /// Keeps every file inside `folder`, which has to exist.
  init(application: TestApplication, folder: URL, scale: CGFloat) throws {
    screen = try TestScreen(size: QuietMac.screenFrame.size, scale: scale)
    self.folder = try TestSaveFolder(
      folder.appending(component: "Saved"), application: application)
    imageFiles = try TestImageFiles(folder.appending(component: "Pictures"))
    temporaryFolder = folder.appending(component: "Temporary")
    try FileManager.default.createDirectory(at: temporaryFolder, withIntermediateDirectories: true)
    drops = TestDrops(application: application)
    questions = TestQuestions(application: application)
  }

  var systemAccess: SystemAccess {
    SystemAccess(
      screen: screen,
      windows: { [screen] in screen.windows },
      // CroptCore measures from the top left corner, and AppKit from the bottom left.
      pointer: {
        CGPoint(x: QuietMac.pointer.x, y: QuietMac.screenFrame.height - QuietMac.pointer.y)
      },
      pasteboard: clipboard.pasteboard,
      temporaryFiles: TemporaryFolder(in: temporaryFolder),
      saveFolders: folder,
      imageFiles: imageFiles,
      settings: settings,
      clock: clock,
      messages: questions,
      namePrompt: names,
      hotKeys: hotKeys,
      menuBar: menuBar,
      sounds: sounds,
      loginItem: loginItem,
      startAgain: { [weak self] in self?.freshStarts += 1 })
  }

  /// How often Cropt started again by itself. In a scenario it goes on instead.
  private(set) var freshStarts = 0

  /// The temporary files that exist now.
  var temporaryFiles: [URL] {
    get throws {
      let names = try FileManager.default.subpathsOfDirectory(
        atPath: temporaryFolder.path(percentEncoded: false))
      return names.map { temporaryFolder.appending(path: $0) }.filter { !$0.isFolder }
    }
  }
}

extension URL {
  /// Whether Cropt itself keeps the file out of backups. The folder it is in counts, but not that
  /// macOS skips the place where the scenarios run.
  var isExcludedFromBackup: Bool {
    get throws {
      try resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
    }
  }

  fileprivate var isFolder: Bool {
    var isFolder: ObjCBool = false
    _ = unsafe FileManager.default.fileExists(
      atPath: path(percentEncoded: false), isDirectory: &isFolder)
    return isFolder.boolValue
  }
}
