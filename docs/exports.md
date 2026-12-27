# After a Capture, and how images leave Cropt

These are decisions that the code alone does not explain.

## After-Capture Actions

The user turns on any of: show the Thumbnail, copy, save, open the Editor, pin. Only the Thumbnail is on by default. Copying is off because it would replace what the user copied before.

They run in this order: Thumbnail, copy, pin, save, Editor. The quick ones come before saving, which can wait for a disk or a question. The Editor comes last, so its window ends in front.

- **Thumbnail and Editor together** work like a click on Edit. The Thumbnail stays hidden while the Editor is open, because it would give away the unedited image. It returns when the Editor closes, with the last exported image.
- **An action that fails** does not stop the others. The user is told, and the Thumbnail appears even when it is off, so the Capture is not lost. This also happens when the user cancels the question about the folder.
- **Closing the Thumbnail or quitting** while the actions run waits for them. When one failed, the Thumbnail and Cropt stay.
- **Quitting** asks once about all Captures that were never copied, saved, dropped into another app, pinned or exported from the Editor. macOS makes logging out wait for the answer too.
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

A copied file has to exist when the user pastes it, perhaps after closing the Thumbnail. So a temporary file is deleted once both are true:

- the Thumbnail or Editor it came from is closed;
- the clipboard no longer offers it.

Cropt checks when to delete when a Thumbnail or Editor closes, and after every copy and Capture. It does not watch the clipboard, so a file can stay until the next of those. Quitting and starting delete every temporary file, so a copied file cannot be pasted after Cropt quits.

## Files other apps get

A file that was dragged or copied out never changes, because an app may read it long after it got it. Each version of an image gets a new folder with a random name, so files can share a visible name and no path is ever used twice. Otherwise an app could find a version in which the user no longer hides something. Dragging or copying the same version again gives the same file, unless another app changed it.

An image is made ready when the pointer comes over its Thumbnail or over the drag handle of the Editor. macOS wants the file as soon as a drag starts, so the file itself is written on the main thread then, and so is an image that is not ready yet.
