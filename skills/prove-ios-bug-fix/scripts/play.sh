#!/bin/bash
# Plays a list of steps in an app on a simulator, and records the screen while it does.
#   play.sh --sim <id> --app <path to the built .app> --steps <Steps.swift> --out <folder>
# Leaves in <folder>: result.txt, recording.mp4, screen.png (the last screen), on-screen.txt (its names).
# Ends with 0: every check passed.  3: the steps worked and a check failed, so the bug is there.
#           1: a step couldn't be done, so it shows nothing about the bug.  2: it couldn't run.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
sim="" app="" steps="" out=""
while [ $# -gt 0 ]; do
  case "$1" in
    --sim) sim=$2; shift 2 ;;
    --app) app=$2; shift 2 ;;
    --steps) steps=$2; shift 2 ;;
    --out) out=$2; shift 2 ;;
    *) sed -n '2,6p' "$0" >&2; exit 2 ;;
  esac
done
[ -n "$sim" ] && [ -d "$app" ] && [ -f "$steps" ] && [ -n "$out" ] || { sed -n '2,6p' "$0" >&2; exit 2; }
xcrun simctl list devices >/dev/null 2>&1 || { echo "Can't reach the Simulator. Either Xcode isn't set up, or this ran in a sandbox and has to run outside it." >&2; exit 2; }

id=$(plutil -extract CFBundleIdentifier raw "$app/Info.plist") || { echo "$app isn't a built app." >&2; exit 2; }
mkdir -p "$out" && out=$(cd "$out" && pwd)
rm -f "$out/result.txt" "$out/recording.mp4" "$out/screen.png" "$out/on-screen.txt" "$out/started" "$out/ended"

# The runner is built outside the project, and kept so the next go is quick.
work="${TMPDIR:-/tmp}/playback-player"
mkdir -p "$work"
# One at a time: another agent may be playing its own steps on the same simulator.
for _ in $(seq 1 300); do
  if mkdir "$work/lock" 2>/dev/null; then echo $$ > "$work/lock/pid"; break; fi
  kill -0 "$(cat "$work/lock/pid" 2>/dev/null || echo $$)" 2>/dev/null || rm -rf "$work/lock"
  sleep 2
done
[ "$(cat "$work/lock/pid" 2>/dev/null)" = $$ ] || { echo "Something else has been using the simulator for ten minutes." >&2; exit 2; }
recorder=""
finish() {
  [ -z "$recorder" ] || { kill -INT "$recorder"; wait "$recorder"; } 2>/dev/null
  recorder=""
}
trap 'finish; rm -rf "$work/lock"' EXIT
# Quitting the Simulator app switches off every simulator, this one too.
why() {
  xcrun simctl list devices booted | grep -q "$sim" && return
  echo "The simulator was switched off, perhaps by quitting the Simulator app. Play it again." >&2
}
xcrun simctl bootstatus "$sim" -b > /dev/null 2>&1 || { echo "There's no simulator $sim. Run simulator.sh start." >&2; exit 2; }
cp -R "$here/../assets/player/." "$work/"
cp "$steps" "$work/Sources/Steps.swift"
if ! xcodebuild build-for-testing -quiet -project "$work/Player.xcodeproj" -scheme Player -destination "id=$sim" \
  -derivedDataPath "$work/build" COMPILER_INDEX_STORE_ENABLE=NO > "$work/build.log" 2>&1; then
  echo "The steps don't build:" >&2
  grep -E "error:" "$work/build.log" | sed 's/^.*Sources\///' | sort -u | head -20 >&2
  exit 2
fi

# Installed afresh each time, so before and after both start from nothing.
xcrun simctl uninstall "$sim" "$id" 2>/dev/null
xcrun simctl install "$sim" "$app" || { echo "The app couldn't be installed on that simulator." >&2; why; exit 2; }

xcrun simctl io "$sim" recordVideo --codec h264 --force "$out/recording.mp4" > "$work/record.log" 2>&1 &
recorder=$!
for _ in $(seq 1 40); do grep -q "Recording started" "$work/record.log" && break; sleep 0.25; done
began=$(date +%s)

TEST_RUNNER_PLAYBACK_APP="$id" TEST_RUNNER_PLAYBACK_OUT="$out" \
  xcodebuild test-without-building -quiet -collect-test-diagnostics never -project "$work/Player.xcodeproj" -scheme Player -destination "id=$sim" \
  -derivedDataPath "$work/build" > "$work/test.log" 2>&1

finish

# Smaller, and without the wait before the app opens, using what comes with macOS.
if [ -s "$out/recording.mp4" ]; then
  cut=()
  if [ -s "$out/started" ] && [ -s "$out/ended" ]; then
    cut=($(awk -v a="$(cat "$out/started")" -v z="$(cat "$out/ended")" -v b="$began" \
      'BEGIN { s = a - b - 1; if (s < 0) s = 0; printf "--start %.1f --duration %.1f", s, z - b - s }'))
  fi
  if avconvert --source "$out/recording.mp4" --output "$out/small.mp4" --preset Preset960x540 ${cut[@]+"${cut[@]}"} --replace > /dev/null 2>&1 && [ -s "$out/small.mp4" ]; then
    mv "$out/small.mp4" "$out/recording.mp4"
  fi
fi
[ -s "$out/screen.png" ] && sips -Z 1200 "$out/screen.png" > /dev/null 2>&1
rm -f "$out/started" "$out/ended" "$out/small.mp4"

if [ ! -s "$out/result.txt" ]; then
  echo "It didn't get to the end of the steps:" >&2
  grep -E "error:|Error" "$work/test.log" | head -8 >&2
  why
  exit 2
fi
cat "$out/result.txt"; echo
case "$(tail -1 "$out/result.txt")" in
  PASSED) exit 0 ;;
  "CHECK FAILED"*) exit 3 ;;
  "STEP FAILED"*) echo "What was on the screen: $out/on-screen.txt" ; exit 1 ;;
  *) exit 2 ;;
esac
