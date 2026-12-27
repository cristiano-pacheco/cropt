import CoreGraphics
import CroptCore
import Foundation
import Testing

/// Hides things as the user does and reads the pixels of what leaves Cropt.
@MainActor
@Suite("Redaction")
struct RedactionTests {
  nonisolated static let methods: [AnnotationChoice.Option] = [.pixelate, .blur]

  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()
  private let box = CGRect(x: 30, y: 20, width: 60, height: 40)
  /// The two colours of the secret. No mix of them is near either.
  private let magenta = KnownImage.Pixel(red: 255, green: 0, blue: 255)
  private let green = KnownImage.Pixel(red: 0, green: 255, blue: 0)

  /// An image of 120 x 80 pixels that alternates between both colours at every pixel.
  private func secret() throws -> CGImage {
    var bytes = Data()
    for row in 0..<80 {
      for column in 0..<120 {
        bytes.append(
          contentsOf: (row + column).isMultiple(of: 2) ? [255, 0, 255, 255] : [0, 255, 0, 255])
      }
    }
    return try KnownImage.make(width: 120, height: 80, bytes: NSData(data: bytes))
  }

  private func open(
    _ image: CGImage, scale: CGFloat = 1, settings: InMemorySettings? = nil
  ) async throws -> (cropt: InMemoryCropt, editor: Editor) {
    let cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: image]), temporaryFiles: disk, saveFolders: folders,
      settings: settings)
    let size = CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
    await cropt.capture(
      CGRect(origin: .zero, size: size), on: Display(id: 1, size: size, scale: scale))
    return (cropt, try await cropt.editNewestThumbnail())
  }

  private func hide(_ box: CGRect, in editor: Editor, by method: AnnotationChoice.Option) {
    #expect(editor.chooseTool(withKey: "b"))
    editor.restyle { $0[.method] = method }
    editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))
  }

  private func copy(_ made: (cropt: InMemoryCropt, editor: Editor)) async throws -> CGImage {
    await made.cropt.controller.perform(.copy, in: made.editor)
    return try KnownImage.decode(try #require(made.cropt.clipboard.png))
  }

  private func distance(_ one: KnownImage.Pixel, _ other: KnownImage.Pixel) -> Int {
    max(
      abs(Int(one.red) - Int(other.red)), abs(Int(one.green) - Int(other.green)),
      abs(Int(one.blue) - Int(other.blue)))
  }

  /// Checks that nothing like a pixel of the secret is left in `box`, edges included.
  private func expectHidden(
    _ box: CGRect, in rows: [[KnownImage.Pixel]], tolerance: Int = 50, _ comment: Comment? = nil
  ) throws {
    for row in Int(box.minY)..<Int(box.maxY) {
      for column in Int(box.minX)..<Int(box.maxX) {
        let pixel = rows[row][column]
        try #require(distance(pixel, magenta) > tolerance, comment)
        try #require(distance(pixel, green) > tolerance, comment)
      }
    }
  }

  @Test(
    "Hides every pixel of its area, edges included, and changes none around it", arguments: methods)
  func hidesTheWholeArea(method: AnnotationChoice.Option) async throws {
    let made = try await open(secret())
    // The pointer is rarely on a whole pixel.
    hide(CGRect(x: 30.4, y: 19.6, width: 59.8, height: 40.2), in: made.editor, by: method)

    let rows = try await KnownImage.rows(of: copy(made))

    try expectHidden(box, in: rows)
    let original = try KnownImage.rows(of: secret())
    for row in 0..<80 {
      for column in 0..<120 where !box.contains(CGPoint(x: column, y: row)) {
        try #require(rows[row][column] == original[row][column])
      }
    }
  }

  // MARK: How much it hides

  @Test("Hides on a transparent image too, without a trace of its shape", arguments: methods)
  func transparency(method: AnnotationChoice.Option) async throws {
    // Black letters on nothing are the same as a mask.
    let alphas = (0..<80).map { row in
      (0..<120).map { column in UInt8((row / 3 + column / 3).isMultiple(of: 2) ? 255 : 0) }
    }
    let made = try await open(KnownImage.make(alphas: alphas))
    hide(box, in: made.editor, by: method)

    let result = try await KnownImage.alphas(of: copy(made))

    #expect(result[20..<60].allSatisfy { $0[30..<90].allSatisfy { $0 == 255 } })
    #expect(result[19] == alphas[19])
    #expect(result[60] == alphas[60])
  }

  @Test("A tiny area is hidden as well as a large one", arguments: methods)
  func tiny(method: AnnotationChoice.Option) async throws {
    let made = try await open(secret())
    for column in stride(from: 10, to: 110, by: 10) {
      hide(CGRect(x: column, y: 30, width: 3, height: 3), in: made.editor, by: method)
    }
    #expect(made.editor.content.annotations.count == 10)
    let rows = try await KnownImage.rows(of: copy(made))
    for column in stride(from: 10, to: 110, by: 10) {
      try expectHidden(CGRect(x: column, y: 30, width: 3, height: 3), in: rows)
    }
  }

  /// The narrowest tile of a mosaic: a run of equal pixels in one row, away from the box's edges.
  private func tileWidth(in rows: [[KnownImage.Pixel]], of box: CGRect) -> Int {
    let row = Array(rows[Int(box.midY)][Int(box.minX)..<Int(box.maxX)])
    let ends = row.indices.dropFirst().filter { row[$0] != row[$0 - 1] }
    return zip(ends.dropFirst(), ends).map { $0 - $1 }.min() ?? row.count
  }

  @Test("It is as coarse on a Retina display, where everything has twice the pixels")
  func pixelScale() async throws {
    var widths: [Int] = []
    for scale in [1, 2] as [CGFloat] {
      let made = try await open(secret(), scale: scale)
      hide(CGRect(x: 3, y: 3, width: 112, height: 60), in: made.editor, by: .pixelate)
      try await widths.append(
        tileWidth(
          in: KnownImage.rows(of: copy(made)), of: CGRect(x: 3, y: 3, width: 112, height: 60)))
    }
    #expect(widths == [8, 16])
  }

  @Test("The user can make it stronger, but no style makes it weaker than the least")
  func strength() async throws {
    let made = try await open(secret())
    hide(box, in: made.editor, by: .pixelate)
    let least = try await tileWidth(in: KnownImage.rows(of: copy(made)), of: box)

    made.editor.restyle { $0[.strength] = .stronger }
    #expect(try await tileWidth(in: KnownImage.rows(of: copy(made)), of: box) == 2 * least)

    // A size kept from another kind, or an option that is not one of its own.
    made.editor.restyle {
      $0.thickness = 0.01
      $0[.strength] = .outlined
    }
    #expect(try await tileWidth(in: KnownImage.rows(of: copy(made)), of: box) == least)
  }

  @Test("The starting style and tool from Settings make it no weaker", arguments: [0.01, 24])
  func startingStyle(thickness: CGFloat) async throws {
    let usual = try await open(secret())
    hide(box, in: usual.editor, by: .pixelate)
    let least = try await tileWidth(in: KnownImage.rows(of: copy(usual)), of: box)

    let store = InMemorySettings()
    let settings = InMemoryCropt(settings: store).controller.settings
    settings.editorStartingTool = try #require(EditorTool.all.first { $0.key == "b" })
    settings[.editorThickness] = thickness
    settings[.editorColor] = .black
    let made = try await open(secret(), settings: store)
    #expect(made.editor.tool.key == "b")
    // The first drag, without touching the toolbar.
    made.editor.drag(from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY))

    let rows = try await KnownImage.rows(of: copy(made))
    try expectHidden(box, in: rows)
    #expect(tileWidth(in: rows, of: box) == least)
  }

  @Test("The tool recommends a filled rectangle for passwords")
  func advice() async throws {
    let made = try await open(secret())
    made.editor.chooseTool(withKey: "b")
    let advice = try #require(made.editor.styleControls.advice)
    #expect(advice.contains("passwords"))
    #expect(advice.contains("filled rectangle"))
    made.editor.chooseTool(withKey: "r")
    #expect(made.editor.styleControls.advice == nil)
  }

  // MARK: Other Annotations

  @Test(
    "Annotations below are hidden, and those above cover it without uncovering", arguments: methods)
  func order(method: AnnotationChoice.Option) async throws {
    let made = try await open(secret())
    let editor = made.editor
    // A thin blue line below, and one above.
    let blue = CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
    let line = CGRect(x: 0, y: 30, width: 120, height: 2)
    editor.change { $0.annotations.append(StampAnnotation(bounds: line, color: blue)) }
    hide(box, in: editor, by: method)
    editor.change {
      $0.annotations.append(StampAnnotation(bounds: line.offsetBy(dx: 0, dy: 10), color: blue))
    }

    let rows = try await KnownImage.rows(of: copy(made))

    let pure = KnownImage.Pixel(red: 0, green: 0, blue: 255)
    #expect(rows[30][10] == pure)
    for column in 30..<90 {
      #expect(distance(rows[30][column], pure) > 40)
      #expect(rows[40][column] == pure)
    }
  }

  @Test(
    "What reads or lights the image from above gets only what the Redaction shows",
    arguments: methods)
  func readersAbove(method: AnnotationChoice.Option) async throws {
    let made = try await open(secret())
    hide(box, in: made.editor, by: method)
    made.editor.change {
      $0.annotations += [
        WindowAnnotation(opening: CGRect(x: 40, y: 25, width: 30, height: 20)),
        MirrorAnnotation(bounds: CGRect(x: 35, y: 22, width: 40, height: 30)),
      ]
    }
    // A second Redaction on top reads the first one.
    hide(CGRect(x: 60, y: 30, width: 20, height: 20), in: made.editor, by: method)

    try await expectHidden(box, in: KnownImage.rows(of: copy(made)))
  }

  @Test("Every other tool, used on top, uncovers nothing", arguments: methods)
  func toolsAbove(method: AnnotationChoice.Option) async throws {
    let made = try await open(secret())
    let editor = made.editor
    hide(box, in: editor, by: method)
    for tool in EditorTool.all where tool != .select && tool != .crop {
      editor.choose(tool)
      editor.restyle { $0.color = .black }
      editor.drag(from: CGPoint(x: 40, y: 30), to: CGPoint(x: 80, y: 50))
      let rows = try await KnownImage.rows(of: copy(made))
      for row in 20..<60 {
        for column in 30..<90 {
          // Dark colours are what the tool drew. The secret has none.
          let pixel = rows[row][column]
          try #require(
            distance(pixel, magenta) > 50 && distance(pixel, green) > 50, "\(tool.title)")
        }
      }
      editor.isTyping = false
      while editor.content.annotations.count > 1 { editor.undo() }
      #expect(editor.content.annotations.count == 1)
    }
  }

  // MARK: Randomness

  @Test("It looks the same in the window and in every Export, until it changes", arguments: methods)
  func stable(method: AnnotationChoice.Option) async throws {
    let made = try await open(secret())
    hide(box, in: made.editor, by: method)
    let first = try await KnownImage.rows(of: copy(made))

    #expect(try KnownImage.rows(of: made.editor.screenshot()) == first)
    made.editor.undo()
    made.editor.redo()
    #expect(try await KnownImage.rows(of: copy(made)) == first)

    // The window may show only a part, and enlarged.
    let part = CGRect(x: 50, y: 30, width: 20, height: 10)
    let zoomed = try KnownImage.rows(of: made.editor.screenshot(zoom: 3, part: part))
    for row in 0..<30 {
      for column in 0..<60 {
        let expected = first[30 + row / 3][50 + column / 3]
        try #require(distance(zoomed[row][column], expected) <= 6)
      }
    }
  }

  @Test("The same Capture gets other randomness in another Editor", arguments: methods)
  func fresh(method: AnnotationChoice.Option) async throws {
    var exports: [[[KnownImage.Pixel]]] = []
    for _ in 0..<3 {
      let made = try await open(secret())
      hide(box, in: made.editor, by: method)
      try await exports.append(KnownImage.rows(of: copy(made)))
    }
    #expect(exports[0] != exports[1])
    #expect(exports[1] != exports[2])
  }

  @Test("Moving, resizing or repeating a Redaction does not measure the same place in another way")
  func noNewMeasurements() async throws {
    // One cell, so nothing else is mixed in.
    let made = try await open(KnownImage.make(width: 60, height: 60, blue: 90))
    let editor = made.editor
    hide(CGRect(x: 10, y: 10, width: 30, height: 30), in: editor, by: .pixelate)
    let first = try await KnownImage.rows(of: copy(made))

    editor.choose(.select)
    editor.drag(from: CGPoint(x: 25, y: 25), to: CGPoint(x: 32, y: 28))
    let moved = try await KnownImage.rows(of: copy(made))
    editor.deleteSelection()
    hide(CGRect(x: 12, y: 11, width: 25, height: 31), in: editor, by: .pixelate)
    let again = try await KnownImage.rows(of: copy(made))

    for row in 14..<40 {
      #expect(first[row][17..<37] == moved[row][17..<37])
      #expect(first[row][17..<37] == again[row][17..<37])
    }
  }

  // MARK: Every way out

  private func expectHidden(inFile data: Data?, tolerance: Int = 50, _ comment: Comment) throws {
    let image = try KnownImage.decode(try #require(data, comment))
    try #require(image.width == 120, comment)
    try expectHidden(box, in: KnownImage.rows(of: image), tolerance: tolerance, comment)
  }

  @Test(
    "Copy, save and drag from the Editor give only the hidden version", arguments: methods,
    ImageFormat.allCases)
  func waysOutOfTheEditor(method: AnnotationChoice.Option, format: ImageFormat) async throws {
    let settings = InMemorySettings()
    let made = try await open(secret(), settings: settings)
    let (cropt, editor) = made
    cropt.controller.settings[.imageFormat] = format
    cropt.controller.settings[.copyMode] = .imageAndFile
    // Everything Cropt could have kept from before.
    await cropt.controller.perform(.copy, in: editor)
    await cropt.controller.prepareForDragging(from: editor)
    let early = try #require(cropt.controller.fileForDragging(from: editor))
    hide(box, in: editor, by: method)

    let unprepared = try #require(cropt.controller.fileForDragging(from: editor))
    #expect(unprepared != early)
    await cropt.controller.prepareForDragging(from: editor)
    let prepared = try #require(cropt.controller.fileForDragging(from: editor))
    await cropt.controller.perform(.save, in: editor)
    await cropt.controller.perform(.copy, in: editor)
    let copied = try #require(cropt.clipboard.file)

    try expectHidden(inFile: disk.files[unprepared], "Dragged at once")
    try expectHidden(inFile: disk.files[prepared], "Dragged after preparing")
    try expectHidden(inFile: folders.files.values.first, "Saved")
    try expectHidden(inFile: cropt.clipboard.png, "Copied as an image")
    try expectHidden(inFile: disk.files[copied], "Copied as a file")
    #expect(folders.files.count == 1)
  }

  @Test(
    "The Thumbnail that returns after an Export has only the hidden version", arguments: methods)
  func waysOutOfTheThumbnail(method: AnnotationChoice.Option) async throws {
    let made = try await open(secret())
    let (cropt, editor) = made
    // An earlier Export without the Redaction must not come back.
    await cropt.controller.perform(.copy, in: editor)
    hide(box, in: editor, by: method)
    await cropt.controller.perform(.copy, in: editor)
    await cropt.controller.perform(.close, in: editor)
    #expect(cropt.user.messages.isEmpty)

    let thumbnail = try #require(cropt.quickAccess.thumbnails.last)
    try expectHidden(box, in: KnownImage.rows(of: thumbnail.preview), "The preview")
    for wayOut in [WayOut.copyThumbnail, .saveThumbnail, .dragThumbnail] {
      try await expectHidden(inFile: wayOut.data(from: cropt, disk: disk), "\(wayOut)")
    }
    await cropt.controller.perform(.pin, on: thumbnail.id)
    let pin = try #require(cropt.pins.pins.last)
    try expectHidden(box, in: KnownImage.rows(of: pin.image), "The Pin")
    // Opened again, the image has no Redaction to take away.
    let again = try await cropt.editNewestThumbnail()
    #expect(again.content.annotations.isEmpty)
    try expectHidden(box, in: KnownImage.rows(of: again.screenshot()), "Edited again")
  }

  // MARK: Changing it

  @Test(
    "It can be selected, moved, resized and deleted, each in one step to undo", arguments: methods)
  func change(method: AnnotationChoice.Option) async throws {
    let made = try await open(secret())
    let editor = made.editor
    hide(box, in: editor, by: method)
    editor.chooseTool(withKey: "b")
    editor.choose(.select)
    #expect(editor.selectedAnnotation == nil)
    let clear = try KnownImage.rows(of: secret())
    func hiddenArea() async throws -> CGRect {
      var area = CGRect.null
      for (row, pixels) in try await KnownImage.rows(of: copy(made)).enumerated() {
        for column in pixels.indices where pixels[column] != clear[row][column] {
          area = area.union(CGRect(x: column, y: row, width: 1, height: 1))
        }
      }
      return area
    }

    let middle = CGPoint(x: box.midX, y: box.midY)
    editor.drag(from: middle, to: middle)
    #expect(editor.selectedAnnotation != nil)
    #expect(try await hiddenArea() == box)
    editor.drag(from: middle, to: CGPoint(x: middle.x + 12, y: middle.y - 7))
    let moved = box.offsetBy(dx: 12, dy: -7)
    #expect(try await hiddenArea() == moved)
    editor.drag(from: CGPoint(x: moved.maxX, y: moved.maxY), to: CGPoint(x: 80, y: 40))
    let resized = CGRect(x: 42, y: 13, width: 38, height: 27)
    #expect(try await hiddenArea() == resized)
    editor.deleteSelection()
    #expect(try await hiddenArea() == .null)

    editor.undo()
    #expect(try await hiddenArea() == resized)
    editor.undo()
    #expect(try await hiddenArea() == moved)
    editor.undo()
    #expect(try await hiddenArea() == box)
    editor.undo()
    #expect(try await hiddenArea() == .null)
    #expect(!editor.canUndo)
  }

  @Test("Its colours follow what is beneath when that changes")
  func followsBeneath() async throws {
    let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let made = try await open(KnownImage.make(width: 60, height: 60, filledWith: white, in: space))
    let whole = CGRect(x: 0, y: 0, width: 60, height: 60)
    let below = StampAnnotation(bounds: whole)
    made.editor.change { $0.annotations.append(below) }
    hide(CGRect(x: 10, y: 10, width: 30, height: 30), in: made.editor, by: .pixelate)
    #expect(try await KnownImage.rows(of: copy(made))[20][20].green < 100)

    made.editor.change { $0.annotations.removeFirst() }

    #expect(try await KnownImage.rows(of: copy(made))[20][20].green > 150)
  }

  @Test("A click with the tool hides nothing")
  func click() async throws {
    let made = try await open(secret())
    hide(CGRect(x: 30, y: 30, width: 1, height: 1), in: made.editor, by: .pixelate)
    #expect(made.editor.content.annotations.isEmpty)
  }
}
