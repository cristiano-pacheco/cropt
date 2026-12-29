import AppKit
import CroptCore

/// The lines that show what an image snapped to, and its size while the user resizes it.
///
/// It lies in the layer of the Board, whose y grows downwards, and divides every length by the zoom,
/// so all of it keeps its size on screen.
final class BoardGuideLayer: CALayer {
  private let halo = CAShapeLayer()
  private let line = CAShapeLayer()
  private let pill = CALayer()
  private let text = CATextLayer()

  private static let textHeight: CGFloat = 15

  override init() {
    super.init()
    halo.strokeColor = DesignColor.accentHalo.nsColor.cgColor
    line.strokeColor = DesignColor.guide.nsColor.cgColor
    pill.backgroundColor = DesignColor.surface.nsColor.cgColor
    pill.cornerRadius = 6
    pill.shadowOpacity = 0.3
    pill.shadowRadius = 2
    pill.shadowOffset = CGSize(width: 0, height: 1)
    text.font = OverlayLabel.font
    text.fontSize = OverlayLabel.font.pointSize
    text.foregroundColor = DesignColor.text.nsColor.cgColor
    text.alignmentMode = .center
    pill.addSublayer(text)
    for layer in [halo, line, pill] { addSublayer(layer) }
  }

  override init(layer: Any) { super.init(layer: layer) }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("BoardGuideLayer is only created in code")
  }

  /// `resized` is the frame of the image whose size to show. `place` turns points of the Board into
  /// points of the view, and the size stays inside `room` of the view.
  func show(
    _ snap: BoardSnap, resized: CGRect?, at place: CGAffineTransform, within room: CGRect,
    screenScale: CGFloat
  ) {
    let zoom = place.a
    let path = CGMutablePath()
    /// In the middle of a screen pixel, so a thin line is not blurred over two.
    func sharp(_ point: CGPoint) -> CGPoint {
      let shown = point.applying(place)
      return CGPoint(
        x: ((shown.x * screenScale).rounded(.down) + 0.5) / screenScale,
        y: ((shown.y * screenScale).rounded(.down) + 0.5) / screenScale)
    }
    func add(_ from: CGPoint, _ to: CGPoint) {
      let toBoard = place.inverted()
      path.move(to: from.applying(toBoard))
      path.addLine(to: to.applying(toBoard))
    }
    for edge in snap.edges { add(sharp(edge.from), sharp(edge.to)) }
    for length in snap.lengths {
      let (from, to) = (sharp(length.from), sharp(length.to))
      add(from, to)
      // A bar across each end says that this is a length.
      let isLevel = abs(to.x - from.x) > abs(to.y - from.y)
      let bar = isLevel ? CGVector(dx: 0, dy: 4) : CGVector(dx: 4, dy: 0)
      for end in [from, to] {
        add(
          CGPoint(x: end.x - bar.dx, y: end.y - bar.dy),
          CGPoint(x: end.x + bar.dx, y: end.y + bar.dy))
      }
    }
    for (layer, width) in [(halo, 3), (line, 1)] as [(CAShapeLayer, CGFloat)] {
      layer.path = path
      layer.lineWidth = width / zoom
      layer.contentsScale = screenScale * max(1, zoom)
    }
    showSize(of: resized, at: place, within: room, screenScale: screenScale)
  }

  private func showSize(
    of frame: CGRect?, at place: CGAffineTransform, within room: CGRect, screenScale: CGFloat
  ) {
    pill.isHidden = frame == nil
    guard let frame else { return }
    let size = "\(Int(frame.width.rounded())) × \(Int(frame.height.rounded()))"
    if text.string as? String != size { text.string = size }
    text.contentsScale = screenScale
    let width =
      ceil((size as NSString).size(withAttributes: [.font: OverlayLabel.font]).width)
      + 2 * Metrics.Space.medium
    let height = OverlayLabel.height
    pill.bounds = CGRect(x: 0, y: 0, width: width, height: height)
    // Also when the image goes on outside the window.
    let shown = frame.applying(place)
    let room = room.insetBy(
      dx: Metrics.Space.small + width / 2, dy: Metrics.Space.small + height / 2)
    let middle = CGPoint(
      x: max(room.minX, min(shown.midX, room.maxX)),
      y: max(room.minY, min(shown.maxY + Metrics.Space.medium + height / 2, room.maxY)))
    pill.position = middle.applying(place.inverted())
    pill.setAffineTransform(CGAffineTransform(scaleX: 1 / place.a, y: 1 / place.a))
    text.frame = CGRect(
      x: 0, y: (height - Self.textHeight) / 2, width: width, height: Self.textHeight)
  }
}
