# Building Prism

Prism is a Flutter app. Every platform also needs Rust, because the
end-to-end encryption library (vodozemac) is compiled from Rust during the
build.

## Requirements for every platform

1. Install [Flutter](https://docs.flutter.dev/get-started/install) (stable
   channel) and check the setup:

   ```sh
   flutter doctor
   ```

2. Install Rust through [rustup](https://rustup.rs):

   ```sh
   curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
   ```

   If Rust is also installed some other way, for example with Homebrew, make
   sure the rustup version comes first:

   ```sh
   export PATH="$HOME/.cargo/bin:$PATH"
   ```

3. Fetch the Dart packages from the project folder:

   ```sh
   flutter pub get
   ```

Finished builds end up in the `build/` folder.

## macOS

Needs a Mac with Xcode.

```sh
rustup target add aarch64-apple-darwin x86_64-apple-darwin
flutter build macos --release
```

The app is at `build/macos/Build/Products/Release/Prism.app`.

To run it while developing:

```sh
flutter run -d macos
```

## iOS

Needs a Mac with Xcode.

```sh
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
```

Run in the iOS simulator:

```sh
open -a Simulator
flutter run -d "iPhone"
```

Build an unsigned `.ipa`, for example to install with Sideloadly or AltStore:

```sh
flutter build ios --release --no-codesign
mkdir -p build/ipa/Payload
cp -R build/ios/iphoneos/Runner.app build/ipa/Payload/Prism.app
cd build/ipa && zip -qry ../Prism-unsigned.ipa Payload && cd ../..
```

The file is at `build/Prism-unsigned.ipa`.

A signed `.ipa` for TestFlight or the App Store needs an Apple Developer
account. Choose your team in Xcode under Runner → Signing & Capabilities, then:

```sh
flutter build ipa
```

## Android

Needs the Android SDK, for example through Android Studio, and Java 21 or newer.

```sh
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
```

Run on a connected phone or an emulator:

```sh
flutter run -d android
```

Build an APK for installing directly, or an App Bundle for Google Play:

```sh
flutter build apk --release
flutter build appbundle --release
```

The files are at `build/app/outputs/flutter-apk/app-release.apk` and
`build/app/outputs/bundle/release/app-release.aab`.

### Signing Android releases

Without your own key, release builds are signed with the debug key of the
machine that built them, and updates won't install over a version built on
another machine. To use your own key, create it once and keep a backup of the
file and its password:

```sh
keytool -genkey -v -keystore ~/prism-release.jks -keyalg RSA -keysize 4096 \
  -validity 10000 -alias prism
```

Then create `android/key.properties`:

```properties
storeFile=/Users/you/prism-release.jks
storePassword=your-password
keyAlias=prism
keyPassword=your-password
```

`key.properties` and `.jks` files are ignored by git. Never commit them.

## Windows

Needs Windows 10 or 11 with Visual Studio 2022 and the **Desktop development
with C++** workload.

```sh
flutter build windows --release
```

The app is in `build\windows\x64\runner\Release\`. Ship the whole folder; the
`.exe` needs the files next to it.

## Linux

Needs the GTK and GStreamer development packages. On Debian or Ubuntu:

```sh
sudo apt-get install clang cmake ninja-build pkg-config libgtk-3-dev \
  liblzma-dev libstdc++-12-dev libgstreamer1.0-dev \
  libgstreamer-plugins-base1.0-dev libsecret-1-dev libnotify-dev
```

Then build:

```sh
flutter build linux --release
```

The app is in `build/linux/x64/release/bundle/`. Ship the whole folder.

## App icons

The icons for every platform are generated from `assets/branding/`. After
changing the artwork:

```sh
dart run flutter_launcher_icons
```

The generator also changes an unrelated setting in
`ios/Runner.xcodeproj/project.pbxproj`. Undo that change afterwards:

```sh
git checkout -- ios/Runner.xcodeproj/project.pbxproj
```

## Tests

```sh
flutter analyze
flutter test
```
