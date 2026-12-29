# Design rules

What the interface must do, and why. Values such as colours, sizes and distances are in the code named here. The approved look is in `Tests/Pictures`. [exports.md](exports.md) says when Thumbnails and Editors appear and leave.

## Look

- Every window is light with dark text, whatever the theme of macOS.
- Take every colour, size, font, shadow and duration from `Sources/CroptApp/Design`, and every control (`PillButton`, `IconPill`, `Slot`, `PopoverMenu`, `designField`) too.
- Text has a contrast of at least 4.5, icons and handles 3. Increase Contrast gives every pill a strong edge.
- Each window has one blue button, the one that finishes the task.
- Every action has a visible button, so the user never needs a shortcut.
- Positions and sizes are whole points, and lines lie on whole device pixels at 1x and 2x.
- With Reduce Motion things only fade. A click during an animation always counts. The root view of a window needs `followingDisplayOptions()`.

Before you call a new window or control finished, look at it in each of these states: hover, pressed, chosen, disabled, keyboard focus, working, failed, wrong value, empty, tiny image, huge image, 1x and 2x.

**Accessibility.** Every control has a name, a role and a state for VoiceOver, and a tooltip with its key. Tab goes from the top bar to the canvas to the bottom bar. Escape closes a popover first.

## Editor

- One row of tools above the image and one bar below. The three style slots keep their place. They hold the colour, the size and one more choice. An empty slot stays blank, so nothing moves.
- A click that brings the Editor back to the front must not draw.
- With a drawing tool, a press on the selected mark moves it, and a press elsewhere draws. Pencil and Highlighter always draw. Space and drag pans with every tool.
- 100% means one image pixel for each screen pixel. `EditorZoom` enlarges small images in whole steps, so they stay sharp.
- An image being prepared never shows an older version, because that may show what a Redaction hides.

## Board

- `BoardScene` says where everything is, how large, and with which corners and shadow. The window shows it with one Core Animation layer for each image, because drawing all of them again takes longer than a frame. `BoardRenderer` draws the Export from it. Put whatever is new to see in `BoardScene`, or the two will differ.
- A layer shows `BoardImage.flat`, made once away from the main thread. Never call `AnnotatedImage.draw` for each frame of the window, because it makes a flat copy at full size every time.
- The white page beneath the images is the whole Export, with its margin. Only the shadow around the page belongs to the window.
- 100% is one point on the Board for one on the screen, because images have different pixels per point. The page is never enlarged to fill the window. The keys, steps and limits are those of the Editor.
- `BoardViewport` says which part the window shows, and is the only conversion between the window and the Board. Zooming and panning change one transform and draw no image again. They never change the Export.
- The Board opens fitted and stays so while the window changes its size, until the user zooms or pans. After that it moves by itself only when new images arrive, to show them.
- Two fingers, the middle button, and Space with a drag pan. A plain drag does not, unlike in the Editor. Part of the images always stays in the window, because an empty surface says nothing about the way back.
- The keys and the bar glide to the new zoom, so the user sees where they are. The pointer and the trackpad change it at once.
- A small image gets smaller corners, or they would cut away its content.
- An empty Board says what to do, and its blue button adds images. After that the blue button is Copy.

## Marks

- Sizes are steps, from Extra small to Extra large. `MarkScale` turns a step into pixels for each image, so marks look right on small and large ones.
- An outline and a soft shadow keep line marks visible on red, dark or busy content. On a white page they disappear. Filled Rectangle, Highlighter, Spotlight and Redaction have none.
- An arrow is drawn in multiples of one unit, which shrinks with its length (`ArrowShape`). So a short arrow is a small arrow and never a bare head.
- A Filled Rectangle is opaque with square corners on whole pixels, because people hide passwords with it.
- Core Graphics shadows ignore the current transform. Multiply their offset and blur by the scale, and check the window and the Export.

## Crop

Choosing Crop starts a `CropSession`. The whole image comes back with the present crop on it.

- **Apply** also happens with Return, a double-click inside, another tool, or any way of finishing the Editor. **Cancel** also happens with Escape. Losing the focus does neither.
- After Apply the session is one undo step. After Cancel it leaves none.
- Until the user drags or types, a drag inside draws a new crop. Afterwards it moves the crop. Without this, a first drag near a corner would resize instead of draw.
- A dragged edge snaps to the image and to straight edges in it (`CropSnapping`). ⌘ turns that off.
- Marks outside the crop stay in the list and return with a wider crop.

## Left out on purpose

| Idea | Why |
| --- | --- |
| Video, cloud, share links | They are out of scope, and Cropt has no network access. |
| History on disk, recovery after a crash | It would write Captures to disk, and the README promises not to. The maintainer decides. |
| Dock icon while an Editor is open | Changing the kind of app while it runs causes focus trouble. |
| Rotate, flip, resize or a larger canvas in the Editor | Every mark and Redaction needs a rule for it first. |
| Own colours, eyedropper | Ten colours cover the cases seen, and the system panel takes the focus. |
