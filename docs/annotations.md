# Add an Annotation

An Annotation is a value in the list of an `EditorContent`, ordered from bottom to top. Undo keeps earlier copies of the list. `ImageEditing` changes them with the tools, and `AnnotatedImage` draws them with their image at any place and scale. Neither needs an Editor. You write no code for selecting, moving, resizing, copying, reordering, restyling, deleting, undo or the remembered style.

1. Write a `struct` in its own file in `Sources/CroptCore/Editor`, with positions in pixels of the original image, so they stay right after a crop. Pick the closest protocol:

   | Protocol | For | What you still write |
   | --- | --- | --- |
   | `BoxShaped` | What fills a box, such as a rectangle | `controls`, `contains`, `draw` |
   | `LineShaped` | What goes from one point to another, such as an arrow | `bounds`, `contains`, `draw` |
   | `ScaledFromCorners` | What keeps its proportions, such as text | `box`, `origin`, `sizeLimits`, `controls`, `bounds`, `contains`, `draw` |
   | `Freehand` | What follows the pointer, such as the pencil | `controls`, `draw` |
   | `Annotation` | Anything else | Everything, including moving, resizing and `resizeEvenly` for ⇧ |

2. Draw in `draw(on:)`. The window and the Export both use it.
   - `canvas.fill` and `canvas.stroke` add the outline and shadow that keep a mark visible on any image. `bounds` must then include them, through `MarkOutline.bounds(around:)`, or strips are left behind. `contains` ignores the shadow.
   - `staysInImage` says that nothing of the kind may show beside its image on the Board. It is `true` for what hides (only a Filled Rectangle then also covers the space beside it), and has to be for whatever only changes how the image looks.
   - `anchors` are the points that say where it is. `BoxShaped`, `LineShaped` and `Freehand` have them. The Board moves an Annotation between the image and `BoardSurface` with them, and scales `style.thickness` itself, so a size stored elsewhere has to follow in `sizeChanged`.
   - `hidesBeneath` says that the kind is there to hide something, as a Redaction does. Give `true` for every such kind, or a drawing at another scale lets a trace through.
   - `canvas.pixelsBeneath(in:)` can reveal what a Redaction hides. Read [redaction.md](redaction.md) before you use it.
3. Say in `controls` what the bar offers: a colour, a size, and one more `AnnotationChoice`. The bar needs no change. Optional:
   - `isSize`, for a choice that takes the place of the size.
   - `advice`, one sentence over the image that leads to a better tool.
   - `example(in:style:)`, the real drawing in small, for the menu of a choice.
   - `usualSize`, how large the kind is at the step Medium.
   - `ownColor`, for a kind that does not start with the colour of the others.
4. In the same file, add the tool. `drawing` is for kinds that one drag draws, and `freehand` for kinds that follow the pointer. Any other kind gives its own `EditorDrag`; if that sets `movesSelected`, it tries `SelectionDrag(selectedAt:)` first.

   ```swift
   extension EditorTool {
     /// Draws lines.
     static let line = drawing(LineAnnotation.self, title: "Line", symbol: "line.diagonal", key: "l")
   }
   ```

5. Add the tool to `marking` in `EditorToolGroups.swift`. The Editor, the Board and the Annotate tab take it from there. The Board has all of them. A kind that hides needs `BoxShaped`, or `BoardContent.parts` cannot divide it. `canStart: false` keeps it out of the "Start with" setting.
6. Test the drawing through the Export, as `EditorShapeTests` does. When one drag draws it and it changes only its own place, add its key to its group in `EditorSelectionTests`. Otherwise test selection in a file of its own, as Spotlight does. Add it to the pictures in `Tests/Pictures/marks`.

All Spotlights share one darkening, at the place of the lowest one. It darkens the image and the Annotations below it. A Spotlight leaves the darkening out and never draws the image again, so it cannot show what a Redaction hides.
