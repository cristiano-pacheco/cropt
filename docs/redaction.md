# What a Redaction protects, and what it does not

A Redaction hides an area by pixelating or blurring it. Ordinary versions of both can be reversed: someone who knows the font tries every likely word, pixelates it the same way and compares. This page explains how Cropt avoids that and where the protection ends.

**For passwords, use a filled rectangle.** It shows nothing about what is beneath it. The Redaction tool says so over the image, and a click there chooses the Filled Rectangle tool.

## How it works

1. The image is divided into large cells of at least 64 x 64 points (128 x 128 pixels on a Retina display). The grid is fixed to the image. It does not follow the Redaction.
2. Each cell that the Redaction touches becomes one colour: the average of that many pixels. Red, green and blue are then each changed at random by up to 32 of 255.
3. The tiles or the blur are drawn from these colours and more random changes. This step never sees the image.

So the visible tiles are decoration. They are finer than what Cropt knows about the hidden pixels, and studying them gives at most the changed average of each cell. `RedactionColors` does steps 1 and 2, and `RedactionMosaic` does step 3.

- **Least strength.** The user can choose larger cells, never smaller ones. Large letters need larger cells too, so a cell is at least twice as large as the shorter side of the box, up to 256 points.
- **Tiny areas** use the same cells. A box of 3 x 3 pixels still shows an average of thousands.
- **Edges of the image.** Where only a part of a cell is left, the averaged area moves back into the image. In an image smaller than a cell, grey takes the place of what is missing. Without this, a cell with one pixel left would show that pixel.
- **Randomness** comes from the system's generator, as a new 256-bit key for each Capture. It stays the same when the Editor closes and opens again. The key stays in memory. The changes are calculated from it with HMAC-SHA256, so the window and every Export match.
- **Moving, resizing or repeating** a Redaction keeps the grid and the key. Cells of the same size keep their colours, so these versions give no new measurements to average. There are only three sizes.
- **Edges of the box.** A Redaction covers whole pixels and is opaque, also on transparent images. If macOS cannot make the picture, the area is plain grey.

## What it protects against

Someone who has the exported file and this source code, and knows the font and the exact position of the text.

`RedactionAttackTests` gives the attacker a list of 100 passwords with the right one in it. From an ordinary mosaic they find it in all 12 attempts. From one Redaction they may find it in at most 3 of 12, or the test fails. That catches a weak Redaction, but not a small advantage.

A larger experiment, on 2026-12-27, measured small advantages. It used black system font on white, at one pixel per point, and pixelating, which shows the same colours as blurring. The attacker averaged many Exports of the same text and knew the exact calculation. Each Export came from a separate Editor, with a new key. "Position" is where the right answer was in the attacker's sorted list, on average: 50% is chance, and 0% is always first.

| Hidden text | Choices | 1 Export | 10 Exports | 100 Exports |
| --- | --- | --- | --- | --- |
| 8 characters, 13 points | 500 | 49% | 47% | 28% |
| The same, across two cells | 500 | 44% | 44% | 30% |
| The same, in a capture of only the text | 500 | 48% | 40% | 32% |
| 8 characters, 26 points | 500 | 48% | 46% | 33% |
| The same, in a capture of only the text | 500 | 42% | 25% | 6% |
| 4 digits, 13 points | 1000 | 48% | 51% | 36% |
| 1 digit, 40 points | 10 | 50% | 39% | 39% |
| 1 bold digit, 60 points | 10 | 43% | 42% | 14% |

There were 200, 100 and 30 attempts, so chance alone moves these numbers by about 2, 3 and 5 points, or a little more. From one Export, the attacker named the right password in 2 of 1000 attempts, which is what guessing gives. Some positions below 50% are a real advantage: they rule out a few unlikely choices.

These are the attacks that were tried. They are not a proof that no other attack works.

## What it does not protect against

- **The overall colour.** It is still visible, roughly. Whether a light is red or green, or a switch is on or off, can often be guessed: in the same experiment, a black block of three characters was told from an empty field in 190 of 200 attempts.
- **Many Exports with different randomness.** Averaging removes the randomness little by little, as the table shows, and faster for large text in a small capture. The randomness is new for each Capture, and also when something below the Redaction changes, such as an arrow that moves. Strength changes the size of the cells, so it gives another measurement too.
- **Text more than about 100 points tall,** because the cells stop growing at 256 points.
- **What the user leaves visible:** a letter that sticks out, the length of the box, the same text elsewhere in the image.
- **A crop beside it.** A cell's average includes the pixels of the cell that are outside the box, also those that a crop removes. They change the average a little. A crop without a Redaction beside it shows nothing of them.
- **What left Cropt earlier.** An After-Capture Action may have copied, saved or pinned the Capture before it was edited, and an earlier Export has no Redaction. Neither changes afterwards.
- **Removing it again.** Closing the Editor keeps a Redaction, and the Thumbnail never gives out the original. Undoing or deleting the Redaction brings back what it hid.

A filled rectangle avoids the first three and the crop. The others apply to it too.
