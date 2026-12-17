#!/bin/bash
# Usage: scan.sh <updates.jsonl>
# Prints a triage report for each pending update from fetch.sh: signals of a compromised release and the added lines
# worth reading first. Ends with the plugins without updates whose repository moved or was archived. It reads git
# objects and the GitHub API only, and runs no plugin code. A clean report is not a verdict. Read the diff anyway.
set -euo pipefail
max_hits=25

export PATTERNS='
exec	vim\.system|jobstart|termopen|io\.popen|os\.execute|fn\.system|systemlist|spawn\(
network	https?://|curl|wget|vim\.net|socket|tcp_connect|getaddrinfo
dynamic-code	loadstring|(^|[^a-z_.:])load\(|dofile|loadfile|string\.char|\\x[0-9a-f][0-9a-f]|\\[0-9][0-9][0-9]|base64|fromhex|from_hex|setfenv|getfenv|debug\.
secrets	getenv|vim\.env|\.ssh|\.aws|\.gnupg|\.netrc|keychain|token|secret|passw|credential|cookie
file-write	writefile|io\.open|fs_write|fs_open|fs_rename|fs_unlink|os\.remove|os\.rename|delete\(
injection	ignore (all |any )?(previous|prior|above)|disregard|system prompt|as an ai|you are (an? )?(ai|assistant|llm|agent)|claude|chatgpt|reviewer|security review'
injection=$(grep '^injection' <<<"$PATTERNS")

lower() { tr '[:upper:]' '[:lower:]' <<<"$1"; }

urls() { grep -oE 'https?://[A-Za-z0-9._~:/?#@!$&*+,;=%-]+' | sort -u; }

added_lines() {
  git -C "$1" diff -U0 --no-color --no-ext-diff "$2..$3" | awk '
    /^\+\+\+ / { file = substr($0, 7); next }
    /^@@/ { split($3, a, ","); line = substr(a[1], 2) + 0; next }
    /^\+/ { print file "\t" line "\t" substr($0, 2); line++ }'
}

commit_messages() {
  git -C "$1" rev-list "$2..$3" | while read -r hash; do
    git -C "$1" log -1 --format=%B "$hash" | awk -v c="commit ${hash:0:12}" '{ print c "\t" NR "\t" $0 }'
  done
}

scan_patterns() {
  awk -F '\t' -v max="$max_hits" '
    BEGIN {
      n = split(ENVIRON["PATTERNS"], rows, "\n")
      for (i = 1; i <= n; i++) if (rows[i] != "") { split(rows[i], kv, "\t"); names[++k] = kv[1]; res[k] = kv[2] }
    }
    {
      text = $3; low = tolower(text)
      for (i = 1; i <= k; i++) if (low ~ res[i]) hit(names[i], $1 ":" $2 ": " text)
      if (length(text) > 400) hit("long-line", $1 ":" $2 ": " length(text) " chars")
    }
    function hit(name, msg) {
      count[name]++
      if (count[name] <= max) out[name] = out[name] "    " substr(msg, 1, 220) "\n"
    }
    END {
      for (name in count) {
        printf "  %s (%d)\n%s", name, count[name], out[name]
        if (count[name] > max) printf "    ... %d more\n", count[name] - max
      }
    }'
}

repo_flags() {
  [[ $1 =~ github\.com[:/]([^/]+/[^/]+)$ ]] || return 0
  local repo=${BASH_REMATCH[1]%.git} info full_name archived
  if ! info=$(gh api "repos/$repo" --jq '[.full_name, .archived] | @tsv' 2>/dev/null); then
    echo "could not query GitHub for $repo: check the owner and archive state by hand"
    return 0
  fi
  IFS=$'\t' read -r full_name archived <<<"$info"
  [[ $(lower "$full_name") == $(lower "$repo") ]] || echo "repository moved: $repo now resolves to $full_name"
  [[ $archived == true ]] && echo "repository is archived"
  return 0
}

quiet=()
while IFS= read -r update; do
  name=$(jq -r .name <<<"$update")
  dir=$(jq -r .dir <<<"$update")
  url=$(jq -r .url <<<"$update")
  from=$(jq -r .from <<<"$update")
  to=$(jq -r .to <<<"$update")
  build=$(jq -r '.build // "none"' <<<"$update")

  flags=()
  while IFS= read -r flag; do flags+=("$flag"); done < <(repo_flags "$url")
  if [[ $from == "$to" ]]; then
    for flag in ${flags[@]+"${flags[@]}"}; do quiet+=("$name: $flag"); done
    continue
  fi

  total=$(git -C "$dir" rev-list --count "$from..$to")
  echo "## $name"
  echo "url: $url"
  echo "range: ${from:0:12}..${to:0:12}, $total commits,$(git -C "$dir" diff --shortstat "$from..$to")"
  echo "build hook in the spec: $build"

  git -C "$dir" merge-base --is-ancestor "$from" "$to" ||
    flags+=("history rewritten: $from is not an ancestor of $to")

  known=$(git -C "$dir" log --format='%an%n%ae' "$from" | sort -u)
  new_authors=$(git -C "$dir" log --format='%an <%ae>' "$from..$to" | sort | uniq -c |
    while read -r n who; do
      email=${who##*<}; email=${email%>}
      grep -qxF "$email" <<<"$known" || grep -qxF "${who% <*}" <<<"$known" || echo "$who ($n)"
    done)
  if [[ -n $new_authors ]]; then
    count=$(wc -l <<<"$new_authors" | tr -d ' ')
    more=""
    ((count > 5)) && more="; ..."
    flags+=("$count authors new to this repository: $(head -n 5 <<<"$new_authors" | paste -sd ';' -)$more")
  fi

  changed=$(git -C "$dir" diff --name-only "$from..$to")
  runtime=$(grep -E '^(lua|plugin|after|autoload|colors|compiler|ftdetect|ftplugin|indent|keymap|lsp|parser|queries|rplugin|syntax)/|^[^/]*\.(lua|vim)$' <<<"$changed" || true)

  lazy_runs=$(grep -E '^(build\.lua|build/init\.lua|lazy\.lua|pkg\.json|[^/]*\.rockspec)$' <<<"$changed" || true)
  [[ -n $lazy_runs ]] && flags+=("changed files that lazy.nvim runs or reads as a spec on update: $(paste -sd ' ' - <<<"$lazy_runs")")
  for f in build.lua build/init.lua; do
    git -C "$dir" cat-file -e "$to:$f" 2>/dev/null && flags+=("lazy.nvim runs $f after every update of this plugin")
  done
  if [[ $build != none && $build != '":'* ]]; then
    build_files=$(grep -E '(^|/)(Makefile|CMakeLists\.txt|Cargo\.toml|build\.zig|package\.json|[^/]*\.(sh|mk|cmake))$' <<<"$changed" || true)
    [[ -n $build_files ]] && flags+=("changed build files that the build hook $build can run: $(paste -sd ' ' - <<<"$build_files")")
  fi
  startup=$(grep -E '^(plugin|ftdetect|after/plugin|after/ftdetect)/' <<<"$changed" || true)
  [[ -n $startup ]] && flags+=("changed files that Nvim sources at startup: $(paste -sd ' ' - <<<"$startup")")
  binary=$(git -C "$dir" diff --numstat "$from..$to" | awk -F '\t' '$1 == "-" { print $3 }')
  [[ -n $binary ]] && flags+=("binary files: $(paste -sd ' ' - <<<"$binary")")
  submodules=$(git -C "$dir" diff --raw "$from..$to" | awk '$1 ~ /160000/ || $2 ~ /160000/ { print $NF }'; grep -x .gitmodules <<<"$changed" || true)
  [[ -n $submodules ]] && flags+=("submodules changed: $(paste -sd ' ' - <<<"$submodules")")
  if [[ -n $runtime ]]; then
    set -f; IFS=$'\n'; runtime_files=($runtime); IFS=$' \t\n'; set +f
    runtime_diff=$(git -C "$dir" diff -U0 --no-color --no-ext-diff "$from..$to" -- "${runtime_files[@]}")
    removed=$(grep -E '^-' <<<"$runtime_diff" | grep -vE '^---' | urls || true)
    added=$(grep -E '^\+' <<<"$runtime_diff" | grep -vE '^\+\+\+' | urls || true)
    new_urls=$(comm -13 <(echo "$removed") <(echo "$added") | grep . || true)
    [[ -n $new_urls ]] && flags+=("URLs new to files Nvim can load: $(head -n 10 <<<"$new_urls" | paste -sd ' ' -)")
  fi

  echo "flags:"
  if ((${#flags[@]})); then printf '  - %s\n' "${flags[@]}"; else echo "  none"; fi

  echo "commits:"
  git -C "$dir" log --format='  %h %an: %s' "$from..$to" | head -n 40
  ((total > 40)) && echo "  ... $((total - 40)) more: git -C $dir log --format='%h %an: %s' $from..$to"

  echo "changed files that Nvim can load: $(grep -c . <<<"$runtime" || true) of $(grep -c . <<<"$changed" || true)"
  [[ -n $runtime ]] && echo "  git -C $dir diff $from..$to -- $(awk -F / '{ print ($2 == "" ? $1 : $1 "/") }' <<<"$runtime" | sort -u | paste -sd ' ' -)"

  echo "added lines that match a pattern:"
  added_lines "$dir" "$from" "$to" | scan_patterns
  echo "commit messages that match the injection pattern:"
  commit_messages "$dir" "$from" "$to" | PATTERNS=$injection scan_patterns
  echo "full diff: git -C $dir diff $from..$to"
  echo
done <"$1"

echo "## Plugins without updates"
if ((${#quiet[@]})); then printf -- '- %s\n' "${quiet[@]}"; else echo "No repository moved or archived."; fi
