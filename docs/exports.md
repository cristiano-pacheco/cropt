# After a Capture, and how images leave Cropt

## Thumbnail and Editor

A Capture has one Thumbnail and at most one Editor.

**While an Editor has the keyboard, its Thumbnail is hidden. In every other case the Thumbnail is on screen, with the image as edited so far.** Each Editor follows this by itself.

- Another app, the wallpaper, Settings, another Editor, minimising and another Space all count as leaving. A popover, question or panel of Cropt and a running selection only borrow the keyboard. `EditorFocus` waits 150 ms, because macOS takes the keyboard from one window before it gives it to the next.
- Copy, save, pin and drag use the current content. The original may show what a Redaction hides, so it does not leave once there are edits. Until the picture of an edited image is ready, the Thumbnail shows an empty card.
- Closing the Editor never asks. The Thumbnail keeps the original, the Annotations as objects and the key of the Redactions. Only the undo history ends.

## After-Capture Actions

They run in this order: Thumbnail, copy, pin, save, Editor. Saving can wait for a disk or a question, so the quick ones come first. The Editor comes last to end in front. Only the Thumbnail is on by default. Copying is off because it would replace what the user copied before.

- When one fails or the user cancels its question, the others go on, and the Thumbnail appears even if it is off, so the Capture is not lost.
- They never close a Thumbnail, because the user did not ask at that moment.
- With none turned on, Cropt warns in Settings, and again instead of capturing.

## When the user is done

Copying, saving and dropping close the Thumbnail and its Editor, unless that is off in Settings. ⌥ with the click does the opposite once. Nothing closes after a failure, a cancelled question, or an edit made during a slow save.

- **Receipt.** It takes the place of the Thumbnail for 6 seconds, longer under the pointer. The other Thumbnails move only after it left, so nothing moves under the pointer.
- **Recently Closed.** Cropt keeps the last five Captures for an hour, in memory only, each with its edits and Redaction key. Quitting does not ask about them.
- **Save All and Close All.** Save All skips what is saved already and stops at the first failure. Close All leaves one Receipt that brings back the last five, and asks first when there are more.
- **Board.** Adding Captures to the Board never closes a Thumbnail and leaves no Receipt. [Captures on the Board](#captures-on-the-board) says more.
- **Pin.** A Capture counts as open while a Pin shows it. Copy and Save from it give exactly what it shows, even when the Capture was edited later. When its Thumbnail, Editor and Pins are all closed, the Capture goes to Recently Closed.

## Board

- **Coming in.** Images come from the Add button, a drop or ⌘V, and all go through `BoardIntake`. Cropt reads a file once, at once and into memory, and never writes to it. It keeps the pixels, turned as the file says, and the resolution. Everything else in the file is dropped, so none of it can be in the Export.
- **From another app.** `NSPasteboard.incomingImages` takes files first, because Finder adds a picture of the icon to a copied file. Then it takes image data, and last a promised file, which the other app writes only during the drop. Cropt never follows a link to an image, because it has no network access.
- **Clipboard.** Cropt reads it only when the user pastes.
- **Size on screen.** 72 pixels per inch are one pixel per point. A file that says nothing counts as 1x, and so does one with a value that no display or scanner has.
- **Unreadable files.** A file that was cut off counts as one, because half a picture could mislead. macOS shows it without an error, so `ImportedImage` checks it. For a few rare kinds, such as BMP, nothing says that a part is missing. The others are added first. Then one message names those that are missing, and counts those that came without a file.
- **Pixels per point.** The Export has as many as the sharpest image. So a scan at 300 pixels per inch makes the whole Export large.
- **Colours.** When all images have the same colour profile, the Export has it too. Otherwise it is Display P3, which holds every colour that a Mac's own displays can show.
- **Transparent background.** It stays transparent in a PNG, with the soft shadows of the images. A JPG cannot be transparent and gets white, like every Export.
- **Too large.** `BoardRenderer` knows the limits. Beyond them Cropt shows a message and makes nothing, because a smaller or cut image would surprise the user.
- The name of a file has the time of the Export. The Board stays open after every way out, whatever the setting for Thumbnails says. Closing its window never asks, and keeps what is on it until Cropt quits.

## Captures on the Board

The menu of a Thumbnail adds its Capture or all open ones, the menu bar menu adds all, and the user can drag a Thumbnail or the image of an Editor there. An open Capture is one with a Thumbnail that is not closed, also while its Editor has the keyboard. One that is only in a Pin does not count.

- The Board gets a flat copy of the current image, drawn when the user asks. It has no original, no Annotations as objects and no Redaction key, so nothing on the Board can bring back what was hidden. Later edits do not change it.
- **It is no way out.** The Board is only in memory, so its Captures do not count as kept, and sharing the Board does not change that.
- **A drop on the Board does not use the dragged file,** because that has the Export options and may be scaled down or a JPG. The Board asks `AppController` for the Capture instead. `DraggableImage` offers this drop as `boardDrop`, an operation of its own, so it is never taken for a drop into another app.

## Quitting

Quitting waits for running work, then asks once about every Capture that would be lost, and about the Board. `RunningWork` holds that work, so run anything slow that may hold the only copy of an image through `RunningWork.run`. `KeptImages` knows which images are safe.

- A Capture is safe when the user saved it, dropped it into another app, or copied it as an image. The clipboard keeps the image after Cropt quits.
- It is not safe when it was only copied as a file, only pinned, or is still being prepared. A Scrolling Capture that has its first image is not safe either. An image edited after it was saved counts again.
- The same makes the Board safe. Sharing it does not make the Captures on it safe. An empty Board never counts.
- `Board.imageID` compares what the Board shows now with every version that was exported. So a new kind of change counts by itself, and undoing it makes the Board safe again. For this, everything the Export shows has to be in `BoardScene`, and nothing that only the window shows.

## Starting again

Cropt starts again by itself to give its memory back. The user must never lose or notice anything, so `AppController.isAtRest` allows it only without all of these. Whatever new thing Cropt keeps in memory for the user has to count there too.

- A Capture, also in a Pin or in Recently Closed. So after a Capture it takes at least an hour.
- An image on the Board, or a change there to undo or redo.
- A file that another app may still read, also one on the clipboard.
- A window, a menu or a question, also one in the Dock.

The new Cropt opens before the old one ends, without the focus and without a window. When macOS refuses, the old one stays and tries again later.

## Export options

`Export.data(with:)` applies them to copies, saves and drags. The Thumbnail, the Editor and Pins keep the original, so Cropt never applies an option twice. The order is:

1. **Scale to 1x.** The image gets one pixel for each point of the display. Cropt never enlarges it.
2. **sRGB.** This happens in the same drawing step.
3. **Border.** One grey pixel goes around the image. It comes after scaling to stay one sharp pixel.
4. **White background.** Only a JPG gets it, because it cannot be transparent.

To add one: [add a setting](settings.md#add-a-setting), a property of `ExportOptions` that reads it, and a step in `applying(_:pixelsPerPoint:)`.

`@2x` goes right before the extension, after any number (`A 2@2x.png`), and only on files with more than one pixel per point. Cropt cleans a typed name like the pattern, and never replaces an existing file.

The image on the clipboard is always PNG, and the file is what saving would give. With both, they are two forms of one clipboard item, so an app pastes one.

Every copy starts with `prepareForNewContents`. Unless the user chose to offer copies to other devices, it gets `.currentHostOnly`, which keeps the image and the file from Universal Clipboard. A changed setting counts from the next copy. Text copied while writing on an image goes through the text view of macOS, and the setting does not cover it.

## Writing in the save folder

Other people may be able to write in the folder the user chose, such as a shared one. So Cropt creates the file and writes it through one descriptor, and never opens it again by name. A link put in its place then leads nowhere.

- After a failed write, Cropt empties the file through the descriptor. It then removes the file only if its name still leads to it.
- Everyone who can open the folder may read the file, as with other files on a Mac. Only the user may write in it.

## Files for other apps

They are in Cropt's private folder, and so are the files that other apps write for the Board.

Cropt never changes a file after a drag or a copy, because the other app may read it much later. Each version of an image gets a folder with a random name, so no app can find an earlier version that still shows what the user hid.

These files hold Captures, so Cropt deletes each one as early as it can:

| File | Deleted |
| --- | --- |
| Dragged from a Capture, but not dropped into an app | When its Thumbnail closes |
| Dragged from the Board, but not dropped into an app | When the drag ends |
| Dropped into another app | 10 minutes after the drop. Cropt cannot know when the other app has read it. |
| Copied | When the clipboard no longer offers it, and its Thumbnail is closed if it has one |
| Copied from the Board | When the clipboard no longer offers it |
| Copied and dropped | At the later of the two, up to 10 minutes after the clipboard stops offering it |
| Written by another app during a drop on the Board | As soon as Cropt has read it |
| Any, when Cropt quits | At once, except those dropped less than 10 minutes ago |
| Whatever is left, also after a forced quit | At the next start |

The last two rows mean that an image can stay on disk for as long as nobody opens Cropt. Cropt accepts this at quit, because deleting a file that another app is still reading would break the drop, and waiting would hold up a logout for 10 minutes. A crash runs no code at all.

So that such an image does not live on in a backup, `TemporaryFolder` excludes its folder from Time Machine. It does so before every write, because the mark goes when the folder is deleted. A failure to set it never stops a drag or a copy. Local snapshots of the disk ignore the mark, and other backup apps may too.

Cropt does not watch the clipboard. It checks when a Thumbnail or Editor closes, and after every copy and Capture.
