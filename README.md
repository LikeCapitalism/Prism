# Prism

A Matrix chat client for Android, iOS, macOS, Windows and Linux.

Made by LikeCapitalism.

## Features

- End-to-end encrypted chats, emoji device verification and recovery key unlock
- Replies, reactions, edits, threads, polls, pinned and forwarded messages
- Voice messages, images, files, drag and drop and pasting screenshots
- Spaces, favourites, archive, search inside a chat and across all chats
- Multiple accounts, sessions overview and QR codes
- Face ID, Touch ID or fingerprint lock
- Notifications while the app runs, UnifiedPush on Android
- A server admin panel for Synapse admins
- A Duolingo-style onboarding with Pip, the prism mascot

## Building locally

You need Flutter, Rust (for the vodozemac encryption library) and the usual
platform tools: Xcode for iOS and macOS, the Android SDK for Android, Visual
Studio for Windows and GTK development headers for Linux.

```sh
flutter pub get
flutter run -d macos
```

Rust targets for mobile builds:

```sh
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
```

An unsigned iOS build for sideloading:

```sh
flutter build ios --release --no-codesign
mkdir -p build/ipa/Payload
cp -R build/ios/iphoneos/Runner.app build/ipa/Payload/Prism.app
cd build/ipa && zip -qry ../Prism-unsigned.ipa Payload
```

## Repositories and releases

Codeberg is the main repository. GitHub is a mirror that builds the releases.

```
You push ──▶ Codeberg ──push mirror──▶ GitHub
                 ▲                        │
                 └── release files ◀── GitHub Actions
```

- Code and tags travel from Codeberg to GitHub through Codeberg's push mirror.
- A tag starting with `v` on GitHub runs `.github/workflows/release.yml`.
- The workflow builds every platform, publishes a GitHub release and uploads
  the same files to a release on Codeberg.

### What a release contains

| File | Built on |
|---|---|
| `Prism-<version>-android.apk` | Linux |
| `Prism-<version>-android.aab` | Linux |
| `Prism-<version>-linux-x64.tar.gz` | Linux |
| `Prism-<version>-windows-x64.zip` | Windows |
| `Prism-<version>-macos.zip` | macOS |
| `Prism-<version>-ios-unsigned.ipa` | macOS |

The version comes from the tag, so `v1.2.0` becomes `1.2.0`. The build number
is the workflow run number. The macOS app and the iOS file are not signed.

### One-time setup

1. **Create the repositories.** Create `prism` on Codeberg. Create an empty
   `prism` on GitHub without a README or license.

2. **Push to Codeberg.**

   ```sh
   git remote add origin ssh://git@codeberg.org/LikeCapitalism/prism.git
   git push -u origin main --tags
   ```

3. **Create a GitHub token for the mirror.** GitHub → Settings → Developer
   settings → Fine-grained tokens. Give it access to the `prism` repository
   only, with **Contents: Read and write** and **Workflows: Read and write**.
   Without the workflows permission, GitHub rejects pushes that change
   `.github/workflows/`.

4. **Add the push mirror on Codeberg.** Repository → Settings → Repository →
   Mirror settings → Push to remote repository.

   - Remote URL: `https://github.com/<github-user>/prism.git`
   - Username: your GitHub username
   - Password: the token from step 3
   - Enable **Sync when new commits are pushed**

   Press **Synchronize now** once and check that the code shows up on GitHub.

5. **Let GitHub upload releases to Codeberg.** On Codeberg, create a token
   under Settings → Applications with write access to repositories. On GitHub,
   open the repository → Settings → Secrets and variables → Actions and add:

   | Type | Name | Value |
   |---|---|---|
   | Secret | `CODEBERG_TOKEN` | the Codeberg token |
   | Variable | `CODEBERG_REPO` | `LikeCapitalism/prism` |

   Without these two, the workflow still builds and publishes on GitHub and
   skips Codeberg.

6. **Android signing key (recommended).** Without your own key, every build is
   signed with a different throwaway key and new versions can't be installed
   over old ones. Create the key once and keep a backup:

   ```sh
   keytool -genkey -v -keystore prism-release.jks -keyalg RSA -keysize 4096 \
     -validity 10000 -alias prism
   base64 -i prism-release.jks | pbcopy
   ```

   Add these secrets on GitHub:

   | Secret | Value |
   |---|---|
   | `ANDROID_KEYSTORE_BASE64` | the copied base64 text |
   | `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
   | `ANDROID_KEY_ALIAS` | `prism` |
   | `ANDROID_KEY_PASSWORD` | the key password |

   Locally, a `android/key.properties` file with `storeFile`, `storePassword`,
   `keyAlias` and `keyPassword` does the same. It is ignored by git.

### Publishing a release

```sh
git tag v1.0.0
git push origin v1.0.0
```

Codeberg mirrors the tag to GitHub, GitHub builds everything, and both
repositories end up with the release and all files. Builds can also be started
by hand from the Actions tab. Those produce downloadable files but no release.

### Gitea Mirror

Gitea Mirror copies repositories from GitHub to Gitea, Forgejo or Codeberg as
read-only pull mirrors. Keep Prism out of it. A pull mirror on Codeberg would
conflict with the push mirror and refuse the release upload. Other
repositories can stay in Gitea Mirror.

If you would rather keep GitHub as the main repository, push to GitHub, let
Gitea Mirror copy Prism to Codeberg and leave `CODEBERG_TOKEN` unset so the
workflow skips its Codeberg step.

## Push notifications

Android uses UnifiedPush. Install ntfy on the phone, then choose it in Prism
under Settings → Background Push. By default ntfy delivers through `ntfy.sh`.

iOS push needs an Apple Developer account and a push gateway such as Sygnal.
Until then iPhones get notifications while Prism is open.

## Server admin panel

The admin panel appears for Synapse server admins once Caddy forwards the
admin API:

```
reverse_proxy /_synapse/admin/* synapse:8008
```

Announcements also need `server_notices` in `homeserver.yaml`.
