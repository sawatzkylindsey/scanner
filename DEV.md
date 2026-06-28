# DEV.md — Building & Running the NFC Check-in App

Cross-platform NFC check-in app built with Capacitor 7. The iOS app reads the
**raw hardware UID** of an NFC tag (no NDEF required) and checks it against an
allow-list.

> iOS is the only platform wired up so far. Android is not yet implemented.

---

## 1. Prerequisites (macOS / iOS)

| Tool | Version used | Notes |
|------|--------------|-------|
| macOS | 26 (Tahoe) | |
| Xcode | 26.x | **Must match the OS.** Older Xcode (e.g. 15.x) is broken on Tahoe — `CoreSimulator.framework` is missing and `pod install` / builds fail. Install from the App Store. |
| Node | 18+ (tested on 23.x) | Required by Capacitor 7. |
| npm | 10.x | |
| CocoaPods | 1.16.x | Install via Homebrew (system Ruby 2.6 is too old): `brew install cocoapods` |
| Apple Developer account | **Paid** ($99/yr) | **NFC Tag Reading requires a paid membership.** A free/personal team can deploy to a device but cannot provision NFC. |
| Physical iPhone | — | **NFC does not work in the Simulator.** You must build to a real device. |

### First-time Xcode setup (after installing/updating Xcode)
```bash
sudo xcodebuild -license accept
sudo xcodebuild -runFirstLaunch    # installs simulator/runtime components (creates CoreSimulator.framework)
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

---

## 2. Build & run (iOS)

```bash
cd nfc-checkin-app

# 1. Install JS dependencies
npm install

# 2. Add the iOS platform (only needed once; skip if ios/ already exists)
npx cap add ios

# 3. Copy web assets + install CocoaPods deps into the native project
npx cap sync ios

# 4. Open in Xcode
npx cap open ios
```

In Xcode:

1. Select the **App** target → **Signing & Capabilities**.
2. Set your **Team** (a paid Apple Developer team).
3. Confirm the **Near Field Communication Tag Reading** capability is present
   with **TAG** checked. (It's already declared in `ios/App/App/App.entitlements`.)
4. Select your connected iPhone as the run destination and press **▶ Run**.

On the device, tap **scan**, hold the tag to the top of the phone, and the UID
appears.

---

## 3. Iterating

- **Web/UI changes** (`www/`): `npx cap copy ios` then re-run from Xcode.
- **Native plugin changes** (`ios/App/App/AppDelegate.swift`): just re-run from
  Xcode (the file is already in the target).
- **Configure the allow-list:** edit `ALLOWED_IDS` in `www/main.js` — UIDs are
  uppercase hex with no separators, e.g. `04A0B1C2D3E4F5`. Replace the
  `checkAccess()` stub with a real backend call when ready.

---

## 4. Architecture notes & gotchas

These are the non-obvious things that caused real trouble during setup — read
before changing NFC code.

### Why a custom native plugin (not an npm NFC plugin)
The app needs the tag's **UID**, not NDEF message content. Available Capacitor
NFC plugins don't fit:
- `@capgo/capacitor-nfc` is **NDEF-only** — it gates the read event behind a
  successful `readNDEF()`, so non-NDEF tags fail with "Failed to read NDEF
  message" and the UID is never delivered. (Removed.)
- `@capawesome-team/capacitor-nfc` and `@ionic-enterprise/nfc` are paid/private.
- `@exxili/capacitor-nfc` is immature and also NDEF-oriented.

So UID reading is done by a small **custom plugin** using `NFCTagReaderSession`,
defined in `ios/App/App/AppDelegate.swift` (kept in that file to avoid editing
`project.pbxproj`, which uses old-style explicit file references — no
file-system-synchronized groups).

### Plugin registration (critical)
Capacitor iOS does **not** auto-discover app-local plugins. `registerPlugins()`
only loads built-ins + plugins listed in the generated `capacitor.config.json`
(i.e. npm packages). The local plugin is therefore registered manually:
- `MainViewController: CAPBridgeViewController` overrides `capacitorDidLoad()`
  and calls `bridge?.registerPluginInstance(UidNfcPlugin())`.
- `ios/App/App/Base.lproj/Main.storyboard` points its root view controller at
  `MainViewController` (`customModule="App"`) instead of stock
  `CAPBridgeViewController`.

Symptom if this breaks: `Capacitor.Plugins.UidNfc` is `undefined` and scanning
throws instantly.

### No bundler → use `Capacitor.Plugins`
`www/main.js` is a plain `<script>` with no bundler, so the only Capacitor
global is the injected native bridge. It exposes `Capacitor.Plugins.*` but
**not** `Capacitor.registerPlugin` (that lives only in the bundled
`@capacitor/core`). Bind plugins with `const { UidNfc } = Capacitor.Plugins;`.

### Entitlements / Info.plist
- `App.entitlements`: `com.apple.developer.nfc.readersession.formats` = `TAG`
  (required for `NFCTagReaderSession`).
- `Info.plist`: `NFCReaderUsageDescription` (the prompt shown during a scan).
  Missing this **crashes** the app on scan.
- **Do not poll `.iso18092` (FeliCa)** in `NFCTagReaderSession` unless you also
  add `com.apple.developer.nfc.readersession.felica.systemcodes` to
  `Info.plist`. Without it, CoreNFC rejects the whole session with a security
  violation ("missing required entitlement", error code 2). We poll only
  `.iso14443` (MIFARE/NTAG) and `.iso15693`.

### Versions
- Capacitor `^7.0.0` (`@capacitor/core`, `cli`, `ios`, `android`). Note the
  `@capgo/capacitor-nfc` plugin never published a 6.x line — its versions track
  the Capacitor major — which is why the stack is on 7, not 6.

---

## 5. Troubleshooting quick reference

| Symptom | Cause / fix |
|---------|-------------|
| `pod install` fails, `CoreSimulator.framework` not found | Xcode too old for the OS. Update Xcode, run `sudo xcodebuild -runFirstLaunch`. |
| `npm install` ETARGET on `@capgo/capacitor-nfc@^6` | No 6.x exists; stack must be Capacitor 7+. |
| Tap "scan" does nothing | A JS error aborted `main.js` before the click handler attached. Check via Safari → Develop → [iPhone] → Console. |
| `Capacitor.Plugins.UidNfc is undefined` | Native plugin not registered — verify `MainViewController` is wired in `Main.storyboard`. |
| Scan fails instantly with "missing required entitlement" [2] | FeliCa (`.iso18092`) polling without the FeliCa Info.plist key, or NFC not provisioned (free account). |
| Always "Access denied" | Add the real tag UID to `ALLOWED_IDS` in `www/main.js`. |

### Inspecting the WebView console on device
Settings → Safari → Advanced → **Web Inspector** ON, then on the Mac:
Safari → **Develop** → [your iPhone] → [the app's WebView] → **Console**.
