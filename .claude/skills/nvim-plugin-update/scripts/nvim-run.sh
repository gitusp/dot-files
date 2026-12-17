#!/bin/sh
# lazy.nvim prints its progress to stdout, so stdout goes to /dev/null.
set -eu
ops=$(cd "$(dirname "$0")" && pwd)/lazy-ops.lua
nvim --headless \
  -c "lua local ok, err = pcall(dofile, [[$ops]]) if not ok then io.stderr:write(tostring(err), '\n') vim.cmd('cquit 1') end" \
  -c 'qa!' >/dev/null
