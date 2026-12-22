# Releasing Aurora

This guide is for publishing a new version of Aurora as an Android APK on GitHub. The app checks
GitHub for new releases and installs them, so every release must be signed with the same key.

## The one thing you must not lose: the signing key

Aurora's release APKs are signed with one permanent key, the **upload key**, stored in a file
called `upload.jks`. Android only installs an update over an app that has the same signature.

- If you lose the key, you can never publish an update that installs over the existing app.
  Users would have to uninstall Aurora and lose their data.
- Keep **at least two backups** of `upload.jks` and its passwords, somewhere other than this
  computer and this repository: for example a password manager's file attachment and an encrypted
  USB stick kept in a drawer.
- Never commit the key. The repository ignores `*.jks` and `*.keystore`, and `android/key.properties`,
  but check with `git status` before every commit anyway.
- Never paste the key or its passwords into chat, issues, logs or screenshots.

If you do not have a key yet, create one once, on your own computer, outside the repository:

```
keytool -genkeypair -v -keystore C:\Users\you\aurora-keys\upload.jks -alias aurora -keyalg RSA -keysize 4096 -validity 10000
```

Keytool asks for passwords. Choose long ones and store them in your password manager.

## One-time setup on GitHub

In the repository, open **Settings → Secrets and variables → Actions**.

Add these **secrets** (the "Secrets" tab):

| Name | What to put in it |
|---|---|
| `AURORA_KEYSTORE_BASE64` | The whole `upload.jks` file encoded as one line of text. On Git Bash: `base64 -w0 upload.jks` (copy the output, all of it) |
| `AURORA_KEYSTORE_PASSWORD` | The keystore password you chose |
| `AURORA_KEY_ALIAS` | The alias, here `aurora` |

Add this **variable** (the "Variables" tab, not secrets):

| Name | What to put in it |
|---|---|
| `AURORA_CERT_SHA256` | The SHA-256 fingerprint of the signing certificate, 64 hex characters |

To read the fingerprint, run:

```
keytool -list -v -keystore C:\Users\you\aurora-keys\upload.jks -alias aurora
```

Copy the value after `SHA256:`. Colons do not matter. The release fails if the APK is signed with
any other certificate, so a wrong value is caught before anything is published.

Do not change repository settings beyond these. The release workflow asks for only the permissions it needs.

## Before each release

1. Change the version in `pubspec.yaml`. The name before `+` is what users see, for example `0.2.0`.
   The number after `+` is the version code. **It must be higher than the previous release.**
   Example: `version: 0.2.0+2` after `0.1.0+1`.
2. Run the checks on your computer:
   ```
   node tools/release-check.mjs
   flutter analyze
   ```
3. Commit the change and merge it into `main`. Wait until the **check** workflow is green.
4. Create the tag with the same version and push it. The tag must be `v` plus the version name:
   ```
   git tag v0.2.0
   git push origin v0.2.0
   ```

The **release** workflow then:

- stops if the tag does not match `pubspec.yaml`, or the version code is not higher than the latest release;
- builds a signed arm64 APK (kept as a test artifact only) and a signed universal APK;
- checks the signature against `AURORA_CERT_SHA256`, the package name and the version;
- publishes a GitHub release with `aurora-<version>.apk` and `aurora-<version>.apk.sha256`.

Those two file names are the ones the app looks for. Do not rename them.

If a release fails, read the first red error in the workflow log. Nothing is published unless every step passes.

## Building a signed APK on your own computer

Local release builds need Java 21 (Android's release code check stops with an error on Java 17) and the same key. Do not put the key in the repository. Choose one of these:

- **Environment variables** (recommended for one-off builds):
  ```
  set AURORA_KEYSTORE_FILE=C:\Users\you\aurora-keys\upload.jks
  set AURORA_KEYSTORE_PASSWORD=...
  set AURORA_KEY_ALIAS=aurora
  flutter build apk --release
  ```
- **A `key.properties` file outside the repository**, pointed to by `AURORA_KEY_PROPERTIES`:
  ```
  storeFile=C:/Users/you/aurora-keys/upload.jks
  storePassword=...
  keyAlias=aurora
  keyPassword=...
  ```

Without these settings a release build stops with the message "Aurora release build needs a signing key".
It never falls back to the debug key.

## Why the rules are strict

- **Same key forever**: the app refuses an update signed with another key.
- **Higher version code**: Android refuses to install an older or equal version code over a newer one,
  and the app checks this before it offers an update.
- **Tag equals version**: the tag, the file names and the version in the app then always agree.
- **Secrets only in the release job**: the keystore is written outside the checkout and deleted again
  at the end, even when a step fails.
