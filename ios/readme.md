# Feijian for iOS

This is Flutter's iOS platform folder. It holds the Xcode project, the app's
`Info.plist`, and the icon set — everything needed to build Feijian as an iOS
app. The Dart code is shared with the Windows and Android builds; nothing
under `lib/` is iOS-specific except where a comment says so.

## Read this first: it cannot be built on Windows

An iOS app can only be built by Xcode, and Xcode only runs on macOS. There is no
cross-compiler, and no way to produce an installable iOS artifact from this
Windows machine — not even an unsigned one, because the build needs Apple's SDK,
clang and `codesign`.

So **there is no `.ipa` in this folder**, and there cannot be one until the
project is built on a Mac. What is here is the project that Mac builds. The
first build has also **not been run** (see [What has and has not been
verified](#what-has-and-has-not-been-verified)).

The artifacts a Mac produces land in `build/` (`build/ios/ipa/Feijian.ipa` for a
signed build, `build/ios/iphoneos/Runner.app` for `--no-codesign`), which git
ignores — a binary that changes on every build and carries a signature is not
source. If one is copied into this folder to hand it around, `.gitignore` keeps
it out of the repository too.

## What works on iOS today

| | |
|---|---|
| Finding devices, sending and receiving files, folders and messages | yes, on the same Wi-Fi network — except for the folder caveat below |
| History (SQLite), settings, manual "add by IP" | yes |
| Received files | land in the app's **Documents/Feijian**, which the Files app shows (`UIFileSharingEnabled`) |
| Notification sound | **silent for now.** Android plays the phone's notification tone through a platform channel; iOS has no equivalent wired up yet (see [Known gaps](#known-gaps-before-this-is-handed-to-anyone)) |
| Running in the background | **not supported.** iOS suspends the sockets a few seconds after the app leaves the foreground, so discovery and transfer stop. Accepted limitation, see `design.md` §7.3 |
| "Save as…" on a received file | not offered on iOS; the file is in Files.app already (desktop-only feature) |
| Received photos in the Photos app | **Android only.** On iOS the picture stays in Documents/Feijian |
| Drag and drop onto the window | not on iOS — the `desktop_drop` plugin has no iOS implementation, so `DropRegion` is inert there |
| Tray icon, single instance | Windows-only |

Two consequences worth knowing before testing:

- **The local network permission is load-bearing.** The first time the app
  announces itself, iOS shows "Feijian would like to find and connect to devices
  on your local network". Refuse it and discovery silently finds nothing, forever
  — there is no error, just an empty device list. If someone did refuse: Settings
  › Privacy & Security › Local Network › Feijian.
- **AP isolation kills discovery here too.** A guest or corporate Wi-Fi network
  that stops clients from talking to each other is the most common reason two
  devices on the same network cannot see each other. The app's manual "add by IP"
  is the way through it (`design.md` §4.1.4).

## Prerequisites

On the Mac that will do the build:

1. **Xcode** from the App Store, opened once so it can install its components and
   accept the licence (`sudo xcodebuild -license accept`). Flutter 3.27 supports
   Xcode 15 and later.
2. **Command line tools point at Xcode**: `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`.
3. **CocoaPods**: `brew install cocoapods` (or `sudo gem install cocoapods`).
   The first build generates `ios/Podfile` and `ios/Podfile.lock` from the
   plugins the app depends on — both files are source and belong in the
   repository. `pod install` is run by `flutter build` itself; there is no need
   to run it by hand unless you are debugging a Pod problem.
4. **Flutter 3.27.4 with Dart 3.6.2** — the SDK this project was developed
   against. A different one may resolve different plugin versions.
5. `flutter doctor` clean for the iOS toolchain: `flutter doctor -v` should show
   Xcode, CocoaPods and, if a device is attached, that device.

Then, on the Mac, from the repository root:

```sh
flutter pub get
```

## Installing on a device

### Without a paid Apple Developer account

A free Apple ID can sign an app for your own devices. What it costs you: the
build **expires after 7 days** and has to be reinstalled, and there are limits
on how many app IDs and devices you can register.

1. Open `ios/Runner.xcworkspace` in Xcode (the **workspace**, not the
   `.xcodeproj` — the workspace is what knows about the Pods).
2. Select the **Runner** target › **Signing & Capabilities**:
   - tick **Automatically manage signing**;
   - choose your **Team** (add your Apple ID under Xcode › Settings › Accounts
     if it is not there);
   - if Xcode complains that the bundle identifier is taken — the default is
     `com.feijian.lan` — change it to something unique to you, e.g.
     `com.yourname.feijian`.
3. Plug the iPhone in, trust the computer on the phone, and select the phone as
   the destination. Press Run.

Or from the command line, with the phone connected and unlocked:

```sh
flutter run --release
```

`flutter run` installs the app; the first launch is refused by iOS with "Untrusted
Developer". Fix it on the phone: Settings › General › VPN & Device Management ›
Developer App › your Apple ID › Trust. Then launch the app again.

An `.ipa` built with a free account can also be installed with Xcode's
**Window › Devices and Simulators** (drag the `.ipa` onto the device) or with
Apple Configurator 2, but the 7-day expiry applies to it too.

### With a paid account (Apple Developer Program, 99 USD/year)

Signing works the same way, but the certificate lasts a year and the app can be
handed to other people:

- **Ad Hoc** — up to 100 registered devices per device type, installed as an
  `.ipa`; devices must be registered in the developer portal first.
- **TestFlight** — up to 10 000 testers, no device registration, builds expire
  after 90 days. This is the practical way to get builds to a tester who is not
  sitting next to you, and the only sane way before an App Store release.

Build the `.ipa` — `tool/release_ios.sh` does it, and files the result under
`ios/` for handing over:

```sh
tool/release_ios.sh --export-method ad-hoc
```

The script bumps the version first (see [Every upload](#every-upload)), runs
`flutter build ipa --release`, and copies the `.ipa` to
`ios/feijian-<version>-ios.ipa`. It refuses to run on anything but macOS, before
it touches the version. Underneath it is the same command you can run by hand:
`flutter build ipa --release`, which archives and exports using the team
selected in the workspace and leaves the `.ipa` in `build/ios/ipa/`. To choose
the distribution method with Xcode instead, open `build/ios/archive/` in
Organizer and use **Distribute App**.

## Publishing to the App Store

### One-time setup

1. **Register the bundle identifier.** In [App Store Connect](https://appstoreconnect.apple.com)
   › Certificates, Identifiers & Profiles › Identifiers, add an App ID for
   `com.feijian.lan` (or whichever identifier you chose in Xcode — the two must
   match exactly). No capabilities need to be enabled: the app uses no push
   notifications, no iCloud, and no multicast entitlement.
2. **Create the app record** in App Store Connect › My Apps › **+** › New App:
   platform iOS, the bundle identifier above, name `Feijian`, primary language
   English, and the SKU (any internal string, e.g. `feijian-ios`).
3. **App Information**: category (Utilities is the closest fit), and a privacy
   policy URL — Apple requires one even for an app that sends nothing anywhere.
   The app collects nothing and transmits nothing outside the local network, so
   the policy can be short, but it has to be reachable.

### Every upload

The version number comes from `pubspec.yaml`: `version: 1.0.15+21` becomes
`CFBundleShortVersionString` = `1.0.15` and `CFBundleVersion` = `21`. **App Store
Connect refuses a build number it has already seen for that version**, so the
`+N` must increase on every upload. `tool/bump_version.sh` is what moves it, and
`tool/release_ios.sh` calls it — so run the release through the script rather
than editing `pubspec.yaml` by hand, and the number the Settings page shows, the
number in the file name and the number in App Store Connect stay the same.

1. `flutter test`, then `tool/release_ios.sh --export-method app-store`.
2. Upload: Xcode Organizer › **Distribute App** › App Store Connect, or drag the
   `.ipa` into **Transporter**. `xcrun altool --upload-app -f <ipa> -t ios
   --apiKey <key> --apiIssuer <issuer>` does the same from a script.
3. In App Store Connect › TestFlight, wait for the build to finish processing
   (usually a few minutes), answer the export-compliance question if asked, and
   add testers.

### Review

- **Screenshots** for 6.9" and 6.5" iPhone, and 13" iPad if the iPad layout is
  shipped (it is — the app is responsive). Apple does not generate them.
- **App privacy**: "Data Not Collected" is the truthful answer. The app has no
  analytics, no crash reporting, no network calls beyond the LAN.
- **Export compliance**: `ITSAppUsesNonExemptEncryption` is already `false` in
  `Info.plist`, which answers the question in advance. It is accurate: the
  transfer protocol is plaintext by design (`design.md` §9.1) and uses no
  encryption of its own.
- **Review notes**: explain in one sentence what the app is and how to test it.
  A reviewer with no second device cannot try a transfer — say so, and say that
  the app is useful with a single device only for its history. Reviewers have
  rejected LAN-only apps for "no obvious utility" before; a note that this is a
  LAN transfer tool for people on the same Wi-Fi is worth writing.
- **Privacy manifest** (`PrivacyInfo.xcprivacy`): Apple requires one from the app
  and every SDK for required-reason APIs. The Flutter plugins ship their own;
  the app itself does not need to declare any API use today, and this project has
  no manifest of its own. If a library you add later does not ship one, the
  upload will be refused with a mail rather than at build time.
- **Icon**: `Assets.xcassets/AppIcon.appiconset` still holds Flutter's default
  icon (as do the Android mipmaps — the project has no product artwork yet). It
  will pass review, and it will look like a Flutter sample. Replace it before
  shipping to anyone: 1024×1024, no transparency, no rounded corners.

Apple review typically takes a day or two; the first submission longer.

## What the iOS build changes in the Dart code

Only one thing, and it is deliberate — `lib/platform/download_path.dart`:

On iOS, `getDownloadsDirectory()` *is* implemented and returns the app's own
`Downloads` folder inside the sandbox, which nothing outside the app shows. A
received file landing there is unreachable. `Documents` is the folder
`UIFileSharingEnabled` exposes to the Files app, so on iOS received files are
written to `Documents/Feijian` instead. Windows and Android are untouched.

The `Info.plist` keys, and why each one is there:

| Key | Why |
|---|---|
| `NSLocalNetworkUsageDescription` | iOS 14+ refuses all local network traffic from an app that does not explain itself. Without this the permission prompt never appears and discovery cannot work. The string is what the user reads. |
| `UIFileSharingEnabled` | Makes `Documents` visible in the Files app, which is how a received file gets out of the app. |
| `LSSupportsOpeningDocumentsInPlace` | The file provider half of the same thing: lets other apps open a file where it lies instead of copying it first. |
| `ITSAppUsesNonExemptEncryption` | `false` — the app uses no encryption of its own. Answers the export-compliance question on every upload. |

`NSBonjourServices` is **deliberately absent**: the app discovers devices with a
plain UDP broadcast on a fixed port, not Bonjour. Declaring a Bonjour service the
app never browses would be a false claim in the plist. `design.md` §7.3 suggests
adding mDNS discovery later; when that lands, `_feijian._tcp` has to be declared
there.

## Known gaps before this is handed to anyone

- **No notification sound.** `NotificationSound.play` asks the platform for the
  system alert sound, and Flutter's own docs say that sound is **ignored on iOS
  and Android** — it is a desktop-only call. The Android path does not use it: it
  goes through `MethodChannel('com.feijian.lan/notification_sound')`, which
  `MainActivity` implements with the phone's notification tone. On iOS that
  channel has no native implementation, so the fallback is a no-op and a message
  arrives silently. The fix is the same shape as Android's — a handler for that
  channel in `ios/Runner/AppDelegate.swift` — and it is deliberately not written
  here because it has never been compiled: the first Mac build should add it,
  not inherit an untested native file.
- **Received photos do not reach the Photos app** (Android-only today). They are
  in `Documents/Feijian` and can be saved from Files.app by hand.
- **No "Save as…"**, no drag and drop, no background transfer. See the table
  above.
- **Sending a *folder* may be refused as unreadable.** Individual files are fine
  — `file_picker` copies a picked file into the app's temporary directory and
  hands back a path the app owns. A picked *directory* is different: iOS gives
  the app a security-scoped URL, and reading inside it needs
  `startAccessingSecurityScopedResource`, which nothing in this project calls.
  The walk would then fail and the app would say "That folder cannot be read on
  this device" — the honest error for the wrong reason. Expected first fix on
  the Mac side: call the scope from Swift for the picked directory, or send
  individual files until it exists.
- **The icon is Flutter's default.** Apple will accept it; people will not.

## What has and has not been verified

Verified on the Windows machine this folder was generated on:

- `flutter analyze lib test tool` — clean.
- `flutter test` — 756 tests pass. These exercise the shared Dart code, so a
  platform branch that broke the app on every platform would be caught.
- `lib/platform/download_path.dart` is the only Dart change made for iOS, and it
  is guarded by `Platform.isIOS`.

**Not verified, because it cannot be on Windows:**

- that the project builds at all. The first `flutter build ios` on a Mac may well
  surface a plugin that needs a newer iOS deployment target (it is set to 12.0,
  Flutter's default) or a CocoaPods version problem. Neither would be a surprise,
  and neither is evidence the code is wrong.
- that discovery works on a real iPhone. It should — raw UDP broadcast and TCP
  are not restricted beyond the local network permission — but this has never
  been run on iOS hardware.
- anything about signing, TestFlight or review.
- `tool/release_ios.sh` beyond its first three lines: the refusal on a non-macOS
  host was run, and it exits without touching the version. Everything after that
  needs Xcode.

## Troubleshooting

- **`CocoaPods not installed` / `pod: command not found`** — install it, then
  `flutter clean && flutter pub get`.
- **A Pod error after changing dependencies** — `rm -rf ios/Pods ios/Podfile.lock
  && flutter pub get && cd ios && pod install`.
- **Device not listed** — unlock it, trust the computer, and make sure
  Xcode › Window › Devices and Simulators shows it; `flutter devices` should
  agree.
- **"Untrusted Developer"** on launch — trust the certificate on the phone, see
  above.
- **The device list stays empty on the phone** — check the local network
  permission first (Settings › Privacy & Security › Local Network), then whether
  the Wi-Fi blocks client-to-client traffic. Both fail silently.
