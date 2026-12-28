import CoreGraphics
import CroptCore
import Foundation
import Testing

/// Reads the pixels that the Editor's window would show and compares them with the Export.
@MainActor
@Suite("What the Editor shows and exports")
struct EditorRenderingTests {
  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()
  private let red = KnownImage.Pixel(red: 255, green: 0, blue: 0)

  private func edit(_ image: CGImage) async throws -> (cropt: InMemoryCropt, editor: Editor) {
    let cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: image]), temporaryFiles: disk, saveFolders: folders)
    let size = CGSize(width: image.width, height: image.height)
    await cropt.capture(
      CGRect(origin: .zero, size: size), on: Display(id: 1, size: size, scale: 1))
    return (cropt, try await cropt.editNewestThumbnail())
  }

  private func copy(_ made: (cropt: InMemoryCropt, editor: Editor)) async throws -> CGImage {
    await made.cropt.controller.perform(.copy, in: made.editor)
    return try KnownImage.decode(try #require(made.cropt.clipboard.png))
  }

  @Test("The Export is, pixel for pixel, what the Editor shows, with crop and Annotations")
  func sameAsShown() async throws {
    let made = try await edit(KnownImage.make(width: 100, height: 50, blue: 90))
    made.editor.change {
      $0.annotations = [
        StampAnnotation(bounds: CGRect(x: 40, y: 20, width: 20, height: 10)),
        MirrorAnnotation(bounds: CGRect(x: 30, y: 10, width: 25, height: 24)),
        StampAnnotation(
          bounds: CGRect(x: 0, y: 0, width: 33, height: 14),
          color: CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 0.5)),
      ]
    }
    made.editor.choose(.crop)
    #expect(made.editor.press(at: CGPoint(x: 25, y: 8), tolerance: 1))
    made.editor.drag(to: CGPoint(x: 80, y: 45))
    made.editor.release()
    made.editor.choose(.select)

    let shown = try KnownImage.rows(of: made.editor.windowImage())

    #expect(shown.count == 37)
    #expect(shown.first?.count == 55)
    #expect(try await KnownImage.rows(of: copy(made)) == shown)
    // Saving and dragging give the same image.
    await made.cropt.controller.perform(.save, in: made.editor)
    let dragged = try #require(made.cropt.controller.fileForDragging(from: made.editor))
    for data in [folders.files.values.first, disk.files[dragged]] {
      #expect(try KnownImage.rows(of: KnownImage.decode(try #require(data))) == shown)
    }
  }

  @Test("An image that was not edited leaves the Editor with every pixel exact")
  func unedited() async throws {
    let image = try KnownImage.make(width: 90, height: 201, blue: 33)
    let made = try await edit(image)
    #expect(try await KnownImage.rows(of: copy(made)) == KnownImage.rows(of: image))
  }

  @Test("Transparent parts stay transparent")
  func transparency() async throws {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let clear = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0)
    let made = try await edit(
      KnownImage.make(width: 8, height: 8, filledWith: clear, in: space))
    let image = try await copy(made)
    let bytes = try #require(image.dataProvider?.data as Data?)
    #expect(![CGImageAlphaInfo.none, .noneSkipLast, .noneSkipFirst].contains(image.alphaInfo))
    #expect(bytes.allSatisfy { $0 == 0 })
  }

  // MARK: Order and position

  @Test("Annotations are drawn in order, at the same place of the image after a crop")
  func orderAndPosition() async throws {
    let made = try await edit(KnownImage.make(width: 100, height: 50))
    made.editor.change {
      $0.annotations = [
        StampAnnotation(bounds: CGRect(x: 60, y: 25, width: 10, height: 10)),
        StampAnnotation(
          bounds: CGRect(x: 65, y: 25, width: 10, height: 10),
          color: CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)),
      ]
    }
    made.editor.chooseCropRatio(.square)

    let rows = try await KnownImage.rows(of: copy(made))

    // The crop starts at column 25.
    #expect(rows[25][34] == KnownImage.Pixel(red: 59, green: 25, blue: 0))
    #expect(rows[25][35] == red)
    #expect(rows[25][40] == KnownImage.Pixel(red: 0, green: 255, blue: 0))
    #expect(rows[24][35] == KnownImage.Pixel(red: 60, green: 24, blue: 0))
  }

  @Test("The topmost Annotation is the one found under the pointer")
  func hitTesting() async throws {
    let made = try await edit(KnownImage.make(width: 100, height: 50))
    let below = StampAnnotation(bounds: CGRect(x: 10, y: 10, width: 20, height: 20))
    let above = StampAnnotation(bounds: CGRect(x: 20, y: 10, width: 20, height: 20))
    made.editor.change { $0.annotations = [below, above] }
    let content = made.editor.content

    #expect(content.annotation(at: CGPoint(x: 25, y: 15), tolerance: 0)?.id == above.id)
    #expect(content.annotation(at: CGPoint(x: 15, y: 15), tolerance: 0)?.id == below.id)
    #expect(content.annotation(at: CGPoint(x: 42, y: 15), tolerance: 0) == nil)
    #expect(content.annotation(at: CGPoint(x: 42, y: 15), tolerance: 3)?.id == above.id)
  }

  @Test("Annotations can be undone and redone, and count as changes")
  func undoAnnotation() async throws {
    let made = try await edit(KnownImage.make(width: 20, height: 20))
    made.editor.change {
      $0.annotations.append(StampAnnotation(bounds: CGRect(x: 0, y: 0, width: 5, height: 5)))
    }
    #expect(made.editor.canUndo)
    #expect(try await KnownImage.rows(of: copy(made))[0][0] == red)

    made.editor.undo()
    #expect(made.editor.content.annotations.isEmpty)
    #expect(try await KnownImage.rows(of: copy(made))[0][0].red == 0)

    made.editor.redo()
    #expect(try await KnownImage.rows(of: copy(made))[0][0] == red)
  }

  // MARK: What an Annotation can see

  @Test("An Annotation can read what is beneath it, with the Annotations below but not above")
  func readsBeneath() async throws {
    let made = try await edit(KnownImage.make(width: 100, height: 50))
    made.editor.change {
      $0.annotations = [
        StampAnnotation(bounds: CGRect(x: 10, y: 10, width: 10, height: 2)),
        MirrorAnnotation(bounds: CGRect(x: 10, y: 10, width: 10, height: 20)),
        StampAnnotation(
          bounds: CGRect(x: 10, y: 14, width: 10, height: 2),
          color: CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)),
      ]
    }

    let rows = try await KnownImage.rows(of: copy(made))

    #expect(rows[29][12] == red, "The first row of the stamp is mirrored to the last one")
    #expect(rows[10][12] == KnownImage.Pixel(red: 12, green: 29, blue: 0))
    #expect(rows[14][12] == KnownImage.Pixel(red: 0, green: 255, blue: 0))
    #expect(rows[25][12] == KnownImage.Pixel(red: 12, green: 14, blue: 0), "Not green")
  }

  @Test("What is beneath stays exact when zoomed or when only a part is on screen")
  func readsBeneathWhenZoomed() async throws {
    let made = try await edit(KnownImage.make(width: 100, height: 50))
    made.editor.change {
      $0.annotations = [
        MirrorAnnotation(bounds: CGRect(x: 10, y: 10, width: 60, height: 30)),
        MirrorAnnotation(bounds: CGRect(x: 40, y: 5, width: 50, height: 40)),
      ]
    }
    let export = try await KnownImage.rows(of: copy(made))

    let part = CGRect(x: 45, y: 20, width: 20, height: 10)
    let zoomed = try KnownImage.rows(of: made.editor.windowImage(zoom: 3, part: part))

    for row in 0..<30 {
      for column in 0..<60 {
        let expected = export[20 + row / 3][45 + column / 3]
        try #require(zoomed[row][column] == expected, "at \(column), \(row)")
      }
    }
  }

  @Test("Many Annotations that read what is beneath them do not slow each other down more and more")
  func stackedReaders() async throws {
    let made = try await edit(KnownImage.make(width: 40, height: 40))
    let box = CGRect(x: 0, y: 0, width: 40, height: 40)
    // If each one drew everything beneath it again, this would take 2 to the power of 40 drawings.
    made.editor.change { content in
      content.annotations = (0..<40).map { _ in MirrorAnnotation(bounds: box) }
    }
    let rows = try await KnownImage.rows(of: copy(made))
    #expect(rows[3][5] == KnownImage.Pixel(red: 5, green: 3, blue: 0))
  }

  @Test("An Annotation can see all the others, so two Spotlights keep both areas clear")
  func seesTheOthers() async throws {
    let made = try await edit(KnownImage.make(width: 100, height: 50))
    made.editor.change {
      $0.annotations = [
        WindowAnnotation(opening: CGRect(x: 10, y: 10, width: 10, height: 10)),
        StampAnnotation(bounds: CGRect(x: 90, y: 0, width: 5, height: 5)),
        WindowAnnotation(opening: CGRect(x: 50, y: 10, width: 10, height: 10)),
      ]
    }

    let rows = try await KnownImage.rows(of: copy(made))

    #expect(rows[15][15] == KnownImage.Pixel(red: 15, green: 15, blue: 0))
    #expect(rows[15][55] == KnownImage.Pixel(red: 55, green: 15, blue: 0))
    #expect(rows[15][30] == KnownImage.Pixel(red: 0, green: 0, blue: 0))
    #expect(rows[2][92] == red)
  }

  // MARK: Zoom

  @Test(
    "Zoomed out, a tall image shows the right colours at the right height", arguments: [0.4, 0.05])
  func zoomedOut(zoom: CGFloat) async throws {
    // Four bands of 500 rows. The odd height makes the halves used for drawing uneven.
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    let made = try await edit(
      KnownImage.make(width: 60, height: 2001, filledWith: white, in: space))
    let colors: [CGFloat] = [0.2, 0.4, 0.6, 0.8]
    made.editor.change { content in
      content.annotations = colors.enumerated().map { index, gray in
        StampAnnotation(
          bounds: CGRect(x: 0, y: index * 500, width: 60, height: 501),
          color: CGColor(srgbRed: gray, green: gray, blue: gray, alpha: 1))
      }
    }
    let export = try await copy(made)
    let flat = try await edit(export).editor  // The same picture, now without Annotations.

    let rows = try KnownImage.rows(
      of: flat.windowImage(zoom: zoom, part: CGRect(x: 0, y: 0, width: 60, height: 2000)))

    for (index, gray) in colors.enumerated() {
      let middle = Int((CGFloat(index) * 500 + 250) * zoom)
      let value = Int(rows[middle][1].green)
      #expect(abs(value - Int(gray * 255)) <= 2)
    }
  }

  @Test("The opening zoom shows a normal image whole and a tall image at a readable width")
  func openingZoom() {
    let window = CGSize(width: 1000, height: 800)
    func zoom(_ width: CGFloat, _ height: CGFloat) -> CGFloat {
      EditorZoom.opening(CGSize(width: width, height: height), in: window)
    }
    #expect(zoom(600, 300) == 1, "An image that covers half of the canvas is not enlarged")
    #expect(zoom(2000, 1000) == 0.5)
    #expect(zoom(2000, 60_000) == 0.5, "The width fits, and the user scrolls down")
    #expect(zoom(800, 60_000) == 1)
    #expect(EditorZoom.fitting(CGSize(width: 1000, height: 64_000), in: window) == 0.0125)
  }

  @Test("A small image opens enlarged in whole steps, and Fit does the same")
  func smallImage() {
    // The smallest window on a Retina display, without its bars.
    let canvas = CGSize(width: 1880, height: 792)
    func zoom(_ width: CGFloat, _ height: CGFloat) -> CGFloat {
      let image = CGSize(width: width, height: height)
      let opening = EditorZoom.opening(image, in: canvas, margin: 64)
      #expect(EditorZoom.fitting(image, in: canvas, margin: 64) == opening)
      return opening
    }
    #expect(zoom(360, 160) == 3, "It covers more than half of the height")
    #expect(zoom(1, 1) == 4)
    #expect(zoom(40, 24) == 4)
    #expect(zoom(600, 270) == 2)
    #expect(zoom(900, 300) == 1, "Twice as large would leave too little around it")
    #expect(zoom(20, 660) == 1, "A thin image that fits is not cut")
    #expect(zoom(3504, 700) == 0.5, "A large one leaves its margin free")
  }

  @Test("Zoom goes up and down in steps, and stops at its limits")
  func zoomSteps() {
    #expect(EditorZoom.step(above: 1) == 1.5)
    #expect(EditorZoom.step(below: 1) == 0.75)
    #expect(EditorZoom.step(above: 0.6) == 0.75)
    #expect(EditorZoom.limited(100, smallest: 0.5) == 8)
    #expect(EditorZoom.limited(0.01, smallest: 0.5) == 0.1)
    #expect(EditorZoom.limited(0.01, smallest: 0.0125) == 0.0125, "A tall image can be seen whole")
  }

  /// A Scrolling Capture gets almost this tall.
  @Test("A very tall image can be marked, cropped and exported", .timeLimit(.minutes(1)))
  func tallImage() async throws {
    let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let screen = InMemoryScreen(images: [
      1: try KnownImage.make(width: 1000, height: 64_000, filledWith: white, in: space)
    ])
    let folders = InMemorySaveFolders()
    let cropt = InMemoryCropt(screen: screen, saveFolders: folders)
    let editor = try await cropt.edit(width: 1000, height: 64_000)
    for (index, key) in ["a", "r", "h", "p", "s", "b"].enumerated() {
      editor.chooseTool(withKey: key)
      let y = CGFloat(index) * 10_000 + 1000
      editor.drag(from: CGPoint(x: 100, y: y), to: CGPoint(x: 900, y: y + 2000))
    }
    // Redactions on each other are the slowest: each one looks at every pixel beneath it.
    editor.drag(from: CGPoint(x: 50, y: 40_000), to: CGPoint(x: 950, y: 48_000))
    editor.duplicateSelection()
    #expect(editor.content.annotations.count == 8)
    editor.choose(.crop)
    editor.drag(from: CGPoint(x: 100, y: 500), to: CGPoint(x: 900, y: 63_500))
    editor.applyCrop()
    await cropt.controller.editor(editor, hasFocus: false)
    #expect(cropt.quickAccess.thumbnails.first?.preview != nil)
    await cropt.controller.perform(.copy, in: editor)
    cropt.controller.settings[.imageFormat] = .jpg
    await cropt.controller.perform(.save, in: editor)
    let files = [try #require(cropt.clipboard.png), try #require(folders.files.values.first)]
    for file in files {
      let image = try KnownImage.decode(file)
      #expect((image.width, image.height) == (800, 63_000))
    }
  }
}
