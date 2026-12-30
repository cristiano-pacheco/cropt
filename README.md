<div align="center">

<img src="docs/images/icon.png" alt="" width="128" height="128">

# Cropt

**Screenshots that explain themselves.**

Capture your screen, point at what matters and share it in seconds.<br>
A free, open source and native Mac app that never goes online and collects no data.

[![Latest release](https://img.shields.io/github/v/release/cristiano-pacheco/cropt)](https://github.com/cristiano-pacheco/cropt/releases/latest)
[![Licence](https://img.shields.io/github/license/cristiano-pacheco/cropt)](LICENSE)

[Features](#features) · [Privacy](#private-by-design) · [Install](#install) · [Build from source](#build-from-source) · [Ideas and bugs](#ideas-and-bugs) · [Support Cropt](#support-cropt)

</div>

## Turn a screenshot into a message

Press ⌥⇧4 and select an area. Hide what is private, light up what matters, say it in two words and paste it.

![Cropt captures the numbers of an app, pixelates the revenue, darkens everything except the new users and the peak of the chart, and adds an arrow with the words "Launch day!"](docs/images/capture.gif)

## Tell the whole story in one image

Some things do not fit in one screenshot: a before and after, the steps of a guide, or an app from its first sketch to its launch. Put the images on the **Board**, link them with arrows, and share them as one.

![The Board joins a sketch, a prototype and the finished app into one image, with a title, arrows and numbers](docs/images/board.gif)

## Why Cropt

- **It is quick.** It waits in the menu bar. One shortcut captures, and one click copies the result.
- **It looks good without effort.** Marks have an outline and a shadow, so a red arrow stays visible on red.
- **You can change your mind.** Open a capture again and every mark can still be moved, restyled or removed.

## Features

- **[Five ways to capture](#capture).** An area, a window, a long page that scrolls, and an area or a window with a self-timer.
- **[Eleven tools to explain it](#annotate).** Arrows, text, numbers, a spotlight and more, and you can still change every mark later.
- **[The Board](#the-board).** Several images, linked with arrows, shared as one.
- **[Quick ways to share](#share).** Copy, save, drag into another app, or pin above all windows.

### Capture

Start any of these from the menu bar icon or with a shortcut.

| Capture | Default shortcut | How it works |
| --- | --- | --- |
| Area | ⌥⇧4 | Drag a rectangle over any part of the screen. Space moves it, and ⇧ keeps it square. |
| Window | ⌥⇧5 | Click a window. Cropt captures only that window, even if something covers it. |
| Scrolling content | ⌥⇧6 | Choose an area and scroll down slowly. Cropt joins everything into one tall image. |
| Area with self-timer | None, you can add one | Choose the area, then open a menu or prepare the screen. Cropt captures when the time is up. |
| Window with self-timer | None, you can add one | Click the window, then get it ready. Cropt captures it when the time is up. |

- The self-timer waits 5 seconds. Set it from 1 to 60 seconds in Settings.
- Turn on a crosshair, a magnifier or a frozen screen in Settings to select with more precision.
- Add, change or remove shortcuts in Settings.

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

### The Board

The Board puts several images in one. Choose **Open Board** from the menu bar icon.

- **Add images.** Drag thumbnails onto it, or add all open captures at once with **Add All Captures to Board** in the menu bar. You can also choose image files, drop images from Finder or another app, or paste one with ⌘V. Cropt never changes the original files.
- **Arrange them.** Choose Row, Column, Two Rows or Grid to keep them tidy, and drag an image to change the order: the others make room. Choose Free to put each one where you like: it snaps into line with the others, unless you hold ⌘. Drag a corner to resize an image.
- **Explain them.** Every tool of the editor works here too. An arrow can lead from one image to another, the numbers go on across all images, and a mark moves with its image. Write titles in the space around the images. Crop works on one image at a time.
- **Look closer.** Pinch, or use ⌘+ and ⌘−. ⌘9 shows everything again.
- **Share the result.** Copy it, save it or drag it into another app as one image, on a white, light grey, dark or transparent background.

Clear empties the Board, and one undo brings everything back. You can close the Board and go on later, until you quit Cropt.

### Share

- Each capture stays as a thumbnail in a corner of the screen. Copy it, save it, edit it, or drag it into another app.
- The thumbnail closes after you copy, save or drop it. One click brings it back with your edits, and the menu keeps the last five for an hour.
- Pin a capture to keep it above all other windows.
- Save as PNG or JPG with your own name pattern. Cropt never replaces an existing file.
- Choose what happens after each capture, such as copying it or opening the editor.
- Let Cropt scale shared images to 1x, convert them to sRGB or add a thin border.

Before Cropt quits, it asks about captures and a Board you have not kept.

## Hide sensitive data

For passwords and other secrets, use Filled Rectangle. It covers them completely.

For everything else, Redaction pixelates or blurs, and the exported file does not contain the original pixels. The rough colours stay visible, and [this page](docs/redaction.md#what-it-does-not-protect-against) explains when to choose which.

If you set Cropt to copy or save after each capture, that first copy is from before your edits.

## Private by design

**Cropt collects no data about you or how you use it.** It has no analytics, no tracking, no ads and no account.

- **It cannot go online.** Cropt runs in Apple's App Sandbox without permission to use the network, so macOS blocks its connections.
- **Your captures stay yours.** Cropt never uploads them and keeps no history on disk. It deletes its [temporary files](docs/exports.md#files-for-other-apps) for you.
- **It asks for one permission.** Screen Recording, which macOS requires from any app that captures the screen.
- **It respects your clipboard.** Cropt reads it only when you paste. Images you copy stay on this Mac, unless you choose in Settings to share them with your other devices.
- **You can check all of this.** The code is open, written in Swift with only Apple frameworks and no third-party packages. GitHub builds each release from it, and you can [verify your download](docs/installing.md#check-a-download).

Found a security problem? [SECURITY.md](SECURITY.md) explains how to report it in private.

## Install

You need a Mac with Apple Silicon and macOS 26 or newer. Intel Macs are not supported.

Cropt is signed with its maintainer's own certificate and is not notarized by Apple. [What that means](docs/installing.md#why-cropt-is-not-notarized).

### With one command

Paste this into Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/cristiano-pacheco/cropt/main/scripts/install.sh | bash
```

[The script](scripts/install.sh) downloads the latest release, checks its SHA-256 and its signing certificate, copies Cropt to the Applications folder and opens it. It never asks for your password.

### With the DMG

1. Download `Cropt-<version>.dmg` from the [latest release](https://github.com/cristiano-pacheco/cropt/releases/latest). You can [check the file](docs/installing.md#check-a-download) before you open it.
2. Open the DMG and drag Cropt to the Applications folder.
3. Open Cropt. The first time, macOS does not open it until you approve it. Close the message and keep the app.
4. Open **System Settings > Privacy & Security**, scroll down to **Security** and click **Open Anyway**.

### Allow Screen Recording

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

Cropt is free, with no ads and no paid version. I build and maintain it on my own.

If it saves you time or helps you explain something, consider buying me a coffee. It is a kind way to say thanks, and it helps me keep working on Cropt.

<a href="https://buymeacoffee.com/cpacheco"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me a Coffee" height="50"></a>

You can also help for free: give the repository a star, or show Cropt to someone who takes a lot of screenshots.

## Licence

[Apache License 2.0](LICENSE). Created by Cristiano Pacheco. If you redistribute Cropt, keep the credit in [NOTICE](NOTICE).
