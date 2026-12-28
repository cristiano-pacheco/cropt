import CoreGraphics
import CroptCore
import Observation

/// What the toolbar shows about the canvas.
@MainActor
@Observable
final class EditorViewState {
  /// How many screen pixels each image pixel gets.
  var zoom: CGFloat = 1
  /// Whether the zoom follows the size of the window and of the crop.
  var isFitted = true
  var isFullScreen = false
  /// Whether some of the typing was undone and can come back.
  var canRedoTyping = false

  /// Whether `EditorCanvas.redo` would do something.
  func canRedo(in editor: Editor) -> Bool { canRedoTyping || editor.canRedo }
}

/// A change of zoom the user can ask for.
enum ZoomChange {
  case larger
  case smaller
  case fit
  case exactly(CGFloat)
}
