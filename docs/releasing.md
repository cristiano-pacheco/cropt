# Checks and releases

| Workflow | Runs on | What it does |
| --- | --- | --- |
| [Check](../.github/workflows/check.yml) | By hand only: `gh workflow run check.yml --ref <branch>` | `scripts/check.sh` and `scripts/e2e.sh`, the same commands you run on your Mac |
| [Audit](../.github/workflows/audit.yml) | Pushes and pull requests to `main`, and every Monday | `scripts/audit.sh`: mistakes in scripts and workflows, known flaws in the pinned actions, and secrets in the git history |
| [Release](../.github/workflows/release.yml) | A tag such as `v1.2.3` | Checks, builds and signs the DMG, then publishes it with its SHA-256 |
| [CodeQL](../.github/workflows/codeql.yml) | Pushes and pull requests to `main` | Security analysis. Do not also turn on the default setup of CodeQL |

Pin actions by commit SHA, with the version in a comment, and give each job only the permissions it needs.

Dependabot proposes new versions of the actions once a week. It does not warn about a flaw in an action pinned by SHA, so the Audit workflow does. The tools that Audit downloads have a version and a SHA-256 in `audit.yml`. Update them by hand.

Run `scripts/verify-sanitizers.sh` on your Mac before each release, and after a change to code that uses `unsafe`, allocates memory or runs outside the main thread.

## Build a DMG on your Mac

```sh
scripts/dmg.sh
```

It writes `dist/Cropt-<version>.dmg` and a `.sha256` file, and verifies the app inside. The release workflow runs the same script.

A DMG built on your Mac holds a [development build](signing.md), which is another app for macOS. Never give it to users.

## Publish a release

[agents/release.md](agents/release.md) has the steps, for a person or an agent.

The tag must match the version in `Info.plist`, and its commit must be in `main`. For a test release, add a suffix such as `v1.2.3-beta.1`. GitHub then marks it as a prerelease.

Releases must always use the same certificate, or users have to grant Screen Recording again. `Support/release-certificate.sha1` holds its public fingerprint. The import stops on any other certificate, and `scripts/dmg.sh` checks the finished app against it. The build log shows it in the line with `designated =>`.

`scripts/install.sh` installs the latest release for users. It takes the script and the fingerprint from `main`, and the DMG from the release. It skips prereleases, unless the user names the version.

## Try by hand before a release

`scripts/e2e.sh` replaces the screen, clipboard, folders and keyboard of macOS, and runs without the App Sandbox. So a person tries these with the finished DMG, built and signed by GitHub:

1. On a user account that never had Cropt, install it from the DMG and start it. macOS opens it, and the icon appears in the menu bar.
2. Capture before giving permission. Cropt explains the Screen Recording permission, and after you give it, a Capture works.
3. Capture an area with ⌥⇧4 while another app is in front. The image has the size and the colours of the screen.
4. Capture a window with ⌥⇧5, with and without its shadow, and a long page with ⌥⇧6.
5. Save for the first time. Cropt asks for a folder, and the file is there. Quit, start Cropt again and save again. It does not ask.
6. Rename that folder and save. Cropt says what is wrong and offers another folder.
7. Drag a Thumbnail, an edited image and the Board into Finder, Mail, a chat app and a page in a browser.
8. Copy an image and paste it into the same apps.
9. With an Editor open and an arrow in it, click another app, then the wallpaper, minimise it, and use Show Desktop and Hide Others. Each time the Thumbnail shows the arrow, and a click on it brings the Editor back.
10. Capture over an app in full screen, and in another Space. Move the Editor by its top bar and make it full screen.
11. With a second display of another scale, capture on each and move an Editor from one to the other.
12. With the dark theme, look at every window, menu and question. The windows are light with dark text.
13. Turn on **Start at login**, log out with an unsaved Capture, and log in again. Cropt asks before it quits, and starts by itself.
14. Turn on VoiceOver, and capture, edit, save and undo a × without the pointer. VoiceOver reads the note that takes the place of the Thumbnail. Turn on **Keyboard navigation** in System Settings: Tab reaches every button of the Editor and of the Board.
15. With an iPhone or a second Mac nearby and Handoff on, turn on **Offer copies to your other Apple devices**, copy an image and paste it there. It arrives. Turn the setting off and copy another image. That one does not arrive.
16. On that new account, install with the command in `README.md`. Cropt opens without a warning. Run it again while Cropt is open: it asks you to quit first.
17. Take the permission away in System Settings and capture. Cropt says what to do.
18. Open the Board and add several photos and screenshots from different folders at once. All of them appear, and a copy of the Board pastes as one image. Drag images around with a trackpad in Grid and in Free: they follow the finger, the others make room without jumping, and in Grid you feel a tap each time. In Free, move and resize one near another: it snaps with a tap, and a pink line shows to what. With a trackpad, pinch, tap twice with two fingers, and pan. With a mouse, zoom with ⌘ and the wheel, and pan with the middle button. Everything follows without a delay, also with 20 screenshots of a whole Retina screen. Write a title above them: the letters appear as you type.
19. Drop several files from Finder on the Board, several photos from Photos, a picture from a page in Safari and one from Chrome. The Board turns blue under the pointer, and all of them appear. Do the same with ⌘C and ⌘V for one image of each app. A drop of a text file does nothing. Drag a Thumbnail and an edited image onto it too. The Thumbnail stays.

## Signing secrets

The workflow reads two secrets. [signing.md](signing.md) shows how to create the certificate. Only the owner stores them:

```sh
scripts/release-key.sh send
```

It copies them from 1Password to the environment and shows neither. It refuses while the repository is private, or when the environment has no reviewer or no limit on branches and tags.

Never store them as repository secrets, because any workflow on any branch can read those. The `release` environment gives them only to runs of `main` or of a `v*` tag that the maintainer approved. Before you approve, look at which tag and commit the run is for.

| Secrets | Tag `v1.2.3` | Tag `v1.2.3-beta.1` | Rehearsal of `main` |
| --- | --- | --- | --- |
| Both | Signed with the certificate | Signed with the certificate | Signed with the certificate |
| None | Fails before building | Ad-hoc, and the release notes say so | Ad-hoc |
| Only one | Fails before building | Fails before building | Fails before building |

A tag on a commit that is not in `main` always fails before building. A rehearsal of another branch does not start, because the environment refuses it.

A stable release never falls back to ad-hoc signing, because every user would lose the Screen Recording permission.

## Protections on GitHub

These are settings of the repository, so no file here shows them. `gh api repos/cristiano-pacheco/cropt/rulesets` lists the rules.

- Only the maintainer changes `main`. Nobody deletes it or force pushes to it.
- Only the maintainer creates `v*` tags. Nobody moves or deletes them.
- The `release` environment takes only `main` and `v*` tags, and the maintainer approves each run. Administrators cannot skip this.
- Private vulnerability reporting is on, because [SECURITY.md](../SECURITY.md) sends people to its form.

Still to do:

- [ ] Turn on secret scanning and its push protection, which blocks a push that contains a secret.
- [ ] Ask for approval before workflows run for any outside contributor, not only for new ones.
- [ ] Require actions to be pinned to a full commit SHA, in **Actions > General**.
- [ ] Turn on the `push` and `pull_request` triggers in `check.yml`, because macOS runners are free for a public repository. Then require the `check` job in the rules of `main`.
- [ ] Add a CodeQL job for the `actions` language, on Linux, which analyses the workflows.
