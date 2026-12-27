/// Where an image leaves Cropt from.
enum ExportSource: Hashable {
  case thumbnail(Thumbnail.ID)
  case editor(Editor.ID)
}
