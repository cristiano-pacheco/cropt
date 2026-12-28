# Cropt today: facts for the usability work

Commit `619ef0a`. Code paths are relative to `Sources`. The pictures it names were working files and are not in the repository.

How each fact was established:

- **Observed**: the real code ran in the harness and I read its state or looked at its picture.
- **Code**: read in the source, not run.
- **Inferred**: a conclusion from the above, not tested.

The shell has neither Screen Recording nor Accessibility permission (checked twice, no prompt raised). So the running Cropt and CleanShot X could not be photographed or driven. Everything about CleanShot X comes from published sources, except its version (4.8.11) and that it runs as a menu bar app without a Dock icon.

## 1. The vanishing Editor

**The Editor is not closed or hidden. It goes behind the window that was clicked, and nothing on screen leads back to it. The edits are kept.**

Observed with a throwaway test harness: a real Editor, an arrow drawn, then another app's window activated over it. The harness activates that window from code; it is not a physical click.

| Step | Cropt active | Editor on screen list | Covered by another app | Thumbnails | Edits | Menu |
|---|---|---|---|---|---|---|
| Captured | no | none | – | 1 | – | – |
| Edit clicked | yes | yes, key | no | **0** | 0 | Show Editor 1 (1200 × 700) |
| Arrow drawn | yes | yes, key | no | 0 | 1 | same |
| Other window activated | **no** | yes, not key | **fully** | **0** | **1, kept** | same |
| That app quit | no | yes, not key | yes, by yet another window | 0 | 1 | same |
| Editor closed | no | no | – | **1, back** | – | – |

`hidesOnDeactivate` was false, the window was never miniaturised, and the activation policy was accessory (1) throughout.

Why it happens:

- The Editor is an ordinary window at the normal level (`Cropt/Editor/EditorWindow.swift:27`). It has no code for losing focus; only closing is handled (`:103-109`).
- Edit takes the Thumbnail away until the Editor closes (`CroptCore/QuickAccess.swift:78-88`, `:214-227`; it returns in `:232-248`).
- `LSUIElement` is true in `Support/Info.plist`, so Cropt has no Dock icon and is not in ⌘Tab.

Ways back today:

1. Menu bar icon → "Show Editor N (W × H)" (`CroptCore/Editor/OpenEditors.swift:200-204`, `Cropt/AppController.swift:174-185`).
2. Open Cropt again. This brings every Editor forward and also opens Settings (`AppController.swift:204-208`, `AppDelegate.swift:82-87`). It is the only app-provided way if the menu bar icon is hidden.
3. Move the other windows away, or use Mission Control.

The code knows the problem: a comment at `OpenEditors.swift:198-199` says an Editor behind other windows has no other way back.

Two related points:

- **Inferred:** with the macOS default "click wallpaper to reveal desktop", a click on the wallpaper would sweep the Editor aside with all other windows. Which of the two the user hit is unknown.
- **Observed:** the canvas does not accept the first click of an inactive window (`acceptsFirstMouse` is false). On return, the first click only activates the window.

## 2. Life of a Thumbnail, an Editor and a Pin

⚠ = the user can lose sight of the Capture. ✖ = the Capture or edit can be lost for good. Cropt keeps no history, so ✖ is final.

| Event | What happens | Risk |
|---|---|---|
| Capture | Thumbnail appears bottom left, on the display captured | |
| Newer Capture | Older Thumbnails stay and stack. All move to the newest Capture's display (`QuickAccess.swift:306-309`) | ⚠ |
| Column full | Wraps to more columns, then covers the oldest (`QuickAccessLayout.swift`) | ⚠ |
| Copy (Thumbnail) | Stays. Observed: looks identical afterwards | |
| Save (Thumbnail) | Stays; icon becomes a tick. The first save asks for a folder | |
| Drag out | Stays | |
| Pin | Pin opens; Thumbnail stays | |
| Edit | **Thumbnail goes, Editor opens** | |
| Click outside the Editor | Editor behind, no Thumbnail | ⚠ |
| Copy or Save in the Editor | Editor stays open. Only Save changes its label | |
| Close the Editor, exported or unchanged | Thumbnail returns | |
| Close the Editor, unexported edits | "Close without exporting your changes?" Keep Editing is the default (`OpenEditors.swift:157-169`, `:221-227`) | ✖ edits, after asking |
| Close (×) on a Thumbnail | **Discards the Capture at once.** No question, no restore. Same size as the other buttons and next to Pin | ✖ |
| "Show the thumbnail" off | The Thumbnail appears only if another action fails | ⚠ |
| Close a Pin | Closes at once. If its Thumbnail is gone, so is the Capture | ✖ |
| Quit | Asks about Captures not yet kept | ✖ after asking |
| Force quit or crash | Everything in memory is lost | ✖ |

Thumbnails never time out. They float above other windows on every Space. Pins float one level lower.

## 3. Pictures

Made by drawing Cropt's real AppKit and SwiftUI views offscreen, with a made-up invoice image. I looked at every picture, most of them in contact sheets.

Differences from the real app: no window shadow, dialogs without their backing or app icon, and Settings switches drawn grey even when on. The pointer is not drawn. A small pale square at the bottom right of some Editors is the empty scroll-bar corner.

| Surface | Files | What shows |
|---|---|---|
| Editor opened | `editor-open-{small,large}-{light,dark}`, `editor-open-tall` | A 360 × 160 image is lost in an 860 × 512 window. The second row is empty except for zoom |
| Each tool | `editor-tool-*` (12) | Select and Spotlight have no options |
| Arrows | `marks-arrows-{light,dark}` | Six sizes, three lengths, eight directions |
| All marks | `marks-all-{light,dark}`, `marks-spotlight`, `marks-typing-{light,dark}` | Flat. The highlighter is nearly invisible on dark |
| Default arrow | `marks-default-arrow-{small,large}`, `marks-export-4x` | Thin on a large image; the 4x one shows the corners |
| Selection | `selected-{arrow,rectangle,text}` | The handle covers the arrow's tip |
| Crop | `crop-1-*` … `crop-15-*` | See section 5 |
| Thumbnail | `thumbnail-rest`, `thumbnail-states-on-{white,dark}` | Same at rest and under the pointer. A tall Capture is an unreadable sliver |
| Pin | `pin-rest`, `pin-hover` | Two small discs on hover |
| Area and window selection | `area-{default,aids}-{before-drag,drag}`, `window-selection` | `aids` = crosshair and magnifier on |
| Scrolling, Self-Timer | `scrolling-controls`, `self-timer` | |
| Dialogs | `dialog-*` (5) | |
| Settings | `settings-1-general` … `settings-7-about` | |

The menu bar menu cannot be drawn offscreen. Its items, observed: Capture Area ⌥⇧4, Capture Window ⌥⇧5, Capture Scrolling Content ⌥⇧6, Capture Area with Self-Timer, Capture Window with Self-Timer, Show Editor…, Settings… ⌘,, Quit Cropt ⌘Q. No icons and no separators.

## 4. Arrows and marks

### The arrow (`CroptCore/Editor/ArrowAnnotation.swift:11-37`, `:46-50`)

One filled polygon with seven points. For thickness *t* and length *L*, in image pixels:

- head length = min(3t + 6, L)
- head width = head length, so the tip is about 53°
- shaft = constant width *t*, capped at half the head width
- tail = square cut; every corner sharp

At the default *t* = 6 the head is 24 px, which is 12 pt on a Retina image. There is one style: no curve, taper, double head, outline or shadow.

What makes it look poor:

1. **It does not scale with the image.** The default is always 6 pixels, 3 pt on Retina (`AnnotationStyle.swift:6-8`). Compare `marks-default-arrow-large` with `-small`.
2. **Every corner is hard.** The square tail and pointed barbs show in `marks-export-4x`.
3. **The shaft has no taper**, and the head is a plain triangle with a flat back.
4. **Short arrows break.** At 30 px long, sizes 10 and up are a bare triangle (`marks-arrows-light`, left column).
5. **Nothing separates it from the image.** No outline or shadow, so it merges with text below it.
6. **Selecting hides the tip** under a 9 pt square handle (`selected-arrow`).

CleanShot X's home page pictures show a tapered arrow: a thin rounded tail that widens into a swept-back head with rounded corners. It has four styles, including curved.

### The other marks

| Mark | Today |
|---|---|
| Line | Round ends |
| Rectangle | Square corners, outline or fill |
| Ellipse | Outline or fill |
| Text | Bold system font, 32 px (16–96). No background, outline or styles; hard to read over content |
| Counter | 48 px disc (24–128), numbered by order. No start number or style |
| Pencil | Round ends |
| Highlighter | 28 px yellow; follows the hand, not the text |
| Spotlight | 60% black outside a square-cornered box; no controls |
| Redaction | Pixelate or blur, three strengths, plus the advice "For passwords, use a filled rectangle." |

Colours: ten fixed ones, default red (0.90, 0.16, 0.16); no custom colour (`AnnotationStyle.swift:51-62`). Sizes: 2, 4, 6, 10, 16, 24 (`:123-124`). No mark has a shadow.

## 5. The Editor

### Layout

- **Window:** at least 860 × 480 (`EditorWindow.swift:10`). Otherwise the image plus a 48 pt margin, up to 85% of the screen (`:85-98`).
- **Zoom:** opens at 100% or smaller; "fit" never enlarges. A 3456 × 2000 image opened at 79%.
- **Row 1** (46 pt): Select V, Crop C | Arrow A, Line L, Rectangle R, Ellipse E | Text T, Counter N | Pencil P, Highlighter H, Spotlight S | Redaction B. On the right: undo, redo, drag-out, Copy, Save.
- **Row 2** (38 pt): colours, size dots, tool options, delete. On the right: zoom.
- **Look:** 15 pt black symbols in 30 × 28 buttons on white. The chosen tool is grey, with no accent colour. No hover state and no names except tooltips.
- **Finish:** Copy and Save are equal grey buttons. There is no Done.
- **Drag-out:** a small picture icon that nothing explains.
- **Canvas:** grey 0.92 around the image, which has no shadow or edge. A white image barely stands out.
- **Selection:** 9 pt white squares with a black edge.

### Interaction

- **Starts on Select**, not a drawing tool (`EditorSettings.swift:19`).
- **Nothing is remembered.** Tool, colour and size return to the Settings values in the next Editor.
- **Undo** covers every change, including each crop drag.
- **Escape** steps back: typing, drag, tool, selection. It never closes.
- **Shortcuts:** ⌘C, ⌘S, ⌘W, ⌘Z, ⇧⌘Z, ⌘+, ⌘−, ⌘0, ⌘9, ⌫.
- **Missing:** Shift for straight or square, duplicate, copy and paste of marks, arrow-key nudge, reorder, rotate, flip, resize, larger canvas, background tool, adding images.
- **Cursors** change for handles, marks, drawing and panning (`EditorCanvas.swift:338-363`).
- **Feedback:** Copy gives none.

### Steps for common tasks (from the code)

| Task | Steps | To clear the screen after |
|---|---|---|
| Capture, arrow, copy | 5: shortcut, drag, Edit, A + drag, ⌘C | 2: ⌘W, then × on the returned Thumbnail |
| Capture, edit, save | 5, plus a folder question the first time | 2 |
| Capture, redact, share | 5: shortcut, drag, Edit, B + drag, then drag out or ⌘C and paste | 2 |

### Crop in depth

All observed with synthetic drags unless marked. Coordinates are image pixels.

| Point | Cropt today | CleanShot X |
|---|---|---|
| Entering | C or the button; not possible as the starting tool | Crop button, first in the bar [home] |
| First rectangle | Whole image | Unconfirmed |
| Frame | 3 px black + white line, eight 9 pt squares (`crop-1-entered`) | White frame, thick L corners, pill edge handles [home] |
| Hit area | 7 pt each side of the whole edge (`CropPart.swift:15-36`) | Unconfirmed |
| Move or draw | Whole-image crop: a drag draws. Smaller crop: inside moves, outside **replaces it** (`CropDrag.swift`) | Unconfirmed |
| Ratios | Free, Original, 1:1, 4:3, 3:2, 16:9, 3:4, 2:3, 9:16 | Yes, list unconfirmed [3.6.1] |
| Typed size | No, text only | Unconfirmed; a separate Resize tool exists [4.7] |
| Snapping | None | To edges [features, 3.1, 3.9] |
| Thirds grid | None | Yes [home] |
| Outside area | 50% black | Dimmed [home] |
| Zoom | Works; no drag to pan | Zoom [4.3], Space to pan [3.9.3] |
| Return | Shows the result | Unconfirmed |
| **Escape** | **Keeps the crop**, same as Return (`Editor.swift:92-102`) | Unconfirmed |
| Apply, Cancel | No buttons | Unconfirmed |
| Crop again | Whole image returns, crop kept | Unconfirmed |
| Undo | One step per drag | Unconfirmed |
| Marks | Kept; cut at the edge | Unconfirmed |
| Arrow keys | Do nothing | Unconfirmed |
| Beyond the image | Not possible | Expands the canvas and matches its colour [3.9, 4.5] |

**Bugs, with steps**

1. **A first drag from a corner gives the opposite area.** Open 1900 × 1100, press C, drag from (6, 6) to (900, 600). Expected: the top-left area. Result: 1006 × 506 at the bottom right (`crop-4-started-at-corner`). The first rectangle is the whole image, so its edges take the drag. The same from an edge: (500, 5) to (1200, 600) gave 1900 × 505. At 79% zoom, (12, 12) did it too. Starting *outside* the image works.
2. **A click in the empty margin selects an invisible mark.** Draw a filled rectangle at (1310, 400)–(1500, 600), crop to (500, 300)–(1300, 800), press Return, click at (1320, 500). Handles appear around nothing (`crop-15-hidden-mark-selected`). Delete would then remove a mark the user cannot see (inferred).

**Design weaknesses**

1. Escape does not cancel, and nothing on screen says how to finish.
2. With a ratio chosen, a drag inside moves the crop instead of drawing. On 3456 × 2000 at 16:9, dragging (400, 400) to (1200, 850) only moved it 28 px down.
3. One drag outside throws away a careful crop. Only undo brings it back.
4. No nudge, no typed size and no snapping, so exact crops are hard.
5. Small images stay tiny. On 120 × 60 the handles cover the crop (`crop-10-small-drawn`).
6. The view does not adapt after a crop. A 200 × 100 result sits tiny in a 1469 × 954 window (`crop-13-small-result`).
7. On a tall image at fit (17.6%), 1 pt of movement is 11.4 px.

"Crop works badly" most likely covers several of these; which one the user met is unknown.

## 6. CleanShot X and Cropt

Sources: [features] cleanshot.com/features. [home] pictures and videos on cleanshot.com. [n.n] that version in cleanshot.com/changelog. [api] cleanshot.com/docs-api. [alch] alchemists.io/articles/clean_shot. [wada] en.wadadigitallab.com/blog/cleanshot-x-review (5.0.2). The site describes 5.0.x; 4.8.11 is installed.

### Capture

| CleanShot X | Cropt today | Gap | Source |
|---|---|---|---|
| Area | Yes | none | features |
| Fullscreen | No | missing | features |
| Window, with background, transparency or shadow | Window, shadow on or off | partial | features |
| All-In-One: size, ratio lock, remembers last area | No | missing | features, 4.2 |
| Self-timer | Yes, area and window | none | features |
| Crosshair, magnifier, freeze | Yes, off by default | none | features, 3.4 |
| Arrow keys move the cursor in area capture | No | missing | 5.0.3 |
| Adjust the area before capturing | No; releasing the mouse captures | missing, for All-In-One | features |
| Scrolling: vertical, horizontal, auto-scroll | Vertical, by hand | partial | features, 4.4, 4.8 |
| OCR and QR codes | No | missing | features |

### Quick Access overlay

| CleanShot X | Cropt today | Gap | Source |
|---|---|---|---|
| The picture itself with rounded corners, no buttons at rest | White card with five permanent buttons | partial | home |
| Copy, save, annotate, pin, drag | Yes | none | features, wada |
| Leaves after a drop | Stays | missing | home |
| ⌘C, ⌘S, ⌘E, ⌘W on hover | No | missing | 4.1, alch |
| **Restore recently closed** | No; × is final | missing | features, 3.4.1 |
| Auto-close with a chosen time | No | missing | 3.1 |
| Swipe or slide away, hide for now | No | missing | features, 3.4 |
| Quick Look with Space | No | missing | 1.1 |
| Right-click menu: Save as, rotate, flip, 1x, trash | No | missing | 4.0.1, 4.1 |
| Save all, close all | No | missing | 4.2 |
| Mark on the newest | No | missing | home, 4.7 |
| Position and size | Corner and three sizes | partial | features |
| Several displays | Follows the newest Capture | partial | features |

### Annotate

| CleanShot X | Cropt today | Gap | Source |
|---|---|---|---|
| One toolbar row joined to the title bar, chosen tool blue | Two rows under a title bar, grey | partial | home |
| Blue **Done**, plus "Save as…" | Equal grey Copy and Save | missing | home, wada |
| Bottom bar: zoom, "Drag me", share, pin, copy | Zoom and an unnamed drag icon on top | partial | home |
| Copy normally closes the window (⌥ keeps it open) | Editor stays open | missing | inferred from 4.8 |
| Can be reached with ⌘Tab; Dock icon option | No | missing | 3.1, alch |
| Always-on-top option | No | missing | 1.0.2 |
| When it loses focus | Goes behind | – | **unconfirmed** |
| Does its overlay return on losing focus? | No | – | **unconfirmed** |
| Reopened screenshots stay editable | Only while that Editor is open | missing | 4.0 |
| Arrow: four styles, curved | One | partial | features, 4.2 |
| Line, rectangle, filled rectangle, ellipse | Yes | none | features |
| Text: seven styles | One | partial | features |
| Counter: style and start number | Number only | partial | changelog |
| Pencil with smoothing | Yes; strokes are drawn as smooth curves (`Freehand.swift:93-143`, code) | none | features |
| Highlighter fits the text | By hand | partial | features |
| Spotlight | Yes | none | features |
| Pixelate, blur, black out | Pixelate, blur; black out via filled rectangle | partial | features, 4.2 |
| Object shadows, can be turned off | None | missing | 3.6 |
| Colour picker, saved colours | Ten fixed | partial | features, 4.8 |
| Shift for perfect shapes and axis lock | No | missing | 2.5, 4.7 |
| Duplicate (⌥-drag, ⌘D), copy and paste | No | missing | 3.4, 4.4, 4.5 |
| Space to pan | Drag with Select | partial | 3.9.3 |
| Crop with snapping and canvas expansion | Basic crop | partial | 3.9, 4.5 |
| Resize, rotate, flip | No | missing | 4.7, 4.8 |
| Combine images | No | missing | 3.9 |
| Background tool: padding, ratio, balance, presets | No | missing | features, 4.5 |
| Project files | No | missing | features |
| A key per tool | Yes | none | 2.6 |

### Pins, history, settings

| CleanShot X | Cropt today | Gap | Source |
|---|---|---|---|
| Always on top, size, opacity | Yes | none | features |
| Arrow-key position, Lock Mode | No | missing | features, 4.3 |
| Copy, save, OCR, annotate from a pin | No | missing | 3.3.6, 4.0.1, 4.1 |
| Middle-click close, close all | No | missing | 4.7 |
| **History up to a month, with filters** | None | missing | features, 4.4 |
| After-capture actions | Copy, save, edit, pin, thumbnail | none | alch, 4.1 |
| Shortcuts for most actions | Five capture actions | partial | changelog, api |
| Shortcut to annotate the last screenshot | No | missing | 4.6 |

**Outside the current spec, by name only:** video recording, GIF, camera and keystroke overlays, video editing, CleanShot Cloud.

## 7. Problems, ranked

| # | Problem | Evidence | Severity | Frequency |
|---|---|---|---|---|
| 1 | The Editor vanishes behind other windows, with no Thumbnail, Dock icon or ⌘Tab | Section 1 | Critical | Any click outside |
| 2 | × on a Thumbnail destroys the only copy, with no restore or history | Section 2 | Critical | Any slip |
| 3 | No clear finish: no Done, Copy is silent, and two windows remain to clear | Section 5 | High | Every edit |
| 4 | Crop from a corner or edge gives the opposite area | `crop-4-started-at-corner` | High | Common: people start at corners |
| 5 | Crop has no Apply or Cancel, and Escape keeps it | `crop-3-after-escape` | High | Every crop |
| 6 | Arrows look crude and too thin on large Captures | `marks-arrows-light`, `marks-default-arrow-large` | High | Most edits |
| 7 | Opens on Select and forgets tool, colour and size | Section 5 | Medium | Every edit |
| 8 | The toolbar is flat: two rows, no accent, no hover, unexplained icons | `editor-open-large-light` | Medium | Always |
| 9 | Small images, and small crop results, are tiny in a big empty window | `editor-open-small-light`, `crop-13-small-result` | Medium | Small Captures |
| 10 | Exact work is hard: no Shift, nudge, duplicate, snapping or typed size | Section 5 | Medium | Often |
| 11 | Text and marks merge with what is below; the highlighter fades on dark | `marks-all-dark` | Medium | Often |
| 12 | The Thumbnail is a crowded card with no hover state, and shows tall Captures as a sliver | `thumbnail-states-on-white` | Medium | Every Capture |
| 13 | A drag outside the crop replaces it, and a chosen ratio stops drawing | Section 5 | Medium | Some crops |
| 14 | A Pin cannot be copied, saved or edited | Section 2 | Medium | Pin users |
| 15 | A click in the margin selects an invisible mark after a crop | `crop-15-hidden-mark-selected` | Low | Rare |

Frequencies are judgements from the flow, not measured use.

## Not observable

- CleanShot X in use, above all what Annotate and its overlay do on losing focus, what Done does exactly, and Return and Escape in its crop. This needs Screen Recording and Accessibility permission for the app that runs the commands.
- The user's real click, and Cropt on the real desktop with real shadows and the open menu.
