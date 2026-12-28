---
name: prove-ios-bug-fix
description: Shows that a bug in an iOS app is real and that a fix works, by playing the same steps in the Simulator before and after the change, with a video and a picture of each. Use when a bug from a Playback report or anyone else needs reproducing, when the user asks "does this actually fix it", "prove it", "show me before and after" or wants evidence for a pull request, and as part of fixing any bug that can be seen on screen. Works with Swift and React Native apps, and needs only Xcode.
---

# Prove a fix

A fix is proved when the same steps fail before it and pass after it. Tests that only ever ran on
the fixed code show nothing, so the order matters: see the bug first, then change the code.

You need a Mac with Xcode. The scripts are in this skill's `scripts` folder. Nothing is added to the
user's project. Keep the recordings where the user can find them later: `<proof>` below is
`~/Movies/Playback/<report id, or a short name>`. Builds and the steps can go in a temporary folder.

## 1. Build the app as it is now, before the fix

If you've already changed the code, build the version from before in a separate copy
(`git worktree add <folder> <commit>`), so nobody's work is disturbed.

`scripts/simulator.sh start` prints the id of a simulator called "Playback", which it makes the first
time. Use it rather than one the user has open: each go reinstalls the app, which clears its data.
Leave it inside the commands, as below, rather than copying the id out: one wrong letter and nothing
is found.

If it says it can't reach the Simulator, your commands are running in a sandbox. Ask the user to let
`simulator.sh`, `play.sh` and `xcodebuild` run outside it.

If `.playback/run.md` is in the project, it says how to build and what to know about running it.
Otherwise work it out (`xcodebuild -list`), then build for that simulator into a folder of its own:

```bash
xcodebuild build -quiet -project App.xcodeproj -scheme App \
  -destination "id=$(scripts/simulator.sh start)" -derivedDataPath <temporary folder>/before
```

The app is in `<temporary folder>/before/Build/Products/Debug-iphonesimulator/`. For React Native,
build with `-configuration Release`, so the JavaScript is inside it and before and after can't load
the same code from Metro.

## 2. Write the steps

Put them in a file outside the project, with no imports. A report's "Steps to reproduce" turn into these nearly word
for word: `Tapped Button “Add Flat white”` is `t.tap("Add Flat white")`. Leave out lines that only
say what happened as a result (`Went to “Basket”`).

```swift
extension Player {
    func steps(_ t: Tester) throws {
        try t.tap("Add Flat white")
        try t.tap("Basket")
        try t.tap("Remove Flat white")
        try t.check(sees: "£0.00")
    }
}
```

End with a check of what should be true once it's fixed. Check the thing the tester complained
about, as closely as the screen allows: a check that would pass with the bug there proves nothing.

| Steps | |
| --- | --- |
| `tap(_:)`, `tap(_:nth:)` | By the name VoiceOver would read, or an accessibility identifier |
| `type(_:into:)` | Into a field, by its name or placeholder |
| `scroll(to:)`, `swipe(.left, on:)`, `hold(_:seconds:)`, `back()` | |
| `see(_:)` | Something that has to be there before going on |
| `leaveAndReturn()`, `relaunch()`, `wait(_:)` | |

| Checks | |
| --- | --- |
| `check(sees:)`, `check(doesNotSee:)` | |
| `checkStillRunning()` | For a crash |
| `check("What should be true", <condition>)` | Anything else, using `t.find(_:)` and `t.app` |

Type only made-up details. If the app needs signing in, use a test account the project already
provides. If there isn't one, stop and ask for one: never use a real person's.

## 3. See it fail

```bash
scripts/play.sh --sim "$(scripts/simulator.sh start)" --app <before>/App.app \
  --steps <Steps.swift> --out <proof>/before
```

| Ends with | Means |
| --- | --- |
| 3, `CHECK FAILED` | The steps worked and the bug is there. Look at `screen.png` to be sure it's the bug that was reported |
| 0, `PASSED` | No bug this time. Compare with the report: another version, device, text size, language or starting point? |
| 1, `STEP FAILED` | A step couldn't be done, which says nothing about the bug. `on-screen.txt` lists what was there: fix the step |
| 2 | It couldn't run. The reason is printed |

Only 3 counts as reproduced. If it won't fail after a few honest tries, say so and what you tried.
Don't change the check until it fails: a made-up "before" is worse than none.

## 4. Fix it, then see it pass

Make the change, build again into another folder, and play the same file, unchanged, into
`<proof>/after`. It has to end with 0. Look at both pictures yourself.

If the check turned out to be wrong, correct it and play **both** again.

## 5. Show it

Tell the user what failed before and passes now, in a sentence, with the full paths to
`before/recording.mp4` and `after/recording.mp4`.

For a GitHub pull request, run this in the project. It prints a table of pictures and links to paste
in the description:

```bash
scripts/share-proof.sh <report id> <proof>/before <proof>/after
```

It puts the four files on a branch called `playback-proof`, which is never merged. Tell the user the
first time, as it's a new branch in their repository. Share only these recordings from the
Simulator. Never put the tester's own screenshot or recording in a pull request: it's their phone.

If the project already has a UI test target, offer to add the steps there as a normal test, so the
bug can't come back unseen.

When you've finished, `scripts/simulator.sh stop`. If you had to work out how to build or run the
app, offer to write it in `.playback/run.md` for next time: the build command, and anything needed to
get past the first screen. No passwords in it, as it's kept with the code.
