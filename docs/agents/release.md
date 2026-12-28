# Publish a new version

The owner asks for a new version, and you run these steps in order. The owner has two jobs that you hand over and wait for: approving runs on GitHub, and trying the app. The owner may not remember how releases work, so each time give the link, the exact clicks and what happens next.

A `v*` tag is permanent. GitHub lets nobody move or delete it, so every check comes before the tag. Create releases only by pushing a tag. The **Releases** page of GitHub would create the tag at once.

## 1. Choose the version

Compare `Support/Info.plist` with `gh release list`.

- The version in `Info.plist` has no release yet: use it as it is.
- It has one: look at `git log v<last>..main --oneline` and propose the next version. A new feature raises the second number, and a release with only fixes raises the third. Set `CFBundleShortVersionString`, and raise `CFBundleVersion` by one.

For a test version, keep the number in `Info.plist` and add the suffix only to the tag, as in `v1.2.3-beta.1`. The install command skips it unless the user names it.

Done when the owner agreed to the version.

## 2. Get main ready

1. Run `scripts/check.sh`, `scripts/e2e.sh` and `scripts/verify-sanitizers.sh`.
2. Commit, merge into `main` and push, with the owner's approval.
3. Wait for the workflows of that commit: `gh run list --commit <sha>`.

Done when all three scripts passed, `git status -sb` shows `main` equal to `origin/main`, and Audit passed on that commit.

## 3. Rehearse

A rehearsal builds and signs the DMG as a release does, and publishes nothing.

1. Start it: `gh workflow run release.yml --ref main`. Find it with `gh run list --workflow release.yml --limit 1`.
2. It stops at `waiting`. Send the owner the link of the run, with these clicks: **Review deployments**, tick **release**, **Approve and deploy**. Only the owner approves, because the approval is what protects the signing key.
3. Follow it with `gh run watch <id> --exit-status`. The `publish` job is skipped in a rehearsal.
4. Look for `ok: signed with the release certificate` in `gh run view <id> --log`.
5. Offer the owner the DMG to try, with the [list to try by hand](../releasing.md#try-by-hand-before-a-release): `gh run download <id> -n dmg -D <new folder>`. GitHub keeps it for one day.

Done when the run succeeded, the log has that line, and the owner tried the DMG or chose to skip that.

## 4. Tag

Ask the owner to confirm the version and the commit. The commit is the one you rehearsed.

```sh
git tag v<version> <commit>
git push origin v<version>
```

The run waits for the owner again, with the same clicks as in the rehearsal. Follow it to the end.

Done when both jobs, `build` and `publish`, succeeded.

## 5. Check what users get

In a new folder:

```sh
gh release download v<version> -R cristiano-pacheco/cropt
shasum -a 256 -c Cropt-<version>.dmg.sha256
gh attestation verify Cropt-<version>.dmg -R cristiano-pacheco/cropt \
  --signer-workflow cristiano-pacheco/cropt/.github/workflows/release.yml
```

Then ask the owner to quit Cropt, run the install command in `README.md` and take a capture. After an update, Cropt still has the Screen Recording permission. If macOS asks for it again, the certificate changed: tell the owner before anyone else updates.

Done when both checks passed and the owner's capture worked. Report the link of the release.

## When a run fails

Read `gh run view <id> --log-failed` first.

| What you see | What to do |
| --- | --- |
| A test fails that passes on the Mac | Run it again: `gh run rerun <id> --failed`. The owner approves again. "Close All closes every Editor at once" failed this way once, on a slow runner. If the same test fails twice, repair it |
| `a stable release needs the signing secrets` | Ask the owner to run `scripts/release-key.sh send` in Terminal and approve it in 1Password. Then rerun |
| `the secret does not hold the release certificate and its key` | The key and `Support/release-certificate.sha1` differ. Stop and read [signing.md](../signing.md). A new certificate costs every user the permission, so that is the owner's decision |
| The code has to change after the tag exists | That version is lost. Repair it, and start again at step 1 with the next version |

The signing key is only in 1Password and in the `release` environment of GitHub. The owner runs `scripts/release-key.sh`, so the key stays out of the agent's session.
