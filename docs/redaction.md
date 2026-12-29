# What a Redaction protects, and what it does not

A Redaction hides an area by pixelating or blurring it. Ordinary versions of both can be reversed: someone who knows the font pixelates every likely word the same way and compares.

**For passwords, use a filled rectangle.** It shows nothing about what is beneath it.

## How it works

1. The image is divided into cells of at least 64 × 64 points. The grid is fixed to the image, not to the Redaction.
2. Each cell that the Redaction touches becomes one colour: its average, with red, green and blue each changed at random by up to 32 of 255 (`RedactionColors`).
3. The tiles or the blur are drawn from these colours alone (`RedactionMosaic`). This step never reads the image, so the finer tiles show nothing more about it.

Keep these properties when you change this code:

- **Large cells.** The user can only make them larger. A cell is at least twice the shorter side of the box, up to 256 points, because large letters need large cells.
- **Full cells.** At the edge of the image the averaged area moves back inside. In an image smaller than a cell, grey fills what is missing. Otherwise a cell with one pixel left would show that pixel.
- **One key for each Capture.** It is 256 random bits, and stays in memory while the Editor is closed. HMAC-SHA256 derives the random changes from it, so the window and every Export match. A new key would give an attacker another measurement to average.
- **The same grid and key after a change.** Moving, resizing or repeating a Redaction then gives no new measurement.
- **Opaque on whole pixels.** This also holds over transparent images. If macOS cannot make the picture, the area is plain grey.
- **Hidden first, scaled later.** Scaling mixes neighbouring pixels, so the edge of a hidden area would show a trace of it. `AnnotatedImage.draw` therefore makes the crop flat, with everything up to the highest Annotation that hides, before it scales. The Editor's window and the small picture of a Thumbnail scale directly, because only the user sees them. Never export such a picture.

## What it protects against

Someone who has one exported file and this source code, and knows the font and the exact position of the text.

`RedactionAttackTests` gives the attacker 100 passwords with the right one among them. From an ordinary mosaic they find it in all 12 attempts. From one Redaction they may find it in at most 3 of 12, or the test fails. That catches a weak Redaction, but not a small advantage.

A larger experiment on 2026-12-27 sorted the choices by likelihood. The right answer lay on average at this place in the list, where 50% is chance and 0% is always first:

| Hidden text | 1 Export | 100 Exports, each with a new key |
| --- | --- | --- |
| 8 characters, 13 points | 49% | 28% |
| 8 characters, 26 points, in a capture of only the text | 42% | 6% |
| 1 bold digit, 60 points | 43% | 14% |

The table has three of the eight cases tried, with the two worst results for 100 Exports. That column had only 30 attempts, so chance alone moves it by about 5 points. These results do not prove that no other attack works.

## What it does not protect against

- **The overall colour.** Whether a light is red or green, or a field is filled or empty, can often be guessed.
- **Many Exports with different randomness.** Averaging removes it little by little. The randomness is new for each Capture, and when something below the Redaction changes. Another strength is another measurement too.
- **Text more than about 100 points tall,** because the cells stop growing.
- **What stays visible:** a letter that sticks out, the length of the box, the same text elsewhere.
- **A crop beside it.** A cell's average includes pixels just outside the box, also those that a crop removes.
- **What left Cropt earlier.** A copy, file or Pin made before the edit still shows everything. So does an image that was put on the Board before it.
- **Removing it again.** In Cropt, undoing or deleting the Redaction brings back what it hid.

A filled rectangle avoids the first three and the crop. The others apply to it too.
