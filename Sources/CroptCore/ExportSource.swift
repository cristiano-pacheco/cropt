/// Where an image leaves Cropt from. An Editor counts as its Thumbnail, because both have the same
/// image.
enum ExportSource: Hashable {
  case thumbnail(Thumbnail.ID)
}
