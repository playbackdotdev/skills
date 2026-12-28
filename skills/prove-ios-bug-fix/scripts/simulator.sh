#!/bin/bash
# A simulator just for Playback, so the ones you have open are left alone.
#   simulator.sh start ["iPhone 17"]   makes it if needed, starts it, prints its id
#   simulator.sh stop                  shuts it down, unless steps are being played on it
set -euo pipefail
name="Playback"

# The first one with exactly our name, on a version of iOS that's still installed.
ours() {
  xcrun simctl list devices available | sed -nE "s/^ +$name \(([0-9A-F-]{36})\) .*/\1/p" | head -1
}

case "${1:-}" in
  start)
    # Some agents run commands in a sandbox the Simulator can't be reached from.
    xcrun simctl list devices >/dev/null 2>&1 || { echo "Can't reach the Simulator. Either Xcode isn't set up, or this ran in a sandbox and has to run outside it." >&2; exit 2; }
    id=$(ours)
    if [ -z "$id" ]; then
      runtime=$(xcrun simctl list runtimes available | sed -nE 's/^iOS .* - (com\.apple\.CoreSimulator\.SimRuntime\.iOS[^ ]*).*/\1/p' | tail -1)
      [ -n "$runtime" ] || { echo "No iOS Simulator is installed. Add one in Xcode › Settings › Components." >&2; exit 2; }
      types=$(xcrun simctl list devicetypes)
      type=""
      for wanted in "${2:-}" "iPhone 17" "iPhone 16" "iPhone 15"; do
        [ -n "$wanted" ] || continue
        type=$(printf '%s\n' "$types" | grep -F "$wanted (" | sed -nE 's/.*\((com\.apple\.CoreSimulator\.SimDeviceType\.[^)]*)\).*/\1/p' | head -1)
        [ -n "$type" ] && id=$(xcrun simctl create "$name" "$type" "$runtime" 2>/dev/null) && break
        id=""
      done
      [ -n "$id" ] || { echo "Couldn't make a simulator. Try one of: $(printf '%s\n' "$types" | grep -oE '^iPhone [^(]*' | tail -4 | tr '\n' ',')" >&2; exit 2; }
    fi
    xcrun simctl bootstatus "$id" -b >/dev/null
    echo "$id"
    ;;
  stop)
    # The same lock play.sh holds while it plays. Held here too, so nobody starts as it's switched off.
    lock="${TMPDIR:-/tmp}/playback-player/lock"
    mkdir -p "$(dirname "$lock")"
    if ! mkdir "$lock" 2>/dev/null; then
      [ -s "$lock/pid" ] && ! kill -0 "$(cat "$lock/pid")" 2>/dev/null || exit 0
      rm -rf "$lock"
      mkdir "$lock" 2>/dev/null || exit 0
    fi
    echo $$ > "$lock/pid"
    trap 'rm -rf "$lock"' EXIT
    id=$(ours)
    [ -z "$id" ] || xcrun simctl shutdown "$id" 2>/dev/null || true
    ;;
  *)
    sed -n '2,4p' "$0" >&2; exit 64
    ;;
esac
