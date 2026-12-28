# After a Capture, and how images leave Cropt

These are decisions that the code alone does not explain.

## After-Capture Actions

The user turns on any of: show the Thumbnail, copy, save, open the Editor, pin. Only the Thumbnail is on by default. Copying is off because it would replace what the user copied before.

They run in this order: Thumbnail, copy, pin, save, Editor. The quick ones come before saving, which can wait for a disk or a question. The Editor comes last, so its window ends in front.

- **The Editor**, with or without the Thumbnail, works like a click on Edit: the Thumbnail exists from the start and is hidden while the user works in the Editor. The next section says when it returns.
- **An action that fails** does not stop the others. The user is told, and the Thumbnail appears even when it is off, so the Capture is not lost. This also happens when the user cancels the question about the folder.
- **Closing the Thumbnail or quitting** while the actions run waits for them. When one failed, the Thumbnail and Cropt stay.
- **Quitting** asks once about every image that would be gone afterwards, each Capture counted once. macOS makes logging out wait for the answer too.
  - An image is safe once it was saved, dropped into another app, or copied as an image or as both forms. The clipboard keeps the image itself after Cropt quits.
  - A copied file and a Pin are not safe, because quitting deletes the one and closes the other. Neither is a Scrolling Capture that has its first image, or a Capture that Cropt still prepares.
  - Every edited version is another image than the original. What counts is the one that the Thumbnail and its Editor show now. So a saved Capture that was edited afterwards counts again.
- **No action**: Cropt warns in Settings, and again instead of capturing.

## Thumbnail and Editor

A Capture has one Thumbnail and at most one Editor. While the Editor has the keyboard, its Thumbnail is hidden. In every other case the Thumbnail is on screen with the image as edited so far. Each of several Editors follows this by itself.

- **What counts as leaving:** another app, the wallpaper, Settings, another Editor, minimising and another Space. A popover, question or panel of Cropt and a running selection only borrow the keyboard. `EditorFocus` waits 150 ms before it decides, because macOS takes the keyboard from one window before it gives it to the next.
- **Copy, save, pin and drag** always use the current content, in both places. The original may show what a Redaction hides, so it does not leave once there are edits. While the picture of an edited image is not ready, the Thumbnail shows an empty card and never the earlier image.
- **Closing the Editor never asks.** The Thumbnail keeps the original, the Annotations and the key of the Redactions, and Edit opens them again as objects. The undo history ends. For a moment after the window closed, until the edited image is ready, the Editor stays without a window and the Thumbnail still takes the image from it.

## After the user is done with a Capture

Copying, saving and dropping close the Thumbnail and its Editor, unless the user turned that off in Settings. ⌥ with the click does the opposite once. An After-Capture Action never closes anything, because the user did not ask for it at that moment. A failure or a cancelled question closes nothing. When the user edits during a slow save, both stay open too, because the newest edits are not in the file.

A **Receipt** takes the place of a Thumbnail that left, for 6 seconds, and longer while the pointer is over it. The other Thumbnails move only after it left, so nothing moves under the pointer.

**Save All** gives a Capture that is saved already no second file, and stops at the first failure, so a full disk is reported once. **Close All** leaves one Receipt, whose Undo brings back the last five. With more than five it asks first, because the others are lost.

**A Pin** is a place of its Capture too. Copy and Save from it give exactly what it shows, even when the Capture was edited later, and it stays. Edit opens the one Editor of the Capture. When the last place of a Capture closes, the Capture goes to Recently Closed. While that last Pin is being copied or saved, it closes only once that worked.

**Recently Closed** keeps the last five closed Captures for an hour, only in memory. Each has the original, the Annotations as objects and the key of its Redactions, so nothing is measured twice. Quitting does not ask about them, because the user closed them.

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
| Dragged, but not dropped into an app | When its Thumbnail closes |
| Dropped into another app | 10 minutes after the drop, whether its Thumbnail is open or not. Cropt cannot know when the other app has read it. |
| Copied | When its Thumbnail is closed and the clipboard no longer offers it |
| Copied and dropped | 10 minutes after the drop, or up to 10 minutes after the clipboard stops offering it |
| Any of them, when Cropt quits | At once, except a file dropped less than 10 minutes ago |
| Whatever is left, also after a forced quit | When Cropt starts again |

Cropt does not watch the clipboard. It checks copied files when a Thumbnail or Editor closes, and after every copy and Capture. A Capture in Recently Closed counts as closed. A copied file cannot be pasted after Cropt quits.

## Files other apps get

A file that was dragged or copied out never changes, because an app may read it long after it got it. Each version of an image gets a new folder with a random name, so files can share a visible name and no path is ever used twice. Otherwise an app could find a version in which the user no longer hides something. Dragging or copying the same version again gives the same file, unless another app changed it or took it in a drop. After a drop, the next drag gets a new file with its own 10 minutes.

An image is made ready when the pointer comes over its Thumbnail or over the drag handle of the Editor. macOS wants the file as soon as a drag starts, so the file itself is written on the main thread then, and so is an image that is not ready yet.
