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
  /// Low enough for the smallest cells.
  private let low = CGRect(x: 10, y: 20, width: 100, height: 30)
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

    let rows = try await made.cropt.exportedRows(of: made.editor)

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
    let rows = try await made.cropt.exportedRows(of: made.editor)
    for column in stride(from: 10, to: 110, by: 10) {
      try expectHidden(CGRect(x: column, y: 30, width: 3, height: 3), in: rows)
    }
  }

  @Test(
    "At the edge of the image, where little of a cell is left, it hides as much", arguments: methods
  )
  func edgeOfTheImage(method: AnnotationChoice.Option) async throws {
    // One black pixel in the corner of a white image, just past the first cell.
    var bytes = Data(repeating: 255, count: 65 * 65 * 4)
    for index in (bytes.count - 4)..<(bytes.count - 1) { bytes[index] = 0 }
    let made = try await open(KnownImage.make(width: 65, height: 65, bytes: NSData(data: bytes)))
    hide(CGRect(x: 62, y: 62, width: 3, height: 3), in: made.editor, by: method)
    let rows = try await made.cropt.exportedRows(of: made.editor)
    #expect(rows[64][64].green > 150, "It would be dark if it showed the pixel")
  }

  @Test("A capture smaller than a cell is hidden as well", arguments: methods)
  func smallCapture(method: AnnotationChoice.Option) async throws {
    let black = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let made = try await open(KnownImage.make(width: 16, height: 8, filledWith: black, in: space))
    hide(CGRect(x: 0, y: 0, width: 16, height: 8), in: made.editor, by: method)
    // 128 pixels of 4096 change the grey by 4 at most, and the randomness by much more.
    let rows = try await made.cropt.exportedRows(of: made.editor)
    #expect(rows.joined().allSatisfy { (70...180).contains($0.green) })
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
      hide(CGRect(x: 3, y: 3, width: 112, height: 30), in: made.editor, by: .pixelate)
      try await widths.append(
        tileWidth(
          in: made.cropt.exportedRows(of: made.editor),
          of: CGRect(x: 3, y: 3, width: 112, height: 30)))
    }
    #expect(widths == [8, 16])
  }

  @Test("The user can make it stronger, but no style makes it weaker than the least")
  func strength() async throws {
    let made = try await open(secret())
    hide(low, in: made.editor, by: .pixelate)
    let least = try await tileWidth(in: made.cropt.exportedRows(of: made.editor), of: low)

    made.editor.restyle { $0[.strength] = .stronger }
    #expect(try await tileWidth(in: made.cropt.exportedRows(of: made.editor), of: low) == 2 * least)

    // A size kept from another kind, or an option that is not one of its own.
    made.editor.restyle {
      $0.thickness = 0.01
      $0[.strength] = .outlined
    }
    #expect(try await tileWidth(in: made.cropt.exportedRows(of: made.editor), of: low) == least)
  }

  @Test(
    "The starting style and tool from Settings make it no weaker",
    arguments: [MarkStep.extraSmall, .extraLarge])
  func startingStyle(step: MarkStep) async throws {
    let usual = try await open(secret())
    hide(low, in: usual.editor, by: .pixelate)
    let least = try await tileWidth(in: usual.cropt.exportedRows(of: usual.editor), of: low)

    let store = InMemorySettings()
    let settings = InMemoryCropt(settings: store).controller.settings
    settings.editorFixedTool = EditorTool.all.first { $0.key == "b" }
    settings[.editorStep] = step
    settings[.editorColor] = .black
    let made = try await open(secret(), settings: store)
    #expect(made.editor.tool.key == "b")
    // The first drag, without touching the toolbar.
    made.editor.drag(from: low.origin, to: CGPoint(x: low.maxX, y: low.maxY))

    let rows = try await made.cropt.exportedRows(of: made.editor)
    try expectHidden(low, in: rows)
    #expect(tileWidth(in: rows, of: low) == least)
  }

  @Test("A higher box gets larger tiles, because it may hide large letters")
  func largeLetters() async throws {
    for (height, width) in [(32, 8), (33, 16), (65, 32)] {
      let area = CGRect(x: 3, y: 3, width: 112, height: height)
      // Two tiles side by side can get the same colour by chance and look like one. Each Capture has
      // its own randomness, so that does not happen in all of them.
      var widths: [Int] = []
      for _ in 1...5 {
        let made = try await open(secret())
        hide(area, in: made.editor, by: .pixelate)
        try await widths.append(
          tileWidth(in: made.cropt.exportedRows(of: made.editor), of: area))
      }
      #expect(widths.min() == width)
    }
  }

  @Test("The tool recommends a filled rectangle for passwords")
  func advice() async throws {
    let made = try await open(secret())
    made.editor.chooseTool(withKey: "b")
    let advice = try #require(made.editor.styleControls.advice)
    #expect(advice.text.contains("passwords"))
    #expect(advice.tool.title == "Filled Rectangle")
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

    let rows = try await made.cropt.exportedRows(of: made.editor)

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

    try await expectHidden(box, in: made.cropt.exportedRows(of: made.editor))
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
      if editor.isTyping { editor.write("on top") }
      let rows = try await made.cropt.exportedRows(of: made.editor)
      for row in 20..<60 {
        for column in 30..<90 {
          // Dark colours are what the tool drew. The secret has none.
          let pixel = rows[row][column]
          try #require(
            distance(pixel, magenta) > 50 && distance(pixel, green) > 50, "\(tool.title)")
        }
      }
      editor.finishTyping()
      while editor.content.annotations.count > 1 { editor.undo() }
      #expect(editor.content.annotations.count == 1)
    }
  }

  @Test(
    "Below, above, inside or partly inside a Spotlight, nothing of the secret shows",
    arguments: methods, ["bs", "sb", "sbs"])
  func spotlight(method: AnnotationChoice.Option, order: String) async throws {
    let made = try await open(secret())
    for area in [box.insetBy(dx: -10, dy: -10), box.offsetBy(dx: 30, dy: 15)] {
      for key in order {
        if key == "b" {
          hide(box, in: made.editor, by: method)
        } else {
          made.editor.chooseTool(withKey: "s")
          made.editor.drag(from: area.origin, to: CGPoint(x: area.maxX, y: area.maxY))
        }
      }
      let rows = try await made.cropt.exportedRows(of: made.editor)
      // The secret goes up and down at every pixel, also when it is darkened.
      for row in rows[20..<60] {
        let greens = row[30..<90].map { Int($0.green) }
        for index in 1..<(greens.count - 1) {
          let before = greens[index] - greens[index - 1]
          let after = greens[index] - greens[index + 1]
          try #require(min(before, after) < 30 && max(before, after) > -30)
        }
      }
      #expect(abs(Int(rows[72][25].green) - Int(rows[72][26].green)) > 90, "Outside it does")
      while made.editor.canUndo { made.editor.undo() }
    }
  }

  @Test("It gets lighter or darker when any Spotlight changes, also one above it")
  func followsSpotlights() async throws {
    let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let made = try await open(KnownImage.make(width: 200, height: 64, filledWith: white, in: space))
    let editor = made.editor
    func spotlight(_ area: CGRect) {
      editor.chooseTool(withKey: "s")
      editor.drag(from: area.origin, to: CGPoint(x: area.maxX, y: area.maxY))
    }
    func green() async throws -> UInt8 {
      try await made.cropt.exportedRows(of: editor)[30][30].green
    }
    spotlight(CGRect(x: 150, y: 5, width: 40, height: 40))
    hide(CGRect(x: 10, y: 10, width: 30, height: 30), in: editor, by: .pixelate)
    #expect(try await green() < 170)

    // The darkness lies below the Redaction, and this one lights it from above.
    spotlight(CGRect(x: 0, y: 0, width: 70, height: 64))
    #expect(try await green() > 180)
    editor.undo()
    #expect(try await green() < 170)
  }

  /// Checks that each tile that lies whole in `area` has one colour, so no letter shows.
  private func expectOnlyTiles(
    in rows: [[KnownImage.Pixel]], _ area: CGRect, _ comment: Comment? = nil
  ) throws {
    for row in Int(area.minY)..<Int(area.maxY) {
      for column in Int(area.minX)..<Int(area.maxX) - 1 where !(column + 1).isMultiple(of: 8) {
        try #require(rows[row][column] == rows[row][column + 1], comment)
      }
    }
  }

  @Test("Text and Counters below are hidden, and their words leave in no form")
  func writing() async throws {
    let words = "hunter2"
    let desk = try await WritingDesk(saveFolders: folders)
    let editor = desk.editor
    editor.chooseTool(withKey: "t")
    desk.click(20, 40)
    editor.write(words)
    editor.finishTyping()
    editor.chooseTool(withKey: "n")
    desk.click(150, 40)
    let ink = try await desk.inkArea()
    // Even numbers, so that tiles are not cut in half.
    let area = CGRect(x: 8, y: 16, width: 176, height: 48)
    #expect(area.contains(ink))
    hide(area, in: editor, by: .pixelate)

    try await expectOnlyTiles(in: desk.export(), area)
    #expect(try await area.contains(desk.inkArea()))

    await desk.cropt.controller.perform(.save, in: editor)
    let png = try #require(desk.cropt.clipboard.png)
    let (path, file) = try #require(folders.files.first)
    #expect(!path.contains(words))
    for data in [png, file] {
      for encoding in [String.Encoding.utf8, .utf16LittleEndian, .utf16BigEndian] {
        #expect(data.range(of: try #require(words.data(using: encoding))) == nil)
      }
      // Compressed text would be in one of these parts of the file.
      for part in ["tEXt", "zTXt", "iTXt"] { #expect(data.range(of: Data(part.utf8)) == nil) }
    }
  }

  @Test("Letters typed under a Redaction are hidden from the first one on")
  func typingBelow() async throws {
    let desk = try await WritingDesk(saveFolders: folders)
    let editor = desk.editor
    editor.chooseTool(withKey: "t")
    desk.click(20, 40)
    editor.write("My password is")
    editor.finishTyping()
    let area = CGRect(x: 48, y: 24, width: 144, height: 32)
    hide(area, in: editor, by: .pixelate)
    editor.choose(.select)

    // The start of the text sticks out, and the user goes on writing there.
    let end = try await CGPoint(x: desk.inkArea().minX + 3, y: 40)
    try #require(editor.editText(at: end, tolerance: 2))
    var typed = "My password is"
    for letter in " hunter2" {
      typed.append(letter)
      editor.write(typed)
      #expect(editor.isTyping)
      try expectOnlyTiles(in: KnownImage.rows(of: desk.windowImage()), area, "In the window")
      try await expectOnlyTiles(in: desk.export(), area, "Copied")
    }
  }

  // MARK: Randomness

  @Test("It looks the same in the window and in every Export, until it changes", arguments: methods)
  func stable(method: AnnotationChoice.Option) async throws {
    let made = try await open(secret())
    hide(box, in: made.editor, by: method)
    let first = try await made.cropt.exportedRows(of: made.editor)

    #expect(try KnownImage.rows(of: made.editor.windowImage()) == first)
    made.editor.undo()
    made.editor.redo()
    #expect(try await made.cropt.exportedRows(of: made.editor) == first)

    // The window may show only a part, and enlarged.
    let part = CGRect(x: 50, y: 30, width: 20, height: 10)
    let zoomed = try KnownImage.rows(of: made.editor.windowImage(zoom: 3, part: part))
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
      try await exports.append(made.cropt.exportedRows(of: made.editor))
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
    let first = try await made.cropt.exportedRows(of: made.editor)

    editor.choose(.select)
    editor.drag(from: CGPoint(x: 25, y: 25), to: CGPoint(x: 32, y: 28))
    let moved = try await made.cropt.exportedRows(of: made.editor)
    editor.deleteSelection()
    hide(CGRect(x: 12, y: 11, width: 25, height: 31), in: editor, by: .pixelate)
    let again = try await made.cropt.exportedRows(of: made.editor)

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
    try expectHidden(box, in: KnownImage.rows(of: #require(thumbnail.preview)), "The preview")
    for wayOut in [WayOut.copyThumbnail, .saveThumbnail, .dragThumbnail] {
      try await expectHidden(inFile: wayOut.data(from: cropt, disk: disk), "\(wayOut)")
    }
    await cropt.controller.perform(.pin, on: thumbnail.id)
    let pin = try #require(cropt.pins.pins.last)
    try expectHidden(box, in: KnownImage.rows(of: pin.image), "The Pin")
    // Opened again, the Redaction is still an object, and still hides.
    let again = try await cropt.editNewestThumbnail()
    #expect(again.content.annotations.count == 1)
    try expectHidden(box, in: KnownImage.rows(of: again.windowImage()), "Edited again")
  }

  // MARK: Changing it

  @Test("Its colours follow what is beneath when that changes")
  func followsBeneath() async throws {
    let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let made = try await open(KnownImage.make(width: 60, height: 60, filledWith: white, in: space))
    let whole = CGRect(x: 0, y: 0, width: 60, height: 60)
    let below = StampAnnotation(bounds: whole)
    made.editor.change { $0.annotations.append(below) }
    hide(CGRect(x: 10, y: 10, width: 30, height: 30), in: made.editor, by: .pixelate)
    #expect(try await made.cropt.exportedRows(of: made.editor)[20][20].green < 100)

    made.editor.change { $0.annotations.removeFirst() }

    #expect(try await made.cropt.exportedRows(of: made.editor)[20][20].green > 150)
  }

  @Test("A click with the tool hides nothing")
  func click() async throws {
    let made = try await open(secret())
    hide(CGRect(x: 30, y: 30, width: 1, height: 1), in: made.editor, by: .pixelate)
    #expect(made.editor.content.annotations.isEmpty)
  }
}
