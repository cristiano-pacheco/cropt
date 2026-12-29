import CoreGraphics
import CroptCore
import Foundation
import Testing

/// Writes on the image as the user does and looks at where the letters are in the Export.
@MainActor
@Suite("Text")
struct EditorTextTests {
  /// Clicks with the text tool and types, without finishing.
  private func write(
    _ text: String, at point: CGPoint = CGPoint(x: 40, y: 40), size: CGFloat = 24,
    on desk: WritingDesk
  ) {
    #expect(desk.editor.chooseTool(withKey: "t"))
    desk.editor.restyle {
      $0.thickness = size
      $0[.textStyle] = .plainLetters
    }
    desk.click(point.x, point.y)
    desk.editor.write(text)
  }

  @Test("A click starts typing there, and what is typed is in the Export")
  func typing() async throws {
    let desk = try await WritingDesk()
    write("Hello", on: desk)

    #expect(desk.editor.isTyping)
    let ink = try await desk.inkArea()
    // It starts at the click, with the middle of the line at its height.
    #expect(abs(ink.minX - 40) <= 4)
    #expect(ink.minY < 40 && ink.maxY > 40)
    #expect(ink.width > 30 && ink.width < 100)
    #expect(ink.height > 10 && ink.height < 30)
  }

  // MARK: What can be written

  @Test("Accents, emoji and several lines are drawn, each line below the one before")
  func lines() async throws {
    let desk = try await WritingDesk()
    write("Ação", at: CGPoint(x: 20, y: 30), on: desk)
    let first = try await desk.inkArea()
    let height = try #require(desk.editor.typingField).lineHeight

    desk.editor.write("Ação\n\n👍🏽")

    let rows = try await desk.export()
    let all = try await desk.inkArea()
    let second = rows[Int(first.maxY) + 1..<Int(first.minY + 1.8 * height)]
    #expect(second.allSatisfy { $0.allSatisfy { $0 == WritingDesk.paper } }, "The empty line")
    #expect(all.minY == first.minY)
    #expect(all.maxY > first.minY + 2 * height)
    #expect(all.maxY <= first.minY + 3 * height + 4)
    // An emoji has its own colours. The text is red.
    let emoji = rows[Int(first.minY + 1.8 * height)...].joined()
    #expect(emoji.contains { $0.green > 120 && $0.red > 150 && $0.blue < 110 })
  }

  @Test("A letter changes in place while its accent is typed")
  func deadKey() async throws {
    let desk = try await WritingDesk()
    write("caf", on: desk)
    desk.editor.write("caf´")  // What an input method shows before the letter comes.
    let waiting = try await desk.inkArea()
    desk.editor.write("café")
    #expect(try await desk.inkArea() != waiting)
    desk.editor.finishTyping()
    let composed = try await desk.export()

    // The same letters, made of a letter and an accent, look the same.
    let other = try await WritingDesk()
    write("cafe\u{301}", on: other)
    #expect(try await other.export() == composed)

    desk.editor.undo()
    #expect(try await desk.inkArea() == .null, "Typing is one step")
  }

  @Test("Pasted text keeps its lines and loses what cannot be seen")
  func pasted() {
    #expect(TypingField.cleaned("a\r\nb\u{2028}c\rd\te\u{0}\u{1b}f👨‍👩‍👧é") == "a\nb\nc\nd    ef👨‍👩‍👧é")
  }

  // MARK: Where it is

  @Test("While typing, the Editor shows exactly what the Export will have")
  func sameAsShown() async throws {
    let desk = try await WritingDesk()
    write("Olá, você\nÇãg 👍", at: CGPoint(x: 23.4, y: 31.7), on: desk)

    let shown = try KnownImage.rows(of: desk.windowImage())
    #expect(try await desk.export() == shown)
    desk.editor.finishTyping()
    #expect(try await desk.export() == shown)
  }

  @Test("At any zoom, each line is in the same place", arguments: [0.5, 2, 3])
  func zoomed(zoom: CGFloat) async throws {
    let desk = try await WritingDesk()
    write("Olá\nvocê", on: desk)
    let ink = try await desk.inkArea()

    let shown = WritingDesk.inkArea(in: try KnownImage.rows(of: desk.windowImage(zoom: zoom)))

    #expect(abs(shown.minX / zoom - ink.minX) <= 2)
    #expect(abs(shown.maxX / zoom - ink.maxX) <= 2)
    #expect(abs(shown.minY / zoom - ink.minY) <= 2)
    #expect(abs(shown.maxY / zoom - ink.maxY) <= 2)
  }

  @Test("The field for the keys is where the letters are")
  func field() async throws {
    let desk = try await WritingDesk()
    write("Hg\nHg", on: desk)
    let field = try #require(desk.editor.typingField)
    let ink = try await desk.inkArea()

    #expect(field.text == "Hg\nHg")
    #expect(field.box.insetBy(dx: -1, dy: -1).contains(ink))
    #expect(field.box.height == 2 * field.lineHeight)
    #expect(abs(field.box.width - ink.width) <= 8)
  }

  @Test("Nothing is cut off, also not accents above the line")
  func boundsCoverEverything() async throws {
    let desk = try await WritingDesk()
    write("A\u{302}\u{301}\u{302}\u{301}\u{302}jg", at: CGPoint(x: 40, y: 80), on: desk)
    let bounds = try #require(desk.editor.selectedAnnotation).bounds
    #expect(bounds.contains(try await desk.inkArea()))
  }

  @Test("Text that grows past the edge moves back, so the user sees what is typed")
  func edge() async throws {
    let desk = try await WritingDesk()
    write("Hello", at: CGPoint(x: 190, y: 155), on: desk)
    let ink = try await desk.inkArea()
    #expect(ink.width > 30)
    #expect(ink.maxX <= 200 && ink.maxX > 190)
    #expect(ink.maxY <= 160)

    // It goes back when it gets short again.
    desk.editor.write("l")
    #expect(try await desk.inkArea().minX >= 185)
  }

  @Test("A long text goes on in the next line at the right edge of the image")
  func longText() async throws {
    let desk = try await WritingDesk(width: 300, height: 300)
    write("One", at: CGPoint(x: 100, y: 40), on: desk)
    let first = try await desk.inkArea()
    let height = try #require(desk.editor.typingField).lineHeight
    desk.editor.write("One two three four five six")
    let all = try await desk.inkArea()
    #expect(all.maxX <= 300)
    #expect(abs(all.minX - first.minX) <= 1 && abs(all.minY - first.minY) <= 1)
    #expect(all.height > height, "It has more than one line")
    #expect(try #require(desk.editor.typingField).text == "One two three four five six")

    // The lines stay when the text moves, grows or is written on again.
    desk.editor.finishTyping()
    let shape = try #require(desk.editor.selectedAnnotation).bounds.size
    desk.editor.chooseTool(withKey: "v")
    desk.editor.drag(from: CGPoint(x: 110, y: 45), to: CGPoint(x: 60, y: 45))
    #expect(try #require(desk.editor.selectedAnnotation).bounds.size == shape)
    #expect(desk.editor.editSelectedText())
    #expect(try #require(desk.editor.selectedAnnotation).bounds.size == shape)
  }

  @Test("A word that is wider than the image is divided")
  func tooWide() async throws {
    let desk = try await WritingDesk()
    write(String(repeating: "W", count: 12), on: desk)
    let ink = try await desk.inkArea()
    #expect(ink.minX >= 0 && ink.maxX <= 200)
    #expect(ink.height > 24)
  }

  // MARK: One session, one step

  @Test("Everything typed in one session is one step to undo and redo")
  func oneStep() async throws {
    let desk = try await WritingDesk()
    for text in ["H", "He", "Hel", "Hell", "Hello"] {
      if text == "H" { write(text, on: desk) } else { desk.editor.write(text) }
    }
    desk.editor.finishTyping()
    let written = try await desk.export()

    desk.editor.undo()
    #expect(try await desk.inkArea() == .null)
    #expect(!desk.editor.canUndo)
    desk.editor.redo()
    #expect(try await desk.export() == written)
    #expect(!desk.editor.isTyping)
  }

  @Test("Undo while typing takes back only the typing, and redo brings it back")
  func undoWhileTyping() async throws {
    let desk = try await WritingDesk()
    write("One", at: CGPoint(x: 20, y: 30), on: desk)
    desk.editor.finishTyping()
    let before = try await desk.export()
    write("Two", at: CGPoint(x: 20, y: 100), on: desk)
    let both = try await desk.export()

    #expect(desk.editor.canUndo)
    desk.editor.undo()

    #expect(!desk.editor.isTyping)
    #expect(try await desk.export() == before)
    desk.editor.redo()
    #expect(try await desk.export() == both)
  }

  @Test("Redo does not interrupt the typing, because what was typed replaced what could come back")
  func redoWhileTyping() async throws {
    let desk = try await WritingDesk()
    desk.editor.chooseTool(withKey: "n")
    desk.click(150, 120)
    let counter = try await desk.export()
    desk.editor.undo()
    desk.editor.chooseTool(withKey: "t")
    desk.click(40, 40)
    desk.editor.write("Hi")

    #expect(!desk.editor.canRedo)
    desk.editor.redo()
    #expect(desk.editor.typingField?.text == "Hi")

    desk.editor.write("")
    #expect(desk.editor.canRedo, "Nothing was written after all")
    desk.editor.redo()
    #expect(try await desk.export() == counter)
  }

  @Test("Undo before anything was typed only leaves the typing")
  func undoNothingTyped() async throws {
    let desk = try await WritingDesk()
    write("One", at: CGPoint(x: 20, y: 30), on: desk)
    desk.editor.finishTyping()
    desk.click(20, 100)
    #expect(desk.editor.isTyping)
    desk.editor.undo()
    #expect(!desk.editor.isTyping)
    #expect(desk.editor.content.annotations.count == 1)
  }

  @Test("A text without letters is not kept, and is no change", arguments: ["", "  \n "])
  func blank(text: String) async throws {
    let desk = try await WritingDesk()
    write(text, on: desk)
    desk.editor.finishTyping()
    #expect(desk.editor.content.annotations.isEmpty)
    #expect(desk.editor.selectedAnnotation == nil)
    #expect(!desk.editor.canUndo)
  }

  // MARK: Changing it later

  @Test("A text can be written on later, with a click of the text tool or from the selection")
  func editLater() async throws {
    let desk = try await WritingDesk()
    write("One", on: desk)
    desk.editor.finishTyping()
    desk.editor.chooseTool(withKey: "t")  // Clears the selection.
    let first = try await desk.export()

    desk.click(50, 40)
    #expect(desk.editor.typingField?.text == "One")
    desk.editor.write("One more")
    desk.editor.choose(.select)
    let second = try await desk.export()
    #expect(desk.editor.content.annotations.count == 1)

    desk.click(50, 40)
    #expect(!desk.editor.isTyping, "One click only selects")
    #expect(desk.editor.editSelectedText())
    desk.editor.write("")
    desk.editor.finishTyping()
    #expect(desk.editor.content.annotations.isEmpty)

    desk.editor.undo()
    #expect(try await desk.export() == second)
    desk.editor.undo()
    #expect(try await desk.export() == first)
  }

  @Test("A double click writes in a text, and does nothing else on other Annotations")
  func doubleClick() async throws {
    let desk = try await WritingDesk()
    write("One", on: desk)
    desk.editor.chooseTool(withKey: "n")
    desk.click(150, 120)
    desk.editor.choose(.select)
    #expect(!desk.editor.editText(at: CGPoint(x: 150, y: 120), tolerance: 2))
    #expect(!desk.editor.editText(at: CGPoint(x: 5, y: 150), tolerance: 2))
    #expect(!desk.editor.isTyping)
    #expect(desk.editor.editText(at: CGPoint(x: 50, y: 40), tolerance: 2))
    #expect(desk.editor.isTyping)
  }

  @Test("Colour and size change while typing, in the same step, and afterwards, in their own")
  func restyle() async throws {
    let desk = try await WritingDesk()
    write("HHH", size: 24, on: desk)
    let small = try await desk.inkArea()
    desk.editor.restyle { $0.thickness = 48 }
    desk.editor.restyle { $0.color = .black }
    #expect(desk.editor.isTyping)
    let large = try await desk.inkArea()
    #expect(abs(large.height / small.height - 2) < 0.3)
    #expect(try await desk.export().joined().contains(.init(red: 0, green: 0, blue: 0)))
    desk.editor.finishTyping()

    desk.editor.restyle { $0.thickness = 24 }
    #expect(try await desk.inkArea() == small)
    desk.editor.undo()
    #expect(try await desk.inkArea() == large)
    desk.editor.undo()
    #expect(try await desk.inkArea() == .null)
  }

  @Test("Text can be moved, resized from a corner and deleted, one step to undo each")
  func change() async throws {
    let desk = try await WritingDesk()
    write("HHH", at: CGPoint(x: 20, y: 30), on: desk)
    desk.editor.choose(.select)
    let before = try await desk.inkArea()

    desk.editor.drag(from: CGPoint(x: 30, y: 30), to: CGPoint(x: 50, y: 70))
    #expect(try await desk.inkArea() == before.offsetBy(dx: 20, dy: 40))
    desk.editor.undo()

    desk.click(30, 30)
    let box = try #require(desk.editor.selectedAnnotation?.selectionFrame)
    desk.editor.drag(
      from: CGPoint(x: box.maxX, y: box.maxY),
      to: CGPoint(x: box.minX + 2 * box.width, y: box.minY + 2 * box.height))
    let large = try await desk.inkArea()
    #expect(abs(large.width / before.width - 2) < 0.2)
    #expect(abs(large.height / before.height - 2) < 0.2)
    #expect(abs(large.minX - before.minX) <= 4)
    desk.editor.undo()
    #expect(try await desk.inkArea() == before)

    desk.editor.deleteSelection()
    #expect(try await desk.inkArea() == .null)
    desk.editor.undo()
    #expect(try await desk.inkArea() == before)
  }

  @Test("Text stays on the same part of the image after a crop")
  func crop() async throws {
    let desk = try await WritingDesk()
    write("Hello", at: CGPoint(x: 60, y: 60), on: desk)
    let before = try await desk.inkArea()
    desk.editor.choose(.crop)
    desk.editor.drag(from: CGPoint(x: 30, y: 20), to: CGPoint(x: 190, y: 150))
    desk.editor.choose(.select)
    #expect(try await desk.inkArea() == before.offsetBy(dx: -30, dy: -20))
  }

  // MARK: Leaving

  @Test("While the user types, letters do not choose tools")
  func toolKeys() async throws {
    let desk = try await WritingDesk()
    write("", on: desk)
    for key in ["v", "r", "n", "T"] { #expect(!desk.editor.chooseTool(withKey: key)) }
    #expect(desk.editor.tool.title == "Text")
    desk.editor.finishTyping()
    #expect(desk.editor.chooseTool(withKey: "r"))
  }

  @Test("Escape leaves the typing and keeps the text, then leaves the tool")
  func escape() async throws {
    let desk = try await WritingDesk()
    write("Hello", on: desk)
    let written = try await desk.export()
    desk.editor.stepBack()
    #expect(!desk.editor.isTyping)
    #expect(desk.editor.tool.title == "Text")
    #expect(try await desk.export() == written)
    desk.editor.stepBack()
    #expect(desk.editor.tool == .select)
  }

  @Test("A click beside the text ends the typing, and the next one starts another text")
  func clickBeside() async throws {
    let desk = try await WritingDesk()
    write("One", on: desk)
    desk.click(20, 130)
    #expect(!desk.editor.isTyping)
    desk.click(20, 130)
    #expect(desk.editor.typingField?.text == "")
    // Nothing was typed there, so a click elsewhere moves the start.
    desk.click(100, 100)
    #expect(desk.editor.typingField?.box.minX == 100)
    #expect(desk.editor.content.annotations.count == 1)
  }

  @Test("An Export made while typing counts, also after the typing ends")
  func exportWhileTyping() async throws {
    let desk = try await WritingDesk()
    write("Hello", on: desk)
    #expect(desk.cropt.controller.needsTimeToQuit)
    _ = try await desk.export()
    #expect(desk.editor.isTyping)
    desk.editor.finishTyping()
    #expect(!desk.cropt.controller.needsTimeToQuit)
  }

  @Test("What was typed is only in the pixels: not in the file, nor in its name")
  func privacy() async throws {
    let folders = InMemorySaveFolders()
    let desk = try await WritingDesk(saveFolders: folders)
    write("Zebra7", on: desk)
    await desk.cropt.controller.perform(.save, in: desk.editor)
    let file = try #require(folders.files.first)
    #expect(!file.key.contains("Zebra7"))
    for encoding in [String.Encoding.utf8, .utf16LittleEndian, .utf16BigEndian] {
      #expect(file.value.range(of: try #require("Zebra7".data(using: encoding))) == nil)
    }
  }

  // MARK: How it stands out

  private nonisolated static let styles: [AnnotationChoice.Option] = [
    .whiteLabel, .label, .outlinedLetters, .plainLetters, .codeLabel,
  ]

  /// Clicks and types in `style`, without finishing.
  private func write(
    _ text: String, in style: AnnotationChoice.Option, on desk: WritingDesk
  ) {
    desk.editor.chooseTool(withKey: "t")
    desk.editor.restyle {
      $0.color = .red
      $0.thickness = 24
      $0[.textStyle] = style
    }
    desk.click(50, 60)
    desk.editor.write(text)
  }

  @Test(
    "Each style looks the same while typing and after it, and fits in its bounds", arguments: styles
  )
  func styleWhileTyping(style: AnnotationChoice.Option) async throws {
    let desk = try await WritingDesk()
    write("Ágil\nfim", in: style, on: desk)
    let typing = try KnownImage.rows(of: desk.windowImage())
    #expect(try #require(desk.editor.typingField).box.origin == CGPoint(x: 50, y: 46))

    desk.editor.finishTyping()

    #expect(try KnownImage.rows(of: desk.windowImage()) == typing)
    #expect(try await desk.export() == typing)
    let bounds = try #require(desk.editor.selectedAnnotation).bounds
    #expect(bounds.insetBy(dx: 0.5, dy: 0.5).contains(try await desk.inkArea()))
  }

  @Test("A new text is black and has no box, whatever colour the other marks have")
  func newText() async throws {
    let desk = try await WritingDesk()
    desk.editor.chooseTool(withKey: "a")
    desk.editor.restyle { $0.color = .red }
    desk.editor.chooseTool(withKey: "t")

    #expect(desk.editor.style[.textStyle] == .plainLetters)
    #expect(desk.editor.style.color == .black)
  }

  @Test("A white label is in the colour, on a box that stays white")
  func whiteLabel() async throws {
    let desk = try await WritingDesk()
    desk.editor.chooseTool(withKey: "t")
    desk.editor.restyle {
      $0.thickness = 24
      $0[.textStyle] = .whiteLabel
    }
    desk.click(50, 60)
    desk.editor.write("Hi")
    let box = try #require(desk.editor.selectedAnnotation?.selectionFrame)
    let white = KnownImage.Pixel(red: 255, green: 255, blue: 255)

    #expect(desk.editor.typingField?.color == .black)
    var rows = try await desk.export()
    #expect(rows[Int(box.midY)][Int(box.minX) + 1] == white)
    #expect(rows.joined().contains { $0.red < 20 && $0.green < 20 && $0.blue < 20 })

    // The colour is for the letters. The box stays white.
    desk.editor.restyle { $0.color = .red }
    #expect(desk.editor.typingField?.color == .red)
    rows = try await desk.export()
    #expect(rows[Int(box.midY)][Int(box.minX) + 1] == white)
  }

  @Test("A label is a box in the colour, with room around the letters and round corners")
  func label() async throws {
    let desk = try await WritingDesk()
    write("Hi", in: .label, on: desk)
    let box = try #require(desk.editor.selectedAnnotation?.selectionFrame)
    let field = try #require(desk.editor.typingField).box
    let rows = try await desk.export()
    let red = KnownImage.Pixel(red: 0xF0, green: 0x34, blue: 0x2F)

    #expect(box == field.insetBy(dx: -8, dy: -3))
    #expect(rows[Int(box.midY)][Int(box.minX)] == red)
    #expect(rows[Int(box.minY)][Int(box.midX)] == red)
    #expect(rows[Int(box.minY)][Int(box.minX)] != red, "The corner")
  }

  @Test("The insertion point of an empty label can be seen on the page")
  func emptyLabel() async throws {
    let desk = try await WritingDesk()
    write("", in: .label, on: desk)
    #expect(desk.editor.typingField?.color == .red)
    desk.editor.write("a")
    #expect(try #require(desk.editor.typingField).color != .red)
  }

  @Test("A text can change its style without moving a letter")
  func changeStyle() async throws {
    let desk = try await WritingDesk()
    write("Hi", in: .label, on: desk)
    for style in Self.styles {
      desk.editor.restyle { $0[.textStyle] = style }
      #expect(desk.editor.typingField?.box.origin == CGPoint(x: 50, y: 46))
    }
  }

  @Test("Letters on a label are black or white, whichever the eye can tell apart better")
  func letterColor() async throws {
    /// How much light the eye gets from a colour, as APCA, the contrast planned for WCAG 3, has it.
    func light(_ color: AnnotationColor) -> Double {
      0.2126 * pow(color.red, 2.4) + 0.7152 * pow(color.green, 2.4) + 0.0722 * pow(color.blue, 2.4)
    }
    let desk = try await WritingDesk()
    write("Hi", in: .label, on: desk)
    for (name, color) in AnnotationColor.palette {
      desk.editor.restyle { $0.color = color }
      let field = try #require(desk.editor.typingField)
      let withWhite = 1 - pow(light(color), 0.65)
      let withBlack = pow(light(color), 0.56)
      #expect((field.color == .black) == (withBlack > withWhite), "\(name)")
    }
  }

  @Test("Text offers font sizes in points, and names any other size too")
  func fontSizes() async throws {
    let image = try KnownImage.make(
      width: 1900, height: 1100, filledWith: AnnotationColor.red.cgColor,
      in: try #require(CGColorSpace(name: CGColorSpace.sRGB)))
    let cropt = InMemoryCropt(screen: InMemoryScreen(images: [1: image]))
    let size = CGSize(width: 950, height: 550)
    await cropt.capture(
      CGRect(origin: .zero, size: size), on: Display(id: 1, size: size, scale: 2))
    let editor = try await cropt.editNewestThumbnail()
    editor.chooseTool(withKey: "t")

    let sizes = try #require(editor.styleControls.sizes).options
    #expect(sizes.map(\.title) == [12, 14, 18, 24, 36, 48, 72].map { "\($0) pt" })
    #expect(sizes.map(\.value) == [24, 28, 36, 48, 72, 96, 144])
    #expect(editor.sizeTitle == "18 pt")
    editor.restyle { $0.thickness = 27 }
    #expect(editor.sizeTitle == "13.5 pt")
    editor.chooseTool(withKey: "a")
    #expect(editor.sizeTitle == "Medium")
  }
}
