import CoreGraphics
import Foundation
import Observation

/// Something the user can do with the whole Board.
public enum BoardAction: Equatable, Sendable {
  /// Let the user choose image files, and put them on the Board.
  case add
  /// Put all of the Board on the clipboard, as one image.
  case copy
  /// Write all of the Board to a new file in the user's folder, as one image.
  case save
}

/// The Board: several images that the user arranges into one Export.
///
/// The window shows `scene`. `AppController` handles what comes in and what leaves. It is only in
/// memory, and lives as long as Cropt does, also while its window is closed.
@MainActor
@Observable
public final class Board {
  /// Everything on the Board as it is now.
  public internal(set) var content = BoardContent()
  /// How many images are being read.
  public internal(set) var arrivingImages = 0
  /// The copy or save that is running, or `nil`.
  public internal(set) var runningAction: BoardAction?
  /// The copy or save that just worked, for a moment.
  public internal(set) var confirmed: BoardAction?

  /// What was exported, or was about to be, and the ID of its flat image.
  @ObservationIgnored private var versions: [(scene: BoardScene, id: Export.ID)] = []
  /// The same for every Export of the Board, so it counts as one thing.
  let captureID = CaptureInfo.ID()

  init() {}

  /// What the Board looks like, for the window. The Export uses the same.
  public var scene: BoardScene { BoardScene(content) }

  /// Tells the flat image of what is here now from others, or `nil` when nobody started to export
  /// it. It compares the scenes, so no change has to report itself, and undoing one counts too.
  var imageID: Export.ID? {
    let scene = scene
    return versions.first { $0.scene == scene }?.id
  }

  /// What the Board shows now, ready to be exported even if the user goes on.
  func makeSnapshot(at time: Date) -> BoardSnapshot {
    let scene = scene
    let id = imageID ?? Export.ID()
    if imageID == nil { versions.append((scene, id)) }
    return BoardSnapshot(
      renderer: BoardRenderer(scene: scene),
      info: CaptureInfo(id: captureID, takenAt: time, pixelsPerPoint: scene.pixelsPerPoint),
      imageID: id)
  }
}

/// What Cropt needs to show the Board.
@MainActor
public protocol BoardPresenting: AnyObject {
  /// Opens the window for `board` in front of every app and with the keyboard, or brings it there
  /// when it is open.
  func show(_ board: Board)
  /// Brings the window forward if it is open. One the user minimised stays in the Dock.
  func bringForwardIfOpen()
}
