import AppKit
import CroptCore

/// How a Thumbnail reports what the user does with it.
@MainActor
struct ThumbnailHandlers {
  /// Called when the user clicks a button.
  let perform: (ThumbnailAction, Thumbnail.ID) -> Void
  /// Called when the user wants a closed Capture back.
  let bringBack: (Thumbnail.ID) -> Void
  /// Called when the pointer comes over a Receipt, and when it leaves.
  let holdReceipt: (Thumbnail.ID, Bool) -> Void
  /// Called when the user is likely to drag the image out.
  let prepareForDragging: (Thumbnail.ID) -> Void
  /// Gives the file to drag into another app, or `nil` when there is none.
  let fileForDragging: (Thumbnail.ID) -> URL?
  /// Called when that drag ends, with whether another app took the file.
  let dragEnded: (Thumbnail.ID, Bool) -> Void
}

/// Draws one Thumbnail: the picture fills the card. Under the pointer, the actions lie over it.
@MainActor
final class ThumbnailView: NSView, PointerFollowing {
  private let id: Thumbnail.ID
  private let handlers: ThumbnailHandlers
  private let picture: DraggableImage
  private let badge = BadgeView()
  private let actions: ThumbnailActionsView
  private var shownPreview: CGImage?
  private var updating: Task<Void, Never>?

  init(thumbnail: Thumbnail, size: CGSize, handlers: ThumbnailHandlers) {
    self.id = thumbnail.id
    self.handlers = handlers
    picture = DraggableImage(
      NSImage(size: size), label: "Capture. Click to edit it, or drag it into another app.",
      fileForDragging: { handlers.fileForDragging(thumbnail.id) },
      dragEnded: { handlers.dragEnded(thumbnail.id, $0) })
    actions = ThumbnailActionsView(size: size)
    super.init(frame: CGRect(origin: .zero, size: size))

    picture.capture = thumbnail.id
    picture.clicked = { handlers.perform(.edit, thumbnail.id) }
    actions.perform = { handlers.perform($0, thumbnail.id) }
    actions.startDragging = { [picture] in picture.startDragging(from: $0) }
    actions.showMenu = { [weak self] in self?.showMenu(under: $0) }
    actions.alphaValue = 0
    actions.isHidden = true
    for view in [picture, actions] {
      view.frame = bounds
      view.makeCard()
    }
    [picture, badge, actions].forEach(addSubview)
    // VoiceOver has no pointer, so the actions are here too.
    picture.setAccessibilityCustomActions(
      Thumbnail.menu.joined().map { action in
        NSAccessibilityCustomAction(name: action.title) {
          handlers.perform(action, thumbnail.id)
          return true
        }
      })
    shownPreview = thumbnail.preview
    showPicture(of: thumbnail)
    show(thumbnail)
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited], owner: self))
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("ThumbnailView is only created in code")
  }

  override var isFlipped: Bool { true }

  /// Changes the picture and the buttons, for example after an edit or a save.
  func show(_ thumbnail: Thumbnail) {
    if thumbnail.preview !== shownPreview {
      shownPreview = thumbnail.preview
      showPicture(of: thumbnail)
    }
    badge.show(thumbnail.badge)
    badge.frame.origin = CGPoint(
      x: Metrics.Space.small, y: bounds.height - badge.frame.height - Metrics.Space.small)
    actions.show(thumbnail.buttons)
  }

  /// While Cropt still draws an edited image, the card is empty. It says why when that takes long.
  private func showPicture(of thumbnail: Thumbnail) {
    updating?.cancel()
    updating = nil
    if thumbnail.preview == nil {
      updating = Task { [weak self] in
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled, let self else { return }
        let card = Self.updatingCard(size: bounds.size)
        picture.image = card
        actions.showBlurred(card)
      }
    }
    let frame = thumbnail.pictureFrame(on: bounds.size)
    let preview = thumbnail.preview
    let card = NSImage(size: bounds.size, flipped: true) { rect in
      DesignColor.emptyPicture.nsColor.setFill()
      rect.fill()
      guard let preview else { return true }
      NSImage(cgImage: preview, size: frame.size).draw(
        in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
        hints: [.interpolation: NSImageInterpolation.high.rawValue])
      return true
    }
    picture.image = card
    picture.dragged = preview.map { (NSImage(cgImage: $0, size: frame.size), frame) }
    actions.showBlurred(card)
  }

  private static func updatingCard(size: CGSize) -> NSImage {
    NSImage(size: size, flipped: true) { rect in
      DesignColor.emptyPicture.nsColor.setFill()
      rect.fill()
      let color = DesignColor.textSecondary.nsColor
      let look = NSImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        .applying(.init(paletteColors: [color]))
      let text = NSAttributedString(
        string: "Updating…", attributes: [.font: Typeface.pill, .foregroundColor: color])
      let pencil = NSImage(systemSymbolName: "pencil", accessibilityDescription: nil)?
        .withSymbolConfiguration(look)
      let icon = pencil?.size ?? .zero
      let top = rect.midY - (icon.height + Metrics.Space.small + text.size().height) / 2
      pencil?.draw(
        in: CGRect(origin: CGPoint(x: rect.midX - icon.width / 2, y: top), size: icon),
        from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      text.draw(
        at: CGPoint(
          x: rect.midX - text.size().width / 2, y: top + icon.height + Metrics.Space.small))
      return true
    }
  }

  // MARK: Pointer

  var isUnderPointer = false {
    didSet {
      guard isUnderPointer != oldValue else { return }
      if isUnderPointer { handlers.prepareForDragging(id) }
      fadeActions()
    }
  }

  override func mouseEntered(with event: NSEvent) { isUnderPointer = true }
  override func mouseExited(with event: NSEvent) { isUnderPointer = false }

  private func fadeActions() {
    let motion = (isUnderPointer ? Motion.hoverLayerAppears : .hoverLayerLeaves)
      .following(.current)
    if isUnderPointer { actions.isHidden = false }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = motion.duration
      context.timingFunction = CAMediaTimingFunction(name: motion.timing)
      actions.animator().alphaValue = isUnderPointer ? 1 : 0
    } completionHandler: {
      MainActor.assumeIsolated {
        // The pointer may be back by now.
        self.actions.isHidden = !self.isUnderPointer
      }
    }
  }

  // MARK: Menu

  override func accessibilityPerformShowMenu() -> Bool {
    showMenu(under: self)
    return true
  }

  private func showMenu(under view: NSView) {
    let place = view.convert(view.bounds, to: self)
    makeMenu().popUp(
      positioning: nil, at: CGPoint(x: place.minX, y: place.maxY + Metrics.Space.tiny), in: self)
  }

  /// The menu of ⋯ and of a right click.
  func makeMenu() -> NSMenu {
    let menu = NSMenu()
    menu.appearance = NSAppearance(named: .aqua)
    for (index, group) in Thumbnail.menu.enumerated() {
      if index > 0 { menu.addItem(.separator()) }
      for action in group {
        let item = NSMenuItem(
          title: action.title, action: #selector(chooseAction), keyEquivalent: "")
        item.target = self
        item.representedObject = action
        item.toolTip = action.help
        menu.addItem(item)
      }
    }
    return menu
  }

  @objc private func chooseAction(_ item: NSMenuItem) {
    guard let action = item.representedObject as? ThumbnailAction else { return }
    handlers.perform(action, id)
  }
}

extension NSView {
  /// Cuts the view to the round corners of a Thumbnail and draws a thin edge over its content.
  fileprivate func makeCard() {
    let isStrong = DisplayOptions.current.increasesContrast
    wantsLayer = true
    layer?.cornerRadius = Metrics.thumbnailRadius
    layer?.cornerCurve = .circular
    layer?.masksToBounds = true
    layer?.borderWidth = isStrong ? 1 : 0.5
    layer?.borderColor = (isStrong ? DesignColor.strongEdge : .swatchEdge).nsColor.cgColor
  }
}
