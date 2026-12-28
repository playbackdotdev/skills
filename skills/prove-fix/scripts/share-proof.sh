#!/bin/bash
# Puts before and after where a GitHub pull request can show them, and prints the lines to paste in it.
#   share-proof.sh <report id> <before folder> <after folder>
# Run it in the project. The files go on a branch of their own, playback-proof, which is never merged:
# your code's history and the folder you're working in aren't touched.
set -euo pipefail
[ $# -eq 3 ] && [ -d "$2" ] && [ -d "$3" ] || { sed -n '2,5p' "$0" >&2; exit 64; }
report=$1
[[ "$report" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "That isn't a report's id." >&2; exit 64; }
branch=playback-proof
remote=$(git remote get-url origin)
web=$(printf '%s' "$remote" | sed -nE 's#^(git@|ssh://git@|https://([^@/]*@)?)github\.com[:/]([^/]+/[^/]+)$#https://github.com/\3#p' | sed 's/\.git$//')

index=$(mktemp -u "${TMPDIR:-/tmp}/playback-index.XXXXXX")
trap 'rm -f "$index"' EXIT
for try in 1 2 3; do
  parent=""
  if git fetch -q origin "+refs/heads/$branch:refs/playback/proof" 2>/dev/null; then parent=$(git rev-parse refs/playback/proof); fi
  rm -f "$index"
  if [ -n "$parent" ]; then GIT_INDEX_FILE=$index git read-tree "$parent"; else GIT_INDEX_FILE=$index git read-tree --empty; fi
  for when in before after; do
    folder=$2; [ "$when" = after ] && folder=$3
    for file in screen.png recording.mp4; do
      [ -s "$folder/$file" ] || continue
      GIT_INDEX_FILE=$index git update-index --add --cacheinfo "100644,$(git hash-object -w "$folder/$file"),$report/$when.${file##*.}"
    done
  done
  tree=$(GIT_INDEX_FILE=$index git write-tree)
  commit=$(git commit-tree "$tree" ${parent:+-p "$parent"} -m "Before and after for $report")
  if git push -q origin "$commit:refs/heads/$branch" 2>/dev/null; then pushed=yes; break; fi
done
git update-ref -d refs/playback/proof 2>/dev/null || true
[ "${pushed:-}" = yes ] || { echo "Couldn't push the $branch branch." >&2; exit 1; }

if [ -n "$web" ]; then
  at="$web/blob/$commit/$report"
  echo "| Before | After |"
  echo "| --- | --- |"
  echo "| <img src=\"$at/before.png?raw=true\" width=\"260\"> | <img src=\"$at/after.png?raw=true\" width=\"260\"> |"
  # GitHub's page for a video has no player, so these download it.
  echo "| [Download the video]($at/before.mp4?raw=true) | [Download the video]($at/after.mp4?raw=true) |"
else
  echo "On the $branch branch, in $report/: before.png, before.mp4, after.png and after.mp4."
fi
