# What a Redaction protects, and what it does not

A Redaction hides an area by pixelating or blurring it. Ordinary versions of both can be reversed: someone who knows the font tries every likely word, pixelates it the same way and compares. This page explains how Cropt avoids that and where the protection ends.

**For passwords, use a filled rectangle.** It shows nothing about what is beneath it. The Redaction tool says so beside its options.

## How it works

1. The image is divided into large cells of at least 64 x 64 points (128 x 128 pixels on a Retina display). The grid is fixed to the image. It does not follow the Redaction.
2. Each cell that the Redaction touches becomes one colour: the average of the whole cell. Red, green and blue are then each changed at random by up to 32 of 255.
3. The tiles or the blur are drawn from these colours and more random changes. This step never sees the image.

So the visible tiles are decoration. They are finer than what Cropt knows about the hidden pixels, and studying them gives at most the changed average of each cell. `RedactionColors` does steps 1 and 2, and `RedactionMosaic` does step 3.

- **Least strength.** The user can choose larger cells, never smaller ones. A box whose shorter side is longer than one cell gets cells of twice the size, and longer than two cells, four times. This is for large letters.
- **Tiny areas** use the same cells, so a box of 3 x 3 pixels shows no more than a large one.
- **Randomness** comes from the system's generator, as a new 256-bit key for each Editor. The key stays in memory. The changes are calculated from it with HMAC-SHA256, so the window and every Export match.
- **Moving, resizing or repeating** a Redaction in one Editor keeps the grid and the key. Cells of the same size keep their colours, so many versions of the image give no new measurements to average. If something below the Redaction changes, its cells get unrelated random changes, so subtracting two versions does not remove them.
- **Edges.** A Redaction covers whole pixels and is opaque, also on transparent images. If macOS cannot make the picture, the area is plain grey.

## What it protects against

Someone who has the exported file and this source code, and knows the font and the exact position of the text.

The tests in `RedactionAttackTests` give the attacker a list of 100 passwords with the right one in it. From an ordinary mosaic they find it every time. From one Redaction they do no better than chance, whether they compare the pattern or the brightness.

A larger experiment, on 2026-12-27, used black system font on white, at one pixel per point, with 40 attempts for each number. The attacker knew the exact calculation. Each Export came from a separate Editor, with a new key. "Position" is where the right answer was in the attacker's sorted list, on average: 50% is chance, and 0% is always first.

| Hidden text | Choices | 1 Export | 10 Exports | 100 Exports |
| --- | --- | --- | --- | --- |
| 8 characters, 13 points, in one cell | 500 | 49% | 48% | 38% |
| 8 characters, 13 points, across two cells | 500 | 45% | 42% | 34% |
| 8 characters, 26 points, across two cells | 500 | 48% | 26% | 6% |
| 4 digits, 13 points | 1000 | 50% | 53% | 41% |
| 1 digit, 40 points | 10 | 49% | 30% | 20% |

These are the attacks that were tried. They are not a proof that no other attack works.

## What it does not protect against

- **The overall colour.** It is still visible, roughly. Whether a light is red or green, or a switch is on or off, can often be guessed: in the same experiment, a black block of three characters was told from an empty field in 39 of 40 attempts.
- **Many Redactions of the same secret from separate Editors.** Each Editor has a new key, so averaging removes the randomness little by little. The table shows that this works, and faster for large text.
- **Letters taller than about 200 points,** which can fill a whole cell of the largest usual size.
- **What the user leaves visible:** a letter that sticks out, the length of the box, the same text elsewhere in the image.
- **A crop beside it.** A cell's average includes the pixels of the cell that are outside the box, also those that a crop removes. They only change the average, but a crop alone shows nothing of them.
- **What left Cropt earlier.** An After-Capture Action may have copied, saved or pinned the Capture before it was edited, and an earlier Export has no Redaction. Neither changes afterwards.
- **Closing without an Export.** When the user discards the changes, the Thumbnail returns with its last Export or with the original Capture, and can give that away.

A filled rectangle avoids the first four, except for what is left visible.
