#!/bin/sh
# Usage: apply.sh <updates.jsonl> <plugin>...
# Moves each named plugin to its `to` commit from updates.jsonl with `Lazy restore`, runs its build hook, and rewrites
# the lockfile. Fails if any installed plugin ends at a commit other than the reviewed one or the lockfile one.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
updates=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
shift
OP=apply UPDATES=$updates NAMES="$*" "$here/nvim-run.sh"
printf '\nApplied %s.\n' "$*"
