# Signing

Two certificates sign Cropt, and they never mix:

| Certificate | Signs | Bundle identifier | Its key is |
| --- | --- | --- | --- |
| `Cropt Development` | Builds on your Mac | `io.github.cristiano-pacheco.cropt.dev` | In your login keychain |
| `Cropt Signing` | Releases, only on GitHub | `io.github.cristiano-pacheco.cropt` | In a GitHub secret and an encrypted offline backup, never in a keychain of a Mac |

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

Only the owner does this, once. The key is made inside an encrypted disk image, so it never enters a keychain or an unencrypted disk. Use `/usr/bin/openssl`: macOS may not be able to import the `.p12` files of newer versions.

1. Create and open the image. Choose a long, new password and keep it in a password manager. If macOS offers to remember it in your keychain, **do not accept**.

   ```sh
   mkdir -m 700 ~/cropt-release-key && cd ~/cropt-release-key
   hdiutil create -size 20m -encryption AES-256 -fs APFS -volname "Cropt Release Key" CroptReleaseKey.dmg
   hdiutil attach -nobrowse CroptReleaseKey.dmg
   cd "/Volumes/Cropt Release Key" && umask 077
   ```

2. Create the certificate. The last command asks for another long, new password, for the `.p12`.

   ```sh
   /usr/bin/openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 3650 \
     -subj "/CN=Cropt Signing" \
     -addext "basicConstraints=critical,CA:false" \
     -addext "keyUsage=critical,digitalSignature" \
     -addext "extendedKeyUsage=critical,codeSigning" \
     -keyout key.pem -out certificate.pem
   /usr/bin/openssl pkcs12 -export -inkey key.pem -in certificate.pem \
     -name "Cropt Signing" -out CroptSigning.p12
   ```

3. Check that the `.p12` holds the certificate and its key. Both lines must be the same:

   ```sh
   /usr/bin/openssl pkcs12 -in CroptSigning.p12 -nokeys | /usr/bin/openssl x509 -noout -pubkey | shasum
   /usr/bin/openssl pkcs12 -in CroptSigning.p12 -nocerts -nodes | /usr/bin/openssl pkey -pubout | shasum
   ```

4. Print the public fingerprint, and put it in `Support/release-certificate.sha1`:

   ```sh
   /usr/bin/openssl x509 -in certificate.pem -noout -fingerprint -sha1 | cut -d= -f2 | tr -d :
   ```

5. Delete the loose key and close the image: `rm key.pem && cd ~ && hdiutil detach "/Volumes/Cropt Release Key"`.
6. Copy `CroptReleaseKey.dmg` to two disks that you keep offline, in different places. Open each copy from its disk, repeat the check of step 3 there, and close it.
7. Store the [signing secrets](releasing.md#signing-secrets). Then delete `~/cropt-release-key`.

## Keep the release key safe

- Never commit a certificate or its private key.
- Never import the release key into a keychain on a Mac, or sign with it there. `scripts/import-signing-identity.sh` refuses to run outside GitHub.
- Keep both passwords in a password manager, with a copy on paper in another place. Without them the backups are useless.
- Without the key, the next release has a new identity and every user has to grant Screen Recording again.
- If someone else may have the key, stop using it, create a new certificate and tell the users. Nobody can revoke a self-signed certificate.
