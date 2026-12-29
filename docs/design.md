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
- The page beneath the images is the whole Export, with its margin. The shadow around the page belongs only to the window, and so does the `Checkerboard` that stands for a transparent background.
- The user chooses the background from the short list in `BoardBackground`. There is no free colour picker, so every choice looks good. It changes only the page: the window stays light, and each image keeps a white sheet beneath its own transparent parts.
- Clear asks nothing, because one undo brings everything back. It leaves the layout and the background as they are.
- 100% is one point on the Board for one on the screen, because images have different pixels per point. The page is never enlarged to fill the window. The keys, steps and limits are those of the Editor.
- `BoardViewport` says which part the window shows, and is the only conversion between the window and the Board. Zooming and panning change one transform and draw no image again. They never change the Export.
- The Board opens fitted and stays so while the window changes its size, until the user zooms or pans. After that it moves by itself only when new images arrive, to show them, or when no image would be left in the window. A plain drag never pans: Space, the middle button and two fingers do.
- Two fingers, the middle button, and Space with a drag pan. A plain drag does not, unlike in the Editor. Part of the images always stays in the window, because an empty surface says nothing about the way back.
- The keys and the bar glide to the new zoom, so the user sees where they are. The pointer and the trackpad change it at once.
- A small image gets smaller corners, or they would cut away its content.
- An empty Board says what to do, and its blue button adds images. After that the blue button is Copy.
- The bottom bar has the layouts in its middle, so Drag out shows only its grip in a narrow window. Undo, Redo and Delete are on the left, as in the Editor. The ways out are on the right.
- A bar without a control at first needs an `onHover` of its own, or SwiftUI never tells the controls that come later about the pointer.
- The user can drop images anywhere on the window. While the Board would take what the pointer holds, the empty Board turns blue, and later a blue line goes around the images. Without that sign, a drop does nothing.
- `BoardDropTarget` asks each `BoardDrop` in turn whether it wants a drag. To accept another kind of thing, add a `BoardDrop`, before `.images` if it also has a file. A Capture has a kind of its own, `.captures`. The Board never takes a drag that began in its own window, or its finished image would land on itself.
- Paste is never disabled, because Cropt would have to look at the clipboard to know.

**Layouts.** The user chooses how the images lie, and the choice lasts, also after a restart. An undone choice does not. The names stand beside the icons, because icons alone did not tell Two Rows from Grid.

- `BoardPlacement` is the only code that gives an image a place or a size.
- Row, Column, Two Rows and Grid are tidy. In a row all images have the same height, and rows of about the same width get the same width, because loose images of different sizes look careless. An image gets smaller for this but never larger, and one that is much lower than the others keeps its size, or it would make them all tiny.
- Free leaves every image where the user put it. New ones arrive at the size they had on screen.
- `BoardContent.rows` is the reading order, and `images` the stacking order. Keep them apart: bringing an image to the front must not change the order of the story.
- After a drag to another row, the picker shows what the rows look like now. New images still follow what the user chose.

**Dragging.** In a tidy layout the image in the hand follows the pointer, a blue place shows where it will land, and the others make room.

- The others only move when that place still holds after they did, and after the pointer went 8 points further. Without this they jump to and fro.
- Sizes stay the same until the user lets go, or the rows would run away from the pointer.
- The page never moves while the user drags, except at the edge of the window. There the Board scrolls (`Board.scrollAtEdge`), faster the further out, also while the pointer rests. In a tidy layout and for a selection it stops at the end of the page, because nothing can go beyond. After the drop, and after every other change, `Board.followContent` fits it again if it was fitted. Arrow keys do that only when a part would be outside, or an image in Free would seem to stand still.
- A drag over the empty surface selects, unlike in the Editor, where it pans.

**Resizing.** A corner of the only selected image resizes it, always in proportion, and never below a size that can still be taken hold of. On small images the reach of the corners shrinks, so the middle stays free to move them.

- In a tidy layout only the bottom right corner can be taken, because the rows hold the others. The image keeps the size that the user chose, the others make room, and its row no longer follows the width of the others. Choosing a layout takes such sizes back.
- Without a pointer, `+` and `-` do it, and Larger and Smaller in the menu of the image.

**Snapping.** `BoardSnapping` pulls a moved image to the edges, centres and spaces of others, and a resized one to their sizes and edges and to its own size at 100%. It has no control, and ⌘ turns it off during the drag.

- It reaches equally far on screen at every zoom, and starts from where the pointer wants the image, never from the last snap. So letting go of a snap costs only that reach.
- Only images in the window count. A snap to something nobody sees looks like a fault.
- In a tidy layout only sizes snap, because the rows decide the places.
- `DesignColor.guide` marks what it snapped to. In the blue of the selection the two would look the same.

**Movement.** Core Animation takes the images to their places (`Motion.boardMakesRoom`), so the main thread does nothing for it. The layers have their final places at once, so a click during the movement counts there. What the pointer holds is never animated. The order of the layers says what lies on what. Do not use `zPosition`: macOS ignores it when it draws a view into a picture.

**Bars.** They read `Board.summary`, which seldom changes. Reading `content` would lay them out again for each frame of a drag.

**Keys.** An arrow key moves the selected Annotation, or the selected images: by 1 point in Free, or 10 with ⇧, and by one place in a tidy layout. With ⌥, or when nothing is selected, it selects the next image, so each one can be reached without a pointer.

**Order and copies.** Bring to Front and Send to Back are there for images only in Free, because in rows nothing overlaps, and always for an Annotation, which changes its place among those of its image. Duplicate has no button, against the rule above: the maintainer decided that the menu of the image and ⌘D are enough.

**Annotations.** The top bar has the tools of the Editor in the same place, with the same keys, looks and controls (`MarkingTools`, `StyleSlots`). An empty Board hides them, and nothing stays on it when the last image goes.

- Cropt decides what an Annotation belongs to when the user draws or moves it, from where it lies (`BoardContent.adopt`). A new colour or a moved image never changes that. A line between two images follows both, one end each. Another mark over several images goes with the one it covers most, or a text or a Counter with the one under its middle. A caption near an image goes with that image. The rest belongs to the Board and stays where it is.
- What reaches over several images or belongs to the Board lies above all images (`BoardScene.Overlay`), and so does what the user puts on it later. An `OverlayLayer` shows it. Counters have one numbering for the whole Board.
- A Redaction or Filled Rectangle becomes one part for each image it touches (`BoardContent.parts`), and a Filled Rectangle also covers the space beside them. A Redaction or Spotlight beside every image does nothing: a new one goes away, and a moved one goes back. A Spotlight darkens only the image under its middle. `docs/redaction.md` has the reasons.
- In a narrow window Add Images is called Add, so that all tools fit. The names of the layouts stay, because their icons alone did not tell Two Rows from Grid.
- Each other Annotation has an `AnnotationLayer` on the layer of its image, so it moves with the image, may reach beyond it, and is covered by images in front. It is drawn again only when it looks different, or once a zoom or a resize ends.
- The handles (`SelectionMarks`) and the view that takes the keys (`CanvasTyping`) are those of the Editor. On the Board they use `Board.selectedAnnotation`, in the measures of the image, because macOS spaces letters differently at each size. They are views, so a zoom does not glide while an Annotation is selected.
- While the user types, keys, ⌘V and ⌘Z go to the text. New images wait until the typing ends.
- VoiceOver reads each Annotation after its image, with the name of its tool and its text. Those above all images come last, with the images they follow.

**Undo.** There is one history for the whole Board. Whatever changes an image or an Annotation records its step with `Board.change` or `Board.recordStep`.

`scripts/e2e.sh "Measure dragging" --keep` drags 20 Retina images and writes what each frame costs to `.build/e2e`.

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

**On the Board** the tool crops the only selected image, and the Board itself has no crop. `BoardCrop` is the same crop, and the Board takes its result over at the end, as one step to undo.

- All of the image lies over the others meanwhile, with what the crop keeps in its place. New images wait until the end.
- In Free the rest of the image and all others then keep their place and scale. A tidy layout lines the images up again after the new proportions.
- Marks that lie only in what was cut wait there unseen. A caption beside the image was never part of it, so it follows the edge it lies beyond, or it could lie on the next image.
- Copy, Save, dragging out, a layout, a background, Clear and closing the window also apply the crop.

## Left out on purpose

| Idea | Why |
| --- | --- |
| Video, cloud, share links | They are out of scope, and Cropt has no network access. |
| History on disk, recovery after a crash | It would write Captures to disk, and the README promises not to. The maintainer decides. |
| Dock icon while an Editor is open | Changing the kind of app while it runs causes focus trouble. |
| Rotate, flip, resize or a larger canvas in the Editor | Every mark and Redaction needs a rule for it first. |
| Own colours, eyedropper | Ten colours cover the cases seen, and the system panel takes the focus. |
