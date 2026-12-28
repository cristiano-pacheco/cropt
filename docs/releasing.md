# Checks and releases

| Workflow | Runs on | What it does |
| --- | --- | --- |
| [Check](../.github/workflows/check.yml) | By hand only, to save macOS minutes: `gh workflow run check.yml --ref <branch>` | `scripts/check.sh` and `scripts/e2e.sh`, the same commands you run on your Mac |
| [Audit](../.github/workflows/audit.yml) | Pushes and pull requests to `main`, and every Monday | `scripts/audit.sh`: mistakes in scripts and workflows, known flaws in the pinned actions, and secrets in the git history |
| [Release](../.github/workflows/release.yml) | A tag such as `v1.2.3` | Checks, builds and signs the DMG, then publishes it with its SHA-256 |
| [CodeQL](../.github/workflows/codeql.yml) | Pushes and pull requests to `main` | Security analysis. Skipped until the repository is public |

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

1. Set `CFBundleShortVersionString` in `Support/Info.plist` and raise `CFBundleVersion` by one. For the first release, also remove the sentences in `README.md` and `SECURITY.md` that say there is none yet. Commit, merge into `main` and wait for the check to pass.
2. Rehearse: `gh workflow run release.yml --ref main`. It builds and signs the DMG and keeps it on the run's page for one day. It publishes nothing.
3. Tag the commit and push the tag:

   ```sh
   git tag v1.2.3
   git push origin v1.2.3
   ```

The tag must match the version in `Info.plist`, and its commit must be in `main`. For a test release, add a suffix such as `v1.2.3-beta.1`. GitHub then marks it as a prerelease.

Releases must always use the same certificate, or users have to grant Screen Recording again. `Support/release-certificate.sha1` holds its public fingerprint. The import stops on any other certificate, and `scripts/dmg.sh` checks the finished app against it. The build log shows it in the line with `designated =>`.

`scripts/install.sh` installs the latest release for users, and needs the repository to be public. It takes the script and the fingerprint from `main`, and the DMG from the release. It skips prereleases, unless the user names the version.

## Try by hand before a release

`scripts/e2e.sh` replaces the screen, clipboard, folders and keyboard of macOS, and runs without the App Sandbox. So a person tries these with the finished DMG, built and signed by GitHub:

1. On a user account that never had Cropt, install it from the DMG and start it. macOS opens it, and the icon appears in the menu bar.
2. Capture before giving permission. Cropt explains the Screen Recording permission, and after you give it, a Capture works.
3. Capture an area with ⌥⇧4 while another app is in front. The image has the size and the colours of the screen.
4. Capture a window with ⌥⇧5, with and without its shadow, and a long page with ⌥⇧6.
5. Save for the first time. Cropt asks for a folder, and the file is there. Quit, start Cropt again and save again. It does not ask.
6. Rename that folder and save. Cropt says what is wrong and offers another folder.
7. Drag a Thumbnail and an edited image into Finder, Mail, a chat app and a page in a browser.
8. Copy an image and paste it into the same apps.
9. With an Editor open and an arrow in it, click another app, then the wallpaper, minimise it, and use Show Desktop and Hide Others. Each time the Thumbnail shows the arrow, and a click on it brings the Editor back.
10. Capture over an app in full screen, and in another Space. Move the Editor by its top bar and make it full screen.
11. With a second display of another scale, capture on each and move an Editor from one to the other.
12. With the dark theme, look at every window, menu and question. The windows are light with dark text.
13. Turn on **Start at login**, log out with an unsaved Capture, and log in again. Cropt asks before it quits, and starts by itself.
14. Turn on VoiceOver, and capture, edit, save and undo a × without the pointer. VoiceOver reads the note that takes the place of the Thumbnail. Turn on **Keyboard navigation** in System Settings: Tab reaches every button of the Editor.
15. With an iPhone or a second Mac nearby and Handoff on, turn on **Offer copies to your other Apple devices**, copy an image and paste it there. It arrives. Turn the setting off and copy another image. That one does not arrive.
16. On that new account, install with the command in `README.md`. Cropt opens without a warning. Run it again while Cropt is open: it asks you to quit first.
17. Take the permission away in System Settings and capture. Cropt says what to do.

## Signing secrets

The workflow reads two repository secrets. [signing.md](signing.md) shows how to create the certificate. Only the owner should do these steps:

1. Open the encrypted image that holds the release key: `hdiutil attach -nobrowse <path to CroptReleaseKey.dmg>`.
2. Store both values. The second command asks for the password of the `.p12`, so it does not stay in the shell history.

   ```sh
   base64 -i "/Volumes/Cropt Release Key/CroptSigning.p12" | gh secret set CROPT_SIGNING_P12_BASE64 -R cristiano-pacheco/cropt
   gh secret set CROPT_SIGNING_P12_PASSWORD -R cristiano-pacheco/cropt
   ```

3. Close the image: `hdiutil detach "/Volumes/Cropt Release Key"`. Never copy the `.p12` out of it.

Anyone who can push to this repository can change a workflow and read repository secrets. The checks in the workflow stop mistakes, not a person who edits the workflow.

| Secrets | Tag `v1.2.3` | Tag `v1.2.3-beta.1` | Rehearsal of `main` | Rehearsal of another branch |
| --- | --- | --- | --- | --- |
| Both | Signed with the certificate | Signed with the certificate | Signed with the certificate | Ad-hoc |
| None | Fails before building | Ad-hoc, and the release notes say so | Ad-hoc | Ad-hoc |
| Only one | Fails before building | Fails before building | Fails before building | Fails before building |

A tag on a commit that is not in `main` always fails before building.

A stable release never falls back to ad-hoc signing, because every user would lose the Screen Recording permission.

## Cost while the repository is private

macOS minutes cost money while the repository is private, so pushes and pull requests do not start the check. Run the scripts on your Mac, and start the check by hand once before a release. Runners are free for a public repository, so then turn `push` and `pull_request` on again in `check.yml`.

## When the repository becomes public

Making it public is the owner's decision.

Before:

- [ ] Look for secrets and personal data in the whole git history, because it becomes public too.

GitHub starts these by itself afterwards. Confirm each one:

- [ ] Artifact attestation. The next release is attested. Check it with `gh attestation verify Cropt-1.2.3.dmg -R cristiano-pacheco/cropt --signer-workflow cristiano-pacheco/cropt/.github/workflows/release.yml`.
- [ ] CodeQL. Start it with `gh workflow run codeql.yml` and look at **Security and quality**. Do not also turn on CodeQL's default setup.
- [ ] Secret scanning. GitHub turns it on for public repositories.

Turn on in **Settings**:

- [ ] Secret scanning push protection, which blocks a push that contains a secret.
- [ ] Private vulnerability reporting, in **Security and quality > Advanced Security**. [SECURITY.md](../SECURITY.md) sends people to its form, so turn it on right after the repository becomes public. Then check that the **Report a vulnerability** button shows, and that GitHub notifies you about new reports.
- [ ] Approval before workflows run for pull requests from outside contributors.
- [ ] A ruleset for `main` that blocks force pushes and requires the `check` job.
- [ ] A ruleset for `v*` tags that stops anyone from moving or deleting them, and lets only the maintainer create them. A `v*` tag on any commit starts a signed release, so do this before the first public one.
- [ ] An environment called `release`, limited to `v*` tags. Move the two signing secrets there and add `environment: release` to the `build` job. Rehearsals from a branch will then need a tag, or their own rule.
- [ ] Require actions to be pinned to a full commit SHA, in **Actions > General**.

Add to the repository:

- [ ] The `push` and `pull_request` triggers in `check.yml`, because macOS runners are then free.
- [ ] A CodeQL job for the `actions` language, on Linux, which analyses the workflows.
