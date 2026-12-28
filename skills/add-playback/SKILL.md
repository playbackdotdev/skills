---
name: add-playback
description: Adds Playback to an iOS app so testers can shake the phone and report bugs from inside it, then checks it works by sending a test report. Handles the package, the key file and hiding private screens, for Swift, SwiftUI, UIKit and React Native. Use when the user wants to add, install or set up Playback or PlaybackKit, wants in-app feedback, shake to report, or bug reports from TestFlight testers, or says reports aren't arriving or Playback won't start.
---

# Add Playback to an app

Playback lets testers report a bug from inside an iOS app: they shake the phone, tap what's wrong and
write a line. It runs in debug and TestFlight builds, never in App Store ones.

## 1. Look before changing anything

- **What it is:** a Swift project (`.xcodeproj`, or one made by XcodeGen, Tuist or a `Package.swift`)
  or React Native (`package.json` with `react-native`, and an `ios` folder).
- **iOS 17 or later** is needed. If the app targets something older, say which users that would drop
  and ask. Don't raise it yourself.
- **Already there?** Search for `PlaybackKit`, `Playback.plist` and `Playback.start`. If so, carry on
  from whatever is missing.
- **More than one app target?** Ask which.

## 2. Get the app key

Ask for this early, as the rest can go on while the user gets it. It's made in their account, so
they have to do it:

> Sign in at https://app.playback.dev, choose **New app**, and download **Playback.plist** from the
> app's page. Tell me where it is, or paste the key that starts with `pk_`.

The `pk_` key can only send reports, so it's fine in the app and in git. One that starts with `sk_`
can read them: if you're given that, don't write it anywhere. Ask for the other one, and suggest
revoking it under **Keys** if it's been in the code.

## 3. Add the package

**Swift:** `https://github.com/playbackdotdev/PlaybackKit`, from `0.2.0`, linked to the app target.

- XcodeGen, Tuist or `Package.swift`: add it to that file and generate again. Don't edit the
  `.xcodeproj` they make.
- An Xcode project: see [references/xcode-project.md](references/xcode-project.md).

**React Native:** 0.74 or later, on iOS.

```bash
npm install react-native-playbackkit    # or the project's own yarn, pnpm or bun
```

Put `import 'react-native-playbackkit';` first in `index.js`, set `platform :ios, '17.0'` in
`ios/Podfile` and the app target's deployment target to 17.0 if they're lower (having asked), then
`pod install` in `ios`. With Expo it needs a development build, and can't run in Expo Go.

## 4. Add the key file

Copy `Playback.plist` into the app target's folder (in `ios/` for React Native), and make sure it's in
the target so it ends up inside the built app. From only a key, make it:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Key</key>
    <string>pk_…</string>
    <key>Endpoint</key>
    <string>https://api.playback.dev/v1</string>
</dict>
</plist>
```

That's all it takes: it starts itself. There's no code to add, and `Playback.start` isn't needed.

## 5. Hide what's private

Text fields, password fields and web views are always hidden, and so is text that reads as an email
address, phone number, card number, IBAN or US social security number. That's found by reading the
picture, which can miss some, and it doesn't know about anything else.

So go through the app's screens for things a tester wouldn't want seen: names, addresses, balances,
medical details, messages, photos of people, membership numbers. Mark the smallest view that holds
them:

```swift
import PlaybackKit

Text(member.address).playbackPrivate()
```

In React Native, wrap it in `<PlaybackPrivate>`. Leave the rest alone, or reports stop being useful:
prices, titles and buttons are what a bug is usually about. In a UIKit screen there's no such mark:
tell the user which ones show private things.

Tell the user what you marked and what you weren't sure of. It's their call.

## 6. Check it works

Build it, then look inside the built app for `Playback.plist` and `Frameworks/PlaybackKit.framework`.

Then send a test report, using the `prove-ios-bug-fix` skill's scripts (in the `prove-ios-bug-fix` folder beside this
one). Go to a screen with something private on it first, so the hiding is tested too:

```swift
extension Player {
    func steps(_ t: Tester) throws {
        try t.tap("Account")
        try t.report("Test report")
    }
}
```

```bash
../prove-ios-bug-fix/scripts/play.sh --sim "$(../prove-ios-bug-fix/scripts/simulator.sh start)" \
  --app <the built .app> --steps <Steps.swift> --out <temporary folder>
```

If the `playback` tools are connected to this app, `list_notes` should show it. Look at its screenshot
with `get_note` to see that what you marked is hidden, then `close_note` as `done`, "Test report". If
they aren't, ask the user to look in the dashboard, and point them to
https://playback.dev/docs/connect so you can read reports next time.

If nothing arrives, the app's log says why:

```bash
xcrun simctl spawn "$(../prove-ios-bug-fix/scripts/simulator.sh start)" log show --last 5m --info --predicate 'subsystem == "PlaybackKit"'
```

`Ready.` means it started. If it didn't, or a report couldn't go, it says so and why. Nothing at all
means the key file isn't in the app, or this is an App Store build.

## 7. Finish

Say, briefly: what you changed, what's marked private, that the test report arrived (or didn't), and
what's next: put a build on TestFlight and tell testers to shake the phone when something's wrong.
