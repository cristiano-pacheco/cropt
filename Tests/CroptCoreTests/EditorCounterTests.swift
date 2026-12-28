import CoreGraphics
import CroptCore
import Testing

/// Places Counters as the user does and looks at the Export.
@MainActor
@Suite("Counters")
struct EditorCounterTests {
  /// Where the tests place up to three Counters of 40 pixels.
  private let places: [(x: CGFloat, y: CGFloat)] = [(30, 30), (100, 80), (160, 130)]

  /// A desk with a Counter at each of `places`, placed in that order.
  private func desk(at places: [(x: CGFloat, y: CGFloat)]) async throws -> WritingDesk {
    let desk = try await WritingDesk()
    #expect(desk.editor.chooseTool(withKey: "n"))
    desk.editor.restyle {
      $0.thickness = 40
      $0.leastOutline = nil
    }
    for place in places { desk.click(place.x, place.y) }
    return desk
  }

  /// The pixels of the Counter of 40 pixels in the middle of `place`.
  private func counter(
    at place: (x: CGFloat, y: CGFloat), in rows: [[KnownImage.Pixel]]
  ) -> [[KnownImage.Pixel]] {
    let (x, y) = (Int(place.x), Int(place.y))
    return rows[(y - 20)..<(y + 20)].map { Array($0[(x - 20)..<(x + 20)]) }
  }

  private func select(_ place: (x: CGFloat, y: CGFloat), on desk: WritingDesk) {
    desk.editor.choose(.select)
    desk.click(place.x, place.y)
  }

  @Test("A click places a Counter around the pointer, selected, in one step to undo")
  func click() async throws {
    let desk = try await desk(at: [places[1]])

    #expect(try await desk.inkArea() == CGRect(x: 80, y: 60, width: 40, height: 40))
    #expect(desk.editor.selectedAnnotation != nil)
    #expect(desk.editor.content.annotations.count == 1)

    desk.editor.undo()
    #expect(try await desk.inkArea() == .null)
    #expect(!desk.editor.canUndo)
    desk.editor.redo()
    #expect(try await desk.inkArea() == CGRect(x: 80, y: 60, width: 40, height: 40))
  }

  @Test("Each new Counter shows another number, in the order they were placed")
  func sequence() async throws {
    let all = try await desk(at: places)
    let rows = try await all.export()
    let numbers = places.map { counter(at: $0, in: rows) }
    #expect(numbers[0] != numbers[1])
    #expect(numbers[1] != numbers[2])
    #expect(numbers[0] != numbers[2])

    // The order counts, not the place.
    let backwards = try await desk(at: places.reversed())
    let other = try await backwards.export()
    #expect(places.reversed().map { counter(at: $0, in: other) } == numbers)
  }

  @Test("What is between two Counters does not count")
  func otherKinds() async throws {
    let expected = try await desk(at: [places[0], places[1]]).export()
    let mixed = try await desk(at: [places[0]])
    mixed.editor.chooseTool(withKey: "r")
    mixed.editor.drag(from: CGPoint(x: 5, y: 100), to: CGPoint(x: 40, y: 150))
    mixed.editor.chooseTool(withKey: "n")
    mixed.click(places[1].x, places[1].y)
    let rows = try await mixed.export()
    #expect(counter(at: places[1], in: rows) == counter(at: places[1], in: expected))
  }

  @Test("Deleting a Counter closes the gap, and undo brings every number back")
  func delete() async throws {
    let desk = try await desk(at: places)
    let before = try await desk.export()

    select(places[0], on: desk)
    desk.editor.deleteSelection()

    // The second and the third are now what two Counters placed there would be.
    let two = try await self.desk(at: [places[1], places[2]]).export()
    #expect(try await desk.export() == two)

    desk.editor.undo()
    #expect(try await desk.export() == before)
    desk.editor.redo()
    #expect(try await desk.export() == two)
  }

  @Test("After a deletion, the next Counter follows on from the last one")
  func continueAfterDeletion() async throws {
    let desk = try await desk(at: places)
    select(places[1], on: desk)
    desk.editor.deleteSelection()
    desk.editor.chooseTool(withKey: "n")
    desk.click(places[1].x, places[1].y)

    let expected = try await self.desk(at: [places[0], places[2], places[1]]).export()
    #expect(try await desk.export() == expected)
  }

  @Test("A Counter that the crop leaves out still counts, so a crop changes no number")
  func crop() async throws {
    let desk = try await desk(at: [places[0], places[1]])
    let before = try await desk.export()
    desk.editor.choose(.crop)
    desk.editor.drag(from: CGPoint(x: 60, y: 50), to: CGPoint(x: 190, y: 150))
    desk.editor.choose(.select)

    let rows = try await desk.export()
    #expect(
      counter(at: (places[1].x - 60, places[1].y - 50), in: rows)
        == counter(at: places[1], in: before))
  }

  @Test("A Counter follows the pointer until the release")
  func placeWithADrag() async throws {
    let desk = try await desk(at: [])
    desk.editor.drag(from: CGPoint(x: 30, y: 30), to: CGPoint(x: 100, y: 80))
    #expect(try await desk.export() == self.desk(at: [places[1]]).export())
  }

  @Test("A click beside the image places the Counter on its edge, where it can be seen")
  func clickOutside() async throws {
    let desk = try await desk(at: [])
    desk.click(-15, 80)
    #expect(try await desk.inkArea() == CGRect(x: 0, y: 60, width: 20, height: 40))
  }

  @Test("A Counter can be moved, resized from a corner and recoloured, one step to undo each")
  func change() async throws {
    let desk = try await desk(at: [places[1]])
    let before = try await desk.export()
    desk.editor.choose(.select)

    desk.editor.drag(from: CGPoint(x: 100, y: 80), to: CGPoint(x: 110, y: 90))
    #expect(try await desk.inkArea() == CGRect(x: 90, y: 70, width: 40, height: 40))
    desk.editor.undo()

    desk.editor.drag(from: CGPoint(x: 80, y: 60), to: CGPoint(x: 60, y: 40))
    #expect(try await desk.inkArea() == CGRect(x: 60, y: 40, width: 60, height: 60))
    desk.editor.undo()

    // From the toolbar, it grows around its middle.
    desk.editor.restyle { $0.thickness = 64 }
    #expect(try await desk.inkArea() == CGRect(x: 68, y: 48, width: 64, height: 64))
    desk.editor.undo()

    desk.editor.restyle { $0.color = .black }
    #expect(try await desk.export()[80][83] == KnownImage.Pixel(red: 0, green: 0, blue: 0))
    desk.editor.undo()
    #expect(try await desk.export() == before)
  }

  @Test("The number is readable on every colour of the toolbar, and stays inside the circle")
  func readable() async throws {
    let desk = try await desk(at: Array(repeating: places[1], count: 100))
    for (name, color) in AnnotationColor.palette {
      desk.editor.restyle { $0.color = color }
      let rows = counter(at: places[1], in: try await desk.export())
      let background = rows[20][2]
      let differences = rows[20].map {
        abs(Int($0.red) - Int(background.red)) + abs(Int($0.green) - Int(background.green))
          + abs(Int($0.blue) - Int(background.blue))
      }
      #expect(try #require(differences[4..<36].max()) > 250, "\(name)")
      #expect(rows[20][1...3].allSatisfy { $0 == background }, "\(name)")
      #expect(rows[20][36...38].allSatisfy { $0 == background }, "\(name)")
    }
  }

  @Test("Counters have their own style, which the shapes do not change")
  func ownStyle() async throws {
    let desk = try await WritingDesk()
    desk.editor.chooseTool(withKey: "r")
    desk.editor.restyle { $0.thickness = 2 }
    desk.editor.chooseTool(withKey: "n")
    #expect(desk.editor.styleControls.hasColor)
    #expect(desk.editor.styleControls.sizes?.title == "Size")
    #expect(desk.editor.style.thickness > 10)
  }
}
