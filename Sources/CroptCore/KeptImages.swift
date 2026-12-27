/// The images that are still somewhere after Cropt quits: the user copied them as an image, saved
/// them or dropped them into another app.
///
/// A Pin does not count, because quitting closes it. Neither does a copied file, because quitting
/// deletes it.
@MainActor
final class KeptImages {
  private var images: Set<Export.ID> = []

  func insert(_ image: Export.ID) { images.insert(image) }

  func contains(_ image: Export.ID) -> Bool { images.contains(image) }
}
