import CoreGraphics

/// Decides where images go and how large they are. Nothing else changes their places.
///
/// This file has what the layouts share, and places in Free. `BoardPlacement+Rows.swift` has the
/// tidy layouts.
enum BoardPlacement {
  /// The space between two images, in points.
  static let gap: CGFloat = 24

  /// Puts `new` after the images already there, in their order.
  static func add(_ new: [BoardImage], to content: inout BoardContent) {
    guard content.layout.isTidy else {
      let start = startOfNew(after: content.images, in: content.tidyLayout)
      content.images += placed(new, in: content.tidyLayout, from: start)
      return
    }
    content.images += new
    append(new.map(\.id), to: &content.rows, in: content.tidyLayout)
    layOut(&content)
  }

  /// Arranges everything in `layout`. Free leaves the images as they are.
  static func choose(_ layout: BoardLayout, in content: inout BoardContent) {
    let wasTidy = content.layout.isTidy
    content.layout = layout
    guard layout.isTidy else { return }
    let order = (wasTidy ? content.rows : readingRows(of: content.images)).flatMap { $0 }
    content.tidyLayout = layout
    content.rows = []
    append(order, to: &content.rows, in: layout)
    layOut(&content)
  }

  /// Takes images away. In a tidy layout the others close the gap.
  static func remove(_ ids: Set<BoardImage.ID>, from content: inout BoardContent) {
    content.images.removeAll { ids.contains($0.id) }
    content.rows = without(ids, in: content.rows)
    layOut(&content)
  }

  /// Puts a copy after each image in `ids`, or beside it in Free, and gives the copies.
  static func duplicate(
    _ ids: Set<BoardImage.ID>, in content: inout BoardContent
  ) -> Set<BoardImage.ID> {
    let originals = content.images.filter { ids.contains($0.id) }
    var copies: Set<BoardImage.ID> = []
    for original in originals {
      var copy = original.copy()
      copies.insert(copy.id)
      if content.layout.isTidy {
        insert(copy.id, after: original.id, in: &content.rows)
      } else {
        copy.frame = copy.frame.offsetBy(dx: gap, dy: gap)
      }
      content.images.append(copy)
    }
    layOut(&content)
    return copies
  }

  // MARK: Free

  /// Moves images from the places in `start`, all by the same distance.
  static func move(
    _ start: [BoardImage.ID: CGRect], by distance: CGVector, in content: inout BoardContent
  ) {
    let group = start.values.reduce(CGRect.null) { $0.union($1) }
    // On half points, which are whole pixels at 2x, so images stay sharp.
    let place = CGPoint(
      x: ((group.minX + distance.dx) * 2).rounded() / 2,
      y: ((group.minY + distance.dy) * 2).rounded() / 2)
    for index in content.images.indices {
      guard let frame = start[content.images[index].id] else { continue }
      content.images[index].frame = frame.offsetBy(
        dx: place.x - group.minX, dy: place.y - group.minY)
    }
  }

  /// A row goes on along the top of the image it follows, and a column along its left side.
  private static func startOfNew(
    after images: [BoardImage], in layout: BoardLayout
  ) -> CGPoint {
    let all = images.reduce(CGRect.null) { $0.union($1.frame) }
    guard !all.isNull else { return .zero }
    switch layout {
    case .row:
      let last = images.max { $0.frame.maxX < $1.frame.maxX }
      return CGPoint(x: all.maxX + gap, y: last?.frame.minY ?? all.minY)
    case .column:
      let last = images.max { $0.frame.maxY < $1.frame.maxY }
      return CGPoint(x: last?.frame.minX ?? all.minX, y: all.maxY + gap)
    case .twoRows, .grid, .free:
      return CGPoint(x: all.minX, y: all.maxY + gap)
    }
  }

  /// `images` at the size they had on screen, in columns that are as wide as their widest image.
  private static func placed(
    _ images: [BoardImage], in layout: BoardLayout, from start: CGPoint
  ) -> [BoardImage] {
    let columns =
      switch layout {
      case .row: max(1, images.count)
      case .column: 1
      case .twoRows: max(1, (images.count + 1) / 2)
      case .grid, .free: max(1, Int(Double(images.count).squareRoot().rounded(.up)))
      }
    var widths = [CGFloat](repeating: 0, count: columns)
    for (index, image) in images.enumerated() {
      widths[index % columns] = max(widths[index % columns], image.frame.width)
    }
    var result = images
    var (x, y, height) = (start.x, start.y, CGFloat(0))
    for index in images.indices {
      if index % columns == 0, index > 0 {
        (x, y, height) = (start.x, y + height + gap, 0)
      }
      result[index].frame.origin = CGPoint(x: x, y: y)
      x += widths[index % columns] + gap
      height = max(height, images[index].frame.height)
    }
    return result
  }

  /// The way a person reads what they see. An image belongs to the row whose first image it mostly
  /// lies beside.
  static func readingRows(of images: [BoardImage]) -> BoardRows {
    var rows: [[BoardImage]] = []
    for image in images.sorted(by: { $0.frame.minY < $1.frame.minY }) {
      if let first = rows.last?.first,
        image.frame.minY < first.frame.midY || image.frame.midY < first.frame.maxY
      {
        rows[rows.count - 1].append(image)
      } else {
        rows.append([image])
      }
    }
    return rows.map { row in row.sorted { $0.frame.minX < $1.frame.minX }.map(\.id) }
  }
}
