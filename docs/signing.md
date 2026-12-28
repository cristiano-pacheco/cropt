# Signing

Two certificates sign Cropt, and they never mix:

| Certificate | Signs | Bundle identifier | Its key is |
| --- | --- | --- | --- |
| `Cropt Development` | Builds on your Mac | `io.github.cristiano-pacheco.cropt.dev` | In your login keychain |
| `Cropt Signing` | Releases, only on GitHub | `io.github.cristiano-pacheco.cropt` | In 1Password and in a GitHub secret, never in a keychain of a Mac |

Programs that run as you may be able to use a key in your login keychain. With the release key they could sign an app that macOS takes for Cropt.

`scripts/bundle.sh` signs the app with the first of these:

1. The identity named in `CROPT_SIGNING_IDENTITY`. `-` forces ad-hoc signing.
2. An identity called `Cropt Development` in the keychain.
3. Ad-hoc signing, with a warning.

It never picks the release certificate by itself. Every build without that certificate, ad-hoc ones too, gets the development bundle identifier. So for macOS it is another app than a release, with its own Screen Recording permission, settings and login item. Quit one before you open the other, because both use the same global shortcuts.

Ad-hoc signing is enough to build and run. But macOS ties the Screen Recording permission to the signature, and an ad-hoc one changes with the code, so the permission has to be granted again after a rebuild. A certificate keeps the identity. If the permission is on but the app does not have it, see [the fix](technical-checks.md#the-permission-is-on-but-the-app-does-not-have-it).

## Create a development certificate

Only the owner of the Mac should do this. No script here creates or trusts certificates.

1. Open Keychain Access: `open "/System/Library/CoreServices/Applications/Keychain Access.app"`.
2. Choose **Keychain Access > Certificate Assistant > Create a Certificate**.
3. Name: `Cropt Development`. Identity Type: **Self Signed Root**. Certificate Type: **Code Signing**.
4. Select **Let me override defaults** and set a long validity, such as 3650 days. A replacement certificate is a new identity.
5. **Clear the email field**, which the assistant fills in, and put nothing personal in the others. Every signed app carries a copy that anyone can read.
6. Accept the other defaults and create it in the **login** keychain.
7. Check that `security find-identity -p codesigning` lists it. `CSSMERR_TP_NOT_TRUSTED` is expected and does not matter, so leave the trust settings alone.
8. Run `scripts/bundle.sh`. When macOS asks about the key, **Always Allow** saves a question on each build. **Allow** is safer, because then nothing signs without you.
9. Run `codesign --display --requirements - dist/Cropt.app`. It must name a certificate, not a `cdhash`.
10. Grant Screen Recording once more, because the identity changed.

This key needs no backup. If you lose it, create another and grant the permission again.

## Create the release certificate

Only the owner does this, once. `scripts/release-key.sh` makes the key on a disk that exists only in memory, and saves it in 1Password with a random password. It never shows either of them, and never puts the key in a keychain.

1. Install the 1Password CLI: `brew install 1password-cli`. In the 1Password app, turn on **Settings > Developer > Integrate with 1Password CLI**.
2. Create the key: `scripts/release-key.sh create`. Approve it when 1Password asks. The item is called `Cropt release key`.
3. Commit `Support/release-certificate.sha1`, which now has the public fingerprint.
4. Store the [signing secrets](releasing.md#signing-secrets).

The script refuses to replace a key that is already in 1Password.

## Keep the release key safe

- Never commit a certificate or its private key.
- Never import the release key into a keychain on a Mac, or sign with it there. `scripts/import-signing-identity.sh` refuses to run outside GitHub.
- 1Password has the only copy that anyone can read back. Keep its Emergency Kit on paper in a safe place, because without the account the key is lost.
- Without the key, the next release has a new identity and every user has to grant Screen Recording again.
- If someone else may have the key, stop using it, create a new certificate and tell the users. Nobody can revoke a self-signed certificate.
