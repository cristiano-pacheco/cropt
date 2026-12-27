# After a Capture, and how images leave Cropt

These are decisions that the code alone does not explain.

## After-Capture Actions

The user turns on any of: show the Thumbnail, copy, save, open the Editor, pin. Only the Thumbnail is on by default. Copying is off because it would replace what the user copied before.

They run in this order: Thumbnail, copy, pin, save, Editor. The quick ones come before saving, which can wait for a disk or a question. The Editor comes last, so its window ends in front.

- **Thumbnail and Editor together** work like a click on Edit. The Thumbnail stays hidden while the Editor is open, because it would give away the unedited image. It returns when the Editor closes, with the last exported image.
- **An action that fails** does not stop the others. The user is told, and the Thumbnail appears even when it is off, so the Capture is not lost. This also happens when the user cancels the question about the folder.
- **Closing the Thumbnail or quitting** while the actions run waits for them. When one failed, the Thumbnail and Cropt stay.
- **Quitting** asks once about every image that would be gone afterwards, each Capture counted once. macOS makes logging out wait for the answer too.
  - An image is safe once it was saved, dropped into another app, or copied as an image or as both forms. The clipboard keeps the image itself after Cropt quits.
  - A copied file and a Pin are not safe, because quitting deletes the one and closes the other. Neither is a Scrolling Capture that has its first image, or a Capture that Cropt still prepares.
  - An exported crop is another image than the original. When the original is what a Thumbnail, an Editor or a Pin shows, it needs its own way out. While the Editor shows the exported crop, Cropt does not ask, just as closing it then keeps only the crop.
- **No action**: Cropt warns in Settings, and again instead of capturing.
- **The Editor alone**: closing it without exporting discards the Capture, like closing a Thumbnail. After a copy or save that failed, Cropt asks first.

## Export options

`Export.data(with:)` applies the options to copies, saves and drags, from the Thumbnail and from the Editor. The Thumbnail, the Editor and Pins keep the original, so nothing is applied twice.

1. **Scale to 1x.** One pixel for each point of the display of the Capture. A Capture from a 1x display does not change, and nothing is ever enlarged.
2. **sRGB.** In the same drawing step. An image that is already sRGB does not change.
3. **Border.** One grey pixel around the image, so it is 2 pixels wider and taller and hides nothing. It comes after scaling to stay one sharp pixel. It follows the edges of the image, not the rounded corners of a window.
4. **White background**, only in a JPG, which cannot be transparent.

`@2x` goes right before the extension, after any number (`A 2@2x.png`), where other tools look for it. Files with one pixel per point never get it: those from a 1x display and those scaled to 1x.

An asked name goes through the same cleaning as the pattern, and an existing file is never replaced. When the user keeps the suggestion or writes nothing, the pattern decides.

## Copying a file

The image form is always PNG. The file form is the file that saving would give. With both, they are two forms of one clipboard item, so an app pastes one of them.

A copied file has to exist when the user pastes it, perhaps after closing the Thumbnail. The next section says when it is deleted.

## When temporary files are deleted

They hold Captures, so none stays longer than needed:

| File | Deleted |
| --- | --- |
| Dragged, but not dropped into an app | When its Thumbnail or Editor closes |
| Dropped into another app | 10 minutes after the drop, whether its Thumbnail or Editor is open or not. Cropt cannot know when the other app has read it. |
| Copied | When its Thumbnail or Editor is closed and the clipboard no longer offers it |
| Copied and dropped | 10 minutes after the drop, or up to 10 minutes after the clipboard stops offering it |
| Any of them, when Cropt quits | At once, except a file dropped less than 10 minutes ago |
| Whatever is left, also after a forced quit | When Cropt starts again |

Cropt does not watch the clipboard. It checks copied files when a Thumbnail or Editor closes, and after every copy and Capture. A copied file cannot be pasted after Cropt quits.

## Files other apps get

A file that was dragged or copied out never changes, because an app may read it long after it got it. Each version of an image gets a new folder with a random name, so files can share a visible name and no path is ever used twice. Otherwise an app could find a version in which the user no longer hides something. Dragging or copying the same version again gives the same file, unless another app changed it or took it in a drop. After a drop, the next drag gets a new file with its own 10 minutes.

An image is made ready when the pointer comes over its Thumbnail or over the drag handle of the Editor. macOS wants the file as soon as a drag starts, so the file itself is written on the main thread then, and so is an image that is not ready yet.
