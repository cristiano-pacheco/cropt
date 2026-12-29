import CoreGraphics
import CroptCore
import Foundation
import Testing

@MainActor
@Suite("Dragging the Board out")
struct BoardDraggingTests {
  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()
  private let cropt: InMemoryCropt
  private var controller: AppController { cropt.controller }

  init() {
    cropt = InMemoryCropt(temporaryFiles: disk, saveFolders: folders)
  }

  @Test("A drag gives the same image as Save, prepared or not", arguments: [false, true])
  func sameAsSave(isPrepared: Bool) async throws {
    controller.settings[.imageFormat] = .jpg
    controller.settings[.addsBorder] = true
    try await cropt.addToBoard([ImageFile(KnownImage.make(width: 100, height: 90))])
    if isPrepared { await controller.prepareBoardForDragging() }
    cropt.clock.now += 60

    let file = try #require(controller.fileForDraggingBoard())

    await controller.perform(.save)
    let saved = try #require(folders.files.first)
    #expect(disk.files[file] == saved.value)
    #expect(saved.key.hasSuffix(file.lastPathComponent), "Named after the time of the drag")
  }

  @Test("What was prepared before a change does not leave")
  func changedAfterPreparing() async throws {
    try await cropt.addToBoard([ImageFile(KnownImage.make(width: 100, height: 90))])
    await controller.prepareBoardForDragging()
    try await cropt.addToBoard([ImageFile(KnownImage.make(width: 100, height: 90))])

    let file = try #require(controller.fileForDraggingBoard())

    await controller.perform(.save)
    let saved = try #require(folders.files.values.first)
    #expect(disk.files[file] == saved)
  }

  @Test("Nothing is written until the user drags, and an empty Board gives no file")
  func writesOnlyWhenNeeded() async throws {
    await controller.prepareBoardForDragging()
    #expect(controller.fileForDraggingBoard() == nil)
    try await cropt.addToBoard([ImageFile(KnownImage.make(width: 100, height: 90))])
    await controller.prepareBoardForDragging()
    #expect(disk.files.isEmpty && cropt.user.messages.isEmpty)
  }

  @Test("The file of a running drag stays, whatever else happens, and goes when no app takes it")
  func runningDrag() async throws {
    controller.settings[.copyMode] = .file
    try await cropt.addToBoard([ImageFile(KnownImage.make(width: 100, height: 90))])
    let file = try #require(controller.fileForDraggingBoard())

    // Each of these deletes the files that nobody needs.
    cropt.clock.now += 1
    await controller.perform(.copy)
    await cropt.capture()
    cropt.clipboard.replaceFromAnotherApp()
    await cropt.capture()
    #expect(disk.files[file] != nil)

    await controller.boardDragWasCancelled()
    #expect(disk.files.isEmpty)
  }

  @Test("A dropped file stays for 10 minutes, and the Board stays open")
  func dropped() async throws {
    controller.settings[.closesAfterExport] = true
    await controller.perform(.openBoard)
    try await cropt.addToBoard([ImageFile(KnownImage.make(width: 100, height: 90))])
    let file = try #require(controller.fileForDraggingBoard())

    await controller.boardWasDropped()

    #expect(cropt.boardWindow.isInFront)
    #expect(controller.board.scene.pictures.count == 1)
    await cropt.clock.advance(by: 599)
    await controller.perform(.copy)
    #expect(disk.files[file] != nil)
    await cropt.clock.advance(by: 1)
    #expect(disk.files[file] == nil)
  }

  @Test("A drag that cannot give the image says why")
  func failures() async throws {
    try await cropt.addToBoard([ImageFile(KnownImage.make(width: 100, height: 90))])
    let tooLong = try KnownImage.make(
      width: 70_000, height: 2, filledWith: CGColor(gray: 0, alpha: 1),
      in: #require(CGColorSpace(name: CGColorSpace.sRGB)))
    disk.refusesWrites = true
    #expect(controller.fileForDraggingBoard() == nil)
    await cropt.clock.advance(by: 0)
    try await cropt.addToBoard([
      ImageFile(KnownImage.make(width: 100, height: 90)), ImageFile(tooLong),
    ])
    await controller.prepareBoardForDragging()
    #expect(controller.fileForDraggingBoard() == nil)
    await cropt.clock.advance(by: 0)

    #expect(
      cropt.user.messages.map(\.title) == [
        "Cropt could not prepare the image for dragging", "The Board is too large for one image",
      ])
  }
}

@MainActor
@Suite("Closing the Board, and quitting with it")
struct BoardQuittingTests {
  private let folders = InMemorySaveFolders()
  private let cropt: InMemoryCropt
  private var controller: AppController { cropt.controller }
  private var questions: [String] { cropt.user.messages.map(\.title) }

  init() throws {
    let screen = InMemoryScreen(images: [1: try KnownImage.make(width: 100, height: 50)])
    cropt = InMemoryCropt(screen: screen, saveFolders: folders)
  }

  private func addImage() async throws {
    try await cropt.addToBoard([ImageFile(KnownImage.make(width: 100, height: 90))])
  }

  @Test("Closing the window never asks, and everything is there when it opens again")
  func closing() async throws {
    await controller.perform(.openBoard)
    try await addImage()
    let before = try await KnownImage.rows(of: cropt.copyBoard())
    try await addImage()
    let pictures = controller.board.scene.pictures.map(\.id)

    cropt.boardWindow.closeFromTitleBar()
    #expect(questions.isEmpty)
    #expect(controller.needsTimeToQuit, "A closed Board can be lost too")
    await controller.perform(.openBoard)

    #expect(cropt.boardWindow.board?.scene.pictures.map(\.id) == pictures)
    #expect(try await KnownImage.rows(of: cropt.copyBoard())[0].count > before[0].count)
  }

  @Test("Quitting asks once about the Board, and Cropt stays open unless the user agrees")
  func asks() async throws {
    try await addImage()

    await controller.perform(.quit)

    #expect(cropt.application.isRunning)
    #expect(controller.board.scene.pictures.count == 1)
    let question = try #require(cropt.user.messages.first)
    #expect(question.title == "Quit and lose the Board?")
    #expect(question.actionTitle == "Quit and Discard" && question.isDestructive)
    #expect(!question.text.contains("pins"), "It says nothing about Captures")

    cropt.user.acceptsMessages = true
    await controller.perform(.quit)
    #expect(!cropt.application.isRunning)
    #expect(questions.count == 2)
  }

  @Test("One question covers the Board and the Captures", arguments: [1, 2])
  func withCaptures(count: Int) async throws {
    try await addImage()
    for _ in 1...count { await cropt.capture() }

    #expect(await !controller.mayQuit())

    #expect(
      questions == [
        count == 1
          ? "Quit and lose 1 capture and the Board?" : "Quit and lose 2 captures and the Board?"
      ])
  }

  private enum WayOut: CaseIterable {
    case copy, copyBoth, save, drop
  }

  private func keep(by wayOut: WayOut) async throws {
    switch wayOut {
    case .copy: await controller.perform(BoardAction.copy)
    case .copyBoth:
      controller.settings[.copyMode] = .imageAndFile
      await controller.perform(BoardAction.copy)
    case .save: await controller.perform(BoardAction.save)
    case .drop:
      _ = try #require(controller.fileForDraggingBoard())
      #expect(controller.needsTimeToQuit, "The user has not dropped it anywhere yet")
      await controller.boardWasDropped()
    }
  }

  @Test("A Board that left Cropt counts as kept, until it changes", arguments: WayOut.allCases)
  private func kept(by wayOut: WayOut) async throws {
    try await addImage()
    try await keep(by: wayOut)
    #expect(!controller.needsTimeToQuit)

    try await addImage()
    #expect(await !controller.mayQuit())
    #expect(questions == ["Quit and lose the Board?"])

    try await keep(by: wayOut)
    #expect(!controller.needsTimeToQuit)
  }

  @Test("Every change counts, and undoing it makes the Board kept again")
  func undo() async throws {
    let board = controller.board
    try await addImage()
    try await addImage()
    board.choose(.free)
    await controller.perform(BoardAction.save)
    let changes: [(String, () -> Void)] = [
      ("move", { board.nudgeSelection(by: CGVector(dx: 1, dy: 0), at: 0) }),
      ("arrange", { board.choose(.column) }),
      ("stack", { board.sendSelectionToBack() }),
      ("duplicate", { board.duplicateSelection() }),
      ("delete", { board.deleteSelection() }),
    ]
    for (name, change) in changes {
      board.select(try #require(board.scene.pictures.last?.id))
      #expect(!controller.needsTimeToQuit, "Selecting before \(name) is no change")

      change()
      #expect(controller.needsTimeToQuit, "\(name)")
      board.undo()
      #expect(!controller.needsTimeToQuit, "\(name), undone")
    }
    board.selectAll()
    board.deleteSelection()
    #expect(!controller.needsTimeToQuit, "An empty Board")
  }

  @Test("A Board copied only as a file, or whose drag no app took, is not kept")
  func notKept() async throws {
    controller.settings[.copyMode] = .file
    try await addImage()
    await controller.perform(BoardAction.copy)
    #expect(await !controller.mayQuit())
    _ = try #require(controller.fileForDraggingBoard())
    await controller.boardDragWasCancelled()
    #expect(await !controller.mayQuit())

    // The file on the clipboard is no Capture.
    #expect(questions == ["Quit and lose the Board?", "Quit and lose the Board?"])
    await controller.perform(BoardAction.save)
    #expect(!controller.needsTimeToQuit)
  }

  @Test("A copy or save that fails does not count")
  func failures() async throws {
    try await addImage()
    cropt.clipboard.refusesWrites = true
    folders.isFull = true
    await controller.perform(BoardAction.copy)
    await controller.perform(BoardAction.save)
    #expect(controller.needsTimeToQuit)
  }

  @Test("An empty Board never causes a question")
  func empty() async {
    await controller.perform(.openBoard)
    await cropt.addToBoard([("notes.txt", Data("no image".utf8))])
    #expect(!controller.needsTimeToQuit)
  }

  @Test("Sharing the Board does not make a Capture safe")
  func captures() async throws {
    await cropt.capture()
    try await addImage()
    for wayOut in WayOut.allCases { try await keep(by: wayOut) }

    #expect(await !controller.mayQuit())

    #expect(questions == ["Quit and lose 1 capture?"])
  }

  @Test("Quitting waits for a running copy or save", arguments: [BoardAction.copy, .save])
  func runningWork(_ action: BoardAction) async throws {
    try await addImage()
    let sharing = Task { await controller.perform(action) }
    while controller.board.runningAction == nil { await Task.yield() }

    await controller.perform(.quit)

    #expect(!cropt.application.isRunning)
    #expect(questions.isEmpty)
    #expect((action == .copy) == (cropt.clipboard.png != nil))
    #expect(folders.files.count == (action == .save ? 1 : 0))
    await sharing.value
  }

  @Test("What changes during a slow save is not kept")
  func changeDuringSave() async throws {
    try await addImage()
    folders.whileWriting = {
      do { try await addImage() } catch { Issue.record(error) }
    }
    await controller.perform(BoardAction.save)
    #expect(folders.files.count == 1)
    #expect(controller.needsTimeToQuit)
  }
}
