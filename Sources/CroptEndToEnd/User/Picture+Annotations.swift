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

extension User {
  /// How a new Annotation of `kind` looks on `picture`, at `step` and otherwise unchanged.
  func style(
    of kind: any Annotation.Type, on picture: Picture, step: MarkStep = .medium
  ) -> AnnotationStyle {
    NewAnnotationStyles(
      color: .red, step: step, hasOutline: true,
      scale: MarkScale(imageSize: picture.bounds.size, pixelsPerPoint: mac.screen.scale))[kind]
  }

  /// The text that a click at `point` starts: its first line has its middle there.
  func text(_ text: String, clickedAt point: CGPoint, on picture: Picture) -> TextAnnotation {
    let style = style(of: TextAnnotation.self, on: picture)
    let height = TextAnnotation.lineHeight(of: Lettering.font(size: style.thickness))
    return TextAnnotation(
      text: text, origin: CGPoint(x: point.x, y: (point.y - height / 2).rounded()), style: style)
  }
}
