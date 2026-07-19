# Release signing

Every release APK needs to be signed with the **same** key every time, or
Android refuses to install a newer build as an update over an existing
install ("There's a problem with the app file" / "Can't install app").

Before this, `android/app/build.gradle.kts` signed release builds with the
debug keystore. On GitHub Actions' hosted runners, that debug keystore is
auto-generated fresh on every single run (there's no persistent
`~/.android/debug.keystore` between jobs), so every CI-built APK had a
different, random signing key — no build could ever install as an update
over the last one.

## Setup (one-time) — done, 2026-07-19

The four secrets below are set on the repo, so CI is now signing with
the real key. Two rounds of copy/paste corruption along the way
(`KEYSTORE_BASE64` truncated from a console-wrapped copy, then
`KEYSTORE_PASSWORD`/`KEY_PASSWORD`/`KEY_ALIAS` re-set via clipboard to
rule out a typo) — always set secret values via `... | Set-Clipboard`
and paste directly, never type or copy from console display output.
This section is kept as a reference for rotating the key or setting up
a fresh clone.

A real release keystore (`jarvis-release.jks`, alias `jarvis`) already
exists locally, gitignored. To wire it into CI, add these as GitHub repo
secrets (**Settings → Secrets and variables → Actions → New repository
secret**) on `xauuuz/PersonalAI`:

| Secret name         | Value                                                    |
|----------------------|-----------------------------------------------------------|
| `KEYSTORE_BASE64`    | base64 of `jarvis-release.jks` — see command below         |
| `KEYSTORE_PASSWORD`  | the store/key password (given separately, not in this file) |
| `KEY_ALIAS`          | `jarvis`                                                   |
| `KEY_PASSWORD`       | same as `KEYSTORE_PASSWORD` (PKCS12 requires they match)   |

To get the base64 value, run this from the `JARVIS` folder and paste the
entire output as `KEYSTORE_BASE64`:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("jarvis-release.jks"))
```

CI decodes it back to `android/app/jarvis-release.jks` and writes
`android/key.properties` from the other three secrets before building
(see `.github/workflows/build-apk.yml`, "Set up release signing" step).
If `KEYSTORE_BASE64` isn't set, the build falls back to debug signing
exactly as before — nothing breaks, updates just won't install cleanly
until this is set up.

## Local release builds

Not required for CI, but if you ever want to build a signed release
locally: create `android/key.properties` with the same four fields
(`storeFile=../../jarvis-release.jks`, `storePassword=...`,
`keyAlias=jarvis`, `keyPassword=...`) and Gradle will pick it up
automatically.

## The one-time reinstall

Every APK built before this fix (v1.3.x, v1.4.x) was debug-signed with a
different random key each time — none of them share a signing key with
each other, or with this new release key. The first APK built with the
new key **cannot install as an update** over whatever's currently on the
phone; Android will need the old app uninstalled first. After that one
reinstall, every future release shares this same key and updates will
install cleanly going forward.

## If the key is ever lost

Without this exact keystore, no future release can be installed as an
update over an app signed with it — every install would need a full
uninstall/reinstall. Keep `jarvis-release.jks` and its password backed up
somewhere durable (password manager, encrypted backup) outside this repo.
