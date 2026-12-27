# Contributing to Cropt

This guide assumes you can program but have never used Swift.

## Set up

You need an Apple Silicon Mac with macOS 26 or newer and the Command Line Tools (`xcode-select --install`). Xcode is optional.

| Command | What it does |
| --- | --- |
| `scripts/check.sh` | Checks formatting, builds and runs the tests. It must pass before every merge. GitHub runs it on every push. |
| `swift format --in-place --recursive Package.swift Sources Tests` | Fixes formatting. |
| `scripts/bundle.sh` | Builds, signs and verifies `dist/Cropt.app`. |
| `scripts/dmg.sh` | Does the same and packs the app in a DMG. See [releasing](docs/releasing.md). |
| `open dist/Cropt.app` | Starts Cropt. Its icon appears in the menu bar. |
| `scripts/test.sh --filter AppMenuTests` | Runs some of the tests. |
| `scripts/test.sh --enable-code-coverage` | Runs the tests and records coverage. |
| `scripts/verify-sanitizers.sh` | Looks for thread and memory errors. |

Use `scripts/test.sh` instead of `swift test`. Without Xcode, `swift test` cannot find the Testing framework, and the script passes its path.

## How the code is organised

Swift Package Manager builds the project. `Package.swift` lists the targets and the compiler settings.

- `Sources/CroptCore` decides what Cropt does. It never touches the screen, clipboard, disk or clock directly.
- `Sources/CroptApp` is the thin app. It gives CroptCore access to macOS and draws the windows.
- `Sources/Cropt` only starts CroptApp. A test can import a library, but not an executable.
- `Sources/CroptProbe` holds [technical checks](docs/technical-checks.md) and is never shipped.
- `Tests/CroptCoreTests` tests CroptCore through its public interface.

Inside CroptCore, `AppController` receives what the user asks for in menus, buttons and shortcuts. Drawing in an open Editor goes straight to `Editor`. `AppController` takes the Captures itself and hands the rest on:

| Type | What it looks after |
| --- | --- |
| `QuickAccess` | The Thumbnails, what the user does with them, and the After-Capture Actions |
| `OpenEditors` | The open Editors, and how their images leave |
| `PinBoard` | The Pins |
| `RunningWork` | Every copy, save, Pin and After-Capture Action that has not ended. Closing and quitting wait for them here. |
| `KeptImages` | Which images are still somewhere after Cropt quits. Quitting asks about the others. |
| `ExportCopier`, `ExportSaver`, `OutgoingFiles` | The clipboard, the user's folder, and the files for other apps |

Run anything slow that may hold the only copy of an image through `RunningWork.run`. Otherwise quitting could lose it.

`GLOSSARY.md` defines the project's words. Use them in names, messages and tests.

When CroptCore needs something from macOS, it declares a `protocol`, a list of what it needs:

```swift
public protocol ApplicationControlling: AnyObject {
  func quit()
}
```

The app implements the protocol with real macOS calls, and the tests implement it in memory.

### Add a setting

1. Name it in CroptCore, in an extension of `SettingKey` like the ones in `SavingSettings.swift`:

   ```swift
   extension SettingKey where Value == Bool {
     /// Whether a Window Capture includes the shadow.
     public static var includesShadow: Self { Self("includesShadow", default: true) }
   }
   ```

2. Read it where it matters: `settings[.includesShadow]`.
3. Add a control to a tab in `Sources/CroptApp/Settings`, one file for each tab: `Toggle("Include the shadow", isOn: settings.binding(.includesShadow))`.

It is kept across restarts by itself. A new tab is a new file and one line in `SettingsTabs.swift`.

When something already on screen must follow the setting, do that in `AppController.applySettings`. A view that draws from the settings, as `PinView.updateLayer` does, needs nothing more: reading a setting there makes macOS draw it again when the setting changes. [docs/settings.md](docs/settings.md) explains the defaults and the settings that need more than a control.

### Change how images leave

[docs/exports.md](docs/exports.md) explains the After-Capture Actions, the Export options and their order, and how long temporary files exist. For a new option, add a setting as above, a property of `ExportOptions` that reads it, and a step in `applying(_:pixelsPerPoint:)`.

### Add an Annotation

An Annotation is a value the Editor keeps in order, from bottom to top. Undo keeps earlier copies of the whole list, so it needs no code of its own.

1. Write a `struct` in its own file in `Sources/CroptCore/Editor`. Its positions are pixels of the original image, so they stay right after a crop. Follow one of these protocols:

   | Protocol | For | What you still write |
   | --- | --- | --- |
   | `BoxShaped` | What fills a box, such as a rectangle | `controls`, `contains`, `draw` |
   | `LineShaped` | What goes from one point to another, such as an arrow | `bounds`, `contains`, `draw` |
   | `ScaledFromCorners` | What keeps its proportions and has one size, such as text | `box`, `origin`, `sizeLimits`, `controls`, `bounds`, `contains`, `draw` |
   | `Freehand` | What follows the pointer, such as the pencil | `controls`, `draw` |
   | `Annotation` | Anything else | Everything, including moving and resizing |

2. In `draw(on:)`, draw in `canvas.context`. The window and the Export both use it. `canvas.pixelsBeneath(in:)` gives what is under it, and `canvas.annotations` gives all the others. A kind that draws from what is beneath it can give hidden things away; read [docs/redaction.md](docs/redaction.md) first.
3. In `controls`, say what the toolbar offers: colour, sizes, and any `AnnotationChoice`, such as outlined or filled. `advice` is one sentence the user should read first. The toolbar shows them without any change to it. A kind that should not start with the colour and thickness of the others gives an `ownStyle`, or an `ownSize` when only its size differs.
4. In the same file, add its tool in an extension of `EditorTool`:

   ```swift
   extension EditorTool {
     /// Draws lines.
     static let line = drawing(LineAnnotation.self, title: "Line", symbol: "line.diagonal", key: "l")
   }
   ```

   `drawing` is for kinds that one drag draws from corner to corner or end to end, and `freehand` for kinds that follow the pointer. Another kind gives its own `EditorDrag`.
5. Add the tool to its group in `EditorToolGroups.swift`. Its button, tooltip and key come from there. The Annotate tab then offers it as the tool an Editor opens with, unless it sets `canStart` to `false`.

Selecting, moving, resizing, changing the style, deleting and undo then work by themselves. When one drag draws it and it changes only its own place, add the tool's key to its group in `EditorSelectionTests` to prove it. Otherwise, as for a Spotlight, test the same things in a file of its own. Test the drawing through the Export, as `EditorShapeTests` does.

The order of the list matters for Spotlights. All of them share one darkening, which lies where the lowest one is: it darkens the image and the Annotations below it, and those above it stand out. A Spotlight only leaves the darkening out and never draws the image again, so it cannot show what a Redaction hides.

## Style

Follow the [Swift API Design Guidelines](https://swift.org/documentation/api-design-guidelines/) for names and the [Google Swift Style Guide](https://google.github.io/swift/) for the rest. The most important rule is clarity where the code is used:

```swift
thumbnails.remove(at: index)  // Clear: removes the item at a position.
thumbnails.remove(index)      // Unclear: is `index` the item or its position?
```

[swift-format](https://github.com/swiftlang/swift-format), which comes with Swift, checks the layout. Do not add SwiftLint or any other tool.

## Rules

### Let the compiler find data races

The project uses the Swift 6 language mode. The compiler rejects code in which two threads could change the same data at once. Interface code runs on the main thread, marked `@MainActor`. Slow work, such as joining images, runs elsewhere with `async`/`await`:

```swift
@MainActor
func finishCapture() async {
  let image = await joiner.join(frames)  // The interface stays responsive here.
  show(image)
}
```

One case has to be slow on the main thread. When a drag starts, macOS wants the file before it goes on. So `fileForDragging` writes it there, and also makes the image if it is not ready. To keep that rare, `prepareForDragging` makes the image elsewhere as soon as the pointer comes near.

Do not silence these errors with `@unchecked Sendable` or `nonisolated(unsafe)`.

### Use `struct` and `enum` by default

A `struct` or `enum` is copied, so nobody can change your copy:

```swift
var first = Crop(width: 100)
var second = first
second.width = 50  // `first.width` is still 100.
```

A `class` is shared. Use one only when identity matters, such as for a window.

### Do not use `!`, `try!` or `as!`

They crash the app when the assumption is wrong. Say what happens instead:

```swift
guard let display = displays.first else {
  throw CaptureError.noDisplay
}
```

In tests, use `try #require(value)`.

### Handle every error

When the user could notice a failure, show a clear message. Never leave a `catch` empty:

```swift
do {
  try folder.save(image)
} catch {
  showMessage("Cropt could not save the image. Choose another folder.")
}
```

### Expose as little as possible

Start with `private`. Remove it when another file needs the code. Use `public` only for what the app uses from CroptCore, and explain every `public` declaration with a `///` comment:

```swift
/// Decides what Cropt does.
public final class AppController {
  private let application: any ApplicationControlling  // Only this type can use it.
}
```

There is one exception. The tests see only what is `public`, because they do not use `@testable`. A few declarations of the Editor are `public` just for them: `finishTyping`, `change(_:)`, the setter of `EditorContent.annotations`, and the named choices of shapes and Redactions, such as `.filled`. Add another only when a test cannot do the same as the user does, and list it here.

### Pass dependencies in

A type receives what it needs through `init`. Do not create your own singletons (`static let shared`). This is what lets the tests use in-memory versions:

```swift
let clipboard = InMemoryClipboard()
let controller = AppController(/* ... */ clipboard: clipboard /* ... */)
```

### Treat warnings as errors

Every warning stops the build. Fix the cause. Strict memory safety is on too, so calls that can break memory, mostly C APIs, need the word `unsafe`:

```swift
let status = unsafe RegisterEventHotKey(/* ... */)
```

Keep such code in one small file per API, and point it out in the review. Two cases differ:

- Core Graphics: `CGContext.canvas` in `ImageDrawing.swift` makes every ordinary drawing area. Only `ScrollBitmap` and `RedactionBitmap` give it memory of their own, each for its own pixel layout.
- The compiler also asks for `unsafe` to read a few old AppKit properties, such as `NSView.window`. That is fine where they are used.

### Add no third-party dependencies

Cropt uses only Apple frameworks. An exception needs the maintainer's approval.

## Tests

Tests use [Swift Testing](https://developer.apple.com/documentation/testing). Write the failing test first, then the code that makes it pass. Test what leaves the app, such as the exported image or the saved file, not internal state:

```swift
@Test("Escape leaves the clipboard as it was")
func cancel() async {
  let before = Data("copied earlier".utf8)
  let clipboard = InMemoryClipboard(png: before)
  let cropt = InMemoryCropt(clipboard: clipboard)  // A whole Cropt without macOS.
  cropt.user.selection = nil  // This user presses Escape.

  await cropt.controller.perform(.captureArea)

  #expect(clipboard.png == before)
}
```

## Security and appearance

- Captures can hold passwords. Never log image content, typed text, file names or window titles.
- `scripts/verify-bundle.sh` lists the only entitlements Cropt may have. A network entitlement is never allowed.
- Never commit signing keys. See [docs/signing.md](docs/signing.md).
- Every window is light with dark text, even when macOS uses the dark theme.

## Licence

Contributions are released under the Apache License 2.0. Keep the credit in `NOTICE`.
