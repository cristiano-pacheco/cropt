import CoreGraphics

/// The outline of an arrow. docs/design/design.md, "Arrow", explains its measures.
struct ArrowShape {
  /// Which ends have a head, and whether the shaft gets thinner.
  enum Form {
    case tapered, straight, double
  }

  /// The measures of an arrow, in multiples of its `unit`.
  private enum Part {
    /// From the tip back to the barbs.
    static let headLength: CGFloat = 3.1
    static let halfHead: CGFloat = 1.5
    /// From the tip back to where shaft and head meet.
    static let notch: CGFloat = 2.8
    static let halfShaft: CGFloat = 0.5
    static let halfTail: CGFloat = 0.16
    static let tipRadius: CGFloat = 0.08
    static let barbRadius: CGFloat = 0.12
    /// The sharp corner lies this far beyond the end, so the rounded tip touches it.
    static let tipShift: CGFloat = 0.111
  }

  private let form: Form
  private let line: SampledCurve
  /// What all parts are multiples of: the thickness, or less in a short arrow, which is a small
  /// arrow and never only a head.
  let unit: CGFloat

  /// `middle` is the point halfway along the arrow.
  init(
    from start: CGPoint, through middle: CGPoint, to end: CGPoint, thickness: CGFloat, form: Form
  ) {
    self.form = form
    line = SampledCurve(from: start, through: middle, to: end)
    unit = min(thickness, line.length / (form == .double ? 9 : 6))
  }

  /// The closed outline.
  var path: CGPath {
    let path = CGMutablePath()
    guard line.length > 0 else { return path }
    // The shaft ends a little before the head, so the corner between them can be round.
    let shaftEnd = line.length - (Part.notch + 0.3) * unit
    let shaftStart = form == .double ? (Part.notch + 0.3) * unit : halfWidth(at: 0)
    let steps = 24
    let places = (0...steps).map {
      shaftStart + (shaftEnd - shaftStart) * CGFloat($0) / CGFloat(steps)
    }
    let one = places.map { side(at: $0, by: halfWidth(at: $0)) }
    let other = places.reversed().map { side(at: $0, by: -halfWidth(at: $0)) }

    path.addLines(between: one)
    addHead(to: path, tip: line.point(at: line.length), from: line.length, then: other[0])
    for point in other { path.addLine(to: point) }
    if form == .double {
      addHead(to: path, tip: line.point(at: 0), from: 0, then: one[0])
    } else {
      let direction = CGVector(from: line.point(at: 0), to: line.point(at: unit))
      let angle = atan2(direction.dy, direction.dx)
      path.addArc(
        center: line.point(at: shaftStart), radius: halfWidth(at: shaftStart),
        startAngle: angle - .pi / 2, endAngle: angle + .pi / 2, clockwise: true)
    }
    path.closeSubpath()
    return path
  }

  /// Half the width of the shaft at `distance` from the start.
  private func halfWidth(at distance: CGFloat) -> CGFloat {
    guard form == .tapered else { return Part.halfShaft * unit }
    let part = distance / (line.length - Part.notch * unit)
    return (Part.halfTail + (Part.halfShaft - Part.halfTail) * part) * unit
  }

  /// The point beside the line at `distance` from the start.
  private func side(at distance: CGFloat, by offset: CGFloat) -> CGPoint {
    let direction = CGVector(
      from: line.point(at: distance - unit / 2), to: line.point(at: distance + unit / 2))
    return line.point(at: distance).moved(along: direction, by: 0, aside: offset)
  }

  /// Adds the head whose tip lies at `distance` from the start. The path goes on to `next`.
  private func addHead(
    to path: CGMutablePath, tip: CGPoint, from distance: CGFloat, then next: CGPoint
  ) {
    let back = 0.9 * Part.headLength * unit
    let direction = CGVector(
      from: line.point(at: distance > 0 ? distance - back : back), to: tip)
    func corner(_ back: CGFloat, _ aside: CGFloat) -> CGPoint {
      tip.moved(along: direction, by: -back * unit, aside: aside * unit)
    }
    let corners: [(point: CGPoint, radius: CGFloat)] = [
      (corner(Part.notch, Part.halfShaft), Part.barbRadius),
      (corner(Part.headLength, Part.halfHead), Part.barbRadius),
      (corner(-Part.tipShift, 0), Part.tipRadius),
      (corner(Part.headLength, -Part.halfHead), Part.barbRadius),
      (corner(Part.notch, -Part.halfShaft), Part.barbRadius),
    ]
    for (index, corner) in corners.enumerated() {
      path.addArc(
        tangent1End: corner.point,
        tangent2End: index + 1 < corners.count ? corners[index + 1].point : next,
        radius: corner.radius * unit)
    }
  }
}

/// A curve that can be measured along its way.
private struct SampledCurve {
  private var samples: [(point: CGPoint, distance: CGFloat)]

  var length: CGFloat { samples[samples.count - 1].distance }

  init(from start: CGPoint, through middle: CGPoint, to end: CGPoint) {
    let control = CGPoint(
      x: 2 * middle.x - (start.x + end.x) / 2, y: 2 * middle.y - (start.y + end.y) / 2)
    samples = [(start, 0)]
    let count = 64
    for index in 1...count {
      let part = CGFloat(index) / CGFloat(count)
      let rest = 1 - part
      func mix(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat) -> CGFloat {
        rest * rest * a + 2 * rest * part * b + part * part * c
      }
      let point = CGPoint(
        x: mix(start.x, control.x, end.x), y: mix(start.y, control.y, end.y))
      let last = samples[index - 1]
      samples.append(
        (point, last.distance + hypot(point.x - last.point.x, point.y - last.point.y)))
    }
  }

  /// The point at `distance` from the start, or the nearest end.
  func point(at distance: CGFloat) -> CGPoint {
    let distance = min(max(distance, 0), length)
    let index = max(1, samples.firstIndex { $0.distance >= distance } ?? samples.count - 1)
    let (one, other) = (samples[index - 1], samples[index])
    let gap = other.distance - one.distance
    let part = gap > 0 ? (distance - one.distance) / gap : 0
    return CGPoint(
      x: one.point.x + (other.point.x - one.point.x) * part,
      y: one.point.y + (other.point.y - one.point.y) * part)
  }
}

extension CGVector {
  /// The direction from `start` to `end`, one pixel long.
  fileprivate init(from start: CGPoint, to end: CGPoint) {
    let length = max(hypot(end.x - start.x, end.y - start.y), 1e-6)
    self.init(dx: (end.x - start.x) / length, dy: (end.y - start.y) / length)
  }
}

extension CGPoint {
  fileprivate func moved(along direction: CGVector, by distance: CGFloat, aside: CGFloat) -> CGPoint
  {
    CGPoint(
      x: x + distance * direction.dx - aside * direction.dy,
      y: y + distance * direction.dy + aside * direction.dx)
  }
}
