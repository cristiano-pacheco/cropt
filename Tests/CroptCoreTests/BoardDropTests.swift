import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Dropping and pasting images on the Board")
struct BoardDropTests {
  private let temporaryFiles = InMemoryTemporaryFiles()
  private let cropt: InMemoryCropt

  init() { cropt = InMemoryCropt(temporaryFiles: temporaryFiles) }

  /// A PNG file whose pixels tell where they are. `blue` tells it from others.
  private func png(width: Int = 100, blue: UInt8 = 0, pixelsPerPoint: Double = 1) throws -> Data {
    try ImageFile(
      KnownImage.make(width: width, height: 90, blue: blue), pixelsPerPoint: pixelsPerPoint
    ).data()
  }

  /// Puts `data` on the disk of the user.
  private func file(_ name: String, _ data: Data) -> IncomingImage {
    cropt.imageFiles.files[name] = data
    return .file(URL(filePath: "/Users/me/Pictures").appending(component: name))
  }

  /// A file that another app writes when it is dropped.
  private func promise(_ name: String, _ data: Data) -> IncomingImage {
    // The same disk as that of the user.
    cropt.imageFiles.files[name] = data
    return .promise { [temporaryFiles] in
      temporaryFiles.anotherAppWrites(data, named: name, in: $0)
    }
  }

  // MARK: Dropping

  @Test("Dropped files lie on the Board in their order")
  func files() async throws {
    await cropt.controller.dropOnBoard([
      file("b.png", try png(width: 100, blue: 10)), file("a.png", try png(width: 80, blue: 20)),
      file("c.png", try png(width: 90, blue: 30)),
    ])

    let row = try await KnownImage.rows(of: cropt.copyBoard())[48 + 40]
    // 48 around everything and 24 between two images.
    #expect(row.count == 414)
    #expect(row[48 + 50].blue == 10 && row[172 + 40].blue == 20 && row[276 + 45].blue == 30)
  }

  @Test("Image data without a file has the size it had on screen, as a file has")
  func data() async throws {
    await cropt.controller.dropOnBoard([.data(try png(width: 200, blue: 5, pixelsPerPoint: 2))])

    let rows = try await KnownImage.rows(of: cropt.copyBoard())
    #expect(rows[0].count == 392)
    #expect(rows[96 + 45][96 + 100] == KnownImage.Pixel(red: 100, green: 45, blue: 5))
  }

  @Test("A file that another app writes at the drop is added, and then deleted")
  func promises() async throws {
    await cropt.controller.dropOnBoard([
      promise("photo.png", try png(blue: 9)), file("a.png", try png(blue: 8)),
    ])

    let row = try await KnownImage.rows(of: cropt.copyBoard())[48 + 40]
    #expect(row[48 + 50].blue == 9 && row[172 + 50].blue == 8)
    #expect(temporaryFiles.files.isEmpty)
    #expect(temporaryFiles.folders.isEmpty)
  }

  @Test("What cannot be read gets the message of the Add button, and the others are added")
  func unreadable() async throws {
    let text = Data("no image".utf8)
    await cropt.controller.dropOnBoard([
      file("notes.txt", text), .data(try png()), promise("mail.txt", text), .data(text),
      .promise { _ in throw CocoaError(.fileWriteUnknown) },
    ])

    let message = try #require(cropt.user.messages.first)
    #expect(cropt.user.messages.count == 1)
    #expect(message.title == "Cropt could not add 4 images")
    #expect(message.text.hasPrefix("“notes.txt”\n“mail.txt”\n2 without a name\n\n"))
    #expect(message.text.hasSuffix("The other images are on the Board."))
    #expect(cropt.controller.board.scene.pictures.count == 1)
    #expect(temporaryFiles.folders.isEmpty)
  }

  @Test("When the file of another app cannot be deleted, a message says so")
  func undeleted() async throws {
    temporaryFiles.refusesRemovals = true
    await cropt.controller.dropOnBoard([promise("photo.png", try png())])

    #expect(cropt.controller.board.scene.pictures.count == 1)
    #expect(cropt.user.messages.map(\.title) == ["Cropt could not delete a temporary image"])
  }

  // MARK: Pasting

  @Test("Pasting adds the image on the clipboard after the ones already there")
  func paste() async throws {
    try await cropt.addToBoard([ImageFile(KnownImage.make(width: 100, height: 90, blue: 1))])
    cropt.clipboard.images = [.data(try png(width: 80, blue: 2))]

    await cropt.controller.perform(.paste)

    let row = try await KnownImage.rows(of: cropt.copyBoard())[48 + 40]
    #expect(row.count == 300)
    #expect(row[48 + 50].blue == 1 && row[172 + 40].blue == 2)
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("Pasting without an image says what to do and changes nothing")
  func nothingToPaste() async {
    await cropt.controller.perform(.paste)

    #expect(cropt.user.messages.map(\.title) == ["There is no image to paste"])
    #expect(cropt.controller.board.scene.pictures.isEmpty)
  }

  @Test("A pasted image that cannot be read gets a message")
  func unreadablePaste() async {
    cropt.clipboard.images = [.data(Data("no image".utf8))]
    await cropt.controller.perform(.paste)

    #expect(cropt.user.messages.map(\.title) == ["Cropt could not add the image"])
    #expect(cropt.user.messages.first?.text.hasPrefix("macOS cannot read it as an image.") == true)
  }

  @Test("Cropt reads the clipboard only when the user pastes")
  func privacy() async throws {
    cropt.clipboard.images = [.data(try png())]

    await cropt.controller.start()
    await cropt.controller.perform(.openBoard)
    await cropt.controller.dropOnBoard([.data(try png())])
    _ = try await cropt.copyBoard()
    await cropt.controller.perform(.save)
    #expect(cropt.clipboard.timesRead == 0)

    await cropt.controller.perform(.paste)
    #expect(cropt.clipboard.timesRead == 1)
  }
}
