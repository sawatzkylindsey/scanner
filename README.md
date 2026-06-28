# NFC check-in app

A small Capacitor app: tap an RFID/NFC tag, see its UID, get an instant
granted/denied screen. Built with plain HTML/CSS/JS (no bundler needed) and
wrapped as a real installable app so it can read NFC on both iPhone and
Android.

The plugin doing the actual NFC work is
[`@capgo/capacitor-nfc`](https://github.com/Cap-go/capacitor-nfc) — free,
no license key, actively maintained, works on both platforms.

## What's in here

```
nfc-checkin-app/
├── package.json
├── capacitor.config.json
└── www/                 <- this is your actual "webpage"
    ├── index.html
    ├── style.css
    └── main.js
```

Everything in `www/` is normal web code. Capacitor just wraps it in a native
shell and bridges the one thing a browser can't do: reading the NFC chip.

## 1. Install dependencies

You'll need [Node.js](https://nodejs.org) installed locally, then:

```bash
cd nfc-checkin-app
npm install
```

## 2. Add the native platforms

```bash
npx cap add ios
npx cap add android
npx cap sync
```

This generates an `ios/` folder (an Xcode project) and an `android/` folder
(an Android Studio project) inside `nfc-checkin-app/`.

## 3. iOS setup (Xcode)

NFC needs explicit setup on iOS or the app will crash on launch:

1. Open the project: `npx cap open ios`
2. Select your app target → **Signing & Capabilities** tab
3. Click **+ Capability** → add **Near Field Communication Tag Reading**
4. Open `Info.plist` and add:
   ```xml
   <key>NFCReaderUsageDescription</key>
   <string>Used to scan badges for check-in</string>
   ```
5. Your Apple Developer account needs the NFC capability enabled — this
   requires a paid ($99/yr) developer account, not a free one.
6. NFC doesn't work in the iOS Simulator — you'll need a physical iPhone
   (7 or newer) plugged in to test.

## 4. Android setup

Open `android/app/src/main/AndroidManifest.xml` and add, just before the
`<application>` tag:

```xml
<uses-permission android:name="android.permission.NFC" />
<uses-feature android:name="android.hardware.nfc" android:required="true" />
```

(Set `android:required` to `false` instead if you still want the app
installable on devices without NFC hardware.)

## 5. Run it

```bash
npx cap open ios       # opens Xcode — pick your device, hit Run
npx cap open android   # opens Android Studio — pick your device, hit Run
```

Whenever you change anything in `www/`, run `npx cap sync` again before
re-running, so the native projects pick up the changes.

## How the demo "access check" works right now

`www/main.js` checks the scanned UID against a hardcoded array:

```js
const ALLOWED_IDS = [
  '04A0B1C2D3E4F5', // replace with your real tag UIDs
];
```

Scan one of your tags first (the app will show you its UID even if it's not
on the list yet), then copy that UID into `ALLOWED_IDS`.

When you're ready for something more real than a hardcoded list — multiple
readers, a shared list of badges, an audit log — swap `checkAccess()` for a
`fetch()` call to a backend instead. There's a commented-out example of
exactly that right at the top of `main.js`.

## Notes

- The full-screen color flash (green = granted, red = denied) is driven by
  a `data-state` attribute on `<body>` in `main.js` — look there if you want
  to change the colors or timing.
- `event.tag.id` is the tag's permanent hardware UID — the same value NFC
  Tools showed you as "Serial Number."
