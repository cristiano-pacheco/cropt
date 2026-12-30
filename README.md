<div align="center">

<img src="docs/images/icon.png" alt="" width="128" height="128">

# Cropt

**Screenshots that explain themselves.**

Capture your screen, point at what matters and share it in seconds.<br>
A free, open source and native Mac app that never goes online.

[![Latest release](https://img.shields.io/github/v/release/cristiano-pacheco/cropt)](https://github.com/cristiano-pacheco/cropt/releases/latest)
[![Licence](https://img.shields.io/github/license/cristiano-pacheco/cropt)](LICENSE)

[Install](#install) · [Features](#features) · [Privacy](#privacy-and-security) · [Build from source](#build-from-source) · [Ideas and bugs](#ideas-and-bugs)

</div>

## Turn a screenshot into a message

Press ⌥⇧4 and select an area. Hide what is private, light up what matters, say it in two words and paste it.

![Cropt captures the numbers of an app, pixelates the revenue, darkens everything except the new users and the peak of the chart, and adds an arrow with the words "Launch day!"](docs/images/capture.gif)

## Tell the whole story in one image

Some things do not fit in one screenshot: a before and after, the steps of a guide, or an app from its first sketch to its launch. Put the images on the **Board**, link them with arrows, and share them as one.

![The Board joins a sketch, a prototype and the finished app into one image, with a title, arrows and numbers](docs/images/board.gif)

## Why Cropt

- **It stays on your Mac.** No account, no cloud and no tracking. macOS blocks its network access.
- **It is quick.** It waits in the menu bar. One shortcut captures, and one click copies the result.
- **It looks good without effort.** Marks have an outline and a shadow, so they stay visible on any image.
- **You can change your mind.** Open a capture again and every mark can still be moved, restyled or removed.
- **It is made for the Mac.** Swift and Apple frameworks only, with no third-party packages.

Install it with one command, on a Mac with Apple Silicon and macOS 26 or newer:

```sh
curl -fsSL https://raw.githubusercontent.com/cristiano-pacheco/cropt/main/scripts/install.sh | bash
```

Cropt is not notarized by Apple. [Read what that means](#install) before you run it.

## Features

### Capture

| Capture | Default shortcut | How it works |
| --- | --- | --- |
| Area | ⌥⇧4 | Drag a rectangle. Space moves it, and ⇧ keeps it square. |
| Window | ⌥⇧5 | Click a window. Cropt leaves out whatever covers it. |
| Scrolling | ⌥⇧6 | Choose an area and scroll down slowly. Cropt joins everything into one tall image. |

- Start the same captures from the menu bar icon, also with a self-timer of up to 60 seconds.
- Turn on a crosshair, a magnifier or a frozen screen in Settings to select with more precision.
- Change or remove any of the shortcuts.

### Annotate

Press the key to choose a tool in the editor.

| Tool | Key | What it is for |
| --- | --- | --- |
| Arrow | A | Point at something. Tapered, straight or double. |
| Line | L | Underline or connect. |
| Rectangle, Ellipse | R, E | Frame something. |
| Text | T | Write a note in one of five styles, including a code label. |
| Counter | N | Number the steps. Each click adds the next number. |
| Highlighter | H | Mark a passage. |
| Pencil | P | Draw freely. |
| Spotlight | S | Darken everything except one area. |
| Redaction | B | Pixelate or blur an area. |
| Filled Rectangle | F | Cover [passwords and other secrets](#hide-sensitive-data). |
| Crop | C | Crop freely, to a fixed ratio or to an exact size. |
| Select | V | Move, resize or restyle a mark. |

Marks have an outline and a shadow, so a red arrow stays visible on red. You can open a capture again and still change every mark.

### Put several images in one

Open the Board from the menu bar icon to tell a story that needs more than one image.

- **Add images.** Drag thumbnails onto it, or add all open captures at once from the ⋯ menu of a thumbnail. You can also choose image files, drop images from Finder or another app, or paste one with ⌘V.
- **Arrange them.** Choose Row, Column, Two Rows or Grid to keep them tidy, and drag an image to change the order: the others make room. Choose Free to put each one where you like: it snaps into line with the others, unless you hold ⌘. Drag a corner to resize an image.
- **Explain them.** Every tool of the editor works here too. An arrow can lead from one image to another, the numbers go on across all images, and a mark moves with its image. Write titles in the space around the images. Crop works on one image at a time.
- **Look closer.** Pinch, or use ⌘+ and ⌘−. ⌘9 shows everything again.
- **Share the result.** Copy it, save it or drag it into another app as one image, on a white, light grey, dark or transparent background.

Clear empties the Board, and one undo brings everything back. You can close the Board and go on later, until you quit Cropt.

### Share

- Each capture stays as a thumbnail in a corner of the screen. Copy it, save it, edit it, or drag it into another app.
- Pin a capture to keep it above all other windows.
- The thumbnail closes when you copy, save or drop it. One click brings it back with your edits, and the menu keeps the last five for an hour.
- Save as PNG or JPG with your own name pattern. Cropt never replaces an existing file.
- Choose what happens after each capture, such as copying it or opening the editor.
- Let Cropt scale shared images to 1x, convert them to sRGB or add a thin border.

Cropt keeps no history on disk. Before it quits, it asks about captures and a Board you have not kept.

## Hide sensitive data

**For passwords, use Filled Rectangle.** It shows nothing about what is beneath it.

Redaction pixelates or blurs, and the exported file does not contain the original pixels. It still shows the rough colour of what it hides, and it has [other limits](docs/redaction.md#what-it-does-not-protect-against).

Copies made before you edited the image do not change. If Cropt copies or saves after each capture, that first copy still shows everything.

## Privacy and security

- **No network access.** Cropt runs in the App Sandbox without the network entitlement, so macOS blocks its connections.
- **One permission.** Cropt asks only for Screen Recording.
- **No third-party packages.** It uses only Apple frameworks.
- **Copies stay on this Mac.** Cropt keeps images you copy out of Universal Clipboard, unless you change that in Settings. Text you copy while you write on an image follows macOS, which may offer it to your other devices.
- **The clipboard is yours.** Cropt reads it only when you paste.
- **The Board is only in memory.** It holds copies of your images, and never changes the files they came from. An edited capture arrives as the finished image, without what you hid. Quitting Cropt deletes the Board.
- **Temporary files are deleted.** Dragging or copying can put an image in Cropt's private folder for a while. Cropt deletes a dropped file after 10 minutes, and the others when you no longer need them or when you quit. After a crash, or if you quit within those 10 minutes, files stay until you open Cropt again. [The details](docs/exports.md#files-for-other-apps) cover every case.

To report a vulnerability, read [SECURITY.md](SECURITY.md).

## Install

You need a Mac with Apple Silicon and macOS 26 or newer. Intel Macs are not supported.

> [!IMPORTANT]
> Cropt is signed with the maintainer's own certificate and is **not notarized**, so Apple has not checked it for malware. Apple [warns about the risk](https://support.apple.com/en-us/102445) of such software. If you do not want to take it, read the code and [build Cropt yourself](#build-from-source).

### With one command

Paste this into Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/cristiano-pacheco/cropt/main/scripts/install.sh | bash
```

[The script](scripts/install.sh) downloads the latest release, checks its SHA-256 and its signing certificate, copies Cropt to the Applications folder and opens it. It never asks for your password. macOS shows no warning, because it does not mark files downloaded this way as coming from the internet.

### With the DMG

1. Download `Cropt-<version>.dmg` from the [latest release](https://github.com/cristiano-pacheco/cropt/releases/latest). You can [check the file](docs/installing.md#check-a-download) before you open it.
2. Open the DMG and drag Cropt to the Applications folder.
3. Open Cropt. macOS blocks it the first time. Close the message without moving Cropt to the Trash.
4. Open **System Settings > Privacy & Security**, scroll down to **Security** and click **Open Anyway**.

### Allow Screen Recording

macOS needs this permission for any app that captures the screen.

1. Start a capture with ⌥⇧4. Cropt offers to open System Settings.
2. Turn on Cropt in **Screen & System Audio Recording**. Cropt does not record sound. macOS uses one name for both.
3. Quit Cropt and open it again.

### Update or remove

Cropt does not update itself. To update, quit it and run the install command again, or download the new DMG.

To remove it, [follow these steps](docs/installing.md#remove-cropt), which also delete its temporary images.

## Build from source

You need the Command Line Tools with Swift 6.2 or newer. Xcode is optional.

```sh
xcode-select --install   # Only if you do not have the tools yet.
git clone https://github.com/cristiano-pacheco/cropt.git
cd cropt
scripts/bundle.sh
open dist/Cropt.app
```

Without a [signing certificate](docs/signing.md), macOS asks for Screen Recording again after you change the code and rebuild. macOS treats your build and a release as two apps, each with its own settings and permission.

## Ideas and bugs

Found a bug or have an idea? [Open an issue](https://github.com/cristiano-pacheco/cropt/issues). Issues are welcome, and they shape what comes next.

Cropt does not take pull requests, because one person maintains it. You are free to fork it, and [CONTRIBUTING.md](CONTRIBUTING.md) explains how the code works.

## Support Cropt

Cropt is free. If it is useful to you, you can buy me a coffee.

<a href="https://buymeacoffee.com/cpacheco"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me a Coffee" height="50"></a>

## Licence

[Apache License 2.0](LICENSE). Created by Cristiano Pacheco. If you redistribute Cropt, keep the credit in [NOTICE](NOTICE).
