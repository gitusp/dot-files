---
name: nvim-upgrade
description: Upgrade Neovim itself, adapt this config to the new release, and replace plugins or custom Lua with features that the release now provides. Use whenever the user asks to upgrade or update Neovim or nvim, move to a new release such as 0.14, or asks what a new Nvim release lets them drop, including Japanese requests such as "neovimをアップグレード" or "nvim本体を上げて". For plugin updates alone, use nvim-plugin-update.
---

# Upgrade Neovim

Neovim comes from the Homebrew formula `neovim`. The config lives in `.config/nvim` of this repository, and `~/.config/nvim` links to it. The smoke check belongs to the **nvim-plugin-update** skill. Keep notes and logs in a scratch folder:

```sh
work=$(mktemp -d -t nvim-upgrade)
smoke=<this skill's folder>/../nvim-plugin-update/scripts/smoke.sh
```

## 1. Find the versions

```sh
nvim --version | head -1
brew update && brew info --json=v2 neovim | jq -r '.formulae[0].versions.stable'
```

If the installed version is the newest stable one, stop and say so.

## 2. Read the release notes

Read the notes of every release after the installed one, up to the target. A release tag holds that release's notes in `runtime/doc/news.txt`, the notes of each earlier minor release in `news-0.N.txt`, and the deprecations of every release in `deprecated.txt`:

```sh
for f in news.txt news-0.13.txt deprecated.txt; do
  gh api -H 'Accept: application/vnd.github.raw' "repos/neovim/neovim/contents/runtime/doc/$f?ref=v0.14.0" >"$work/$f"
done
```

A patch release lists its fixes in its GitHub release: `gh release view v0.14.1 -R neovim/neovim`.

From the notes, make two lists:

- What can break the config: breaking changes, removed features, deprecations, changed features, changed defaults, and renamed runtime plugins.
- What can replace a plugin or custom code: new features, new defaults, new options, and new built-in plugins.

## 3. Record the baseline

```sh
"$smoke" "$work/before"
```

## 4. Upgrade

```sh
brew upgrade neovim
nvim --version | head -1
```

Homebrew deletes the old version during the upgrade. Finish step 5 in the same session, so the user is not left with a config that fails to start.

## 5. Follow the release in the config

```sh
"$smoke" "$work/after"
diff "$work/before/summary.txt" "$work/after/summary.txt"
diff "$work/before/maps.txt" "$work/after/maps.txt"
```

Fix each new line at its cause. Rerun until the diffs show no new line that the config can fix. A new health check can fail only because Nvim runs headless. Report such a line, and leave it.

The smoke check runs only the code that startup, the opened files, and `:checkhealth` reach. Also search for each removed, renamed, or deprecated name on your first list: `rg -n '<name>' .config/nvim`. Search the plugins in `~/.local/share/nvim/lazy` too, and report what you find. Fix plugins with the **nvim-plugin-update** skill, review included. Do not run `:Lazy update`.

The config calls private and experimental APIs, such as `require('vim._core.ui2')`. These change without a deprecation notice. Find them with `rg -n 'vim\._' .config/nvim`, and check each one against the new runtime in `$VIMRUNTIME/lua`. Headless Nvim runs no UI code, so check UI APIs in Nvim with a UI attached.

## 6. Replace plugins and custom code with built-ins

1. List what each plugin does for this config, and what the custom code does: the virtual plugin specs in `.config/nvim/lua/plugins/`, the modules in `.config/nvim/lua/config/`, and `init.lua`. List the commands, keymaps, options, autocmds, and behaviors that the config uses. A plugin usually does more than the config uses. Only the used part has to be covered.
2. Match that list against your second list from step 2. Confirm each match in the new `:help`, in `$VIMRUNTIME/doc`.
3. Replace when the result is one plugin fewer or less code, and the built-in covers every used behavior. Keep the user's keymaps, the behavior they see, and the state they saved, such as sessions and files under `stdpath('data')`. To remove a plugin, delete its spec, run `nvim --headless '+Lazy! clean' +qa`, and check that `lazy-lock.json` no longer lists it.
4. Report a partial match as a candidate, with what the built-in lacks. Report a match on an experimental feature as a candidate too, unless the config already uses that feature.

Replacing lazy.nvim with `vim.pack` is a migration of its own. It drops lazy loading and the scripts of the nvim-plugin-update skill. Report it as a candidate, and do not do it here.

Run the smoke check from step 5 again after the replacements.

## 7. Report

Leave the changes uncommitted. Report:

- The version change.
- Each breaking change that hit the config, and its fix.
- Each changed default that the user will notice, even where the config needed no edit.
- Each replacement, and what the user sees differently, if anything.
- The candidates you left, each with its gap.
- The smoke diffs, and each new line you left with its reason.
