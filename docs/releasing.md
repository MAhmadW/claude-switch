# Releasing

How a version of Claude Switch gets from this repository to a disk image
someone can download and open.

## The version

The version is the one line in `VERSION`, for example `0.1.0`. The build
scripts read it and stamp it into the app. To make a new version, change that
line.

## Build the disk image

```sh
scripts/package-dmg.sh
```

This leaves two files in `build/`:

- `ClaudeSwitch-<version>.dmg`, holding the app and a shortcut to the
  Applications folder
- `ClaudeSwitch-<version>.dmg.sha256`, its checksum

The script does four things and stops at the first that fails:

1. Builds the Release app for both Apple silicon and Intel.
2. Checks it: both halves are present, the version matches `VERSION`, the
   signature verifies, and the app runs.
3. Packs it into a compressed disk image.
4. Writes the checksum.

An optional number sets the build number: `scripts/package-dmg.sh 42`.

### Check it before handing it out

```sh
# The checksum matches.
(cd build && shasum -a 256 -c ClaudeSwitch-*.dmg.sha256)

# The app inside the image installs and uninstalls correctly.
open build/ClaudeSwitch-*.dmg
APP="/Volumes/Claude Switch/ClaudeSwitch.app" bash scripts/test-installer.sh
```

Then do what a user would: drag the app to Applications, open it, and run
Setup.

## Release through GitHub

Work lands on `develop`. The `production` branch holds released versions, and
pushing to it is what publishes one.

1. On `develop`, change `VERSION`, commit and push. Wait for CI to pass.
2. Bring `production` up to date and push it:

   ```sh
   git switch production
   git merge develop
   git push origin production
   git switch develop
   ```

   The first time, create the branch instead:

   ```sh
   git switch -c production develop
   git push -u origin production
   git switch develop
   ```

That push starts the Release workflow, `.github/workflows/release.yml`. It:

1. Reads `VERSION`, and stops if that version was released before.
2. Runs the shim tests.
3. Runs `scripts/package-dmg.sh`, exactly as you would by hand.
4. Runs the installer tests against the packed app.
5. Creates the tag `v<version>` on the merged commit and publishes a release
   with the disk image and its checksum attached.

The release's description starts with the install steps in
`.github/RELEASE_HEADER.md`, followed by GitHub's list of what changed.

### Rehearse first

On GitHub, open Actions › Release › Run workflow. Everything above happens
except the last step. The disk image is kept with the run, under Artifacts,
so you can download it and try it before releasing for real.

### If it stops with "already released"

`VERSION` still names a version that has a tag. Change it on `develop` and
merge again.

## What an unsigned build means

The app is signed ad hoc and is not notarized by Apple. That is free and needs
no Apple developer account, and it has consequences.

**The first launch is blocked.** A downloaded app carries a quarantine mark,
and macOS refuses to open a quarantined app it cannot verify. The user has to
allow it once:

1. Open the app. macOS says it could not verify it. Click Done.
2. Open System Settings › Privacy & Security, scroll to the message about
   ClaudeSwitch, and click **Open Anyway**.

Or, in a terminal:

```sh
xattr -dr com.apple.quarantine /Applications/ClaudeSwitch.app
```

An app you built yourself is never quarantined, so none of this applies to it.

**Every build is a stranger to macOS.** Permissions are tied to an app's
signature, and an ad hoc signature changes with every build. After each update
macOS asks again whether the app may control Terminal, and Launch at login has
to be turned on again.

**Homebrew's main collection will not carry it.** It only accepts apps that
pass that same check.

## Signing and notarization

All of the above goes away once the app is signed with a Developer ID and
notarized by Apple. That needs a paid Apple Developer Program membership,
which this project does not have yet. The steps are already in place and
switch themselves on when the credentials appear.

**This path has never run.** It follows Apple's documented procedure, but
without a certificate there was nothing to try it with. Rehearse the first
signed release with Run workflow before merging to `production`.

### What you need from Apple

- A **Developer ID Application** certificate, exported from Keychain Access as
  a `.p12` file with a password.
- An **App Store Connect API key** for notarization: a `.p8` file, its key ID,
  and your issuer ID.

### On your own Mac

With the certificate in your keychain:

```sh
DEVELOPER_ID="Developer ID Application: Your Name (ABCDE12345)" \
NOTARY_KEY_PATH="$HOME/keys/AuthKey_XXXXXXXXXX.p8" \
NOTARY_KEY_ID="XXXXXXXXXX" \
NOTARY_ISSUER_ID="00000000-0000-0000-0000-000000000000" \
scripts/package-dmg.sh
```

`DEVELOPER_ID` alone signs without notarizing. The script then signs the app
with the hardened runtime, signs the disk image, sends it to Apple, waits for
the answer, and staples Apple's approval to the file.

### On GitHub

Add these under Settings › Secrets and variables › Actions:

| Secret | What it holds |
|---|---|
| `MACOS_CERT_P12_BASE64` | The `.p12` file, encoded: `base64 -i certificate.p12` |
| `MACOS_CERT_PASSWORD` | The password you gave the `.p12` file |
| `NOTARY_KEY_P8_BASE64` | The `.p8` key file, encoded the same way |
| `NOTARY_KEY_ID` | The key's ID |
| `NOTARY_ISSUER_ID` | Your issuer ID |

The Release workflow looks for the first one. If it is there, the build is
signed; if the notarization key is there too, the build is notarized. With no
secrets it behaves exactly as before. The certificate is unpacked into a
keychain that exists only for that run and is deleted at the end.

### Afterwards

Take the "Open Anyway" steps out of `.github/RELEASE_HEADER.md`, and out of
the section above. They no longer apply to a notarized build.

## Two build details

**The hardened runtime.** Release builds turn on macOS's hardened runtime,
with one stated exception in `ClaudeSwitch/App/ClaudeSwitch.entitlements`: the
app may send requests to other apps, which is how it asks Terminal to open a
window. Apple requires the hardened runtime for notarization. Until then it
changes nothing a user would notice.

**The app icon.** `ClaudeSwitch/Resources/AppIcon.icns` is drawn by
`scripts/make-icon.sh`. Run that script after changing the drawing in it, and
commit the new file.
