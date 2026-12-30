# Check a download, and remove Cropt

The [README](../README.md#install) explains how to install Cropt. This page has the steps that not everyone needs.

## Check a download

The install command checks the SHA-256 and the certificate for you. For a DMG you download yourself, do this before you open it.

Download `Cropt-<version>.dmg` and `Cropt-<version>.dmg.sha256` only from the [Releases page of this repository](https://github.com/cristiano-pacheco/cropt/releases). Open Terminal in the folder with both files, and replace `<version>` in the commands with the version you downloaded.

If a check fails, do not open the file.

### The download is complete and unchanged

```sh
shasum -a 256 -c Cropt-<version>.dmg.sha256
```

It must print `Cropt-<version>.dmg: OK`. This does not prove where the file came from, because someone who replaces the DMG can replace the `.sha256` file too.

### This repository's release workflow built the file

You need the [GitHub CLI](https://cli.github.com), signed in with `gh auth login`:

```sh
gh attestation verify Cropt-<version>.dmg -R cristiano-pacheco/cropt \
  --signer-workflow cristiano-pacheco/cropt/.github/workflows/release.yml
```

The command fails if GitHub has no matching attestation. An attestation says where the file was built, not that the app has no flaws.

## Why Cropt is not notarized

Notarization is an automatic malware check by Apple. Cropt has not been through it, and is signed with the maintainer's own certificate instead. Apple [describes the risk](https://support.apple.com/en-us/102445) of opening software it has not checked.

The install command leads to no warning from macOS, because macOS does not mark files downloaded that way as coming from the internet.

You do not have to rely on trust: read the code, [check your download](#check-a-download) or [build Cropt yourself](../README.md#build-from-source).

## Open Cropt for the first time

macOS blocks an app from a DMG that is not notarized. The **Open Anyway** button in **System Settings > Privacy & Security** is there for about an hour after you tried to open Cropt. If it is gone, open Cropt again. macOS may ask for your login password.

This allows Cropt only. Your Mac keeps checking every other app. Apple describes the same steps in its [guide for macOS 26](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/26/mac/26).

## Remove Cropt

1. Open Cropt and quit it once. This deletes temporary images that a crash or an early quit left behind. If you dropped an image into another app in the last 10 minutes, wait until they have passed.
2. Move Cropt from the Applications folder to the Trash.
