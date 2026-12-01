#!/usr/bin/env bash
# Run a second-opinion review with the Grok Build (Cursor) CLI, read only, in a throwaway copy of the branch.
# The copy is a snapshot of everything: commits, staged, unstaged and new files (not ignored ones).
# Usage: crosscheck.sh <base> <model> <out dir> <input file>...
#   check            only test that the CLI is installed and logged in
set -euo pipefail

skill_dir="$(cd "$(dirname "$0")/.." && pwd)"

if [ "${1:-}" = check ]; then
  command -v agent >/dev/null || { echo "The agent CLI is not installed (Grok Build / Cursor CLI)."; exit 1; }
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
  if out=$(cd "$tmp" && agent -p --trust --mode ask "Reply with the single word: ok" 2>&1) && [ -n "$out" ]; then
    echo "agent CLI works"
  else
    echo "agent CLI fails: $(echo "$out" | tail -1)"; echo "Try: agent logout && agent login"; exit 1
  fi
  exit 0
fi

[ $# -ge 3 ] || { echo "Usage: crosscheck.sh <base> <model> <out dir> <input file>..."; exit 1; }
base=$1 model=$2 out=$3; shift 3
mkdir -p "$out"; out=$(cd "$out" && pwd)
rm -f "$out"/progress.log "$out"/*.exit "$out"/*.md "$out"/*.jsonl "$out"/*.err "$out"/wrote-files.txt "$out"/ended
trap 'touch "$out/ended"' EXIT  # tells watch.sh the run is over, also when it fails
cd "$(git rev-parse --show-toplevel)"
git rev-parse -q --verify "$base^{commit}" >/dev/null || { echo "Unknown base: $base"; exit 1; }

# Snapshot the working tree into a commit, using a temporary index so the real one is untouched.
idx=$(mktemp)
cp "$(git rev-parse --git-path index)" "$idx"
GIT_INDEX_FILE=$idx git add -A
snap=$(git commit-tree "$(GIT_INDEX_FILE=$idx git write-tree)" -p HEAD -m "crosscheck snapshot")
rm -f "$idx"
mb=$(git merge-base "$base" "$snap")
real_before=$(git status --porcelain -uall | shasum)

wt="$(mktemp -d)/repo"
git worktree add --detach -q "$wt" "$snap"
cleanup() { git worktree remove --force "$wt" 2>/dev/null || true; touch "$out/ended"; }
trap cleanup EXIT

# Inputs the reviewer reads: the plan, intent, checks and so on, plus the diff.
mkdir -p "$wt/.crosscheck"
for f in "$@"; do [ -f "$f" ] && cp "$f" "$wt/.crosscheck/"; done
# Generated files and very large files (specs, data) stay out of the diff, so it fits the reviewer.
# They are listed in skipped.txt; the reviewer can still read them in the copy.
skip=()
: > "$wt/.crosscheck/skipped.txt"
while IFS= read -r f; do
  p="$wt/$f"; [ -f "$p" ] || continue
  if head -c 2000 "$p" | grep -q "DO NOT EDIT\|@generated" || [ "$(wc -c < "$p")" -gt 200000 ]; then
    skip+=(":(exclude)$f"); echo "$f" >> "$wt/.crosscheck/skipped.txt"
  fi
done < <(git diff --name-only "$mb" "$snap")
git diff "$mb" "$snap" -- . ${skip[@]+"${skip[@]}"} > "$wt/.crosscheck/diff.patch"
git diff --stat "$mb" "$snap" > "$wt/.crosscheck/diff-stat.txt"
echo "/.crosscheck/" >> "$(git -C "$wt" rev-parse --git-path info/exclude)"

for pass in correctness improve; do
  prompt=$(sed "s/{{BASE}}/$mb/g" "$skill_dir/prompt-$pass.md")
  ( cd "$wt" && agent -p --trust --mode ask --model "$model" --workspace "$wt" --output-format stream-json "$prompt" \
      2> "$out/$pass.err" | python3 -I "$skill_dir/scripts/progress.py" "$pass" "$out" "$wt" && rc=0 || rc=$?
    echo "$rc" > "$out/$pass.exit" ) &
done
wait

# The CLI's read-only modes are not fully trusted: report any file it wrote.
wrote=$(git -C "$wt" status --porcelain -uall)
if [ -n "$wrote" ]; then echo "$wrote" > "$out/wrote-files.txt"; echo "WARNING: the reviewer changed files in the copy (see wrote-files.txt). Nothing reached the real branch."; fi
[ "$(git status --porcelain -uall | shasum)" = "$real_before" ] || echo "WARNING: the real working tree changed during the run (you, or the reviewer). Check git status."

for pass in correctness improve; do
  echo "$pass: exit $(cat "$out/$pass.exit"), $(wc -c < "$out/$pass.md" | tr -d ' ') bytes -> $out/$pass.md"
done
echo "snapshot $snap, base $mb, model $model"
