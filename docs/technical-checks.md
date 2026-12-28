# Technical checks

These facts about macOS come from checks by hand, because no automated test can show them. The checks ran on 2026-12-27 with macOS 26.7.3, Apple Silicon and Swift 6.3.3, without Xcode.

## The probe

`CroptProbe` is signed with the same entitlements as Cropt. It prints sizes and counts, and never saves an image.

| Command | Checks | Result |
| --- | --- | --- |
| `scripts/probe.sh capture` | ScreenCaptureKit inside the sandbox | Passed |
| `scripts/probe.sh hotkey` | Global shortcuts inside the sandbox. Press ⌥⇧4 within 30 seconds. | They register. Nobody has pressed one yet. |
| `scripts/probe.sh freeze` | How long Frozen Screen takes to appear | Not measured yet |

The first `capture` asks for Screen Recording and reports `NOT OBSERVED`. Turn on **CroptProbe** in **System Settings > Privacy & Security > Screen & System Audio Recording** and run it again, without `--rebuild`: a rebuild with ad-hoc signing can lose the permission.

Cropt writes the delay of each Frozen Screen to the system log:

```sh
/usr/bin/log show --last 10m --predicate 'subsystem == "io.github.cristiano-pacheco.cropt"'
```

### The permission is on, but the app does not have it

This happened with the probe. Clearing its entry and granting the permission again fixed it:

```sh
tccutil reset ScreenCapture io.github.cristiano-pacheco.cropt.probe
scripts/probe.sh capture
```

The likely cause is an entry tied to an earlier ad-hoc build.

## Limits of a Scrolling Capture

An image has at most 60,000 rows and 64 megapixels. JPEG cannot be taller than 65,535 pixels, and 64 megapixels take 256 MB of memory.

macOS sends up to 60 frames a second, so a frame has 16.7 ms. Joining one took a median of 1.8 ms for 800 × 600 pixels, 7.8 ms for 1600 × 1600 and 17.5 ms for 3456 × 2100. At the largest size some frames are skipped, and the rest still overlap.

`FrameMatcher` gets these cases wrong:

- Content that repeats exactly, after a jump of that distance, looks as if nothing moved.
- Cards that differ only in a number, after a jump of more than half the area, give a wrong image without a warning. Normal scrolling sends many frames for that distance.
- A smooth picture without edges, such as the sky, often gives a warning.

## Not observed yet

- A global shortcut firing, and Frozen Screen on real displays.
- The Screen Recording permission surviving a rebuild that is signed with the development certificate.
- Real frames from ScreenCaptureKit in a Scrolling Capture, compared pixel by pixel.
