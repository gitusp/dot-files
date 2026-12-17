#!/bin/sh
# Usage: smoke.sh <out-dir> [file...]
# Starts headless Nvim with the user's config, loads every plugin, opens each file (default: init.lua and a Markdown
# file), and runs :checkhealth. Writes stderr.txt, messages.txt, health.txt and maps.txt (every global mapping) to
# out-dir, then prints and saves the error and warning lines as summary.txt. Run it before and after a change, and
# diff the two summary.txt files and the two maps.txt files.
set -eu
mkdir -p "$1"
out=$(cd "$1" && pwd)
shift
if [ $# -eq 0 ]; then
  printf '# Smoke\n\n- [ ] item\n\n| a | b |\n|---|---|\n| 1 | 2 |\n' >"$out/smoke.md"
  set -- "$(nvim --headless -u NONE -c 'lua io.stdout:write(vim.fn.stdpath("config"))' -c 'qa!')/init.lua" "$out/smoke.md"
fi
files=$(for f in "$@"; do (cd "$(dirname "$f")" && echo "$(pwd)/$(basename "$f")"); done)
smoke=$(cd "$(dirname "$0")" && pwd)/smoke.lua
OUT=$out FILES=$files nvim --headless \
  -c "lua local ok, err = pcall(dofile, [[$smoke]]) if not ok then io.stderr:write(tostring(err), '\n') end" \
  -c 'qa!' >/dev/null 2>"$out/stderr.txt" || true
{
  grep -E '^- .*(WARNING|ERROR)' "$out/health.txt" | sed 's/^/health.txt: /' || true
  for f in stderr messages; do
    grep -E 'E[0-9]+:|[Ee]rror|[Ww]arn|[Dd]eprecat|stack traceback' "$out/$f.txt" | sed "s/^/$f.txt: /" || true
  done
} >"$out/summary.txt"
cat "$out/summary.txt"
echo "$(wc -l <"$out/summary.txt" | tr -d ' ') error or warning lines. Logs in $out."
