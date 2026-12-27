# Signing

`scripts/bundle.sh` signs the app. It picks the identity in this order:

1. The name in `CROPT_SIGNING_IDENTITY`. Use `-` to force ad-hoc signing.
2. An identity called `Cropt Signing`, if the keychain has one.
3. Ad-hoc signing, with a warning.

Ad-hoc signing is enough to build and run the app. Its drawback is the Screen Recording permission: macOS ties it to the signature, and an ad-hoc signature changes whenever the code does. After a rebuild, macOS treats Cropt as a new app and the permission has to be granted again. A certificate keeps the identity the same between builds.

If the permission is on in System Settings but the app still does not have it, see [the fix that worked for the probe](technical-checks.md#the-permission-is-on-but-the-probe-says-not-granted).

## Create a stable identity

Only the owner of the Mac should do this. No script in this repository creates or trusts certificates.

1. Open Keychain Access: `open "/System/Library/CoreServices/Applications/Keychain Access.app"`.
2. In the menu bar, choose **Keychain Access > Certificate Assistant > Create a Certificate**.
3. Name: `Cropt Signing`. Identity Type: **Self Signed Root**. Certificate Type: **Code Signing**.
4. Select **Let me override defaults** and set a long validity, such as 3650 days. The default is one year, and a replacement certificate is a new identity.
5. **Leave the email field empty.** The assistant fills it in for you, so clear it. Every signed app carries a copy of the certificate, and anyone who downloads Cropt can read its fields. Put nothing personal in the others either.
6. Accept the other defaults and create it in the **login** keychain.
7. Check that `security find-identity -p codesigning` lists `Cropt Signing`. It says `CSSMERR_TP_NOT_TRUSTED`. Signing works anyway, so do not change the trust settings.
8. Run `scripts/bundle.sh`. When macOS asks whether `codesign` may use the key, choose **Always Allow**, or **Allow** to be asked again on every build.

To confirm it worked, run `codesign --display --requirements - dist/Cropt.app`. The output must name a certificate, not a `cdhash`, and must stay the same after a code change and a rebuild.

Then grant Screen Recording once more, because the identity changed from ad-hoc to the certificate.

On 2026-12-27 these steps worked on the maintainer's Mac, with the certificate left untrusted. The signature named the certificate and had no `cdhash`. Nobody has yet confirmed that the permission survives a rebuild.

GitHub signs releases with the same certificate. See [Signing secrets](releasing.md#signing-secrets).

## Keep the key safe

- Never commit the certificate or its private key. `.gitignore` blocks the usual file types.
- Keep an encrypted backup. Without the key, the next release has a new identity and every user has to grant Screen Recording again.
- A self-signed certificate does not replace notarization. macOS still warns on first launch.
