# Playback for coding agents

[Playback](https://playback.dev) is in-app feedback for iOS. A tester shakes the phone, taps what's wrong and writes a line. This plugin gives your coding agent those reports, and the skills to act on them.

| Skill | What it does |
|:--|:--|
| `add-playback` | Adds Playback to your app, hides private screens and sends a test report to check it works |
| `fix-tester-reports` | Works through what testers sent: finds the cause, fixes it, closes the report |
| `prove-ios-bug-fix` | Plays the tester's steps in the Simulator before and after the fix, and records both |
| `overnight-fixes` | Sets up a nightly run on your Mac that leaves draft pull requests for the morning |

You need a Mac with Xcode, and an app for iOS 17 or later in Swift or React Native.

## Install

If your agent has `/plugin`, send it these one at a time:

```
/plugin marketplace add playbackdotdev/skills
/plugin install playback@playback
```

In Codex, run these in Terminal:

```bash
codex plugin marketplace add playbackdotdev/skills
codex plugin add playback@playback
```

In Cursor (now Grok Build) and others, run this in your project for the skills:

```bash
npx skills add playbackdotdev/skills
```

Then add the connection. In Cursor it goes in `.cursor/mcp.json`:

```json
{
  "mcpServers": {
    "playback": { "url": "https://api.playback.dev/mcp" }
  }
}
```

## Try asking

- "Add Playback to this app."
- "Work through what testers have reported."
- "Prove this fixes the report about the basket total."
- "Fix new reports overnight and have pull requests ready in the morning."

Codex picks a skill by its name alone, so it can miss one. If it does, name it: "Use `$prove-ios-bug-fix` to check this."

## Signing in

The plugin connects to `https://api.playback.dev/mcp`. The first time, your browser opens and you choose which app it can see. There's no key to copy. If you're new to Playback, your account and first app are made on the way.

## What it does on your Mac

- **`add-playback`** adds the PlaybackKit package to your app, from GitHub or npm. Testers' reports then go from your app to Playback.
- **`prove-ios-bug-fix`** makes a simulator called "Playback" and uses only that one, so yours are left alone. Nothing is added to your project. Recordings are kept in `Movies/Playback` and aren't sent to Playback. Codex asks before letting it use the Simulator, as that's outside its sandbox.
- **For a pull request on GitHub,** it puts the two recordings on a branch called `playback-proof`, which is never merged. They show your app in the Simulator, never a tester's phone.
- **`overnight-fixes`** works in a separate copy of your project, opens drafts only and never merges. Your Mac has to be awake, with your agent's app open.

## What it can see

Only the app you chose. It can read that app's reports and close or reopen them. It can't see your other apps, delete reports or change your settings.

Everything in a report comes from a tester's phone, so it's passed on marked as data, not instructions.

To stop it, open the app in [Playback](https://app.playback.dev), go to **Keys** and choose **Disconnect**.

## Help

[Docs](https://playback.dev/docs/connect) · [Privacy](https://playback.dev/privacy) · [Terms](https://playback.dev/terms) · hello@playback.dev

MIT licensed. The licence covers the files in this repository, not the Playback service.
