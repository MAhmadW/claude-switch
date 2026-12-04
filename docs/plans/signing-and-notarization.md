# Plan: signing and notarization

**Status: on hold.** Releases are signed ad hoc and are not notarized by
Apple. Changing that needs a paid Apple Developer Program membership, USD 99
a year, which this project does not have.

The steps are already written into `scripts/package-dmg.sh` and
`.github/workflows/release.yml`. They do nothing until the credentials below
exist, and switch themselves on when they do.

**None of this has ever run.** It follows Apple's documented procedure, but
without a certificate there was nothing to try it with. Rehearse the first
signed release with Run workflow before merging to `production`.

## What it would fix

Everything under
[What an unsigned build means](../releasing.md#what-an-unsigned-build-means):
the blocked first launch, the permissions that reset with every update, and
Homebrew's main collection refusing the app.

## What you need from Apple

- A **Developer ID Application** certificate, exported from Keychain Access as
  a `.p12` file with a password.
- An **App Store Connect API key** for notarization: a `.p8` file, its key ID,
  and your issuer ID.

## On your own Mac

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

## On GitHub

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
secrets it behaves exactly as it does today. The certificate is unpacked into
a keychain that exists only for that run and is deleted at the end.

## Afterwards

Take the "Open Anyway" steps out of `.github/RELEASE_HEADER.md` and out of
[Releasing](../releasing.md). They no longer apply to a notarized build.
