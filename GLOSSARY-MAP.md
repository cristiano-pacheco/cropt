# Glossary Map

This repository has one context, [Cropt](GLOSSARY.md). The tables name the types to open first for each of its terms.

`Sources/CroptCore` decides what happens. `Sources/CroptApp` gives it access to macOS and draws the windows. Every menu item, button and shortcut goes through `AppController`. Drawing in an open **Editor** goes straight to `Editor`, which inherits the tools from `ImageEditing`.

## Capturing

| Term | Decides | Shows |
| --- | --- | --- |
| Capture | `Capture`, `CaptureStart` | `DisplayScreen` |
| Area Capture | `AreaSelection` | `AreaSelectionOverlay` |
| Window Capture | `WindowSelection` | `WindowSelectionOverlay` |
| Scrolling Capture | `ScrollingCapture` | `ScrollingControls` |
| Self-Timer | `SelfTimer` | `SelfTimerPanel` |
| Frozen Screen | `SelectionAids` | `SelectionAidViews` |

## After a capture

| Term | Decides | Shows |
| --- | --- | --- |
| Quick Access, Thumbnail | `QuickAccess`, `Thumbnail` | `QuickAccessStack`, `ThumbnailView` |
| Receipt, Recently Closed | `Receipt`, `RecentlyClosed` | `ReceiptView` |
| Pin | `PinBoard` | `PinWindows` |
| After-Capture Action | `AfterCaptureAction` | `AfterCaptureSection` |

## Editing

| Term | Decides | Shows |
| --- | --- | --- |
| Editor | `Editor`, `ImageEditing`, `OpenEditors` | `EditorWindow`, `EditorCanvas` |
| Annotation | `Annotation`, `AnnotatedImage`, one `*Annotation` file for each kind | `EditorCanvas` |
| Redaction | `RedactionAnnotation`, `RedactionColors` | `EditorCanvas` |
| Counter, Spotlight | `CounterAnnotation`, `SpotlightAnnotation` | `EditorCanvas` |
| Board | `Board`, `BoardContent`, `BoardScene` | `BoardWindow`, `BoardCanvas`, `BoardLayers`, `AnnotationLayer`, `BoardDropTarget` |
| Export | `Export`, `ExportOptions` | `Clipboard`, `SaveFolders`, `DraggableImage` |

On the **Board**, `BoardIntake` brings images in from files, drops, the clipboard and `QuickAccess`, `BoardPlacement` gives them their places in a `BoardLayout`, `BoardBackground` is what lies beneath them, `BoardDrag` follows the pointer, `BoardSnapping` lines a dragged image up with others, `BoardViewport` says which part the window shows, `BoardRenderer` draws the **Export**, and `BoardSharing` copies, saves and drags it out.

`BoardCrop` is the `ImageEditing` of the image that the user crops there, and `BoardCropView` shows it.

Each Annotation on the Board is a `BoardAnnotation`: the Annotation in the measures of its `Owner`, and that owner. `BoardTools` is the `ImageEditing` of the Board. It works on `BoardSurface`, where all Annotations lie together, and `BoardContent.adopt` gives each one back to its owner.
