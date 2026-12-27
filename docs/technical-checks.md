# Technical checks

These are the questions that could change the plan for Cropt, and what was observed. A check is **passed** only when the behaviour itself was seen.

Environment: macOS 26.7.3 (25G342), Apple Silicon, Swift 6.3.3, Command Line Tools without Xcode, ad-hoc signing. Date: 2026-12-27.

| Check | Result |
| --- | --- |
| Build, sign and test with only the Command Line Tools | Passed |
| App Sandbox and Hardened Runtime on, no network entitlement | Passed |
| `--sanitize=thread` without Xcode | Passed |
| `--sanitize=address` without Xcode | Passed |
| Register Option+Shift shortcuts inside the sandbox | Passed |
| Option+Shift shortcut fires inside the sandbox | Not observed: moved to ticket 291 |
| ScreenCaptureKit capture inside the sandbox | Passed |

## Checks that need a person

`CroptProbe` is a small app signed with the same entitlements and options as Cropt. It is never shipped.

### ScreenCaptureKit

```sh
scripts/probe.sh capture
```

The first run asks for the permission and reports `NOT OBSERVED`. Turn on **CroptProbe** in System Settings > Privacy & Security > Screen & System Audio Recording, then run the same command again. It passes when the last line is `capture: PASSED`. The probe prints image sizes and a colour count, and never saves the image.

Do not add `--rebuild` between the two runs. With ad-hoc signing, a rebuild can lose the permission.

Observed, with the permission granted (exit code 0):

```text
mode: capture
sandbox: io.github.cristiano-pacheco.cropt.probe
screen recording permission: granted
displays: 3, windows: 292
image: 1920x1080 px, scale 1.0
distinct colours in a 64x64 reduction: 720
capture: PASSED
```

#### The permission is on, but the probe says NOT GRANTED

This happened here: **CroptProbe** was turned on in System Settings, and the probe kept reporting `NOT GRANTED`. Clearing its permission entry fixed it:

```sh
tccutil reset ScreenCapture io.github.cristiano-pacheco.cropt.probe
scripts/probe.sh capture
```

Grant the permission at the new prompt, then run the probe again. The likely cause is an entry tied to an earlier ad-hoc build, but this was not proven.

### Global shortcut

```sh
scripts/probe.sh hotkey
```

Press Option+Shift+4 within 30 seconds, with any app in front. It passes when the last line is `fired Option+Shift+4: PASSED`.

Nobody has run this check with a real key press. The shortcuts stay in the plan as specified, and ticket 291 now includes seeing one fire. This was a planning decision, not a test that passed: the user does not use the shortcuts day to day, and capture can also start from the menu.

Observed so far, with nobody pressing keys:

```text
mode: hotkey
sandbox: io.github.cristiano-pacheco.cropt.probe
InstallEventHandler: 0
register Option+Shift+4: ok
register Option+Shift+5: ok
register Option+Shift+6: ok
ready: waiting 30 seconds for a shortcut
fired: NOT OBSERVED
```

## Sanitizers

`scripts/verify-sanitizers.sh` runs two tests with deliberate bugs and requires each sanitizer to report its bug. It then runs Cropt's own tests under both. Observed:

```text
WARNING: ThreadSanitizer: data race
ERROR: AddressSanitizer: heap-use-after-free
```

Cropt's tests passed under both.

## Signature

`scripts/bundle.sh` ends with `scripts/verify-bundle.sh`, which fails on a missing protection or an entitlement outside its short list. Observed on `dist/Cropt.app`:

```text
CodeDirectory v=20500 size=514 flags=0x10002(adhoc,runtime)
"com.apple.security.app-sandbox" => true
ok: App Sandbox on, Hardened Runtime on, no network entitlement
```

The script was also run on three copies signed the wrong way. It rejected the one without Hardened Runtime, the one without entitlements, and the one with `com.apple.security.network.client`.

## Menu bar

With `dist/Cropt.app` running, the macOS window list showed a new visible menu bar item on each of the three displays. macOS created the app's sandbox container. The app ended when it received a standard quit request. Nobody has clicked **Quit Cropt** in the menu yet; the automated test covers what the item does, not the click.

## Area Capture

On 2026-12-27, a person used Cropt signed with `Cropt Signing` on a Mac with three displays:

- An area captured from the menu and pasted into another app was sharp and showed only the selected area, without the dimming, border or size label. That the pasted image came from Cropt is inferred, not proven.
- The person was asked to check a capture on each of the other two displays, Escape leaving the clipboard unchanged, and the permission message with Screen Recording turned off. They answered that it worked, without details for each check.

Not observed: Option+Shift+4 firing (ticket 291), the image's pixel size compared with the size label, and the permission surviving a rebuild. Full resolution rests on the scale tests and the sharp image.

## Quick Access

On 2026-12-27, a throwaway app compiled from Cropt's own window and disk code ran with Cropt's entitlements, ad-hoc signing and invented images, on a Mac with three displays. It captured nothing from the screen. Observed:

- One full-display capture on each display gave three stacked Thumbnails, all on the display of the newest capture. Each appeared 43 to 93 ms after its image was ready.
- The app in front stayed in front, and no Cropt window took the keyboard.
- Simulated clicks on **Copy** and **Close** worked on the first click. **Copy** gave all 1920x1080 pixels.
- A second click on **Close**, right after the next Thumbnail moved under the pointer, closed nothing.
- The file for dragging held all 1920x1080 pixels, in a folder only the user can open. **Close** deleted it.
- A file left by `kill -9` was still there when the app opened again, and gone once it had started.

Not observed there: a real drag into another app, because it needs a person.

The same day, a person was asked to check the finished app: a real capture, **Copy**, a drag to the Desktop and into an app, Thumbnails stacking while typing, and **Close**. They answered that it worked, without details for each check. The Thumbnails were in the bottom right corner then; they moved to the bottom left afterwards, at that person's request.

Not observed: whether macOS asked for Screen Recording again after the rebuild, and the pixel size of an image dragged by a person.

## Scrolling Capture

An image has at most 60,000 rows and 64 megapixels (67,108,864 pixels), whichever comes first. JPEG files cannot be taller than 65,535 pixels, and 64 megapixels take 256 MB of memory.

On 2026-12-27, an optimised throwaway program joined frames of a page of made-up text on a Retina scale, moving 20 to 120 pixels per frame, until the limit. macOS sends at most 60 frames a second, so a frame has 16.7 ms.

| Area in pixels | Image at the limit | Median per frame | Slowest frame | Memory added after the first frame |
| --- | --- | --- | --- | --- |
| 800 × 600 | 800 × 60,000 | 1.8 ms | 5.2 ms | 206 MB |
| 1600 × 1600 | 1600 × 41,943 | 7.8 ms | 16.2 ms | 263 MB |
| 3456 × 2100 | 3456 × 19,418 | 17.5 ms | 20.9 ms | 268 MB |

In all three, every row of the image was equal to the page. Making the PNG and the Thumbnail from an image at the limit took about 1.6 s. The slowest area is larger than a frame's time, so some frames are skipped there, and the rest still overlap.

Pairs of frames from other pages, such as tables, cards and pages with a fixed header, took 5 to 30 ms on average and at most 47 ms for an area of 1600 × 1600 pixels.

### What it cannot tell apart

The same program compared pairs of frames at random distances. Jumps in prose, tables with row numbers and cards with different text never gave a wrong movement. These did:

- Content that repeats exactly, after a jump of exactly that distance, looks as if nothing moved.
- Cards that are the same except for one number, after a jump of more than half the area between two frames. The image is then wrong and there is no warning. A person who scrolls normally sends many frames for that distance.

A smooth picture without edges, such as a photo of the sky, often gives a warning.

Not observed: frames from ScreenCaptureKit itself, because they need the permission and a person who scrolls.

## Frozen Screen, crosshair and magnifier

On 2026-12-27, a throwaway program compiled from Cropt's own selection and settings code drew them offscreen with invented images of 3456x2234 pixels at scale 2 and 1920x1080 pixels at scale 1. It captured nothing from the screen. Observed:

- The magnifier showed one square for each pixel, and its lines met at the corner where the area starts or ends.
- One pointer move took about 0.03 ms of work with the magnifier on, before drawing.
- The panels that both selections share opened on the three real displays, empty and clear. One had the keyboard, and all closed when something was chosen.
- The frozen images were gone from memory 0.2 seconds after the selection ended.

### The delay before the screen is frozen

Not measured yet: it needs the Screen Recording permission. The probe asks macOS for the same images as Cropt, and prints how long each step took and, when macOS says so, the moment each display's image shows.

```sh
scripts/probe.sh capture   # Asks for the permission. Grant it, then run it again.
scripts/probe.sh freeze
```

Cropt also writes the delay to the system log at each Frozen Screen, as a duration and the number of displays. It leaves out the time macOS takes to deliver the shortcut:

```sh
/usr/bin/log show --last 10m --predicate 'subsystem == "io.github.cristiano-pacheco.cropt"'
```

Not observed: Frozen Screen on real displays, a menu that stays in the capture, and the magnifier following a real display.
