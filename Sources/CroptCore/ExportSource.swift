/// Where an image leaves Cropt from. An Editor counts as its Thumbnail, because both have the same
/// image.
enum ExportSource: Hashable {
  case thumbnail(Thumbnail.ID)
  case board

  /// What the user calls it, in a message.
  var name: String {
    switch self {
    case .thumbnail: "capture"
    case .board: "Board"
    }
  }
}
