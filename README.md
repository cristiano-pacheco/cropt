# Cropt

Cropt is a screenshot app for macOS. You capture an area, a window or content that scrolls, and a small thumbnail stays in a corner of the screen until you close it or quit Cropt. From the thumbnail you copy, save, edit, pin or drag the image into another app.

It is native, open source and works offline. It takes still images only and does not record video.

**Cropt has no release yet.** Until the first one, [build it from the source](#build-from-source). The [install](#install) section describes how releases will work.

## Requirements

- A Mac with Apple Silicon. Intel Macs are not supported.
- macOS 26 or newer.

## Features

### Capture

| What | Default shortcut |
| --- | --- |
| Area: drag a rectangle. Space moves it, ⇧ keeps it square | ⌥⇧4 |
| Window: click a window to capture it without what covers it | ⌥⇧5 |
| Scrolling content: choose an area and scroll down slowly while Cropt joins the image | ⌥⇧6 |

- You can change or remove each shortcut. The menu bar icon starts the same captures.
- A self-timer of 1 to 60 seconds works for areas and windows. Start it from the menu, or give it shortcuts in Settings.
- A crosshair, a magnifier and a frozen screen can help you select an area. All three are off until you turn them on in Settings.
- A window capture can include the window's shadow or leave it out.

Scrolling captures only join content from top to bottom, and you do the scrolling. When Cropt cannot join a part, it tells you and keeps what it had.

### After a capture

- Thumbnails stack in the corner you choose, in one of three sizes. Click one to edit it, drag it into another app, or point at it to copy, save, pin or close it.
- After each capture, Cropt can show the thumbnail, copy, save, open the editor or pin the image. Only the thumbnail is on at first.
- Saving takes one click and never replaces an existing file. The first time, Cropt asks you to confirm the folder, starting at the Desktop.
- A pin keeps an image above other windows. You can move it, resize it and change its opacity, and copy, save or edit from it. A tall scrolling capture opens at a size you can read, and you scroll over the pin to see the rest.

When you copy, save or drop a capture into another app, its thumbnail and editor close. A note in their place brings them back with one click, and the menu keeps the last five for an hour, with your edits. You can turn the closing off in Settings.

Cropt keeps no history on disk. Before it quits, Cropt asks about captures and edits you have not saved, copied as an image or dragged out. Quitting closes pins, ends a scrolling capture and deletes files you copied, so these do not keep a capture.

### Edit

- Crop freely, to a fixed ratio or to an exact size in pixels.
- Add arrows, lines, rectangles, ellipses, text, numbered counters, pencil and highlighter strokes, and spotlights that darken everything else.
- Hide an area by pixelating or blurring it. Read [Hide sensitive data](#hide-sensitive-data) first.
- Click outside the editor and its thumbnail comes back with your changes. Click it to go on where you were. Closing the editor keeps your changes too, and you can still move or change every mark later.
- Move, change, duplicate and delete marks, or right-click one to put it in front of the others. Undo and redo work until you close the editor.
- The editor starts with the tool, colour and size you used last. You can fix the tool in Settings.

### Export

- Save as PNG or JPG, with your own file name pattern or a name you type after each capture.
- Copy as an image, a file or both.
- Scale to 1x, convert to sRGB, add a 1 px border, or add `@2x` to the names of Retina files.

## Hide sensitive data

**For passwords, cover the text with a filled rectangle.** It shows nothing about what is beneath it.

The redaction tool pixelates or blurs, and the exported file does not contain the original pixels. It still shows the rough colour of what it hides, and someone who collects many exports of the same content can learn more. [What a redaction protects, and what it does not](docs/redaction.md) has the measurements and the other limits.

Copies made before you edited the image do not change. If Cropt copies or saves after each capture, that first copy still shows everything.

## Privacy and security

- Cropt asks for one privacy permission, Screen Recording. macOS needs it for any app that captures the screen.
- Cropt has no network access. It runs in the macOS App Sandbox without the network entitlement, so macOS blocks connections. The link in the About tab opens in your browser.
- If you use Universal Clipboard, macOS may offer an image you copy to your other Apple devices nearby.
- It uses only Apple frameworks, with no third-party packages.
- Temporary copies stay in Cropt's private folder. Cropt deletes a file you dropped into another app after 10 minutes. It deletes the others when you close the thumbnail or editor, but keeps a copied file while you can still paste it. Quitting deletes them all, except files dropped in the last 10 minutes. Those go the next time Cropt starts.

To report a vulnerability, see [SECURITY.md](SECURITY.md).

## Install

This section applies from the first release on.

Releases are signed with the maintainer's own certificate and are **not notarized**. A test release may have no certificate, and its notes then say so. Apple has not checked Cropt for malware, and macOS blocks it the first time you open it. Apple [warns](https://support.apple.com/en-us/102445) that software that is not notarized might expose your Mac and personal information to malware. If you do not want to take that risk, read the code and [build it yourself](#build-from-source).

### 1. Download

Download `Cropt-<version>.dmg` and `Cropt-<version>.dmg.sha256` only from the [Releases page of this repository](https://github.com/cristiano-pacheco/cropt/releases). Do not use copies from other sites.

### 2. Check the file before you open it

Open Terminal in the folder with both files. In the commands below, replace `<version>` with the version you downloaded.

Check that the download is complete and unchanged:

```sh
shasum -a 256 -c Cropt-<version>.dmg.sha256
```

It must print `Cropt-<version>.dmg: OK`. This does not prove where the file came from, because someone who replaces the DMG can replace the `.sha256` file too.

Check that this repository's release workflow built the file. You need the [GitHub CLI](https://cli.github.com), signed in with `gh auth login`:

```sh
gh attestation verify Cropt-<version>.dmg -R cristiano-pacheco/cropt \
  --signer-workflow cristiano-pacheco/cropt/.github/workflows/release.yml
```

The command fails if GitHub has no matching attestation. Attestations depend on this repository being public. A release published while it is private has none, and cannot be checked this way.

If a check fails, do not open the file. An attestation says where the file was built, not that the app has no flaws.

### 3. Open Cropt for the first time

1. Open the DMG and drag Cropt to the Applications folder.
2. Open Cropt. macOS says that it cannot verify the app. Close the message without moving Cropt to the Trash.
3. Open **System Settings > Privacy & Security** and scroll down to **Security**.
4. Next to the message about Cropt, click **Open Anyway**. The button is there for about an hour after you tried to open the app.
5. Confirm that you want to open Cropt, and enter your login password if macOS asks.

This allows Cropt only. Your Mac keeps checking every other app. Apple describes the same steps in its [guide for macOS 26](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/26/mac/26).

### 4. Allow Screen Recording

1. Start a capture. Cropt explains the permission and offers to open System Settings.
2. Turn on Cropt in **Privacy & Security > Screen & System Audio Recording**. Cropt does not record sound. macOS uses one name for both.
3. Quit Cropt and open it again.

Cropt does not update itself. To update, download the new version and check it in the same way.

## Build from source

You need the Command Line Tools with Swift 6.2 or newer. Xcode is optional.

```sh
xcode-select --install   # Only if you do not have the tools yet.
git clone https://github.com/cristiano-pacheco/cropt.git
cd cropt
scripts/bundle.sh
open dist/Cropt.app
```

While the repository is private, only people with access can clone it.

Without a signing certificate, the script signs the app ad hoc. The app works, but macOS asks for Screen Recording again after you change the code and rebuild. [Signing](docs/signing.md) explains how a certificate of your own should avoid that.

[CONTRIBUTING.md](CONTRIBUTING.md) explains the code, the tests and the rules for changes.

## Licence

[Apache License 2.0](LICENSE). Created by Cristiano Pacheco. If you redistribute Cropt, keep the credit in [NOTICE](NOTICE).
