# Checks and releases

| Workflow | Runs on | What it does |
| --- | --- | --- |
| [Check](../.github/workflows/check.yml) | By hand only, to save macOS minutes: `gh workflow run check.yml --ref <branch>` | `scripts/check.sh` and `scripts/e2e.sh`, the same commands you run on your Mac |
| [Release](../.github/workflows/release.yml) | A tag such as `v1.2.3` | Checks, builds and signs the DMG, then publishes it with its SHA-256 |
| [CodeQL](../.github/workflows/codeql.yml) | Pushes and pull requests to `main` | Security analysis. Skipped until the repository is public |

Actions are pinned by commit SHA, with the version in a comment. Each job gets only the permissions it needs.

## Build a DMG on your Mac

```sh
scripts/dmg.sh
```

It writes `dist/Cropt-<version>.dmg` and a `.sha256` file next to it. It mounts the DMG and stops unless the app inside is arm64 only, asks for macOS 26, and has the App Sandbox, the Hardened Runtime and no network entitlement. The release workflow runs the same script.

## Publish a release

1. Set `CFBundleShortVersionString` in `Support/Info.plist` and raise `CFBundleVersion` by one. For the first release, also remove the sentences in `README.md` and `SECURITY.md` that say there is none yet. Commit, merge into `main` and wait for the check to pass.
2. Rehearse: `gh workflow run release.yml --ref main`. It builds and signs the DMG and keeps it on the run's page for one day. It publishes nothing.
3. Tag the commit and push the tag:

   ```sh
   git tag v1.2.3
   git push origin v1.2.3
   ```

The tag must match the version in `Info.plist`. For a test release, add a suffix such as `v1.2.3-beta.1`. GitHub then marks it as a prerelease.

Releases must always use the same certificate, or users have to grant Screen Recording again. `scripts/import-signing-identity.sh` holds its public fingerprint and stops on any other certificate. The build log shows it in the line with `designated =>`.

## Try by hand before a release

`scripts/e2e.sh` replaces the screen, the clipboard, the folders and the keyboard of macOS, and it runs without the App Sandbox. So a person tries these with the finished DMG:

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
15. Take the permission away in System Settings and capture. Cropt says what to do.

## Signing secrets

The workflow reads two repository secrets. [signing.md](signing.md) shows how to create the certificate. Only the owner should do these steps:

1. In Keychain Access, open the **login** keychain and **My Certificates**. Select `Cropt Signing`, choose **File > Export Items**, and save it as a `.p12` outside this repository. Choose a long, new password.
2. Store both values. The second command asks for the password, so it does not stay in the shell history.

   ```sh
   base64 -i ~/path/to/CroptSigning.p12 | gh secret set CROPT_SIGNING_P12_BASE64 -R cristiano-pacheco/cropt
   gh secret set CROPT_SIGNING_P12_PASSWORD -R cristiano-pacheco/cropt
   ```

3. Move the `.p12` to an encrypted backup and delete the copy.

How the key is protected:

- One step receives the secrets, after the checks have passed. It puts the certificate in a throwaway keychain, deletes the `.p12` file at once, and gives the key only to `codesign`.
- GitHub hides secret values in logs, and the script never prints them.
- GitHub does not give secrets to pull requests from forks.
- Anyone who can push to this repository can change a workflow and read the secrets. Give write access with care.

| Secrets | Tag `v1.2.3` | Tag `v1.2.3-beta.1` | Rehearsal |
| --- | --- | --- | --- |
| Both | Signed with the certificate | Signed with the certificate | Signed with the certificate |
| None | Fails before building | Ad-hoc, and the release notes say so | Ad-hoc |
| Only one | Fails before building | Fails before building | Fails before building |

A stable release never falls back to ad-hoc signing, because every user would lose the Screen Recording permission.

## Cost while the repository is private

Checked on 2026-12-27. GitHub Free includes [$12 of Actions a month](https://docs.github.com/en/billing/concepts/product-billing/github-actions), and a macOS minute costs [$0.062](https://docs.github.com/en/billing/reference/actions-runner-pricing), with each job rounded up to a whole minute. That is about 190 macOS minutes a month. Public repositories pay nothing for these runners.

Pushes and pull requests do not start the check, because macOS minutes cost money while the repository is private. Run the scripts on your Mac, and start the check by hand once before a release. When the repository is public, turn `push` and `pull_request` on again in `check.yml`.

## When the repository becomes public

These depend on a public repository on the Free plan. Making it public is the owner's decision.

Before:

- [ ] Look for secrets and personal data in the whole git history. It becomes public too.
- [ ] Remove the sentence in `README.md` that says only people with access can clone the repository.

Works by itself afterwards. Confirm each one:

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
- [ ] Require actions to be pinned to a full commit SHA, in **Actions > General**. This one is available now too.

Add to the repository:

- [ ] `.github/dependabot.yml` with the `github-actions` ecosystem and a weekly schedule. Pinned actions get no security fixes by themselves. Dependabot proposes each new version as a pull request, with its SHA. This works in a private repository too, but the check has to be started by hand for each proposal until the repository is public.
