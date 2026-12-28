# Signing

`scripts/bundle.sh` signs the app with the first of these:

1. The identity named in `CROPT_SIGNING_IDENTITY`. `-` forces ad-hoc signing.
2. An identity called `Cropt Signing` in the keychain.
3. Ad-hoc signing, with a warning.

Ad-hoc signing is enough to build and run. But macOS ties the Screen Recording permission to the signature, and an ad-hoc one changes with the code, so the permission has to be granted again after a rebuild. A certificate keeps the identity. If the permission is on but the app does not have it, see [the fix](technical-checks.md#the-permission-is-on-but-the-app-does-not-have-it).

## Create a stable identity

Only the owner of the Mac should do this. No script here creates or trusts certificates.

1. Open Keychain Access: `open "/System/Library/CoreServices/Applications/Keychain Access.app"`.
2. Choose **Keychain Access > Certificate Assistant > Create a Certificate**.
3. Name: `Cropt Signing`. Identity Type: **Self Signed Root**. Certificate Type: **Code Signing**.
4. Select **Let me override defaults** and set a long validity, such as 3650 days. A replacement certificate is a new identity.
5. **Clear the email field**, which the assistant fills in, and put nothing personal in the others. Every signed app carries a copy that anyone can read.
6. Accept the other defaults and create it in the **login** keychain.
7. Check that `security find-identity -p codesigning` lists it. `CSSMERR_TP_NOT_TRUSTED` is expected and does not matter, so leave the trust settings alone.
8. Run `scripts/bundle.sh`, and choose **Always Allow** when macOS asks about the key.
9. Run `codesign --display --requirements - dist/Cropt.app`. It must name a certificate, not a `cdhash`.
10. Grant Screen Recording once more, because the identity changed.

GitHub signs releases with the same certificate. See [Signing secrets](releasing.md#signing-secrets).

## Keep the key safe

- Never commit the certificate or its private key.
- Keep an encrypted backup. Without the key, the next release has a new identity and every user has to grant Screen Recording again.
