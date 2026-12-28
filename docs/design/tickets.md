# Tickets

Ready to create in Sofa as tasks under a new epic. Titles are in Portuguese like the earlier ones. Base: `main`.

All of them follow `design.md` ("D1" is its section 1). `[P]` marks a criterion that only a person can confirm.

Every ticket also needs: `scripts/check.sh` and `scripts/bundle.sh` pass; tests through CroptCore's public interface; the documents in D9 that it makes untrue are changed; the entitlements do not change.

Paths are those after U1, which moves `Sources/Cropt` to `Sources/CroptApp`.

**From U3 on, every ticket also needs**: an end-to-end scenario for each new behaviour, a picture at 1x and 2x for each new surface or state, `scripts/e2e.sh` green, and every row of "Every state" in D2 that applies. A bug fix starts with a test that fails.

## Order and parallel work

| Wave | Tickets | Together |
|---|---|---|
| 1 | U1 end-to-end tests | **Alone**: it moves every file of the app |
| 2 | U2 picture tests, U3 life cycle, U4 visual foundation, U5 arrow | All four |
| 3 | U6 crop, U7 Editor layout, U8 receipt and Recently Closed, U9 other marks | All four |
| 4 | U10 Thumbnail, U11 precision and memory, U12 crop snapping, U13 overlay and menu | All four |
| 5 | U14 Pins | |
| 6 | U15 polish, then U16 check against the targets | One after the other |

In wave 2, merge U2 first, because U3 to U5 add their pictures with it before they merge. Then U3: it is the first complaint and is useful alone. In wave 3, merge U6 before U7.

| Shared file | Rule |
|---|---|
| `Editor.swift` | U6 puts the session in its own file; U11 comes a wave later |
| `EditorCanvas.swift` | U4 splits it: handles, crop frame and pointer get files of their own |
| Top bar | U4 splits it: U6 owns `CropControls.swift`, U7 the rest |
| `AppController.swift` | U3 and U8 change it most; U7 adds only `.pin` |
| `ThumbnailView.swift`, `QuickAccessStack.swift` | U3 small, then U8, then U10 |
| `Tests/Pictures/` | One folder for each surface. After a merge, make conflicting pictures again and look at them |

---

## U1. Testes de ponta a ponta que clicam no app

**Goal.** D8 without pictures: an executable that drives the real app, with the first scenarios on today's behaviour. No visible change.

**Files.** `Package.swift`; `Sources/Cropt/*` to `Sources/CroptApp/` (only `main.swift` stays); `AppDelegate.swift`, new `SystemAccess.swift`; new `Sources/CroptEndToEnd/`; new `scripts/e2e.sh`; `.github/workflows/check.yml`; `scripts/bundle.sh` if it depends on paths; `CONTRIBUTING.md`, `docs/releasing.md`. Starts from the spike.

**Criteria**
- [ ] `design.md` and `mockups/` (with `src`) are in the repository under `docs/design/`.
- [ ] The file moves are a commit of their own. The shipped app behaves as before and contains no test code.
- [ ] Clicks, drags, keys, typing, hover, menus and popovers work in quiet mode.
- [ ] Scenarios for today: capture, Thumbnail, Edit, arrow, text, redaction, crop, Save, Copy, drag, several Editors, quit question. Files are compared pixel by pixel.
- [ ] The crop from the corner is recorded as a known failure. The run says so, and fails once it unexpectedly passes.
- [ ] A test proves that the user's clipboard, settings, folders, menu bar, focus and running Cropt are untouched.
- [ ] Removing any one handler in `AppDelegate` makes at least one scenario fail. Tried and undone.
- [ ] 50 runs in a row here and 10 in GitHub Actions without a failure, at 1x and 2x, within the times in D8.
- [ ] Real focus mode runs in CI, or the ticket says why it cannot.
- [ ] `docs/releasing.md` has the manual list for what is not covered.

**Blockers.** None. If GitHub's runner cannot show windows, stop and report before the other tickets rely on it.

## U2. Testes por imagem

**Goal.** "Pictures" in D8.

**Files.** `Sources/CroptEndToEnd/` (pictures), `Tests/Pictures/`, `scripts/e2e.sh`, `.github/workflows/check.yml`.

**Criteria**
- [ ] References exist for Editor, Thumbnail, Pin, overlay, Settings and each mark as they are now, at 1x and 2x.
- [ ] A changed colour, an icon moved by 2 pt and a missing icon each fail. Tried and undone.
- [ ] The same commit passes on this Mac and in CI.
- [ ] A failure leaves wanted, actual and difference pictures; CI keeps them.
- [ ] `--approve` changes only the named pictures and refuses to run in CI.

**Blockers.** U1.

## U3. Clicar fora do Editor traz a miniatura de volta

**Goal.** An Editor never gets lost. D1: rule, states, "What the Thumbnail gives out", implementation notes. Without receipt and Recently Closed.

**Files.** `CroptCore/QuickAccess.swift`, `Editor/OpenEditors.swift`, `Editor/Editor.swift` (small), `Editor/EditorExport.swift`, `Editor/RedactionColors.swift`, `AppController.swift`, `AppMessage.swift`, `Thumbnail.swift`; `CroptApp/Editor/EditorWindow.swift`, `EditorWindows.swift`, `AppDelegate.swift`, `QuickAccessStack.swift`; tests for opening, quitting, After-Capture.

**Criteria**
- [ ] When an Editor loses the focus, its Thumbnail is on screen with the edited image; when it gets it back, the Thumbnail leaves.
- [ ] Each of several Editors follows this by itself. An Editor opened without a Thumbnail gets one.
- [ ] Questions, folder panels and popovers of Cropt, and a running selection, do not count as losing the focus.
- [ ] Edit on that Thumbnail returns to the same Editor, with marks, undo history, selection and zoom.
- [ ] Copy, Save, Pin and drag from it give the current content. A test with a Redaction proves the original never leaves.
- [ ] Closing an Editor never asks and keeps the edits. Opening it again gives the marks as objects, and the same colours in every Redaction.
- [ ] Quitting asks once and counts edits that were never exported.
- [ ] Losing the focus while typing, or during a drag, loses nothing.
- [ ] A click on another app, on the wallpaper, on Settings; minimising; full screen; another Space: the Thumbnail is there within 300 ms. [P]
- [ ] It stays when macOS sweeps the windows aside to show the desktop, and with Hide Others. [P]

**Blockers.** U1.

## U4. Base visual: cores, medidas e botões

**Goal.** One place for D2, and Editor files small enough for parallel work. Little visible change.

**Files.** New `CroptApp/Design/` (colours, sizes, motion, pill, icon pill, slot with popover, tool capsule); `NSView+Card.swift`, `ActionButton.swift`, `PaletteButtons.swift`; splits of `EditorCanvas.swift`, `EditorToolbar.swift`, `EditorOptions.swift`.

**Criteria**
- [ ] Every token, state and size of D2 exists by name, for SwiftUI and AppKit, and no new code writes a colour by hand.
- [ ] Hover, pressed, chosen, disabled and keyboard focus look as in D2, shown in one picture like `mockups/states.png`.
- [ ] Increase Contrast and Reduce Motion are read in one place each.
- [ ] Handles, crop frame, pointer, crop controls and style controls are in separate files.
- [ ] The existing tests pass unchanged. Pictures of the canvas are the same as before.
- [ ] Forced dark mode changes nothing.

**Blockers.** U1.

## U5. Setas novas

**Goal.** The arrow of D4, with sizes that follow the image, outline and shadow.

**Files.** `CroptCore/Editor/ArrowAnnotation.swift`, `AnnotationStyle.swift`, `LineShaped.swift`, `Annotation.swift` (scale for shadows), `EditorRenderer.swift`, `EditorSettings.swift`, new `MarkSize.swift` and `MarkOutline.swift`; `CroptApp/Settings/AnnotateSettings.swift`; the size buttons in the Editor.

**Criteria**
- [ ] The geometry gives the reference numbers of D4, for Tapered, Straight, Double and a 30 px arrow.
- [ ] The middle handle bends an arrow, straightens it near the middle, and the bend follows when an end moves. Each is one undo step.
- [ ] *u* gives the table in D4 for its five images. Steps are stored in settings, px in the Annotation.
- [ ] Outline and shadow match in the window at 50, 100 and 300% and in the Export, and nothing is cut at the edges of `bounds`.
- [ ] Yellow and white get the dark outline.
- [ ] The setting turns outline and shadow off for new marks only.
- [ ] A sheet like `mockups/arrows.png`, made by the real renderer, looks like it.
- [ ] The user likes the arrows. [P]

**Blockers.** U1.

## U6. Recorte refeito

**Goal.** D5 without snapping, and both crop bugs.

**Files.** `CroptCore/Editor/CropDrag.swift`, `CropPart.swift`, `CropGeometry.swift`, `CropRatio.swift`, `EditHistory.swift`, new `CropSession.swift`, `Editor.swift`, `EditorContent.swift` (hits); `CroptApp/Editor/` crop frame, `CropControls.swift`, canvas pointer; `EditorCropTests`.

**Criteria**
- [ ] A first drag from each corner and edge of the image gives the drawn area: 8 of 8, at 100% and at 79%.
- [ ] After choosing a ratio, a drag inside draws a crop with that ratio.
- [ ] Later drags inside move, handles resize, and an outside drag of 8 pt or less changes nothing.
- [ ] Apply, Return, double-click and each other way out keep the crop. Cancel and Escape restore the one from before.
- [ ] A session is one undo step after Apply and none after Cancel. Inside it, undo steps through its drags.
- [ ] W and H set an exact size, limited to the image, also with a ratio. Swap turns the ratio.
- [ ] Arrow keys as in D5.
- [ ] Nothing outside the crop can be selected or deleted. Those marks return with a wider crop.
- [ ] Copy during a session gives the image with that crop.
- [ ] The known failure from U1 is now a normal test.
- [ ] The frame looks like `mockups/editor-crop.png` on light, dark, tall and very small images.
- [ ] Cropping with mouse and trackpad feels right. [P]

**Blockers.** U4.

## U7. Editor com barra única

**Goal.** The layout of D3: one top bar, style slots, bottom bar, Done, window size and zoom.

**Files.** `CroptApp/Editor/EditorToolbar.swift`, style controls, new `EditorBottomBar.swift`, `EditorWindow.swift`, `MainMenu.swift`; `CroptCore/Editor/EditorToolGroups.swift`, `EditorZoom.swift`, `OpenEditors.swift` (`.pin`), `AppController.swift` (`.pin`), new tool Filled Rectangle.

**Criteria**
- [ ] The Editor looks like `editor-idle`, `editor-arrow`, `editor-arrow-styles` and `editor-small`, compared side by side.
- [ ] Order, keys and names of the tools as in D3. The slots keep their place and offer what the table says, for a tool and for a selection.
- [ ] Done closes the Editor and the Thumbnail returns with the edits. It copies and saves nothing.
- [ ] Undo, redo, duplicate, delete, zoom, pin, copy, save and drag out all work with the mouse alone. (Duplicate comes with U11; leave its place.)
- [ ] Redaction shows its advice on the canvas, and a click on it chooses Filled Rectangle.
- [ ] Filled Rectangle covers whole pixels with square corners, and `EditorShapeTests` still proves it.
- [ ] Opening zoom and Fit follow D3, also after a crop. A 360 × 160 image uses at least half of the canvas height.
- [ ] Everything fits at 940 × 500, and a popover does not make the Thumbnail appear.
- [ ] VoiceOver names every control.
- [ ] Space and drag pans with every tool.
- [ ] The window moves by its top bar, and full screen works. [P]

**Blockers.** U3, U4. Uses U5's styles when present.

## U8. Copiar e salvar fecham, com como desfazer

**Goal.** D1: Closed, receipt, Recently Closed, the setting.

**Files.** `CroptCore/QuickAccess.swift`, new `RecentlyClosed.swift` and `Receipt.swift`, `OpenEditors.swift`, `AppController.swift`, `QuickAccessLayout.swift`, `QuickAccessSettings.swift`; `CroptApp/QuickAccessStack.swift`, new `ReceiptView.swift`, `MenuBarIcon.swift`, `Settings/QuickAccessSettings.swift`, `AppDelegate.swift`.

**Criteria**
- [ ] Copy, Save and an accepted drop close Thumbnail and Editor, with the right receipt. A failure or a cancelled question closes nothing.
- [ ] After-Capture copies and saves do not close the Thumbnail.
- [ ] × gives "Closed – Undo". Undo and Bring Back return the Capture with editable marks.
- [ ] The receipt leaves after 6 s, waits while the pointer is over it, and no other Thumbnail moves before that.
- [ ] Recently Closed keeps five for 60 minutes and nothing on disk. Quitting does not ask about them.
- [ ] A brought back Redaction has the same colours as before.
- [ ] A copied file stays available as `docs/exports.md` says.
- [ ] With the setting off, both stay open and the button confirms. ⌥-click does the opposite.
- [ ] VoiceOver announces the receipt. [P]

**Blockers.** U3, U4.

## U9. Texto e demais marcas

**Goal.** The table "Other marks" of D4, and the text slots.

**Files.** `CroptCore/Editor/TextAnnotation.swift`, `Lettering.swift`, `CounterAnnotation.swift`, `ClosedShape.swift`, `RectangleAnnotation.swift`, `EllipseAnnotation.swift`, `LineAnnotation.swift`, `PencilAnnotation.swift`, `Freehand.swift`, `HighlighterAnnotation.swift`; `CroptApp/Editor/EditorTextView.swift`.

**Criteria**
- [ ] The four text styles look as in `mockups/editor-text.png`, also while typing, and letters do not move when the typing ends.
- [ ] Text offers the sizes of D4 in pt.
- [ ] Letters in a label are black or white, whichever has more contrast, for all ten colours.
- [ ] Line, Rectangle, Ellipse, Pencil and Counter have outline and shadow, equal in window and Export.
- [ ] Filled shapes have neither. Nothing under a Filled Rectangle can be read in the Export.
- [ ] A pencil stroke of 20,000 pointer events still draws in 43 ms, within a quarter.
- [ ] Highlighter on #1D1D24: the tint is visible, and #E0E0E0 text keeps a contrast of 4.5.

**Blockers.** U5.

## U10. Miniatura nova

**Goal.** The Thumbnail of D6.

**Files.** `CroptApp/ThumbnailView.swift`, `QuickAccessStack.swift`, `DraggableImage.swift`; `CroptCore/Thumbnail.swift`, `QuickAccessSettings.swift` (sizes), `QuickAccess.swift` (Save All, Close All).

**Criteria**
- [ ] Rest, hover on light and dark Captures, edited and tall look like `mockups/thumbnails.png`, in all three sizes.
- [ ] A click on the picture or the layer edits. A drag from anywhere on the card drags the image and does not edit.
- [ ] Edit has a word, an icon and a tooltip. Every action works on the first click while another app is in front.
- [ ] ⋯ and a right click open the same menu. Save All and Close All work, and Close All asks above five.
- [ ] Hover follows the pointer when a card appears, moves or leaves under it. No click reaches a card that just moved there.
- [ ] VoiceOver finds every action without the pointer. [P]
- [ ] The user finds Edit at once. [P]

**Blockers.** U4, U8.

## U11. Precisão e memória do Editor

**Goal.** D4: selection, precision, remembered.

**Files.** `CroptCore/Editor/AnnotationDrags.swift`, `Editor.swift`, `BoxHandle.swift`, `BoxShaped.swift`, `LineShaped.swift`, `EditorSettings.swift`, `AnnotationStyle.swift`; canvas pointer, handles, bottom bar, `Settings/AnnotateSettings.swift`.

**Criteria**
- [ ] ⇧ and ⌥ as in the table, also pressed or released in the middle of a drag.
- [ ] Duplicate, order and nudge, by key and by mouse where the table says so. Nudges within 1 s are one undo step.
- [ ] With a drawing tool, the selected mark can be moved, and a press elsewhere draws.
- [ ] Handles look like `editor-arrow.png`, and the tip of an arrow stays visible.
- [ ] The next Editor starts with the last tool, colour, step and styles, also after a restart. Crop is never the start. A fixed tool can be chosen.
- [ ] The first Editor ever starts with Arrow.

**Blockers.** U5, U6, U7.

## U12. Recorte que gruda nas bordas

**Goal.** Snapping of D5.

**Files.** New `CroptCore/Editor/CropSnapping.swift`, `CropDrag.swift`, `ImageLevels.swift` (reading pixels), crop frame.

**Criteria**
- [ ] A dragged edge within 6 pt snaps to the image edges, its middle, and a panel edge in a test image. On a gradient or noise it does not snap to content.
- [ ] ⌘ turns it off during the drag. The line shows where it snapped.
- [ ] With a ratio, the ratio holds.
- [ ] One step of a drag takes less than 4 ms on 3456 × 2000 and on 1000 × 64,000.
- [ ] It helps more than it disturbs. [P]

**Blockers.** U6.

## U13. Seleção na tela e menu

**Goal.** Capture overlay and menu bar of D6.

**Files.** `CroptApp/AreaSelectionView.swift`, `SelectionAidViews.swift`, `WindowSelectionView.swift`, `MenuBarIcon.swift`; `CroptCore/AreaDrag.swift`, `AppController.swift` (`menuItems`).

**Criteria**
- [ ] Space moves the area during the drag and ⇧ keeps a square, both inside the display.
- [ ] Darkening, edge and pill as in D6, on light and dark screens.
- [ ] The hint shows three times and never appears in a Capture.
- [ ] The menu has the groups and symbols of D6, and Recently Closed from U8.

**Blockers.** U4, U8.

## U14. Pins completos

**Goal.** Pins of D6, and no lost Capture when one closes.

**Files.** `CroptCore/Pin.swift`, `PinBoard.swift`, `AppController.swift`; `CroptApp/PinView.swift`, `PinWindows.swift`.

**Criteria**
- [ ] Copy, Save and Edit from a Pin. Edit opens the one Editor of that Capture, not a second.
- [ ] Closing the last place of a Capture moves it to Recently Closed, with an Undo.
- [ ] Close All Pins.
- [ ] A Pin of an edited image never gives out the original.

**Blockers.** U8, U10.

## U15. Polimento final, imagem por imagem

**Goal.** A fresh agent that built none of it compares the app with the mockups and fixes the differences.

**Files.** Any view in `CroptApp`; no behaviour in CroptCore.

**Criteria**
- [ ] For each mockup, a picture of the built app in the same state and size, side by side, with a list of differences: position, size, colour, weight, radius, shadow. Each is fixed, or kept with a reason.
- [ ] Positions within 1 pt, colours equal to the tokens, at 1x and 2x.
- [ ] Every row of "Every state" in D2 was looked at on every surface.
- [ ] Motion as in D2, also with Reduce Motion. Increase Contrast and forced dark mode were looked at.
- [ ] Tab reaches every control in the order of D2, with a visible ring. Every control has name, role and state.
- [ ] No text is cut at the smallest window and Thumbnail sizes.
- [ ] The approved pictures become the references.
- [ ] The user finds the result refined, beside CleanShot X. [P]

**Blockers.** U10 to U14.

## U16. Conferir com as metas e com o CleanShot X

**Goal.** Prove D7 and find what does not fit together.

**Criteria**
- [ ] The scorecard is filled in with measured numbers, and every step path was counted in the app.
- [ ] Editor tests of 1000 × 64,000 keep the times from before this epic within a quarter: open 0.75 s, draw 1 to 23 ms, copy 0.7 s, start a prepared drag 3 ms.
- [ ] README, `docs/` and glossary describe what the app does.
- [ ] A manual script of at most 12 steps covers every `[P]`, and the list in `docs/releasing.md` is up to date.
- [ ] The coverage table in D8 is true. Nothing claims the app is free of bugs.
- [ ] The user went through it. [P]

**Blockers.** All.

---

## Later

| Gap | Why not now |
|---|---|
| Canvas larger than the image when cropping | The crop has to work first; it also changes what "inside the image" means in all geometry |
| Background tool, add image | Whole features with their own controls. The top bar keeps room for both |
| Rotate, flip, resize | Every mark and Redaction needs a rule for it |
| Own colour and eyedropper | Ten colours cover the cases seen. The system colour panel also takes the focus |
| Dock icon and ⌘Tab while an Editor is open | U3 already gives a visible way back, and changing the kind of app while it runs has caused focus trouble |
| Survive a crash | Needs Captures on disk, against the present security promise. The user should decide |
| History of a month | Same reason |
| All-In-One capture, full screen, adjusting an area before capturing | Capture was not part of the complaint |
| OCR, QR codes | Useful but unrelated |
| Highlighter that fits the text | Needs text recognition |
| Share button | Copy, save and drag cover it |
| Swipe away, auto-close, Quick Look, keys on hover | Small gains for a mouse user |
| Pin lock and arrow keys | Rare |
| More text styles | Four now; the reference has seven |
