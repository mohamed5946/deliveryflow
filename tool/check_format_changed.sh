#!/usr/bin/env bash
# Elite-perf format gate: dart format check on ADDED Dart files.
#
# The legacy tree is not dart-format clean today (formatting the
# two screens this branch touches would churn ~400 lines of pure
# reflow and bury the real change). Gating every touched file
# would therefore fail on pre-existing style, not on the change
# under review. This gate checks files ADDED vs a base ref
# (default: merge-base with origin/main, else HEAD~1) — new code
# must be formatted from day one — and reports touched legacy
# files as skipped so the gap stays visible, not hidden.
#
# Usage: tool/check_format_changed.sh [base-ref]
set -euo pipefail

base="${1:-}"
if [[ -z "$base" ]]; then
  if git rev-parse --verify -q origin/v27-41-test >/dev/null; then
    base=$(git merge-base HEAD origin/v27-41-test)
  elif git rev-parse --verify -q origin/main >/dev/null; then
    base=$(git merge-base HEAD origin/main)
  else
    base="HEAD~1"
  fi
fi

# Changed, still-existing Dart files under lib/ and test/.
mapfile -t files < <(
  git diff --name-only --diff-filter=A "$base"...HEAD -- 'lib/*.dart' 'test/*.dart' 'lib/**/*.dart' 'test/**/*.dart' \
    | sort -u
)
# Also include untracked (new, uncommitted) files when run locally.
mapfile -t dirty < <(
  git ls-files --others --exclude-standard -- lib test | grep '\.dart$' || true
)
files+=("${dirty[@]}")
# Touched legacy files: reported, not gated (see header).
mapfile -t touched < <(
  git diff --name-only --diff-filter=M "$base"...HEAD -- 'lib/*.dart' 'test/*.dart' 'lib/**/*.dart' 'test/**/*.dart' | sort -u
)
if [[ "${#touched[@]}" -gt 0 ]]; then
  echo "FORMAT GATE: touched legacy Dart file(s) skipped (not format-clean tree):"
  printf '  %s\n' "${touched[@]}"
fi

# De-duplicate and drop missing files.
declare -A seen=()
existing=()
for f in "${files[@]}"; do
  [[ -n "$f" && -f "$f" ]] || continue
  [[ -n "${seen[$f]:-}" ]] && continue
  seen[$f]=1
  existing+=("$f")
done

if [[ "${#existing[@]}" -eq 0 ]]; then
  echo "FORMAT GATE: no added Dart files vs $base — nothing to check."
  exit 0
fi

echo "FORMAT GATE: checking ${#existing[@]} added Dart file(s) vs $base"
printf '  %s\n' "${existing[@]}"
dart format --output=none --set-exit-if-changed "${existing[@]}"
echo "FORMAT GATE PASS"
