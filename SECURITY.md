# Security policy

## Supported versions

Only the latest release gets security fixes, and each fix is a new release. Cropt does not update itself, so watch this repository's releases to hear about one.

There is no release yet. Until the first one, fixes go to the `main` branch.

## Report a vulnerability

Do not describe the vulnerability in a public issue, pull request or discussion.

1. Open the **Security and quality** tab of [this repository](https://github.com/cristiano-pacheco/cropt).
2. Click **Report a vulnerability** and fill in the form. Only you and the maintainer can read it.

GitHub offers this form only in public repositories, after the maintainer turns it on. If you do not see the button, open an issue that asks for a private way to report. Do not say anything about the vulnerability in it.

Please include:

- the version from **Settings > About**, or the commit you built;
- your macOS version;
- the steps that show the problem, and what an attacker gains from it.

Use invented data in your examples. Do not send captures that show real passwords or personal information.

One person maintains Cropt, so there is no guaranteed response time. Please keep the details private until a fix is out.

## What counts

Examples of what to report:

- An exported file contains pixels that were cropped or hidden, or personal data such as a user name or window title.
- A redaction can be reversed more easily than [docs/redaction.md](docs/redaction.md) says.
- Cropt connects to the network, or gets access it does not declare.
- Cropt writes outside its private folder and the folder the user chose, or leaves temporary images behind after it quits and starts again.
- A release does not match the code it claims to come from.

These are known limits, not vulnerabilities:

- Cropt is self-signed and not notarized, so macOS blocks it the first time. The [README](README.md#install) explains how to check a download.
- Pixelating and blurring have the limits listed in [docs/redaction.md](docs/redaction.md#what-it-does-not-protect-against). For passwords, use a filled rectangle.
- A file dropped less than 10 minutes before Cropt quits, and any temporary file after a crash, stays in Cropt's private folder [until the next start](docs/exports.md#files-for-other-apps).
- Other apps can read what you copy to the clipboard.
