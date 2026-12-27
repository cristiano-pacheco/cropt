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
  let settings = TestSettings()
  let clock = TestClock()
  let questions: TestQuestions
  let names = TestNamePrompt()
  let hotKeys = TestHotKeys()
  let menuBar = TestMenuBar()
  let sounds = TestSounds()
  let loginItem = TestLoginItem()
  let drops: TestDrops
  let menus = TestMenus()

  /// Keeps every file inside `folder`, which has to exist.
  init(application: TestApplication, folder: URL, scale: CGFloat) throws {
    screen = try TestScreen(size: QuietMac.screenFrame.size, scale: scale)
    self.folder = try TestSaveFolder(folder.appending(component: "Saved"))
    temporaryFolder = folder.appending(component: "Temporary")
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
      settings: settings,
      clock: clock,
      messages: questions,
      namePrompt: names,
      hotKeys: hotKeys,
      menuBar: menuBar,
      sounds: sounds,
      loginItem: loginItem)
  }

  /// The temporary files that exist now.
  var temporaryFiles: [URL] {
    let all = FileManager.default.enumerator(
      at: temporaryFolder, includingPropertiesForKeys: [.isRegularFileKey])
    return (all?.allObjects as? [URL] ?? []).filter {
      (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
    }
  }
}
