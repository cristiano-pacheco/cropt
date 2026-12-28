import CroptCore
import Foundation
import Testing

@testable import CroptApp

@Suite("Writing a saved file")
struct NewFileTests {
  private let image = Data("the image".utf8)
  private let original = Data("original".utf8)

  @Test("A large image arrives complete")
  func large() throws {
    let folder = try ScratchFolder()
    let data = Data((0..<5_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })

    try NewFile(at: folder.file("A.png")).write(data)

    #expect(try Data(contentsOf: folder.file("A.png")) == data)
  }

  @Test("Everyone may read the file, and only the user may write in it")
  func permissions() throws {
    let folder = try ScratchFolder()

    try NewFile(at: folder.file("A.png")).write(image)

    let path = folder.file("A.png").path(percentEncoded: false)
    let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
    #expect(mode == 0o644)
  }

  @Test("A file swapped for a link does not lead Cropt to another file")
  func swappedForLink() throws {
    let folder = try ScratchFolder()
    let (name, other) = (folder.file("A.png"), folder.file("other"))
    try original.write(to: other)

    let file = try NewFile(at: name)
    try FileManager.default.removeItem(at: name)
    try FileManager.default.createSymbolicLink(at: name, withDestinationURL: other)
    try file.write(image)

    #expect(try Data(contentsOf: other) == original)
  }

  @Test("A name that is taken stays as it is", arguments: Taken.allCases)
  func taken(by kind: Taken) throws {
    let folder = try ScratchFolder()
    let (name, other) = (folder.file("A.png"), folder.file("other"))
    switch kind {
    case .file:
      try original.write(to: name)
    case .folder:
      try FileManager.default.createDirectory(at: name, withIntermediateDirectories: false)
    case .link:
      try original.write(to: other)
      try FileManager.default.createSymbolicLink(at: name, withDestinationURL: other)
    case .brokenLink:
      try FileManager.default.createSymbolicLink(at: name, withDestinationURL: other)
    }
    let before = try folder.names

    #expect(throws: SaveFolderError.nameTaken) { try NewFile(at: name).write(image) }

    #expect(try folder.names == before)
    if kind == .file || kind == .link { #expect(try Data(contentsOf: name) == original) }
  }

  enum Taken: CaseIterable { case file, folder, link, brokenLink }

  @Test("Cropt asks for another folder when this one cannot be used")
  func unavailable() throws {
    let folder = try ScratchFolder()
    try original.write(to: folder.file("file"))
    let locked = folder.file("locked")
    try FileManager.default.createDirectory(
      at: locked, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o500])
    let places = [
      folder.file("missing"), folder.file("file"), locked,
      // The volume of macOS, which is read-only.
      URL(filePath: "/"),
    ]

    for place in places {
      #expect(throws: SaveFolderError.unavailable, "\(place.lastPathComponent)") {
        try NewFile(at: place.appending(component: "A.png")).write(image)
      }
    }
  }

  @Test("A name that is too long fails, because another folder would not help")
  func longName() throws {
    let folder = try ScratchFolder()

    #expect(throws: SaveFolderError.failed) {
      try NewFile(at: folder.file(String(repeating: "a", count: 256))).write(image)
    }
  }

  @Test("Giving up leaves nothing behind")
  func discarding() throws {
    let folder = try ScratchFolder()

    try NewFile(at: folder.file("A.png")).discard()

    #expect(try folder.names == [])
  }

  @Test("Giving up leaves a file or folder that took the name")
  func discardingAfterSwap() throws {
    let folder = try ScratchFolder()
    let (first, second) = (folder.file("A.png"), folder.file("B.png"))

    let file = try NewFile(at: first)
    try FileManager.default.removeItem(at: first)
    try original.write(to: first)
    file.discard()
    let other = try NewFile(at: second)
    try FileManager.default.removeItem(at: second)
    try FileManager.default.createDirectory(at: second, withIntermediateDirectories: false)
    try original.write(to: second.appending(component: "inside"))
    other.discard()

    #expect(try Data(contentsOf: first) == original)
    #expect(try Data(contentsOf: second.appending(component: "inside")) == original)
  }
}

/// A folder of its own for each test, gone when the test ends.
private final class ScratchFolder {
  private let url = FileManager.default.temporaryDirectory
    .appending(component: "CroptAppTests-\(UUID().uuidString)", directoryHint: .isDirectory)

  init() throws {
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }

  deinit { try? FileManager.default.removeItem(at: url) }

  func file(_ name: String) -> URL { url.appending(component: name) }

  var names: [String] {
    get throws {
      try FileManager.default.contentsOfDirectory(atPath: url.path(percentEncoded: false)).sorted()
    }
  }
}
