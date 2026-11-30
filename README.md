<div align="center">

<img width="420" src="assets/branding/pip/pip-indigo-happy.png" alt="Prism">

# Prism

**A Matrix chat client for Android, iOS, macOS, Windows and Linux.**

[![Release](https://img.shields.io/github/v/release/LikeCapitalism/Prism?style=flat&color=AF52DE&label=release)](https://github.com/LikeCapitalism/Prism/releases/latest)
[![Matrix](https://img.shields.io/badge/Matrix-client-007AFF?style=flat&logo=matrix&logoColor=white)](https://matrix.org)
[![Platforms](https://img.shields.io/badge/platforms-Android_|_iOS_|_macOS_|_Windows_|_Linux-34C759?style=flat)](#download)
[![Codeberg](https://img.shields.io/badge/mirror-Codeberg-FF9500?style=flat&logo=codeberg&logoColor=white)](https://codeberg.org/LikeCapitalism/Prism)

<a href="https://github.com/LikeCapitalism/Prism/releases/latest"><img height="52" src="https://art.maximjsx.com/api/button?text=Download&icon=download&color=5856D6&height=52" alt="Download"></a>

</div>

## Features

| | |
|---|---|
| Messages | Replies, reactions, edits, threads, polls, pinned and forwarded messages |
| Media | Voice messages, photos and files, drag and drop, pasting screenshots |
| Organizing | Spaces, favourites, archive and message search |
| Security | End-to-end encryption with emoji device verification, Face ID, Touch ID or fingerprint lock |
| Accounts | Multiple accounts, a sessions overview, QR codes to share and scan |
| Notifications | With UnifiedPush on Android |
| Appearance | Light, dark or automatic, nine accent colors |

Server admins running Synapse also get an admin panel inside the app.

## Download

Every [release](https://github.com/LikeCapitalism/Prism/releases/latest) has a build for each platform, also mirrored on [GitHub](https://github.com/LikeCapitalism/Prism/releases).

| Platform | File | |
|---|---|---|
| Android | `-android.apk` | Install directly on the phone |
| Android | `-android.aab` | App Bundle for Google Play |
| iOS | `-ios-unsigned.ipa` | Sideload with Sideloadly or AltStore |
| macOS | `-macos.zip` | Contains `Prism.app` |
| Windows | `-windows-x64.zip` | Unzip and keep the files next to `prism.exe` |
| Linux | `-linux-x64.tar.gz` | Unpack and keep the folder together |

## Building

Prism is a Flutter app. The encryption library ([vodozemac](https://github.com/matrix-org/vodozemac)) is compiled from Rust during the build, so every platform needs Flutter and Rust:

```sh
flutter pub get
flutter run
```

Platform requirements, release builds and Android signing are in [BUILDING.md](BUILDING.md).

<div align="center">
<br>
<sub><a href="https://github.com/LikeCapitalism/Prism/releases">GitHub releases</a> | <a href="https://codeberg.org/LikeCapitalism/Prism/releases">Codeberg releases</a> | Made by <a href="https://github.com/LikeCapitalism">LikeCapitalism</a></sub>
</div>