import CroptCore
import SwiftUI

/// How the images lie. Each layout has its name beside its icon, so nobody has to guess.
struct BoardLayoutPicker: View {
  let board: Board

  var body: some View {
    ToolCapsule(
      items: BoardLayout.allCases.map {
        .init(id: $0, title: $0.title, symbol: $0.symbol, help: $0.help)
      },
      chosen: board.summary.layout, choose: board.choose
    )
    .fixedSize()
  }
}

extension BoardLayout {
  fileprivate var title: String {
    switch self {
    case .row: "Row"
    case .column: "Column"
    case .twoRows: "Two Rows"
    case .grid: "Grid"
    case .free: "Free"
    }
  }

  fileprivate var symbol: String {
    switch self {
    case .row: "rectangle.split.3x1"
    case .column: "rectangle.split.1x2"
    case .twoRows: "rectangle.split.2x2"
    case .grid: "square.grid.3x3"
    case .free: "hand.draw"
    }
  }

  fileprivate var help: String {
    switch self {
    case .row: "Side by side"
    case .column: "One below the other"
    case .twoRows: "In two rows"
    case .grid: "In a block"
    case .free: "Wherever you drag them"
    }
  }
}
