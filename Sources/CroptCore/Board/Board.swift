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
  public internal(set) var content = BoardContent() {
    didSet { imageID = Export.ID() }
  }
  /// What part of it the window shows. It has no part in the Export.
  public internal(set) var viewport = BoardViewport()
  /// How many images are being read.
  public internal(set) var arrivingImages = 0
  /// The copy or save that is running, or `nil`.
  public internal(set) var runningAction: BoardAction?
  /// The copy or save that just worked, for a moment.
  public internal(set) var confirmed: BoardAction?

  /// Tells the flat image of what is here now from earlier ones.
  private(set) var imageID = Export.ID()
  /// The same for every Export of the Board, so it counts as one thing.
  let captureID = CaptureInfo.ID()

  init() {}

  /// What the Board looks like, for the window. The Export uses the same.
  public var scene: BoardScene { BoardScene(content) }
}

/// What Cropt needs to show the Board.
@MainActor
public protocol BoardPresenting: AnyObject {
  /// Whether the user has not closed the window. One that is minimised or covered is open.
  var isOpen: Bool { get }
  /// Opens the window for `board` in front of every app and with the keyboard, or brings it there
  /// when it is open.
  func show(_ board: Board)
  /// Brings the window forward if it is open. One the user minimised stays in the Dock.
  func bringForwardIfOpen()
}
