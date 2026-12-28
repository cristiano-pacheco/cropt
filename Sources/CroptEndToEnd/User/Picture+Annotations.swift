import CoreGraphics

@testable import CroptCore

extension Picture {
  /// What this picture looks like with `annotations` on it, from bottom to top, and then cropped to
  /// `crop`.
  ///
  /// CroptCore draws it, without a window, so a scenario proves that the pointer and the keyboard
  /// gave exactly these. How each one looks is tested in CroptCoreTests.
  func with(
    _ annotations: [any Annotation], croppedTo crop: CGRect? = nil
  ) async throws -> Picture {
    guard let image, let levels = await ImageLevels(of: image) else {
      throw Failure("macOS cannot draw the picture that is wanted")
    }
    var content = EditorContent(crop: crop ?? bounds)
    content.annotations = annotations
    let renderer = EditorRenderer(levels, pixelsPerPoint: 1)
    guard let result = renderer.flatImage(of: content).flatMap(Picture.init) else {
      throw Failure("macOS cannot draw the picture that is wanted")
    }
    return result
  }

  /// How many pixels at `rect` are the same as in `other`.
  func countOfSamePixels(as other: Picture, in rect: CGRect) -> Int {
    (Int(rect.minY)..<Int(rect.maxY)).reduce(0) { count, y in
      count + (Int(rect.minX)..<Int(rect.maxX)).count { self[$0, y] == other[$0, y] }
    }
  }
}

extension TextAnnotation {
  /// The text that a click at `point` starts: its first line has its middle there.
  init(_ text: String, clickedAt point: CGPoint) {
    let style = AnnotationStyle(
      color: AnnotationStyle().color, thickness: Self.ownSize ?? AnnotationStyle().thickness)
    let height = Self.lineHeight(of: Lettering.font(size: style.thickness))
    self.init(
      text: text, origin: CGPoint(x: point.x, y: (point.y - height / 2).rounded()), style: style)
  }
}
