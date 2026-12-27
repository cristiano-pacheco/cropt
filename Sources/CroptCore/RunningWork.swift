/// Where an image leaves Cropt from.
enum ExportSource: Hashable {
  case thumbnail(Thumbnail.ID)
  case editor(Editor.ID)
}

/// The copies, saves and After-Capture Actions that have not ended.
///
/// Closing and quitting wait for them here, so no file is cut short and no image is lost when one
/// fails. Everything slow that may hold the only copy of an image goes through `run`.
@MainActor
final class RunningWork {
  enum Kind {
    case copy, saveFromThumbnail, saveFromEditor, afterCapture

    /// Whether each one waits for those that started before it. The clipboard then ends with what the
    /// user copied last.
    fileprivate var isInOrder: Bool {
      switch self {
      case .copy, .saveFromEditor: true
      // A slow save must not hold up the next Capture.
      case .saveFromThumbnail, .afterCapture: false
      }
    }
  }

  private struct Item {
    let number: Int
    let kind: Kind
    let source: ExportSource
    let task: Task<Bool, Never>
  }

  /// Oldest first.
  private var items: [Item] = []
  private var nextNumber = 1

  /// Does `work`, and returns what it returns: whether it worked.
  ///
  /// Whoever waits for it goes on as soon as `work` returns, before the caller of `run` does. So
  /// `work` itself has to tell the user about a failure and remember a success.
  func run(
    _ kind: Kind, from source: ExportSource, _ work: @escaping @MainActor () async -> Bool
  ) async -> Bool {
    let earlier = kind.isInOrder ? items.last { $0.kind == kind }?.task : nil
    let number = nextNumber
    nextNumber += 1
    let task = Task {
      _ = await earlier?.value
      let hasWorked = await work()
      items.removeAll { $0.number == number }
      return hasWorked
    }
    items.append(Item(number: number, kind: kind, source: source, task: task))
    return await task.value
  }

  var isEmpty: Bool { items.isEmpty }

  func isRunning(from source: ExportSource) -> Bool {
    items.contains { $0.source == source }
  }

  /// The newest work of this kind, to wait for its result, or `nil` when there is none.
  func newest(_ kind: Kind, from source: ExportSource) -> Task<Bool, Never>? {
    items.last { $0.kind == kind && $0.source == source }?.task
  }

  /// Waits for all work from `source`, also for what starts in the meantime.
  func finish(from source: ExportSource) async {
    while let item = items.first(where: { $0.source == source }) { _ = await item.task.value }
  }

  /// Waits for all work, also for what starts in the meantime. Stops and returns `false` when
  /// something fails: the user was told, and its image may be nowhere else.
  func finishAll() async -> Bool {
    while let item = items.first {
      guard await item.task.value else { return false }
    }
    return true
  }
}
