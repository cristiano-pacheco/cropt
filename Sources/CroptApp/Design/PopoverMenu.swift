import AppKit
import SwiftUI

/// What a `Slot` offers: a list with a drawn example for each option, or a grid of colours.
struct PopoverMenu {
  struct Option: Identifiable {
    let title: String
    var isChosen = false
    /// Draws the example. It gets the colour of the text beside it.
    var example: ((DesignColor) -> AnyView)?
    /// The room for the example, so that all titles begin at the same place.
    var exampleWidth: CGFloat = 62
    let choose: () -> Void
    var id: String { title }
  }

  enum Layout: Equatable {
    case list(width: CGFloat)
    /// Swatches, this many in each row.
    case grid(columns: Int)
  }

  var layout = Layout.list(width: 180)
  let options: [Option]

  /// The option an arrow key goes to from `index`.
  func index(after index: Int, _ direction: MoveCommandDirection) -> Int {
    let step: Int
    switch (layout, direction) {
    case (.list, .up): step = -1
    case (.list, .down): step = 1
    case (.grid, .left): step = -1
    case (.grid, .right): step = 1
    case (.grid(let columns), .up): step = -columns
    case (.grid(let columns), .down): step = columns
    default: step = 0
    }
    return options.indices.contains(index + step) ? index + step : index
  }
}

/// The surface of a popover with its options.
struct PopoverMenuView: View {
  let menu: PopoverMenu
  /// The option that the arrow keys reached.
  var focusedIndex: Int?
  let choose: (PopoverMenu.Option) -> Void
  @Environment(\.displayOptions) private var options

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Metrics.popoverRadius, style: .circular)
    content
      .background {
        shape.fill(DesignColor.surface).elevation(.popover)
        shape.strokeBorder(
          options.increasesContrast ? DesignColor.strongEdge : .surfaceEdge,
          lineWidth: options.increasesContrast ? 1 : 0.5)
      }
      .fixedSize()
  }

  @ViewBuilder private var content: some View {
    switch menu.layout {
    case .list(let width):
      VStack(spacing: 0) {
        ForEach(Array(menu.options.enumerated()), id: \.element.id) { index, option in
          PopoverRow(option: option, isFocused: index == focusedIndex) { choose(option) }
        }
      }
      .padding(Metrics.popoverPadding)
      .frame(width: width)
    case .grid(let columns):
      Grid(horizontalSpacing: 14, verticalSpacing: 14) {
        ForEach(Array(stride(from: 0, to: menu.options.count, by: columns)), id: \.self) { start in
          GridRow {
            ForEach(start..<min(start + columns, menu.options.count), id: \.self) { index in
              let option = menu.options[index]
              SwatchButton(option: option, isFocused: index == focusedIndex) { choose(option) }
            }
          }
        }
      }
      .padding(.horizontal, 18)
      .padding(.vertical, 14)
    }
  }
}

/// One option of a list.
struct PopoverRow: View {
  let option: PopoverMenu.Option
  var isFocused = false
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(option.title)
    }
    .buttonStyle(
      StatefulButtonStyle(isChosen: option.isChosen, ringRadius: Metrics.rowRadius) {
        label, state in
        let color: DesignColor =
          state == .chosen ? .accent : state == .disabled ? .disabled : .text
        HStack(spacing: 0) {
          if let example = option.example {
            example(color).frame(width: option.exampleWidth, alignment: .leading)
          }
          label.font(.design(Typeface.pill)).foregroundStyle(color).lineLimit(1).fixedSize()
          Spacer(minLength: 0)
        }
        .padding(.horizontal, Metrics.Space.medium)
        .frame(height: option.example == nil ? 32 : Metrics.rowHeight)
        .background {
          RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .circular)
            .fill(state == .chosen ? DesignColor.accentTint : isFocused ? .hover : state.overlay)
        }
      }
    )
    .accessibilityLabel(option.title)
    .accessibilityAddTraits(option.isChosen ? .isSelected : [])
  }
}

/// One colour of a grid. A ring marks the chosen one.
private struct SwatchButton: View {
  let option: PopoverMenu.Option
  let isFocused: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) { option.example?(.text) }
      .buttonStyle(
        StatefulButtonStyle(ringRadius: Metrics.swatch / 2) { label, state in
          label
            .frame(width: Metrics.swatch, height: Metrics.swatch)
            .overlay { Circle().fill(state.overlay) }
            .overlay { Circle().strokeBorder(DesignColor.swatchEdge, lineWidth: 0.5) }
            .overlay {
              if option.isChosen || isFocused {
                Circle()
                  .stroke(
                    option.isChosen ? DesignColor.accent : .fieldEdgeHover,
                    lineWidth: Metrics.focusRing
                  )
                  .padding(-3)
              }
            }
        }
      )
      .help(option.title)
      .accessibilityLabel(option.title)
      .accessibilityAddTraits(option.isChosen ? .isSelected : [])
  }
}

extension View {
  /// Shows `menu` under this view, or above it in the lower half of the window.
  func popoverMenu(_ menu: PopoverMenu, isOpen: Binding<Bool>) -> some View {
    background { PopoverAnchor(menu: menu, isOpen: isOpen).accessibilityHidden(true) }
  }
}

/// Puts a `PopoverLayer` over the whole window while the popover is open.
private struct PopoverAnchor: NSViewRepresentable {
  let menu: PopoverMenu
  @Binding var isOpen: Bool

  final class Coordinator {
    var layer: PopoverLayer?
  }

  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeNSView(context: Context) -> NSView { NSView() }

  func updateNSView(_ view: NSView, context: Context) {
    let coordinator = context.coordinator
    if !isOpen {
      coordinator.layer?.remove()
      coordinator.layer = nil
    } else if let layer = coordinator.layer {
      layer.show(menu)
    } else if let content = unsafe view.window?.contentView {
      let layer = PopoverLayer(menu, under: view, in: content) { isOpen = false }
      coordinator.layer = layer
    }
  }

  static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
    coordinator.layer?.remove()
  }
}

/// A popover that is part of its window: the window keeps the keyboard, and a text being written
/// stays open. A click outside, Escape or a choice closes it.
@MainActor
private final class PopoverLayer: NSView {
  private static let gap: CGFloat = 6

  private var shown: PopoverMenu
  private var focusedIndex: Int?
  private let close: () -> Void
  private weak var anchor: NSView?
  private var host: NSHostingView<AnyView>?
  private var monitor: Any?

  init(
    _ menu: PopoverMenu, under anchor: NSView, in content: NSView, close: @escaping () -> Void
  ) {
    shown = menu
    self.anchor = anchor
    self.close = close
    super.init(frame: content.bounds)
    autoresizingMask = [.width, .height]
    content.addSubview(self)
    show(menu)
    setAccessibilityRole(.popover)
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      guard let self else { return event }
      return unsafe event.window === window && takes(event) ? nil : event
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("PopoverLayer is only created in code")
  }

  func remove() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    removeFromSuperview()
  }

  func show(_ menu: PopoverMenu) {
    shown = menu
    let view = AnyView(
      PopoverMenuView(menu: menu, focusedIndex: focusedIndex) { [weak self] in self?.choose($0) }
        .followingDisplayOptions())
    if let host {
      host.rootView = view
    } else {
      let host = NSHostingView(rootView: view)
      addSubview(host)
      self.host = host
    }
    place()
  }

  override func resizeSubviews(withOldSize oldSize: NSSize) { place() }

  private func place() {
    guard let host, let anchor else { return }
    let size = host.fittingSize
    let place = convert(anchor.bounds, from: anchor)
    let isBelow = place.midY > bounds.midY
    let x = min(max(place.midX - size.width / 2, Self.gap), bounds.maxX - size.width - Self.gap)
    let y = isBelow ? place.minY - Self.gap - size.height : place.maxY + Self.gap
    host.frame = CGRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)
  }

  private func choose(_ option: PopoverMenu.Option) {
    close()
    option.choose()
  }

  // MARK: Pointer

  // A click outside only closes the popover.
  override func mouseDown(with event: NSEvent) { close() }
  override func rightMouseDown(with event: NSEvent) { close() }
  override func scrollWheel(with event: NSEvent) {}
  override func resetCursorRects() { addCursorRect(bounds, cursor: .arrow) }

  // MARK: Keyboard

  /// Whether the popover did something with the key.
  private func takes(_ event: NSEvent) -> Bool {
    // Shortcuts of the menu work as always.
    guard event.modifierFlags.isDisjoint(with: [.command, .control]) else {
      close()
      return false
    }
    switch event.specialKey {
    case .upArrow: move(.up)
    case .downArrow: move(.down)
    case .leftArrow: move(.left)
    case .rightArrow: move(.right)
    case .carriageReturn, .enter:
      if let focusedIndex { choose(shown.options[focusedIndex]) } else { close() }
    default:
      if event.charactersIgnoringModifiers == " ", let focusedIndex {
        choose(shown.options[focusedIndex])
      } else {
        close()
        // A letter goes on to the image, where the user may be writing. Escape and Tab do not.
        return !event.isLetter
      }
    }
    return true
  }

  private func move(_ direction: MoveCommandDirection) {
    if let focusedIndex {
      self.focusedIndex = shown.index(after: focusedIndex, direction)
    } else {
      focusedIndex = shown.options.firstIndex(where: \.isChosen) ?? 0
    }
    show(shown)
  }
}

extension NSEvent {
  /// Whether the key writes something, unlike Escape, Tab and the keys for functions.
  fileprivate var isLetter: Bool {
    guard specialKey == nil, let scalar = characters?.unicodeScalars.first else { return false }
    return scalar.properties.generalCategory != .control
  }
}
