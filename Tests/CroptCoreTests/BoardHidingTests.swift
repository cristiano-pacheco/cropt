import Accelerate
import CoreGraphics
import CroptCore
import Foundation
import Testing

/// What the user hides on the Board. Each test looks at the image that leaves Cropt.
@MainActor
@Suite("What is hidden on the Board never leaves Cropt")
struct BoardHidingTests {
  private let story = BoardStory()
  private var board: Board { story.board }
  private var tools: BoardTools { board.tools }

  /// The tools that hide, each on images shown smaller and larger.
  nonisolated static let cases: [(key: String, width: CGFloat)] = ["f", "b"].flatMap { key in
    [137, 311].map { (key, $0) }
  }

  // MARK: The images

  /// What nobody may see, in pixels of each image of 200 x 200.
  private let secrets = [
    CGRect(x: 110, y: 60, width: 90, height: 70), CGRect(x: 0, y: 60, width: 90, height: 70),
  ]

  /// Blue, with a secret in pure red and green for a Redaction, and in green for a Filled Rectangle.
  private func image(hiding secret: CGRect, from key: String) throws -> CGImage {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let canvas = unsafe CGContext(
      data: nil, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: space,
      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    let context = try #require(canvas)
    context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0.4, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
    for y in stride(from: secret.minY, to: secret.maxY, by: 2) {
      for x in stride(from: secret.minX, to: secret.maxX, by: 2) {
        let isRed = key == "b" && Int(x + y) % 4 == 0
        context.setFillColor(
          CGColor(srgbRed: isRed ? 1 : 0, green: isRed ? 0 : 1, blue: 0, alpha: 1))
        context.fill(CGRect(x: x, y: 198 - y, width: 2, height: 2))
      }
    }
    return try #require(context.makeImage())
  }

  /// Images side by side in Free, each `width` points wide.
  private func add(_ count: Int, for key: String, width: CGFloat = 200) async throws {
    board.choose(.row)
    board.choose(.free)
    try await story.cropt.addToBoard(
      try secrets.prefix(count).map { ImageFile(try image(hiding: $0, from: key)) })
    for index in 0..<count where width != 200 {
      board.select(id(index))
      board.resizeSelection(by: width - 200, at: Double(index) * 10)
      if index > 0 {
        board.nudgeSelection(by: CGVector(dx: width - 200, dy: 0), at: Double(index) * 10)
      }
    }
    #expect(try await leaks(key) > 100)
  }

  private func id(_ image: Int) -> BoardImage.ID { board.scene.pictures[image].id }
  private func frame(_ image: Int) -> CGRect { board.scene.pictures[image].frame }

  /// How many pixels of the Export show something of a secret. For a Filled Rectangle a trace is
  /// enough. The colours of a Redaction come from the average, so there only pure ones count.
  private func leaks(_ key: String) async throws -> Int {
    try await Self.count(in: story.cropt.copyBoard(), key)
  }

  /// Away from the main thread, which the other tests need.
  @concurrent
  private nonisolated static func count(in copy: CGImage, _ key: String) async throws -> Int {
    guard try mostDifference(in: copy, key) > (key == "f" ? 1 : 120) else { return 0 }
    return try KnownImage.rows(of: copy).joined().count {
      let (red, green) = (Int($0.red), Int($0.green))
      return key == "f" ? green > red + 1 : abs(green - red) > 120
    }
  }

  /// How much more green than red a pixel has at most, or for a Redaction also less. To look at each
  /// pixel by itself takes too long for a test of many steps.
  private nonisolated static func mostDifference(
    in copy: CGImage, _ key: String
  ) throws -> Float {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let canvas = unsafe CGContext(
      data: nil, width: copy.width, height: copy.height, bitsPerComponent: 8,
      bytesPerRow: copy.width * 4, space: space,
      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    let context = try #require(canvas)
    context.draw(copy, in: CGRect(x: 0, y: 0, width: copy.width, height: copy.height))
    let bytes = try unsafe #require(context.data).assumingMemoryBound(to: UInt8.self)
    let count = copy.width * copy.height
    var (red, green) = ([Float](repeating: 0, count: count), [Float](repeating: 0, count: count))
    unsafe vDSP_vfltu8(bytes, 4, &red, 1, vDSP_Length(count))
    unsafe vDSP_vfltu8(bytes + 1, 4, &green, 1, vDSP_Length(count))
    let difference = vDSP.subtract(green, red)
    return key == "f" ? vDSP.maximum(difference) : vDSP.maximumMagnitude(difference)
  }

  private func expectHidden(_ key: String, _ when: String) async throws {
    #expect(try await leaks(key) == 0, "\(when)")
  }

  // MARK: The pointer

  private func drag(_ key: String, _ start: CGPoint, _ end: CGPoint) {
    #expect(tools.chooseTool(withKey: key))
    board.press(at: start, zoom: 1)
    board.drag(
      to: CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2), zoom: 1, snaps: false)
    board.drag(to: end, zoom: 1, snaps: false)
    board.release()
  }

  /// Draws over the secrets of `images`. Where a pixel of the image is larger than one of the
  /// screen, it starts and ends in the middle of one, which has to be hidden as a whole.
  private func hide(_ images: ClosedRange<Int>, with key: String) {
    let scale = frame(0).width / 200
    let (first, last) = (secrets[images.lowerBound], secrets[images.upperBound])
    let inside = scale > 1 ? 0.4 : 0
    func place(_ x: CGFloat, _ y: CGFloat, on image: Int) -> CGPoint {
      CGPoint(x: frame(image).minX + x * scale, y: frame(image).minY + y * scale)
    }
    let start = place(first.minX + inside, first.minY + inside, on: images.lowerBound)
    let end = place(last.maxX - inside, last.maxY - inside, on: images.upperBound)
    func half(_ value: CGFloat, _ rule: FloatingPointRoundingRule) -> CGFloat {
      (value * 2).rounded(rule) / 2
    }
    drag(
      key, CGPoint(x: half(start.x, .down), y: half(start.y, .down)),
      CGPoint(x: half(end.x, .up), y: half(end.y, .up)))
    #expect(tools.chooseTool(withKey: "v"))
    board.stepBack()
  }

  private func move(_ image: Int, by distance: CGVector) {
    board.select(id(image))
    board.nudgeSelection(by: distance, at: 1000)
    board.select(id(image))
  }

  private func crop(_ image: Int, to area: CGRect?) throws {
    board.select(id(image))
    #expect(tools.chooseTool(withKey: "c"))
    let crop = try #require(board.crop)
    if let area {
      _ = crop.press(at: area.origin, tolerance: 1)
      crop.drag(to: CGPoint(x: area.maxX, y: area.maxY), with: .command)
      crop.release()
    } else {
      crop.resetCrop()
    }
    crop.applyCrop()
  }

  // MARK: Hidden pixels

  /// Everything the user can do with the images, one after the other.
  private func changeEverything(_ key: String, images: Int) async throws {
    try await expectHidden(key, "drawn")
    var steps = 0
    func check(_ when: String) async throws {
      steps += 1
      try await expectHidden(key, when)
    }
    for index in 0..<images {
      move(index, by: CGVector(dx: 13, dy: CGFloat(31 * (index + 1))))
      try await check("moved \(index)")
      board.resizeSelection(by: 45, at: 2000)
      try await check("resized \(index)")
      try crop(index, to: CGRect(x: 40, y: 71, width: 133, height: 40))
      try await check("cropped \(index)")
      try crop(index, to: CGRect(x: 20, y: 30, width: 161, height: 90))
      try await check("cropped wider \(index)")
      try crop(index, to: CGRect(x: 90, y: 140, width: 15, height: 50))
      try await check("cropped beside it \(index)")
      try crop(index, to: nil)
      try await check("the crop reset \(index)")
      move(index, by: CGVector(dx: 60, dy: -45))
      try await check("moved over another \(index)")
      board.bringSelectionToFront()
      try await check("in front \(index)")
      board.sendSelectionToBack()
      try await check("at the back \(index)")
    }
    board.selectAll()
    board.duplicateSelection()
    try await check("duplicated")
    for layout in [BoardLayout.row, .column, .twoRows, .grid, .free] {
      board.choose(layout)
      try await check("\(layout)")
    }
    for _ in 0..<steps where board.canUndo && board.scene.pictures.count >= images {
      if !(try await isHiddenAfterUndo(key)) { break }
    }
    while board.canRedo { board.redo() }
    try await expectHidden(key, "redone")
  }

  /// Undoes a step, unless that takes the hiding mark itself away.
  private func isHiddenAfterUndo(_ key: String) async throws -> Bool {
    board.undo()
    if board.scene.pictures.allSatisfy({ $0.image.content.annotations.isEmpty }) {
      board.redo()
      return false
    }
    try await expectHidden(key, "undone")
    return true
  }

  @Test("Over one image", arguments: cases)
  func one(key: String, width: CGFloat) async throws {
    try await add(1, for: key, width: width)
    hide(0...0, with: key)
    try await changeEverything(key, images: 1)
  }

  @Test("Across two images, as one step to undo", arguments: cases)
  func two(key: String, width: CGFloat) async throws {
    try await add(2, for: key, width: width)
    hide(0...1, with: key)
    #expect(board.scene.pictures.map(\.image.content.annotations.count) == [1, 1])
    try await expectHidden(key, "drawn")
    board.undo()
    #expect(board.scene.pictures.map(\.image.content.annotations.count) == [0, 0])
    board.redo()
    try await changeEverything(key, images: 2)
  }

  @Test("On the image beneath another too", arguments: ["f", "b"])
  func beneath(key: String) async throws {
    try await add(2, for: key)
    // The second lies on the first, with one secret on the other.
    move(1, by: CGVector(dx: frame(0).minX + 110 - frame(1).minX, dy: 0))
    let place = CGRect(x: frame(0).minX + 110, y: frame(0).minY + 60, width: 90, height: 70)
    drag(key, place.origin, CGPoint(x: place.maxX, y: place.maxY))
    try await expectHidden(key, "drawn")
    move(1, by: CGVector(dx: 300, dy: 20))
    try await expectHidden(key, "apart")
  }

  @Test("While the pointer still draws, and after it moves away", arguments: ["f", "b"])
  func moving(key: String) async throws {
    try await add(2, for: key)
    hide(0...0, with: key)
    let start = CGPoint(x: frame(0).minX + 150, y: frame(0).minY + 90)
    board.press(at: start, zoom: 1)
    // One part for the other image comes and goes.
    for x in [200.0, 201, 40] {
      board.drag(to: CGPoint(x: start.x + x, y: start.y), zoom: 1, snaps: false)
    }
    board.drag(to: start, zoom: 1, snaps: false)
    board.release()
    #expect(board.scene.pictures.map(\.image.content.annotations.count) == [1, 0])
    #expect(board.scene.pictures[0].image.content.annotations[0].bounds == secrets[0])
  }

  // MARK: Changed while a crop hides a part

  @Test(
    "A mark that is nudged while its image is cropped still hides all of it",
    arguments: ["f", "b"], [BoardLayout.row, .grid])
  func nudgedWhileCropped(key: String, layout: BoardLayout) async throws {
    try await add(2, for: key)
    board.choose(layout)
    hide(1...1, with: key)
    hide(0...0, with: key)
    try crop(0, to: CGRect(x: 10, y: 10, width: 140, height: 180))
    let count = board.scene.pictures[1].image.content.annotations.count
    for step in [-1.0, 1, -1, 1] {
      let image = frame(0)
      let place = CGPoint(x: image.minX + 120 * image.width / 140, y: image.midY)
      #expect(board.selectAnnotation(at: place, zoom: 1))
      board.nudgeSelection(by: CGVector(dx: 0, dy: step), at: 5000)
    }
    // It may hide something of the other image too, but only once.
    #expect(board.scene.pictures[1].image.content.annotations.count <= count + 1)
    try await expectHidden(key, "nudged")
    try crop(0, to: nil)
    try await expectHidden(key, "cropped wider")
    board.choose(.free)
    move(1, by: CGVector(dx: 300, dy: 0))
    try await expectHidden(key, "apart")
  }

  @Test(
    "A mark that is resized by its handles while its image is cropped still hides all of it",
    arguments: ["f", "b"], [BoxHandle.left, .top, .bottom, .topLeft, .bottomLeft])
  func resizedWhileCropped(key: String, handle: BoxHandle) async throws {
    try await add(2, for: key)
    board.choose(.row)
    hide(1...1, with: key)
    hide(0...0, with: key)
    // The other image comes nearer, beneath the part of the mark that the crop does not show.
    try crop(0, to: CGRect(x: 10, y: 10, width: 140, height: 180))
    let image = frame(0)
    let inside = CGPoint(x: image.minX + 120 * image.width / 140, y: image.midY)
    #expect(board.selectAnnotation(at: inside, zoom: 1))
    let before = try #require(board.scene.pictures[0].image.content.annotations.first).bounds
    let selected = try #require(board.selectedAnnotation)
    let place = try #require(selected.annotation.handles.first { $0.kind == .box(handle) })
      .position.applying(selected.toBoard)
    board.press(at: place, zoom: 1)
    // Away from the secret, so all of it has to stay hidden.
    let way = CGVector(
      dx: [.left, .topLeft, .bottomLeft].contains(handle) ? -9 : 0,
      dy: [.top, .topLeft].contains(handle) ? -9 : handle == .left ? 0 : 9)
    for part in [0.5, 1] {
      board.drag(
        to: CGPoint(x: place.x + way.dx * part, y: place.y + way.dy * part), zoom: 1, snaps: false)
    }
    board.release()
    let after = try #require(board.scene.pictures[0].image.content.annotations.first).bounds
    #expect(after.width > before.width || after.height > before.height, "it was resized")
    try await expectHidden(key, "resized")
    try crop(0, to: nil)
    try await expectHidden(key, "cropped wider")
    board.choose(.free)
    move(1, by: CGVector(dx: 300, dy: 0))
    try await expectHidden(key, "apart")
  }

  // MARK: Changed until it lies across two images

  /// How the user changes a mark on one image until it also hides the secret of the other.
  enum Change: CaseIterable { case move, resize, nudge }

  @Test(
    "A mark that is moved, resized or nudged across two images keeps hiding both",
    arguments: ["f", "b"], Change.allCases)
  func changedAcross(key: String, change: Change) async throws {
    for moved in 0...1 {
      let story = BoardHidingTests()
      try await story.changeAcross(key, change, thenMove: moved)
    }
  }

  private func changeAcross(_ key: String, _ change: Change, thenMove moved: Int) async throws {
    try await add(2, for: key)
    // Both secrets and the gap, as drawn in one go.
    let goal = CGRect(
      x: frame(0).minX + 110, y: frame(0).minY + 60, width: frame(1).minX - frame(0).minX - 20,
      height: 70)
    let start =
      change == .resize
      ? CGRect(x: goal.minX, y: goal.minY, width: 60, height: 70)
      : goal.offsetBy(dx: -100, dy: 0)
    drag(key, start.origin, CGPoint(x: start.maxX, y: start.maxY))
    #expect(tools.chooseTool(withKey: "v"))
    board.stepBack()
    let before = board.scene
    let inside = CGPoint(x: start.minX + 20, y: start.midY)
    switch change {
    case .move:
      board.press(at: inside, zoom: 1)
      // Back and forth, which must not make more parts.
      for x in [60.0, 100, 20, 130, 100] {
        board.drag(to: CGPoint(x: inside.x + x, y: inside.y), zoom: 1, snaps: false)
      }
      board.release()
    case .resize:
      #expect(board.selectAnnotation(at: inside, zoom: 1))
      let selected = try #require(board.selectedAnnotation)
      let handle = try #require(
        selected.annotation.handles.first { $0.kind == .box(.right) }
      ).position.applying(selected.toBoard)
      board.press(at: handle, zoom: 1)
      for x in [goal.maxX - 40, goal.maxX - 150, goal.maxX] {
        board.drag(to: CGPoint(x: x, y: handle.y), zoom: 1, snaps: false)
      }
      board.release()
    case .nudge:
      #expect(board.selectAnnotation(at: inside, zoom: 1))
      for x in [50.0, 50, -50, 50] {
        board.nudgeSelection(by: CGVector(dx: x, dy: 0), at: 3000)
      }
    }
    try await expectHidden(key, "\(change)")
    #expect(board.scene.pictures.map(\.image.content.annotations.count) == [1, 1])
    let after = board.scene
    board.undo()
    #expect(board.scene == before, "one step to undo")
    board.redo()
    #expect(board.scene == after)
    board.stepBack()
    move(moved, by: CGVector(dx: moved == 0 ? -60 : 60, dy: 150))
    try await expectHidden(key, "\(change), then moved image \(moved)")
    move(moved, by: CGVector(dx: 0, dy: 200))
    try await expectHidden(key, "\(change), then moved image \(moved) again")
  }

  /// Every run does the same. A failure says after which steps.
  /// `isMoved`: one mark that was moved across both images hides everything, instead of one each.
  @Test("After many steps in any order", arguments: ["f", "b"], [false, true])
  func anyOrder(key: String, isMoved: Bool) async throws {
    try await add(2, for: key)
    if isMoved {
      let goal = CGRect(
        x: frame(0).minX + 110, y: frame(0).minY + 60, width: frame(1).minX - frame(0).minX - 20,
        height: 70)
      let start = goal.offsetBy(dx: -100, dy: 0)
      drag(key, start.origin, CGPoint(x: start.maxX, y: start.maxY))
      #expect(tools.chooseTool(withKey: "v"))
      board.nudgeSelection(by: CGVector(dx: 100, dy: 0), at: 0)
      board.stepBack()
      try await expectHidden(key, "moved across")
    } else {
      hide(1...1, with: key)
      hide(0...0, with: key)
    }
    var random = FixedNumbers(state: 407)
    for round in 0..<12 {
      let start = board.scene
      var done: [String] = []
      for _ in 0..<8 {
        done.append(try change(using: &random))
        let count = try await leaks(key)
        #expect(count == 0, "round \(round): \(done.joined(separator: ", "))")
        if count > 0 { return }
      }
      while board.scene != start, board.canUndo { board.undo() }
      #expect(board.scene == start)
    }
  }

  /// One step that takes no mark away from what it hides.
  private func change(using random: inout FixedNumbers) throws -> String {
    let image = Int.random(in: 0..<board.scene.pictures.count, using: &random)
    switch Int.random(in: 0..<14, using: &random) {
    case 12, 13: return moveMarkAcross(from: image, using: &random)
    case 0...2:
      func whole(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &random) }
      let area = CGRect(
        x: whole(0...120), y: whole(0...120), width: whole(30...80), height: whole(30...80))
      try crop(image, to: area)
      return "crop \(image) to \(area)"
    case 3:
      try crop(image, to: nil)
      return "widen \(image)"
    case 4...6:
      let distances: [CGFloat] = [1, 7, 40]
      let distance = distances.randomElement(using: &random) ?? 1
      return nudgeMark(on: image, by: distance, using: &random)
    case 7:
      board.select(id(image))
      board.resizeSelection(by: .random(in: -40...60, using: &random), at: 0)
      return "resize \(image)"
    case 8:
      let layout = BoardLayout.allCases.randomElement(using: &random) ?? .row
      board.choose(layout)
      return "\(layout)"
    case 9:
      board.select(id(image))
      let isFront = Bool.random(using: &random)
      if isFront { board.bringSelectionToFront() } else { board.sendSelectionToBack() }
      return "\(image) to the \(isFront ? "front" : "back")"
    case 10 where board.scene.pictures.count < 4:
      board.select(id(image))
      board.duplicateSelection()
      return "duplicate \(image)"
    case 10:
      move(image, by: CGVector(dx: .random(in: -90...90, using: &random), dy: 30))
      return "move \(image)"
    default:
      let before = board.scene
      board.undo()
      // A mark that is not there hides nothing.
      board.redo()
      #expect(board.scene == before)
      return "undo and redo"
    }
  }

  /// Moves a mark that is seen on `image` until its middle lies between that one and another,
  /// and back again, so nothing stays uncovered on purpose.
  private func moveMarkAcross(from image: Int, using random: inout FixedNumbers) -> String {
    let others = board.scene.pictures.indices.filter { $0 != image }
    guard let other = others.randomElement(using: &random),
      let mark = board.scene.pictures[image].image.content.annotations
        .randomElement(using: &random)
    else { return "nothing" }
    let seen = board.scene.pictures[image].frame(of: mark.bounds).intersection(frame(image))
    board.stepBack()
    guard !seen.isEmpty,
      board.selectAnnotation(at: CGPoint(x: seen.midX, y: seen.midY), zoom: 1)
    else { return "nothing" }
    let before = board.scene
    let (from, to) = (frame(image), frame(other))
    let way = CGVector(
      dx: (from.midX + to.midX) / 2 - seen.midX, dy: (from.midY + to.midY) / 2 - seen.midY)
    for part in [1.0, -1] where part == 1 || board.scene != before {
      board.nudgeSelection(by: CGVector(dx: way.dx * part, dy: way.dy * part), at: 9000)
    }
    board.stepBack()
    return "across \(image) and \(other)"
  }

  /// Moves a mark that is seen on `image` away and back again.
  private func nudgeMark(
    on image: Int, by distance: CGFloat, using random: inout FixedNumbers
  ) -> String {
    let frame = frame(image)
    let marks = board.scene.pictures[image].image.content.annotations
    guard let mark = marks.randomElement(using: &random) else { return "nothing" }
    let seen = board.scene.pictures[image].frame(of: mark.bounds).intersection(frame)
    board.stepBack()
    guard !seen.isEmpty,
      board.selectAnnotation(at: CGPoint(x: seen.midX, y: seen.midY), zoom: 1)
    else { return "nothing" }
    let isAcross = Bool.random(using: &random)
    let step = Bool.random(using: &random) ? distance : -distance
    let before = board.scene
    // A Redaction that would leave every image stays where it is, so there is no way back.
    for way in [step, -step] where way == step || board.scene != before {
      board.nudgeSelection(by: CGVector(dx: isAcross ? way : 0, dy: isAcross ? 0 : way), at: 9000)
    }
    board.stepBack()
    return "nudge on \(image) by \(step) \(isAcross ? "across" : "down")"
  }
}

/// The same numbers in every run.
struct FixedNumbers: RandomNumberGenerator {
  var state: UInt64

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var value = state
    value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
    value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
    return value ^ (value >> 31)
  }
}

/// How the three tools work beside and above the images.
@MainActor
@Suite("Redaction, Filled Rectangle and Spotlight on the Board")
struct BoardCoveringTests {
  private let story = BoardStory()
  private var board: Board { story.board }
  private var tools: BoardTools { board.tools }
  private func frame(_ image: Int) -> CGRect { board.scene.pictures[image].frame }
  private var counts: [Int] { board.scene.pictures.map(\.image.content.annotations.count) }

  private func addFree(_ sizes: [(Int, Int)] = [(200, 200), (200, 200)]) async throws {
    board.choose(.row)
    board.choose(.free)
    try await story.add(sizes)
  }

  private func drag(_ key: String, _ start: CGPoint, _ end: CGPoint) {
    #expect(tools.chooseTool(withKey: key))
    board.press(at: start, zoom: 1)
    board.drag(to: end, zoom: 1, snaps: false)
    board.release()
  }

  private func draw(_ key: String, _ area: CGRect) {
    drag(key, area.origin, CGPoint(x: area.maxX, y: area.maxY))
  }

  private func write(_ text: String, at point: CGPoint) {
    #expect(tools.chooseTool(withKey: "t"))
    tools.restyle { $0.color = .red }
    drag("t", point, point)
    tools.write(text)
    board.stepBack()
  }

  /// The pixels of the Export in `area` of the Board.
  private func pixels(in area: CGRect) async throws -> [KnownImage.Pixel] {
    let page = board.scene.page
    let area = area.intersection(page)
    let rows = try KnownImage.rows(of: await story.cropt.copyBoard())
    return rows[Int(area.minY - page.minY)..<Int(area.maxY - page.minY)].flatMap {
      $0[Int(area.minX - page.minX)..<Int(area.maxX - page.minX)]
    }
  }

  private func isRed(_ pixel: KnownImage.Pixel) -> Bool {
    Int(pixel.red) > Int(pixel.green) + 60 && Int(pixel.red) > Int(pixel.blue) + 60
  }

  @Test("A Redaction hides an arrow between two images, and a later mark shows")
  func arrow() async throws {
    try await addFree()
    let y = frame(0).midY
    drag("a", CGPoint(x: frame(0).minX + 20, y: y), CGPoint(x: frame(1).midX, y: y))
    let area = CGRect(x: frame(0).minX + 60, y: y - 40, width: 100, height: 80)
    #expect(try await pixels(in: area).contains(where: isRed))
    draw("b", area)
    #expect(try await !pixels(in: area).contains(where: isRed))
    // The rest of the arrow stays.
    #expect(try await pixels(in: area.offsetBy(dx: 110, dy: 0)).contains(where: isRed))
    // A click there means the Redaction.
    #expect(board.selectAnnotation(at: CGPoint(x: area.midX, y: y), zoom: 1))
    board.deleteSelection()
    #expect(try await pixels(in: area).contains(where: isRed))
    board.undo()
    draw("r", area.insetBy(dx: 20, dy: 20))
    #expect(try await pixels(in: area).contains(where: isRed))
  }

  @Test("A Redaction hides what another image shows beyond its edge")
  func besideAnother() async throws {
    try await addFree()
    // Beside the second image, and then over the first one.
    write("SECRET", at: CGPoint(x: frame(1).minX + 40, y: frame(1).maxY + 10))
    board.select(board.scene.pictures[1].id)
    board.nudgeSelection(by: CGVector(dx: frame(0).minX - frame(1).minX, dy: -160), at: 0)
    let area = CGRect(x: frame(0).minX, y: frame(1).maxY + 1, width: 200, height: 100)
    #expect(try await pixels(in: area).contains(where: isRed))
    draw("b", area)
    #expect(try await !pixels(in: area).contains(where: isRed))
  }

  @Test("A Filled Rectangle hides titles and arrows beside the images")
  func beside() async throws {
    try await addFree()
    let gap = CGRect(
      x: frame(0).maxX - 50, y: frame(0).midY - 40, width: 100 + frame(1).minX - frame(0).maxX,
      height: 80)
    write("SECRET", at: CGPoint(x: frame(0).minX, y: frame(0).maxY + 150))
    let title = CGRect(x: frame(0).minX - 5, y: frame(0).maxY + 140, width: 300, height: 80)
    drag(
      "a", CGPoint(x: frame(0).midX, y: gap.midY), CGPoint(x: frame(1).midX, y: gap.midY))
    #expect(try await pixels(in: title).contains(where: isRed))

    #expect(tools.chooseTool(withKey: "f"))
    tools.restyle { $0.color = .black }
    draw("f", gap)
    draw("f", title)
    for area in [gap, title] {
      #expect(try await pixels(in: area).allSatisfy { [$0.red, $0.green, $0.blue] == [0, 0, 0] })
    }
    // Another one on it shows.
    tools.restyle { $0.color = .red }
    draw("f", gap.insetBy(dx: 10, dy: 10))
    #expect(try await pixels(in: gap.insetBy(dx: 10, dy: 10)).allSatisfy(isRed))
  }

  @Test("A Redaction and a Spotlight beside the images do nothing", arguments: ["b", "s"])
  func nothing(key: String) async throws {
    try await addFree()
    let image = frame(0)
    draw(key, CGRect(x: image.minX, y: image.maxY + 100, width: 80, height: 50))
    #expect(counts == [0, 0] && board.scene.overlays.isEmpty)
    #expect(tools.selectedAnnotation == nil)
    // No step for it: undo takes the images away.
    board.undo()
    #expect(board.scene.pictures.isEmpty)
    board.redo()

    draw(key, CGRect(x: image.minX + 20, y: image.minY + 20, width: 80, height: 50))
    #expect(counts == [1, 0])
    let before = board.scene
    let start = CGPoint(x: image.minX + 60, y: image.minY + 45)
    drag("v", start, CGPoint(x: start.x, y: start.y + 400))
    #expect(board.scene == before)
  }

  @Test("A Redaction looks the same on a copy and after its image was moved and resized")
  func sameKey() async throws {
    try await addFree([(200, 200)])
    let area = CGRect(x: frame(0).minX + 30, y: frame(0).minY + 30, width: 100, height: 90)
    draw("b", area)
    let before = try await pixels(in: frame(0))
    board.selectAll()
    board.nudgeSelection(by: CGVector(dx: 70, dy: 30), at: 0)
    board.resizeSelection(by: 100, at: 10)
    board.resizeSelection(by: -100, at: 20)
    #expect(try await pixels(in: frame(0)) == before)
    board.duplicateSelection()
    board.nudgeSelection(by: CGVector(dx: 400, dy: 0), at: 30)
    #expect(try await pixels(in: frame(1)) == before)
  }

  @Test("A Spotlight darkens its own image only, and shows nothing that is hidden")
  func spotlight() async throws {
    try await addFree()
    let area = CGRect(x: frame(0).minX + 40, y: frame(0).minY + 40, width: 80, height: 80)
    draw("b", area)
    let hidden = try await pixels(in: area)
    let other = try await pixels(in: frame(1))
    draw("s", area.insetBy(dx: -10, dy: -10))
    #expect(try await pixels(in: area) == hidden)
    #expect(try await pixels(in: frame(1)) == other)
    let corner = CGRect(x: frame(0).minX + 20, y: frame(0).midY, width: 1, height: 1)
    #expect(try await pixels(in: corner)[0].blue < 40)
  }

  @Test("What lies beside an image stays when something is hidden on it", arguments: ["b", "f"])
  func besideHidden(key: String) async throws {
    try await addFree([(200, 200)])
    let image = frame(0)
    write("CAPTION", at: CGPoint(x: image.minX + 10, y: image.maxY + 10))
    drag(
      "a", CGPoint(x: image.maxX + 100, y: image.midY),
      CGPoint(x: image.maxX - 60, y: image.midY))
    let caption = CGRect(x: image.minX, y: image.maxY + 1, width: 200, height: 40)
    let arrow = CGRect(x: image.maxX + 1, y: image.midY - 20, width: 90, height: 40)
    let before = [try await pixels(in: caption), try await pixels(in: arrow)]
    #expect(before.allSatisfy { $0.contains(where: isRed) })
    draw(key, CGRect(x: image.minX + 20, y: image.minY + 20, width: 60, height: 60))
    #expect(try await [pixels(in: caption), pixels(in: arrow)] == before)
  }

  @Test("A crop leaves a Filled Rectangle over what it hides beside the image", arguments: [80, 5])
  func croppedBeside(distance: CGFloat) async throws {
    try await addFree([(200, 200)])
    let image = frame(0)
    write("SECRET", at: CGPoint(x: image.maxX + distance, y: image.midY))
    #expect(tools.chooseTool(withKey: "f"))
    tools.restyle { $0.color = .black }
    draw("f", CGRect(x: image.maxX - 20, y: image.midY - 30, width: 420, height: 90))
    func reds() async throws -> Int {
      try KnownImage.rows(of: await story.cropt.copyBoard()).joined().count(where: isRed)
    }
    #expect(try await reds() == 0)
    var counts: [Int] = []
    for width in [140.0, nil, 140, nil] {
      board.select(board.scene.pictures[0].id)
      #expect(tools.chooseTool(withKey: "c"))
      let crop = try #require(board.crop)
      if let width {
        _ = crop.press(at: CGPoint(x: 10, y: 10), tolerance: 1)
        crop.drag(to: CGPoint(x: 10 + width, y: 190), with: .command)
        crop.release()
      } else {
        crop.resetCrop()
      }
      crop.applyCrop()
      #expect(try await reds() == 0)
      counts.append(board.scene.overlays.count)
    }
    // Doing it again adds nothing.
    #expect(counts[0] == counts[2] && counts[1] == counts[3])
  }

  @Test(
    "A Filled Rectangle changed until it lies across two images also hides the caption of the other",
    arguments: BoardHidingTests.Change.allCases, [0, 1])
  func changedOverCaption(change: BoardHidingTests.Change, moved: Int) async throws {
    try await addFree()
    write("SECRET", at: CGPoint(x: frame(1).minX + 60, y: frame(1).maxY + 15))
    let goal = CGRect(
      x: frame(0).minX + 100, y: frame(0).maxY - 40,
      width: frame(1).maxX + 20 - frame(0).minX - 100, height: 100)
    let way = frame(1).minX - frame(0).minX
    #expect(tools.chooseTool(withKey: "f"))
    tools.restyle { $0.color = .black }
    draw(
      "f",
      change == .resize
        ? CGRect(x: goal.minX, y: goal.minY, width: 60, height: 100)
        : goal.offsetBy(dx: -way, dy: 0))
    #expect(tools.chooseTool(withKey: "v"))
    board.stepBack()
    func reds() async throws -> Int {
      try KnownImage.rows(of: await story.cropt.copyBoard()).joined().count(where: isRed)
    }
    #expect(try await reds() > 100)
    let before = board.scene
    let inside = CGPoint(x: frame(0).minX + 110, y: goal.minY + 20)
    #expect(board.selectAnnotation(at: inside, zoom: 1))
    switch change {
    case .move: drag("v", inside, CGPoint(x: inside.x + way, y: inside.y))
    case .resize:
      let selected = try #require(board.selectedAnnotation)
      let handle = try #require(selected.annotation.handles.first { $0.kind == .box(.right) })
        .position.applying(selected.toBoard)
      drag("v", handle, CGPoint(x: goal.maxX, y: handle.y))
    case .nudge:
      for part in [0.5, 0.5, -0.5, 0.5] {
        board.nudgeSelection(by: CGVector(dx: way * part, dy: 0), at: 0)
      }
    }
    #expect(try await reds() == 0)
    // Back and forth adds nothing, and a click on the other image means the whole mark.
    let after = board.scene
    let whole = board.selectedAnnotation?.annotation.id
    board.stepBack()
    #expect(board.selectAnnotation(at: CGPoint(x: frame(1).midX, y: goal.minY + 20), zoom: 1))
    #expect(board.selectedAnnotation?.annotation.id == whole)
    for step in [-3.0, 3, -3, 3] {
      board.nudgeSelection(by: CGVector(dx: 0, dy: step), at: 5000)
    }
    #expect(counts == after.pictures.map(\.image.content.annotations.count))
    #expect(board.scene.overlays.count == after.overlays.count)
    board.undo()
    board.undo()
    #expect(board.scene == before)
    board.redo()
    #expect(board.scene == after)

    board.select(board.scene.pictures[moved].id)
    board.nudgeSelection(by: CGVector(dx: moved == 0 ? -80 : 80, dy: 250), at: 9000)
    #expect(try await reds() == 0, "moved image \(moved)")
  }

  @Test("A later Highlighter lies on an arrow between two images")
  func highlighter() async throws {
    try await addFree()
    let y = frame(0).midY
    drag("a", CGPoint(x: frame(0).minX + 20, y: y), CGPoint(x: frame(1).midX, y: y))
    let area = CGRect(x: frame(0).minX + 60, y: y - 1, width: 50, height: 2)
    let before = try await pixels(in: area)
    #expect(before.contains(where: isRed))
    drag("h", CGPoint(x: frame(0).minX + 30, y: y), CGPoint(x: frame(0).minX + 150, y: y))
    #expect(try await zip(pixels(in: area), before).allSatisfy { $0 != $1 })
  }
}
