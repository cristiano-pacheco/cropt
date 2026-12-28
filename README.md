# Cropt

Take a screenshot on your Mac, annotate it, and share it. Cropt captures an area, a window or a page that scrolls. You add arrows, text, numbers and highlights to show other people what you mean.

It is native, open source and works offline.

![Cropt captures an area, adds a box, an arrow and a label, and copies the image](docs/images/demo.gif)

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

The menu bar icon starts the same captures, also with a self-timer. In Settings you can change the shortcuts and turn on a crosshair, a magnifier or a frozen screen.

### Annotate

- Draw arrows, lines, rectangles, ellipses and pencil strokes.
- Write text, and number the steps with counters.
- Highlight a passage, or darken everything except one area with a spotlight.
- Pixelate, blur or cover private data. Read [Hide sensitive data](#hide-sensitive-data) first.
- Crop freely, to a fixed ratio or to an exact size.

You can still move and change every mark after you close the editor.

### Share

- Each capture stays as a thumbnail in a corner of the screen. Copy it, save it, pin it above other windows, or drag it into another app.
- When you copy, save or drop it, the thumbnail closes. One click brings it back with your edits, and the menu keeps the last five for an hour.
- Save as PNG or JPG with your own name pattern. Cropt never replaces an existing file.
- In Settings, choose what happens after each capture, and whether Cropt scales or converts the images you share.

Cropt keeps no history on disk. Before it quits, it asks about captures you have not kept.

## Hide sensitive data

**For passwords, cover the text with a filled rectangle.** It shows nothing about what is beneath it.

The redaction tool pixelates or blurs, and the exported file does not contain the original pixels. It still shows the rough colour of what it hides. [Its other limits](docs/redaction.md) are listed separately.

Copies made before you edited the image do not change. If Cropt copies or saves after each capture, that first copy still shows everything.

## Privacy and security

- Cropt asks for one permission, Screen Recording, which macOS needs for any app that captures the screen.
- It has no network access. It runs in the App Sandbox without the network entitlement, so macOS blocks connections.
- It uses only Apple frameworks, with no third-party packages.
- Cropt keeps temporary copies in its private folder, and asks macOS to leave them out of Time Machine backups. It deletes a file 10 minutes after you drop it into another app, and [the others](docs/exports.md#files-for-other-apps) when you no longer need them or when you quit.
- If you quit less than 10 minutes after a drop, or Cropt crashes, temporary copies stay on your Mac until you open Cropt again. Before you remove Cropt, open it and quit it once to delete them.
- An image you copy stays on this Mac. In Settings you can let macOS offer it to your other Apple devices nearby, with Universal Clipboard. Text you copy while you write on an image follows macOS, which may offer it to them.

To report a vulnerability, see [SECURITY.md](SECURITY.md).

## Install

This section applies from the first release on.

Releases are signed with the maintainer's own certificate and are **not notarized**. Apple has not checked Cropt for malware, and [warns](https://support.apple.com/en-us/102445) that such software can put your Mac and your data at risk. If you do not want to take that risk, read the code and [build it yourself](#build-from-source).

### With one command

Paste this into Terminal. The same command updates Cropt later.

```sh
curl -fsSL https://raw.githubusercontent.com/cristiano-pacheco/cropt/main/scripts/install.sh | bash
```

[The script](scripts/install.sh) downloads the latest release from this repository. It checks the SHA-256 and that the app has the certificate of Cropt's releases, copies Cropt to the Applications folder and opens it. It never asks for your password.

macOS does not mark what this command downloads as coming from the internet, so it does not block Cropt or warn you the first time. You trust this repository instead. To check the file yourself first, install it by hand.

Then [allow Screen Recording](#allow-screen-recording).

### By hand

#### 1. Download

Download `Cropt-<version>.dmg` and `Cropt-<version>.dmg.sha256` only from the [Releases page of this repository](https://github.com/cristiano-pacheco/cropt/releases). Do not use copies from other sites.

#### 2. Check the file before you open it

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

#### 3. Open Cropt for the first time

1. Open the DMG and drag Cropt to the Applications folder.
2. Open Cropt. macOS blocks it the first time and says that it cannot verify the app. Close the message without moving Cropt to the Trash.
3. Open **System Settings > Privacy & Security** and scroll down to **Security**.
4. Next to the message about Cropt, click **Open Anyway**. The button is there for about an hour after you tried to open the app.
5. Confirm that you want to open Cropt, and enter your login password if macOS asks.

This allows Cropt only. Your Mac keeps checking every other app. Apple describes the same steps in its [guide for macOS 26](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/26/mac/26).

### Allow Screen Recording

1. Start a capture. Cropt explains the permission and offers to open System Settings.
2. Turn on Cropt in **Privacy & Security > Screen & System Audio Recording**. Cropt does not record sound. macOS uses one name for both.
3. Quit Cropt and open it again.

Cropt does not update itself. To update, quit it and run the command again, or download the new version and check it in the same way.

## Build from source

You need the Command Line Tools with Swift 6.2 or newer. Xcode is optional.

```sh
xcode-select --install   # Only if you do not have the tools yet.
git clone https://github.com/cristiano-pacheco/cropt.git
cd cropt
scripts/bundle.sh
open dist/Cropt.app
```

Without a [signing certificate](docs/signing.md), macOS asks for Screen Recording again after you change the code and rebuild.

macOS treats your build and a release as two apps. Each has its own settings and its own Screen Recording permission.

To change the code, read [CONTRIBUTING.md](CONTRIBUTING.md). It has the commands and the rules for changes.

## Licence

[Apache License 2.0](LICENSE). Created by Cristiano Pacheco. If you redistribute Cropt, keep the credit in [NOTICE](NOTICE).
