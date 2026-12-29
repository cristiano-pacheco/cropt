import CroptCore
import SwiftUI

/// Shows what lies beneath the images on the Board, and offers the other backgrounds.
struct BoardBackgroundSlot: View {
  let board: Board

  var body: some View {
    let chosen = board.summary.background
    Slot(
      title: "Background", value: chosen.title,
      menu: PopoverMenu(
        layout: .list(width: 160),
        options: BoardBackground.allCases.map { background in
          .init(
            title: background.title, isChosen: background == chosen,
            example: { _ in AnyView(BackgroundSwatch(background: background)) },
            exampleWidth: 26
          ) { board.setBackground(background) }
        })
    ) {
      BackgroundSwatch(background: chosen)
    }
  }
}

private struct BackgroundSwatch: View {
  let background: BoardBackground

  var body: some View {
    Group {
      if let color = background.color {
        Circle().fill(Color(cgColor: color))
      } else {
        Circle().fill(ImagePaint(image: Image(nsImage: Checkerboard.tile(square: 4))))
      }
    }
    .overlay { Circle().strokeBorder(DesignColor.swatchEdge, lineWidth: 0.5) }
    .frame(width: 16, height: 16)
  }
}

extension BoardBackground {
  fileprivate var title: String {
    switch self {
    case .white: "White"
    case .lightGrey: "Light Grey"
    case .dark: "Dark"
    case .transparent: "Transparent"
    }
  }
}
