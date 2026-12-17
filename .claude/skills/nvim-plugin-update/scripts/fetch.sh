#!/bin/sh
# Usage: fetch.sh <updates.jsonl>
# Fetches every lazy.nvim plugin and checks nothing out, so no new plugin code runs. Writes one line per installed git
# plugin: {"name","dir","url","from","to","build"}, with `to` equal to `from` when it has no update. Fails if an
# installed plugin is not at its lockfile commit.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
: >"$1"
OP=fetch OUT=$(cd "$(dirname "$1")" && pwd)/$(basename "$1") "$here/nvim-run.sh"
echo "$(jq -s 'map(select(.from != .to)) | length' "$1") of $(wc -l <"$1" | tr -d ' ') plugins have updates. Listed in $1."
