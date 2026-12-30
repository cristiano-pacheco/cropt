# Contributing to Cropt

[Open an issue](https://github.com/cristiano-pacheco/cropt/issues) for a bug or an idea. Cropt takes no pull requests from other people, and GitHub lets only collaborators open one. The rest of this page is for the maintainer and for anyone who works on a fork.

You need an Apple Silicon Mac with macOS 26 or newer and the Command Line Tools (`xcode-select --install`). Xcode is optional.

| Command | What it does |
| --- | --- |
| `scripts/check.sh` | Checks formatting, builds, runs the tests. Must pass before every commit. |
| `scripts/e2e.sh` | Uses the real app from [end to end](docs/end-to-end.md). |
| `swift format --in-place --recursive Package.swift Sources Tests` | Fixes formatting. |
| `scripts/test.sh --filter AppMenuTests` | Runs some of the tests. Without Xcode, plain `swift test` cannot find the Testing framework. |
| `scripts/audit.sh` | Looks for mistakes in the scripts and workflows, and for secrets in the git history. |
| `scripts/verify-sanitizers.sh` | Looks for thread and memory errors. |
| `scripts/bundle.sh` | Builds, [signs](docs/signing.md) and verifies `dist/Cropt.app`. |

[GLOSSARY.md](GLOSSARY.md) defines the project's words, and [GLOSSARY-MAP.md](GLOSSARY-MAP.md) says where each one lives in the code. Recipes: [an Annotation](docs/annotations.md), [a setting](docs/settings.md), [an Export option](docs/exports.md#export-options).

## Code

Follow the [Swift API Design Guidelines](https://swift.org/documentation/api-design-guidelines/), then the [Google Swift Style Guide](https://google.github.io/swift/). `swift format` is the only style tool.

- **Keep decisions in CroptCore.** When CroptCore needs something from macOS it declares a protocol. CroptApp implements it with macOS, and the tests implement it in memory.
- **Pass dependencies through `init`.** No singletons of our own.
- **Let the compiler find data races.** Interface code is `@MainActor`, and slow work such as joining images runs elsewhere with `async`. Fix these errors without `@unchecked Sendable` or `nonisolated(unsafe)`.
- **Prefer `struct` and `enum`.** Use a `class` only when identity matters, as for a window.
- **Handle every failure.** Use `guard` or `throw` in place of `!`, `try!` and `as!`, and `try #require` in tests. When the user could notice a failure, show a message that says what to do. Never leave a `catch` empty.
- **Keep access narrow.** Start with `private`. Use `public` only for what CroptApp needs, with a `///` comment.
- **Warnings are errors**, and strict memory safety is on. Keep code that needs `unsafe`, mostly C APIs, in one small file for each API. Make drawing areas with `CGContext.canvas`. Only `ScrollBitmap` and `RedactionBitmap` allocate their own memory.
- **Apple frameworks only.** A third-party package needs the maintainer's approval.

One slow task has to stay on the main thread. macOS wants the file as soon as a drag starts, so `fileForDragging` writes it there. `prepareForDragging` makes the image earlier, when the pointer comes near.

## Tests

Write the failing test first, with [Swift Testing](https://developer.apple.com/documentation/testing). Check what leaves the app, such as the exported image or the saved file, through CroptCore's public interface. `InMemoryCropt` is a whole Cropt without macOS:

```swift
@Test("Escape leaves the clipboard as it was")
func cancel() async {
  let before = Data("copied earlier".utf8)
  let clipboard = InMemoryClipboard(png: before)
  let cropt = InMemoryCropt(clipboard: clipboard)
  cropt.user.selection = nil  // This user presses Escape.

  await cropt.controller.perform(.captureArea)

  #expect(clipboard.png == before)
}
```

`CroptCoreTests` does not use `@testable`. A few declarations are `public` only for it: `ImageEditing.finishTyping`, `ImageEditing.change(_:)`, `ImageEditing.image`, the setter of `EditorContent.annotations`, and the named choices such as `.filled`. Add another only when a test cannot do the same as the user, and list it here.

`CroptAppTests` is only for the parts of CroptApp that work on real files, such as `NewFile`. It uses `@testable`, writes in a temporary folder of its own and never opens a window.

Each new screen and each repaired bug also needs an [end-to-end scenario](docs/end-to-end.md).

## Security

- Captures can hold passwords. Never log image content, typed text, file names or window titles.
- `scripts/verify-bundle.sh` lists the only entitlements Cropt may have. A network entitlement is never allowed.
- Never commit signing keys.

## Licence

The code is released under the Apache License 2.0. A fork keeps the credit in `NOTICE`.
