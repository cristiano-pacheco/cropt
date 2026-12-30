# End-to-end tests

`scripts/e2e.sh` starts the real app, clicks, drags and types in its windows, and compares the files that come out pixel by pixel. The windows are invisible, and your clipboard, settings, files and pointer are left alone, so you can go on working.

```sh
scripts/e2e.sh                  # Every scenario, at 1x and 2x.
scripts/e2e.sh crop --scale 2   # Those with "crop" in their name, at 2x.
scripts/e2e.sh --rounds 50      # Each 50 times, to find one that fails sometimes.
scripts/e2e.sh --help
```

A failure says what was wrong, what was on screen and what the user had done. `.build/e2e` has the wanted and actual images and a picture of each window.

## Write a scenario

A scenario is an entry in a list in `Sources/CroptEndToEnd/Scenarios`. A new list goes into `Scenario.all`.

```swift
Scenario("Draw an arrow and save it") { user in
  let picture = try await user.captureArea()
  let editor = try await user.edit()
  try await editor.choose("Arrow")
  try await editor.drag(from: CGPoint(x: 60, y: 80), to: CGPoint(x: 420, y: 300))

  try await user.click("Save", in: editor)
  let arrow = ArrowAnnotation(
    start: CGPoint(x: 60, y: 80), end: CGPoint(x: 420, y: 300), style: AnnotationStyle())
  try check(try await user.savedPicture(), is: try await picture.with([arrow]), "the file")
}
```

- `user` is the person, and `user.mac` their Mac in memory: screen, clipboard, folder, clock, menu bar.
- Points are pixels of the image, from the top left corner. Every screen pixel has its own colour, so an image that is one pixel off fails.
- Find a control by the name VoiceOver says. `"Arrow"` also finds "Arrow (A)". A control without a name is a bug in the app.
- Choose from a menu with `click("100%", in: editor, choosing: "200%")`. Answer a question with `user.answer("Quit and lose 1 capture?", .no)`. A question nobody expects is a failure.
- `User+Gestures` has the trackpad and the wheel, such as `user.pinch(by:at:in:)`.
- Check what leaves the app: the file, the clipboard, the drop. Check a window only when nothing leaves.
- Every action returns once the main thread is idle. For later work use `user.wait(for:until:)`, and for the app's clock `user.letTimePass`. Never wait for a fixed time.
- Cropt quits at the end. If a Capture is then nowhere else, say `user.capturesToLose = 1`. For a Board that was not kept, say `user.losesBoard = true`.
- A covered window cannot be clicked. Bring it to the front first.
- If a scenario fails and then passes, the scenario or the app has a bug. Look for it with `--rounds 50`.
- Put a bug that another ticket will repair in `user.knownFailure`, with part of today's message. It fails once the bug is gone, so the mark gets removed.

`focus: .real` shows windows and takes the keyboard, for what quiet mode cannot prove. Run those with `--real-focus`, and leave the Mac alone meanwhile.

This is the only target that may use `@testable`. What it cannot cover, such as real screens, permissions and drops into other apps, is in the [list to try by hand](releasing.md#try-by-hand-before-a-release).

## Pictures

The scenarios in `Pictures.swift` compare every surface with an approved picture in `Tests/Pictures`, at 1x and 2x. These pictures are the visual reference of the design.

```sh
scripts/e2e.sh Pictures                  # Only these.
scripts/e2e.sh --approve editor/idle     # Accepts this picture as it is now. A folder works too: editor.
```

Look at the `-actual` picture in `.build/e2e`, at both scales, before you approve it. Try a new picture with `--rounds 10`, because nothing that blinks, fades or is random may be in it.

`scripts/e2e.sh "The controls work" --keep` leaves a picture of every control in every state. `user.keepPicture(of:as:)` does the same for a window in any scenario.

## The films in the README

Two scenarios film the real app on an example screen, so nothing private can be in them. One shows a Capture, the other the Board. `ExampleApp.swift` draws the made-up app they are about, and the chat at the end. They run only when you name them. Make them again when the design changes, and look at them before you commit them:

```sh
scripts/e2e.sh "for the README" --scale 2 --keep
cp .build/e2e/film-a-capture-for-the-readme-2x/capture.gif docs/images/
cp .build/e2e/film-the-board-for-the-readme-2x/board.gif docs/images/
```
