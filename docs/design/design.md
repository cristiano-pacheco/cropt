# Cropt: usability and visual overhaul

The design every implementer follows. Facts: `facts.md`. Pictures: `mockups/*.png`, which are the **quality gate**: the built app is compared with them picture by picture. They were drawn from code with made-up content, and are made by `mockups/src` (`swiftc -swift-version 5 *.swift -o /tmp/mock && /tmp/mock <folder>`). Words follow `GLOSSARY.md`.

**Units.** pt = screen point. px = pixel of the original image. `ppp` = pixels per point of the Capture (2 on Retina).

**What is known about CleanShot X.** The user supplied three pictures and one statement. They confirm the Editor layout, the style slots of Arrow and Text, the look of the arrow, the hover state of the Thumbnail, and that Done closes the editor and brings the Thumbnail back. **Crop mode, and what happens on a click outside, are still unconfirmed.** Those two are designed on merit and claim no parity. Copy none of its icons, artwork or texts.

**This replaces two exclusions of spec 276**, because the user now asks for them: recovering a closed Capture, and changing Annotations after the Editor closed. Both stay in memory only. The rest of 276 holds: sandbox, no network, Screen Recording as the only permission, no third-party code, lossless PNG, irreversible Redaction.

---

## 1. Life of a Capture

### The rule

1. **While an Editor has the keyboard, its Thumbnail is hidden. In every other case the Thumbnail is on screen, with the image as edited so far.**
2. **It stays until the user copies, saves, drops or closes it. Even then it can be brought back.**

A click elsewhere never hides or closes the Editor window. It stays where it was, and other windows may cover it. Hiding it would repeat the complaint ("the window vanished") and stop the user from reading another window beside it.

The rule follows the keyboard focus, not whether the window is covered. Focus is one clear event. "Covered" flickers while windows move, and the user could not predict it.

### States

| State | On screen | What is kept |
|---|---|---|
| **Resting** | Thumbnail | Original, plus edits if there are any |
| **Editing** | Editor with the keyboard | The same, live |
| **Set aside** | Editor without the keyboard, and Thumbnail | The same, live |
| **Closed** | Receipt for 6 s, then nothing | The same, in Recently Closed |
| **Gone** | Nothing | Nothing |

### Transitions

| From | Event | To | Details |
|---|---|---|---|
| – | Capture | Resting | |
| – | Capture, only "Open the Editor" is on | Editing | A Thumbnail exists from the start, hidden |
| Resting | Edit, or a click on the picture | Editing | Editor in front with focus. Earlier marks are still objects |
| Editing | Another app gets the focus | Set aside | Thumbnail within 300 ms |
| Editing | Click on the wallpaper | Set aside | macOS may sweep windows aside; the Thumbnail must stay (`.stationary`) |
| Editing | Settings, or another Editor, gets the focus | Set aside | Each Editor follows the rule by itself, so with several only the front one has no Thumbnail |
| Editing | Editor still fully visible beside the other window | Set aside | Same rule. The small redundancy is the price of being predictable |
| Editing | Minimised, or the user changes Space | Set aside | |
| Editing in full screen | The user leaves that Space or app | Set aside | A click on the Thumbnail returns to that Space |
| Editing | A popover, question or folder panel of Cropt opens | Editing | Not a loss of focus. Check again when it closes |
| Editing | An area or window selection opens | Editing | Check again when it ends |
| Set aside | Click on the picture, Edit, the menu bar item, or the Editor itself | Editing | The same window, with marks, selection, undo history and zoom |
| Editing, Set aside | **Done**, ⌘W, red button | Resting | **Never asks.** Edits stay editable. Copies and saves nothing. Undo history ends |
| Editing, Set aside | Copy or Save worked, or a drop was accepted | Closed | Window and Thumbnail both leave |
| Resting | The same | Closed | |
| Any | Copy or Save failed or was cancelled | Unchanged | The existing message explains |
| Resting, Editing, Set aside | Pin | Unchanged | A Pin is not a kept copy |
| Resting, Set aside | × | Closed | Receipt "Closed – Undo". A running copy or save finishes first, as today |
| Closed | Undo or Bring Back, on the receipt or in the menu | Resting | Edits editable |
| Pin | Closed, and its Capture is nowhere else | Closed | |
| Closed | Five newer ones, 60 minutes, "Clear Recently Closed", or quit | Gone | |
| Any but Closed | Quit | Gone, after asking | One question that counts every image not kept, including edits |

Consequences:

- **No slip leads to Gone.** What remains is a crash or forced quit (see "later" in `tickets.md`) and the last two rows.
- The dialogs "Close without exporting your changes?" and "Close and lose this capture?" disappear.
- An automatic After-Capture copy or save does not close the Thumbnail. Only the user's own action does.
- When the screen is full of Thumbnails, the newest covers the oldest, as today. "Save All" and "Close All" (section 6) reach them.

### What the Thumbnail of an edited Capture gives out

Every action uses the **current** content, never the original or an older Export. While the Editor is open, Copy, Save, Pin and drag on the Thumbnail go through `OpenEditors`. This is a security rule: the original may show what a Redaction hides.

- Draw the preview with the renderer at preview size, without encoding a PNG. Make the full Export on hover or on the action.
- If the preview takes longer than 200 ms, show a grey card with a pencil. Never show the unedited image meanwhile.
- Text being typed is part of the picture and stays open. A crop in progress counts as applied in the picture. Losing the focus ends neither.

### Recently Closed

- At most 5, for at most 60 minutes, in memory. Nothing goes to disk. Quitting does not ask about them: the user closed them.
- Each keeps the original PNG, the `EditorContent`, the last preview and the **key of the Redaction colours**. A new key on every reopening would give an attacker another measurement (`docs/redaction.md`). The same holds between Resting and Editing.
- Menu bar: "Recently Closed ▸", with items such as "14:32 – 1900 × 1100" and a small picture, then "Clear Recently Closed". Absent when empty.

### Receipt

A slip in the place of the Thumbnail that left: same width, 44 pt high, at the edge of its slot nearest the corner. See `mockups/thumbnails.png`.

| After | Text | Action |
|---|---|---|
| Copy | Copied | Bring Back |
| Save | Saved | Bring Back |
| Drop | Dropped | Bring Back |
| × | Closed | Undo |

It leaves after 6 s, and the time stops while the pointer is over it. The other Thumbnails close the gap only then, so nothing moves under the pointer. VoiceOver announces it. When an Editor copies or saves, the receipt appears in the slot of its Thumbnail.

### Setting

Quick Access tab: **"Close after copying, saving or dropping"**, on by default. When off, both stay open and the button shows "Copied" or "Saved" with a tick for 1.5 s. ⌥-click does the opposite once.

### Implementation notes

- Report `windowDidBecomeKey` and `windowDidResignKey` of `EditorWindow` to CroptCore. On resign, wait 150 ms, then check that the key window is neither this one, nor a child window or popover of it, nor modal.
- Decide everything in CroptCore, so tests can drive it.
- `ThumbnailPanel`: add `.stationary` to `collectionBehavior`, and set `canHide = false` so Hide Others keeps it.
- `EditorCanvas.acceptsFirstMouse` stays false: the click that returns to an Editor must not draw.

---

## 2. Visual language

Soft white pills on a very light surface, one blue. Always `NSAppearance(.aqua)`; never `.labelColor` or other colours that follow the theme.

### Colours (sRGB)

| Token | Value | Use | Contrast |
|---|---|---|---|
| `text` | #1D1D1F | Text and icons | 16.4 on bar |
| `textSecondary` | #5C5C63 | Labels, chevrons, sizes | 6.5 on bar, 6.0 on canvas |
| `accent` | #0B63E5 | Primary pill, chosen tool, links, handles | 5.3 with white, 5.2 on bar |
| `accentTint` | #DCE8FD | Chosen row in a popover | 4.3 with accent |
| `bar` | #FCFCFD | Top and bottom bar | |
| `canvas` | #F3F4F6 | Around the image | |
| `surface` | #FFFFFF | Pills, popovers, fields | |
| `group` | #EBECEF | Capsule behind the tools | 14 with text |
| `separator` | #DADCE1 | Lines | |
| `groupSeparator` | #D0D2D8 | Lines between tools | |
| `fieldEdge` | #B9BCC4 | Edge of text fields | |
| `disabled` | #A9ABB2 | Disabled icons | exempt |
| `success` | #1B7F3B | Tick | 5.1 on white |
| `danger` | #C62828 | Destructive text | 5.6 on white |
| `warningTint` | #FFE9B3 | Behind a message that asks for something else | 14 with text |

Text needs at least 4.5, icons and handles 3. With Increase Contrast on, every pill gets a 1 pt #6E7078 edge and separators use that colour.

### Shapes and sizes

- Pill: 28 pt high, fully round, `surface`, shadow y 1, blur 4, black 13%, edge 0.5 pt black 9%. Icon pill 40 wide, slot with chevron 48, middle slot 62.
- Tool: 36 × 28 inside the capsule. The chosen one is a full `accent` pill with a white icon.
- Popover: radius 12, rows 40 pt with radius 8, 6 pt padding, shadow y 6, blur 20, black 25%.
- Thumbnail and receipt: radius 14.
- Spacing: 4, 8, 12, 16, 24, 32 pt.
- System font: 13 medium in pills, 13 semibold in the primary pill, 12 for secondary text, 11 semibold in badges. Monospaced digits for numbers.
- SF Symbols, medium weight, 13.5 pt in the bars, 12.5 pt semibold on the Thumbnail.

### States

| State | Pill | Tool | Primary |
|---|---|---|---|
| Hover | Black 6% over it | Black 8% | #0A58CC |
| Pressed | Black 12% | Black 14% | #084AAC |
| Chosen | – | `accent`, white icon | – |
| Disabled | `disabled` content | same | `accent` at 40% |
| Keyboard focus | 2 pt `accent` ring, 2 pt outside | same | same |

Every icon has a tooltip with name and key, such as "Arrow (A)". Tooltips also work while Cropt is not in front.

The image on the canvas has a shadow of y 2, blur 10, black 18%, and a 0.5 pt edge of black 12%.

### Motion

| What | Motion |
|---|---|
| Thumbnail appears | 180 ms ease-out: fade, and 8 pt from the side of its corner |
| Thumbnail hover layer | 120 ms fade in, 100 ms out |
| Thumbnail to receipt | 160 ms cross-fade |
| Stack closes a gap | 200 ms ease-in-out |
| Crop applied or cancelled | 200 ms zoom to the new fit |
| Tool, button states | Immediate |

With Reduce Motion: no movement or zoom, only 100 ms fades. A click during an animation always counts.

### Every state

`mockups/states.png` shows them. A surface is finished when each of these was built and looked at:

| Case | What happens |
|---|---|
| Hover, pressed, chosen, keyboard focus, disabled | The table above |
| Working | After 200 ms the label gives way to a spinner; the button keeps its width |
| Failed | The existing message says what happened and what to do. Capture, edits and windows stay as they were |
| Wrong value | `danger` edge and a reason beside the field |
| Nothing to show | An empty style slot leaves its space blank. "Recently Closed" is absent. No empty popover or menu ever opens |
| Tiny image (1 × 1 to 40 × 24 px) | Thumbnail shows it at its own size on #EDEFF3. The Editor enlarges it. Handles stay usable |
| Huge image (3456 × 2000, 1000 × 64,000) | Thumbnail shows the top and the size badge. The Editor follows the zoom rules |
| Long text | Text marks wrap at the right edge of the image. Labels in the app never wrap: the minimum window width has room for all of them |
| 1x and 2x display | Lines of 1 pt and edges of frames lie on whole device pixels. Edges of 0.5 pt become 1 device pixel at 1x |

**Aligned to the pixel**: positions and sizes of every control are whole points, and whole device pixels after centring. Icons sit on the optical centre of the pill, at most 0.5 pt off.

**Keyboard and VoiceOver**: Tab goes from left to right through the top bar, the canvas, the bottom bar. Arrow keys move inside the tool capsule and in popovers, Escape closes a popover first. Every control has a name, a role and its state ("Arrow, selected"), slots also their value ("Colour, red"). The end-to-end tests find controls by those names, so a missing one fails a test.

---

## 3. Editor

See `editor-idle.png`, `editor-arrow.png`, `editor-arrow-styles.png`, `editor-text.png`, `editor-small.png`.

### Structure

One row in the title bar, the canvas, and one thin bottom bar. No second row of options. 52 pt + canvas + 52 pt.

**Top bar**, from left to right:

1. Traffic lights.
2. **Crop** as its own pill. The space beside it is for "add image" and "background", which are later work.
3. The capsule: Select V, Rectangle R, Filled Rectangle F, Ellipse E, Line L, Arrow A, Text T, Redaction B, Spotlight S, Counter N, Pencil P, Highlighter H.
4. Three **style slots** that keep their place and follow the tool or the selection.
5. At the right: **Save**, then **Done** in blue.

**Bottom bar**: zoom menu, Undo and Redo, then Duplicate and Delete with a selection | "Drag out" in the middle | size of the result, Pin, Copy.

Symbols: `cursorarrow`, `rectangle`, `rectangle.fill`, `circle`, `line.diagonal`, `arrow.up.right`, `textformat`, `checkerboard.rectangle`, `flashlight.on.fill`, `1.circle`, `scribble.variable`, `highlighter`, `crop`.

### Style slots

| Tool | Slot 1 | Slot 2 | Slot 3 |
|---|---|---|---|
| Arrow | Colour | Thickness | Tapered, Straight, Double |
| Text | Colour | Font size, shown as "18 pt" | White label, Label, Outlined, Plain, Code label |
| Line, Rectangle, Pencil | Colour | Thickness | – |
| Ellipse | Colour | Thickness | Outlined, Filled |
| Filled Rectangle | Colour | – | – |
| Counter, Highlighter | Colour | Size | – |
| Redaction | – | Strength | Pixelate, Blur |
| Select without a selection, Spotlight | – | – | – |

An empty slot shows nothing, and the others do not move. A slot opens a popover under it: colours as two rows of five 24 pt swatches, everything else as rows with a drawn example and a name (`editor-arrow-styles.png`). A choice applies at once and closes the popover. The examples use the real geometry.

With Redaction chosen, a white pill on the canvas, 8 pt below the top bar, says "For passwords, use Filled Rectangle". A click on it chooses that tool. The advice must stay visible, not only in a popover.

### Where this differs from the reference, and why

| Difference | Reason |
|---|---|
| Undo and Redo as buttons, bottom left | The picture shows none. This user works with the mouse and does not use shortcuts |
| Duplicate and Delete appear beside them | Same reason |
| Copy has its word, not only an icon | It is one of the two actions that finish the work, and unexplained icons were a finding |
| "Save" instead of "Save as…" | Decided: it writes to the chosen folder without a dialog |
| Canvas #F3F4F6 instead of white | Most Captures are white pages. On white, only a shadow would show where the image ends |
| Very small images open enlarged | At 100% a 180 × 80 pt image is hard to crop or mark. Those as large as the one in the picture stay at 100% |
| No add image, background, share, cloud | See "later". Cloud is out of scope |

### Window

- `.fullSizeContentView`, transparent title bar, title hidden but set, for VoiceOver and the menu. An empty unified `NSToolbar` gives the large corners and centres the traffic lights; use it if the content can lie under it. Empty parts of the top bar move the window, and a double-click there zooms it.
- Smallest content: 940 × 500. Otherwise the image at 100% plus 32 pt on each side plus the bars, up to 85% of the visible screen. It keeps its size when a crop is applied.

### Zoom

100% means one image pixel for each screen pixel, as today. Opening zoom, first rule that applies:

1. Very tall or very wide image: as today.
2. The image at 100% covers less than half of the canvas in both directions: the largest of 400, 300 and 200% that covers at most 70% of it in both.
3. Otherwise fit, never above 100%.

"Fit in Window" follows the same rules, also after a crop and when the window changes, until the user chooses a zoom. The menu has Fit in Window, 50, 100, 200 and 400%. Pinch, ⌘ and wheel, and the keys stay. **Space and drag pans with every tool.**

### Finish actions

| Action | Feedback | Next state |
|---|---|---|
| Done, ⌘Return, ⌘W, red button | The Thumbnail appears with the edits | Resting |
| Copy, ⌘C | Receipt "Copied" | Closed |
| Save, ⌘S | Receipt "Saved" | Closed |
| Drag out | Receipt "Dropped", if accepted | Closed. Not accepted: unchanged |
| Pin | The Pin appears; the button shows a tick for 1.5 s | Unchanged |

If an image takes longer than 200 ms, the button shows a small spinner and the other finish actions wait.

The first Save still asks once for the folder, starting at the Desktop. The sandbox allows nothing else without a new entitlement.

---

## 4. Marks

### Size follows the image

One base size *u* for each Editor, fixed when it opens. *w* and *h* are the original in px:

    d = sqrt(min(w, 2h) · min(h, 2w)) / ppp
    u = max(1, round(clamp(d / 150, 2.5, 7) · ppp))

| Image | u | Arrow at step M |
|---|---|---|
| 360 × 160 @2x | 5 px | 7 px |
| 1900 × 1100 @2x | 10 px | 14 px |
| 3456 × 2000 @2x | 14 px | 20 px |
| 1900 × 1100 @1x | 7 px | 10 px |
| 1000 × 64,000 @2x | 9 px | 13 px |

Steps: XS 0.5, S 0.75, **M 1**, L 1.5, XL 2.25. An Annotation stores px. What is remembered between Editors is the step.

| Kind | Size at step M |
|---|---|
| Arrow, thickness *t* | 1.4 u |
| Line, Rectangle, Ellipse, Pencil | 0.6 u |
| Highlighter | 3 u |
| Counter, diameter | 4.4 u |
| Text, font size | 3.6 u |

Round to whole px, at least 1. Text shows its size in pt (px / ppp) and also offers 12, 14, 18, 24, 36, 48 and 72 pt. The setting `editorThickness` (px) gives way to a new key for the step; the old value is ignored.

### Colours

Red #F0342F (default), orange #FF8A00, yellow #FFCC00, green #1FA851, blue #1273FF, purple #8A4DFF, pink #F0468F, black #000000, grey #8E8E93, white #FFFFFF. Black stays pure: it is the colour to hide things with.

### Arrow

See `mockups/arrows.png`. `mockups/src/Arrow.swift` is the reference geometry; take the shape from it, not its code style.

*t* is the width of the shaft where it meets the head. All parts are multiples of the unit *k*, so a short arrow is a small arrow and never a bare triangle:

    k = min(t, L / 6)     tapered and straight
    k = min(t, L / 9)     double
    L = length along the curve

| Part | Value |
|---|---|
| Head length, tip to barbs | 3.1 k |
| Half width at the barbs, before rounding | 1.5 k |
| Notch: where shaft and head meet, from the tip | 2.8 k |
| Half width of the shaft at the head | 0.5 k |
| Half width at the tail, tapered | 0.16 k |
| Half width at the tail, straight | 0.5 k |
| Tail | Half circle that ends at the start point |
| Radius of tip, barbs, notch | 0.08 k, 0.12 k, 0.12 k |
| Tip shift | 0.111 k: the sharp corner lies this far beyond the end, so the rounded tip touches it |

**Compared with the user's picture.** I measured its three arrows (113, 93 and 71 px long, all the same thickness) and an arrow of ours with the same length:

| At a length of 113 | Picture | Ours |
|---|---|---|
| Shaft at the tail | 2.5 | 2.5 |
| Shaft in the middle | 5.5 | 5.5 |
| Shaft at the head | about 7.4 | 7.3 |
| Widest part of the head | about 20.5 | 20.7 |
| Head length | about 22 | 23 |

In the picture the head keeps its size when the arrow gets shorter, as ours does. It has no visible outline and a very faint shadow, at most 5% darker.

**Styles**: Tapered (default), Straight, Double (straight, with a head at both ends).

**Bending.** Any arrow bends when the user drags its middle handle. With start S, end E and middle M, the centre line is the quadratic curve from S to E with control point C = 2M − (S + E)/2. Measure widths along the curve; 64 samples are enough. A head points from the place 2.8 k before the tip to the tip. It is straight again when M comes within 4 pt of the middle of S–E. Moving an end turns and scales M with S–E.

**Reference for tests**, (0, 0) to (200, 0), t = 10, tapered: bounds x 0 to 200 and y ± 14.0, all ± 0.1. Half width 2.6 at x = 50, 3.6 at 100, 4.6 at 150, 12.2 at 175, 9.9 at 180, 5.2 at 190, all ± 0.15. For (0, 0) to (30, 0): k = 5, half height 7.0.

### Legible on red and busy backgrounds

A thin outline and a soft shadow, on every mark drawn as a line, and on Outlined text. On a light page the white outline disappears into the page, so the arrow looks flat and clean as in the picture. On red, dark or busy content the same outline separates it.

- **Outline**: the shape stroked with round joins below the fill, *halo* wide on each side: max(0.09 k, 0.5 ppp). For strokes use k = 1.5 × the stroke width; for text a third of the font size.
- White. For colours with brightness above 0.75 (0.299 R + 0.587 G + 0.114 B), which are yellow and white, #2B2B30.
- **Shadow** cast by the outline: 0.15 k downwards, blur 0.6 k, black 28%.
- Setting: Annotate, "Outline and shadow on marks", on by default. It is stored in the style, so old marks do not change.
- Never on filled shapes, Highlighter, Spotlight or Redaction.

**Traps**

- Core Graphics shadows ignore the current transform. Multiply offset and blur by the scale of the context, and check the direction both in the window and in the Export.
- `bounds` must include outline and shadow, or strips are left behind.
- `contains` ignores the shadow.

### Other marks

| Mark | Change |
|---|---|
| Rectangle | Corner radius min(2 × stroke, a quarter of the shorter side) |
| Filled Rectangle | Its own tool, not a choice of Rectangle. **Square corners, opaque, whole pixels, no outline or shadow**: it hides passwords |
| Text | Starts black, not with the colour of the other marks. **White label** (default): letters in the colour on a white rounded box. **Label**: rounded box in the colour, letters black or white, whichever reads better; padding 0.35 × and 0.12 × the font size, radius 0.25 ×. **Outlined**: coloured letters with outline. **Plain**. **Code label**: a Label in the monospaced system font |
| Counter | Outline and shadow |
| Highlighter | On dark: strength 0.30 instead of 0.20. #E0E0E0 on #1D1D24 then keeps a contrast of 6.9 |
| Pencil, Line, Ellipse | Outline and shadow |
| Spotlight, Redaction | The drawing does not change |

### Selection

- Ends of arrows and lines: hollow ring, 14 pt, 2 pt `accent` with 1 pt white on both sides. The tip shows through.
- Middle of an arrow: white disc, 11 pt, 2 pt `accent` edge.
- Boxes: white discs, 10 pt, 2 pt `accent` edge, and a 1 pt `accent` frame.
- Hit area: 10 pt around each.
- Only what lies inside the shown area can be hit. After a crop, a selection wholly outside it ends.

### Precision

| Input | Effect |
|---|---|
| ⇧ while drawing or dragging an end | Steps of 45° |
| ⇧ while drawing or resizing a box | Square or circle for a new one; keeps the proportions of an old one |
| ⇧ while moving | Only horizontal or only vertical |
| ⌥ and drag a mark | Moves a copy |
| ⌘D or Duplicate | Copy, 12 pt right and down, selected |
| Arrow keys | 1 px, with ⇧ 10 px. Presses within 1 s are one undo step |
| Right click on a mark | Duplicate, Bring to Front, Send to Back, Delete |

⇧ also counts when pressed or released during a drag. ⌘C always copies the image.

With a drawing tool, a press on the **selected** mark moves it, and a press elsewhere draws. Pencil and Highlighter always draw.

### Remembered

Tool, colour, step and style of each kind, for the next Editor and after a restart. Crop is never remembered. The first time: Arrow, red, M, Tapered. Annotate tab: "Start with" offers **Last used** (default) or one fixed tool.

This changes a reason in `docs/settings.md` ("the first drag draws nothing by accident"). Undo is one click, and choosing the tool again cost one in every edit.

---

## 5. Crop

See `mockups/editor-crop.png`. Unconfirmed in CleanShot, so designed on merit.

### Session

Choosing Crop starts a session: the whole image comes back with the present crop on it. The top bar shows only what crop needs: ratio menu, swap orientation, W and H, Reset, and **Cancel** and **Apply** in the place of Save and Done. So there is one blue button, and it says how to finish.

| End | How |
|---|---|
| **Apply** | Apply, Return, double-click inside, the key of another tool, Copy, drag out, Pin, ⌘S, ⌘W |
| **Cancel** | Cancel, Escape. The crop is as before the session |

- Then the tool from before is active again, unless the user chose another.
- Undo and redo inside the session step through its drags. After Apply **the whole session is one undo step**. After Cancel it leaves none.
- Escape during a drag cancels only that drag.
- Losing the focus keeps the session open.

### Drag rules

A crop is **untouched** while it is the whole image or only came from choosing a ratio, and the user has not dragged or typed in this session.

| Press on | Untouched | Otherwise |
|---|---|---|
| Handle or edge | Resizes. Hit area **only outside** the crop: 0 pt inside, 20 pt outside | Resizes. 8 pt inside (at most a quarter of the side), 14 pt outside |
| Inside | **Draws a new crop** from there | Moves |
| Outside | Draws a new crop once the drag is longer than 8 pt | Same. A click does nothing |

This fixes the corner bug: (6, 6) to (900, 600) gives exactly that area. It also fixes a chosen ratio that stopped drawing. The 32 pt around the image keep the handles within reach.

⇧ keeps a square while drawing, and the present proportions while resizing. Space and drag pans. The pointer shows what a press would do.

### Frame

- Outside: black 50%. Marks stay visible under it.
- White line of 1 pt. Corners 22 pt long and 4 pt thick, bars of 26 pt in the middle of each side, white with a 0.75 pt edge of black 45%, just outside the crop.
- No bar on a side shorter than 70 pt. On a crop smaller than 48 pt, corners are a third of the side.
- Thirds only during a drag: 1 pt, white 75%, with a black 18% edge.
- During a drag, a white pill with the size below the bottom right corner, or inside when there is no room.

### Controls

- Ratios as today. Swap exchanges 16:9 and 9:16 and so on; disabled for Free, Original and 1:1.
- W and H take whole px. Return in a field, or leaving it, applies the value around the same centre, limited to the image. With a ratio the other field follows. Return in a field does not end the session. Text that is no number, or a size outside the image, gives the field a `danger` edge and a short reason in place of Reset (`states.png`). Leaving the field then brings the old value back.
- Reset gives the whole image and Free, and makes the crop untouched.
- Arrow keys move 1 px, with ⇧ 10 px. With ⌥ they move the right and bottom edges. Presses within 1 s are one step.

### Snapping

Within 6 pt, a dragged edge snaps to the edges of the image, then its middle lines, then straight edges in the content. ⌘ during the drag turns it off. A 1 pt `accent` line shows it. Moving a crop snaps to the image only.

Content edges, for a vertical one: look only at columns within 6 pt of the pointer, and at up to 512 evenly spaced rows of the crop. A column counts when at least 60% of the rows become brighter, or at least 60% darker, by 12 of 255 or more than the column before it. The common direction keeps noise out. More than 3 such columns in a row are a gradient and do not count, and a crop side under 20 pt does not look at the content. The highest share wins, then the nearest. On images longer than 4096 px, the rows come from 32 parts spread over the crop. Horizontal edges likewise. With a ratio, only the dragged side snaps.

### After Apply

The view fits the result with the zoom rules of section 3. Marks outside stay in the list, invisible and impossible to select, and return with a wider crop.

---

## 6. Thumbnail, Pins, capture overlay, menu, Settings

### Thumbnail

See `mockups/thumbnails.png`. Sizes: 168 × 120, **216 × 152**, 296 × 208 pt.

**At rest**: only the picture, with rounded corners, an edge and a shadow. A badge at the lower left: pencil and "Edited" with edits, otherwise the size in px when part of the image is cut away.

**Under the pointer**: the picture blurs (5 pt) under white at 74%, and the actions appear:

| Place | Action |
|---|---|
| Middle, stacked | **Copy**, **Save**, as pills of 76 × 28 |
| Top left | × |
| Top right | Pin |
| Bottom left | **Edit** |
| Bottom right | ⋯ |

- **Edit** is a pill with pencil, word and accent colour, not a small disc, because the user reaches for it most. In addition, **a click anywhere else on the picture edits**, so it has the largest target of all. Tooltip: "Edit, or click the picture". In the small size it is a disc.
- **⋯** takes the place of the cloud button and opens the context menu: Copy, Edit, Save, Pin | Save All, Close All | Close. A mouse user would otherwise never find Save All and Close All.
- **Light layer instead of a dark one.** It follows the rule of light interfaces. Legibility does not depend on the picture: every control is an opaque white pill with dark text (16.8), and with an edge and a shadow it stands out from the layer on white and on black Captures. Both are in the mockup.
- Buttons work on the first click. More than 3 pt of movement anywhere on the card, also from the layer, is a drag.
- Actions also exist for VoiceOver without the pointer.
- After a card appears or moves under a still pointer, clicks wait for one double-click interval, as today.
- Picture: fills the card when at most 35% is cut away. Taller images fill the width from the top, wider ones the height from the left. Small ones keep their size, centred on #EDEFF3.
- "Close All" gives one receipt whose Undo brings back the last five. With more than five it asks first.

### Pins

- Under the pointer: Copy, ⋯, ×, as discs like those of the Thumbnail.
- Menu: Copy, Save, Edit | Opacity | Close Pin, Close All Pins. Edit opens the Editor of its Capture, and the Pin stays as it is.

### Capture overlay

- Darkening 35% instead of 25%. Edge: 1 pt white with 1 pt black 40% outside.
- Size pill as in the crop.
- Space during the drag moves the whole area. ⇧ keeps a square.
- A hint for the first three selections: "Drag to capture – Esc to cancel".

### Menu bar

Groups with separators and SF Symbols: captures | self-timer | open Editors, Recently Closed | Settings | Quit.

### Settings

Annotate: "Start with", colour, step, "Outline and shadow on marks". Quick Access: "Close after copying, saving or dropping".

---

## 7. Targets

Ten times fewer clicks is impossible: the shortest path already needs a capture, a drag and an action. The honest measure is dead ends removed, plus steps.

### Steps

A step is a click, a drag or a key. "Clean" means nothing of Cropt is left on screen.

| Path | Before | After | Counted |
|---|---|---|---|
| Capture, copy, clean | 4 | 3 | 3 |
| Capture, arrow, copy, clean | 7 | 5 | 5 |
| Capture, crop, save, clean | 8 | 7 | 7 |
| Capture, redact, drop, clean | 7 | 6, or 5 with Redaction remembered | 6, and 5 with Redaction remembered |
| Back to an Editor after a click outside | 2, hidden in the menu | 1, in view | 1 |
| Undo a wrong × | Impossible | 1 | 1 |
| Change a mark after closing the Editor | Impossible | 1 to reopen | 1 |
| Crop to exactly 1200 × 630 | By luck | 4: Crop, W, H, Apply | 4 |
| Cancel a crop | 1 undo for each drag | 1 | 1 |
| Change the colour | 1 | **2**: the price of the single row. Remembering the colour makes it rarer | 2 |

The scenario "The usual paths take as few steps as the design says" clicks, drags and presses each path in the app and counts. Typing a number counts with the click on its field.

### Scorecard

| # | Measure | Before | Target | Measured |
|---|---|---|---|---|
| 1 | Ways to lose sight of an open Editor with no visible way back | Every loss of focus | 0 | 0 of those a test can try: another app, Settings, another Editor, ⌘W |
| 2 | One-click ways to lose a Capture for good | 2 (× on Thumbnail and Pin) | 0 | 0 |
| 3 | Questions when closing an edited Editor | 1 | 0 | 0 |
| 4 | Copy and Save, in Thumbnail and Editor, with visible confirmation | 2 of 4 | 4 of 4 | 4 of 4 |
| 5 | First crop drags from the 4 corners and 4 edges that give the drawn area | 0 of 8 | 8 of 8 | 8 of 8 |
| 6 | Visible ways to finish a crop | 0 | 2 | 2: Apply and the Crop button. A double click and Return also work |
| 7 | Head length of the default arrow at the opening zoom, on 360 × 160, 1900 × 1100 and 3456 × 2000 | 12, 12, 9 pt | 18 to 36 pt | 32.6, 21.7 and 21.9 pt. Without Retina 12.4, 19.9 and 10.9 pt |
| 8 | Arrows of 30 px that keep a shaft, over all sizes | 3 of 6 | 5 of 5 | 5 of 5 |
| 9 | Colours whose arrow has an outline and a shadow on white, #1C1D24 and red | 0 of 10 | 10 of 10 | 10 of 10 on each |
| 10 | Share of the canvas height used by a 360 × 160 image | About 19% | At least 50% | 61%. **Without Retina 40%** |

The numbers are from 2026-12-27, on a display of 1728 × 1117 pt for 7 and on the smallest window for 10. Numbers 7 and 10 miss their target on a display without Retina: an image there has half the pixels for the same place, its marks are about as many points as on Retina at 100%, and 300% would be too wide for the window.

An image of 1000 × 64,000 px, release build: opens in 0.56 s (0.75 s before), draws in 2 to 12 ms from 2% to 800% (1 to 23 ms), copies in 0.68 s (0.7 s) and starts a prepared drag in 2 ms (3 ms).

All ten are tests: 1 to 7 and 10 end to end, 8 and 9 in CroptCore (section 8).

---

## 8. Tests that click

The user asked for tests that use the app as a person does and catch regressions. No test suite proves that an app has no bugs. This section says what is covered, and what is not.

### Approach, proven by a spike

`CroptEndToEnd` is a separate executable of the package that never ships. It starts the **real** `AppDelegate`, controller, windows, views and renderer in its own process, and sends real `NSEvent`s through the app's event loop. XCUITest needs Xcode and a permission to control the Mac, so it is not used.

I ran a spike against `main` in a separate worktree, since removed. Its files became `Sources/CroptEndToEnd`. It did this:

1. Selected an area on the real selection overlay by dragging.
2. Clicked Edit on the real Thumbnail; the Editor opened and got the keyboard.
3. Clicked the Arrow button (SwiftUI) and **dragged an arrow** from (150, 200) to (600, 400). The editor held exactly that arrow.
4. ⌘Z, ⇧⌘Z, chose Text, clicked, typed "Olá 42", Escape.
5. Took the focus away and gave it back.
6. Dragged the image out and got a file.
7. Clicked Save. The PNG in the temporary folder had **every pixel** of the edit.
8. Clicked Copy. A private pasteboard got the image; the user's clipboard did not change, and the app in front stayed the same.

It took 1.5 to 2.5 s. **40 runs, alternating 1x and 2x, passed all 20 checks**, and the window picture was identical in every run of the same scale. It also reproduced today's crop bug: a drag from (6, 6) to (300, 250) gave a crop at (294, 244).

### What the spike taught

| Finding | Consequence |
|---|---|
| `NSApplication.postEvent` moves mouse events in every window that is not at the top left | A `TestApplication` with its own queue. It overrides `nextEvent`, `run`, `sendEvent`, `currentEvent`, `keyWindow`, `mainWindow`, `isActive` |
| Tests must not take the user's focus or cover the screen | "Quiet" mode: windows are real but fully clear and ignore the real pointer. The test keeps which window is key and calls `becomeKey` and `resignKey`, so delegates get the real calls |
| SwiftUI builds its accessibility tree only when asked | Set `AXEnhancedUserInterface` on the own application. No permission is needed. Controls are then found by the name VoiceOver says |
| A drag session would use the real pointer | Replace `beginDraggingSession` in the test process. It records the file and reports a drop, or a refused drop |
| An executable cannot be imported by another one | The app moves to a library, `CroptApp`. `Cropt` keeps only `main.swift` |
| The real menu bar icon appeared during the runs | The menu bar becomes one of the replaced parts |
| Scale can be set to 1 or 2 on any display | Both scales run on every machine |

Only these are replaced, through one `SystemAccess` value given to `AppDelegate`: screen, pasteboard, temporary folder, save folder, settings, clock, messages, name prompt, global shortcuts, menu bar icon, login item, sounds, quitting. The replacement of methods lives in the test executable, so the shipped app has no test code.

Hover on SwiftUI views and popovers work in quiet mode. **Not proven yet:** GitHub's runner, since no run was paid for. Menus run a loop of their own, so tests choose an item through the menu, not with the pointer.

### Scenarios

Each starts a fresh app and ends by checking that no question was asked unexpectedly, that no temporary file is left, and that the user's clipboard is unchanged.

1. Capture, hover, Edit, arrow, text, redaction, crop, Done; the Thumbnail shows the edit; Edit again; move the arrow; Save. The file equals the expected image, pixel by pixel, and the redacted area holds nothing of the original.
2. The same, ending with Copy, and with a drag, accepted and refused.
3. Click outside the Editor; by another Editor, Settings and a popover; while typing; in the middle of a drag; during a crop.
4. × and Undo; Copy and Bring Back; Recently Closed; its limits, with a clock the test moves.
5. Three Editors; each Thumbnail returns to its own.
6. Quitting with unkept Captures: cancel, then confirm.
7. Every crop handle and corner, ratio, typed size, Apply, Cancel, undo.
8. Every tool, by mouse only.
9. Save with a missing folder, and a save and a copy that fail.
10. The next Editor has the tool, colour and size used last.
11. The steps and measures of section 7, and the motion of section 2 frame by frame, also with Reduce Motion.

Check window state (visible, key, order) where no file results.

### Pictures

- One reference for each surface and state of the mockups and for each mark, at 1x and 2x, in `Tests/Pictures/`, as PNG with fixed content.
- Drawn by the view itself with `cacheDisplay`. The screen is never captured. Window shadows and the system's glass are not in them.
- A pixel is wrong when a channel is more than 8 of 255 outside what the 3 × 3 pixels around it have in the reference. A picture fails with more than 4 wrong pixels in any block of 12 × 12. That catches an icon that is missing or moved 2 points.
- Text can look different on another macOS version. References therefore belong to the version in CI. If the runner and this Mac differ beyond the tolerance, keep one set for each major version, not a larger tolerance.
- A failure writes the wanted, the actual and the difference picture. CI keeps them as an artifact.
- `scripts/e2e.sh --approve <name>` accepts new pictures. The commit then shows them, and the reviewer looks at each. CI never approves.

### Running

- `scripts/e2e.sh [filter]`, and as its own step in the Check workflow after `scripts/check.sh`.
- Scenarios run in separate processes, as many as there are cores.
- Target: **60 s on this Mac and 3 minutes in CI**, without the build. All 210 runs took 49 s here. CI was not measured. A scenario is stopped after 20 s.
- No fixed waits. A test waits until the event queue is empty, or for a condition with a limit. Time is moved by the test. Only the scenarios about motion watch real animations.
- No automatic retries: a test that passes on the second try is a bug. Before a merge of the foundation: 50 runs in a row without a failure, and 10 in CI.
- **Real focus mode**, `--real-focus`: a few scenarios with visible windows and real activation beside a small second app. CI only, or by hand when nobody uses the Mac.

**Rule from now on**: each ticket adds its scenario and pictures, and each bug fix starts with a test that fails.

### What these tests cannot cover

| Not covered | How it is checked instead |
|---|---|
| Real screen capture, its colours and scale | `CroptProbe` on a real Mac, and the release script below |
| Permission prompts and losing the permission | By hand on a new user account, before a release |
| Real global shortcuts | Registration through `CroptProbe`; pressing them by hand |
| Drops into real apps, pasting into them | By hand: Finder, Mail, Slack, a browser |
| Clicks on the real wallpaper, Show Desktop, Spaces, full screen, several displays | Partly real focus mode; the rest by hand |
| Signing, sandbox, notarization, updates | The checks in `scripts/bundle.sh` and `scripts/dmg.sh`, and the first start of the finished DMG. **The test executable runs without the sandbox**, so saving is also tried by hand in the bundle |
| The macOS folder panel and alerts | Replaced in the tests; by hand. Pictures of the alerts were looked at once |
| VoiceOver itself, and Tab with "Keyboard navigation" turned on in macOS | The tests read only the names VoiceOver would say; by hand |
| A quit and a start with the real settings and clipboard | Replaced in the tests; by hand |
| Whether it looks and feels right | Pictures a person looked at, and the user |

The manual part is one list in `docs/releasing.md`, at most 15 steps, done before each release.

---

## 9. Documents that change with the code

`docs/exports.md` (Thumbnail and Editor together, closing, quitting), `docs/redaction.md` ("Closing without an Export", key kept while the Capture lives, name of the tool in the advice), `docs/settings.md` (tool and thickness), `CONTRIBUTING.md` (table of types, adding an Annotation), `GLOSSARY.md` (**Receipt**, **Recently Closed**), `README.md`. Each ticket changes the parts it makes untrue.
