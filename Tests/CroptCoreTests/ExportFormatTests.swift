import CoreGraphics
import CroptCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@MainActor
@Suite("Format and hidden data of what leaves Cropt")
struct ExportFormatTests {
  private static let display = Display(id: 1, size: CGSize(width: 100, height: 50), scale: 1)
  private static let wholeDisplay = CGRect(origin: .zero, size: display.size)
  private let folders = InMemorySaveFolders()
  private let disk = InMemoryTemporaryFiles()

  /// Captures the whole of a display that shows `image`.
  private func capture(
    _ image: CGImage, as format: ImageFormat, settings: InMemorySettings? = nil
  ) async -> InMemoryCropt {
    let cropt = InMemoryCropt(
      screen: InMemoryScreen(images: [1: image]), temporaryFiles: disk, saveFolders: folders,
      settings: settings)
    cropt.controller.settings[.imageFormat] = format
    await cropt.capture(Self.wholeDisplay, on: Self.display)
    return cropt
  }

  private func type(of data: Data) throws -> String {
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    return try #require(CGImageSourceGetType(source)) as String
  }

  // MARK: Format

  @Test("Choosing JPG changes saved and dragged files, and lasts after Cropt restarts")
  func jpg() async throws {
    let settings = InMemorySettings()
    let image = try KnownImage.make(width: 100, height: 50, blue: 90)
    let cropt = await capture(image, as: .jpg, settings: settings)

    try await cropt.saveNewestThumbnail()
    let id = try #require(cropt.quickAccess.thumbnails.first?.id)
    let dragged = try #require(cropt.controller.fileForDragging(id))

    let (path, saved) = try #require(folders.files.first)
    #expect(path.hasSuffix("/Cropt 2026-12-27 at 14.05.09.jpg"))
    #expect(dragged.lastPathComponent == "Cropt 2026-12-27 at 14.05.09.jpg")
    #expect(cropt.controller.exampleFileName.hasSuffix(".jpg"))
    for data in [saved, try #require(disk.files[dragged])] {
      #expect(try type(of: data) == UTType.jpeg.identifier)
      let pixels = try KnownImage.rows(of: KnownImage.decode(data))
      #expect(pixels.count == 50)
      let pixel = try #require(pixels[25].dropFirst(60).first)
      #expect(isClose(pixel, KnownImage.Pixel(red: 60, green: 25, blue: 90)))
    }
    #expect(InMemoryCropt(settings: settings).controller.settings[.imageFormat] == .jpg)
  }

  @Test("PNG is the format until the user changes it")
  func defaultFormat() {
    #expect(InMemoryCropt().controller.settings[.imageFormat] == .png)
    #expect(ImageFormat.allCases.map(\.title) == ["PNG", "JPG"])
  }

  @Test("Transparent parts turn white in a JPG, which cannot be transparent")
  func jpgOnWhite() async throws {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let clear = try KnownImage.make(
      width: 100, height: 50, filledWith: CGColor(red: 0, green: 0, blue: 0, alpha: 0), in: space)
    let cropt = await capture(clear, as: .jpg)

    try await cropt.saveNewestThumbnail()

    let saved = try #require(folders.files.values.first)
    let pixel = try #require(KnownImage.rows(of: KnownImage.decode(saved)).first?.first)
    #expect(isClose(pixel, KnownImage.Pixel(red: 255, green: 255, blue: 255)))
  }

  // MARK: Hidden data

  @Test("The colour profile of a display, which can name its owner, does not leave the app")
  func displayProfile() async throws {
    // An iPad used as a display gives its own name to the profile, such as "Ana's iPad".
    let owner = "Ana's iPad"
    let space = try colorSpace(called: owner)
    #expect(mentions(owner, try #require(space.copyICCData() as Data?)))
    let color = CGColor(srgbRed: 0.8, green: 0.4, blue: 0.2, alpha: 1)
    let image = try KnownImage.make(width: 100, height: 50, filledWith: color, in: space)
    let expected = try #require(KnownImage.rows(of: image).first?.first)

    for format in ImageFormat.allCases {
      folders.files = [:]
      let cropt = await capture(image, as: format)
      try await cropt.saveNewestThumbnail()
      let copied = try await cropt.copyNewestThumbnail()

      let saved = try KnownImage.decode(try #require(folders.files.values.first))
      for image in [saved, copied] {
        let profile = try #require(image.colorSpace?.copyICCData() as Data?)
        #expect(!mentions(owner, profile))
        let pixel = try #require(KnownImage.rows(of: image).first?.first)
        #expect(isClose(pixel, expected), "The colours stay the same")
      }
    }
  }

  @Test("Files describe only the image", arguments: ImageFormat.allCases)
  func metadata(format: ImageFormat) async throws {
    let cropt = await capture(try KnownImage.make(width: 100, height: 50), as: format)
    try await cropt.saveNewestThumbnail()
    let saved = try #require(folders.files.values.first)

    let source = try #require(CGImageSourceCreateWithData(saved as CFData, nil))
    let properties = try #require(
      CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
    // Everything that holds text must be one of these harmless values.
    #expect(Set(texts(in: properties)).isSubset(of: ["RGB", "sRGB IEC61966-2.1"]))
    #expect(
      CGImageSourceCopyMetadataAtIndex(source, 0, nil).map(tagNames)?.isSubset(
        of: Self.harmlessTags) ?? true)
  }

  /// Sizes, colours and the version of the metadata format.
  private static let harmlessTags: Set<String> = [
    "PixelXDimension", "PixelYDimension", "ColorSpace", "ExifVersion", "FlashPixVersion",
    "ComponentsConfiguration", "SceneCaptureType", "XResolution", "YResolution", "ResolutionUnit",
    "Orientation", "InterlaceType", "Gamma", "sRGBIntent", "Chromaticities",
  ]

  private func tagNames(of metadata: CGImageMetadata) -> Set<String> {
    let tags = CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag] ?? []
    return Set(tags.compactMap { CGImageMetadataTagCopyName($0) as String? })
  }

  private func texts(in value: Any) -> [String] {
    switch value {
    case let text as String: [text]
    case let list as [Any]: list.flatMap(texts)
    case let dictionary as [String: Any]: dictionary.values.flatMap(texts)
    default: []
    }
  }

  /// A Display P3 profile with another name of the same length and slightly other colours. With
  /// the same colours, macOS would notice and write the standard profile by itself.
  private func colorSpace(called name: String) throws -> CGColorSpace {
    let displayP3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
    var profile = try #require(displayP3.copyICCData() as Data?)
    let original = try #require("Display P3".data(using: .utf16BigEndian))
    let replacement = try #require(name.data(using: .utf16BigEndian))
    // A profile counts bytes, so another length would break it.
    try #require(replacement.count == original.count)
    while let place = profile.range(of: original) {
      profile.replaceSubrange(place, with: replacement)
    }
    // The brightness curve starts 12 bytes into its entry, as a whole part and a fraction.
    let curve = try #require(profile.range(of: Data("para".utf8), options: .backwards))
    let fraction = curve.lowerBound + 14
    profile.replaceSubrange(fraction..<(fraction + 2), with: [0x20, 0x00])
    return try #require(CGColorSpace(iccData: profile as CFData))
  }

  /// Whether `data` holds `name`, in either of the ways colour profiles write text.
  private func mentions(_ name: String, _ data: Data) -> Bool {
    [String.Encoding.utf8, .utf16BigEndian].contains { encoding in
      name.data(using: encoding).map { data.range(of: $0) != nil } ?? false
    }
  }

  private func isClose(_ one: KnownImage.Pixel, _ other: KnownImage.Pixel) -> Bool {
    zip([one.red, one.green, one.blue], [other.red, other.green, other.blue])
      .allSatisfy { abs(Int($0) - Int($1)) <= 4 }
  }
}
