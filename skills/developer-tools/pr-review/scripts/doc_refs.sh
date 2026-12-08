#!/usr/bin/env bash
# List the code names, file names, and repo paths in backticks, in the given doc files,
# that no longer exist in the repo. Each hit is a lead: the doc may describe code that
# was renamed or removed. A name that still exists anywhere else is not reported, and a
# path with an extension no file in this repo has (another repo's path) is skipped.
#
# Usage: doc_refs.sh [--rev <rev>] [--include-docs] <doc file>...
#   --rev           revision to check against (default: HEAD)
#   --include-docs  also search Markdown and other doc files, for a repo whose code is
#                   itself Markdown (a prompt library). By default only non-doc files
#                   are searched for names, so one stale doc can't vouch for another.
# Doc paths are relative to the repo root; run from anywhere inside the repo.
# Prints "<doc>:<line> (§ <heading>): `<name>` …" per stale name, then a summary.
# Exit 0 either way.
set -euo pipefail

usage() { sed -n '2,14p' "$0" >&2; exit 2; }
rev=HEAD; include_docs=""; docs=()
while [ $# -gt 0 ]; do
  case "$1" in
    --rev) rev="${2:-}"; [ -n "$rev" ] || usage; shift 2 ;;
    --include-docs) include_docs=1; shift ;;
    -h|--help) usage ;;
    *) docs+=("$1"); shift ;;
  esac
done
[ ${#docs[@]} -gt 0 ] || usage
cd "$(git rev-parse --show-toplevel)"
git rev-parse -q --verify "$rev^{commit}" >/dev/null || { echo "error: unknown revision $rev" >&2; exit 1; }

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

pathspec=(-- .)
if [ -z "$include_docs" ]; then
  for ext in md mdx markdown rst adoc txt; do pathspec+=(":(exclude,glob)**/*.$ext"); done
else
  for d in "${docs[@]}"; do pathspec+=(":(exclude)$d"); done
fi

git ls-tree -r --name-only "$rev" > "$tmp/files"
awk -F/ '{ print $NF }' "$tmp/files" | sort -u > "$tmp/basenames"
awk -F/ '$NF ~ /\./ { n = split($NF, p, "."); print p[n] }' "$tmp/files" | sort -u > "$tmp/exts"

# 1. Backtick spans outside fenced blocks: first line, count, and the heading above.
for d in "${docs[@]}"; do
  [ -f "$d" ] || { echo "warning: $d not found, skipped" >&2; continue; }
  awk -v doc="$d" '
    /^[[:space:]]*(```|~~~)/ { fence = !fence; next }
    fence { next }
    /^#+ / { h = $0; sub(/^#+ +/, "", h); if (length(h) > 48) h = substr(h, 1, 45) "..." }
    { s = $0
      while (match(s, /`[^`]+`/)) {
        t = substr(s, RSTART + 1, RLENGTH - 2); s = substr(s, RSTART + RLENGTH)
        if (!(t in first)) { first[t] = FNR; head[t] = h; order[++n] = t }
        count[t]++
      } }
    END { for (i = 1; i <= n; i++) { t = order[i]; printf "%s\t%d\t%d\t%s\t%s\n", doc, first[t], count[t], head[t], t } }
  ' "$d"
done > "$tmp/spans"

has_ext() { grep -qxF -- "${1##*.}" "$tmp/exts"; }

# 2. Classify each span: a path, a file name, a code name, or prose (skipped).
#    A code name has an underscore, a dot, a trailing (), or a camelCase hump; a plain
#    word such as `ended` or `Exception` is prose.
ident='^[A-Za-z_$][A-Za-z0-9_$]*(\.[A-Za-z_$][A-Za-z0-9_$]*)*(\(\))?$'
: > "$tmp/names"; : > "$tmp/paths"; : > "$tmp/filenames"
while IFS=$'\t' read -r doc line count head tok; do
  case "$tok" in *://*|/*|*' '*|*'*'*|*'<'*|*'{'*|*'$'*|*..*) continue ;; esac
  row=$(printf '%s\t%s\t%s\t%s' "$doc" "$line" "$count" "$head")
  if [[ "$tok" == */* ]]; then
    [[ "$tok" =~ ^[A-Za-z0-9_./@+-]+$ ]] || continue
    # A path needs a trailing slash or an extension this repo uses; branch names,
    # design tokens, and other repos' paths have neither.
    if [[ "$tok" == */ ]] || { [[ "${tok##*/}" == *.* ]] && has_ext "$tok"; }; then
      printf '%s\t%s\n' "$row" "${tok%/}" >> "$tmp/paths"
    fi
  elif [[ "$tok" != *'()' && "$tok" == *.* ]] && has_ext "$tok" && [[ "$tok" =~ ^[A-Za-z0-9_.@+-]+$ ]]; then
    printf '%s\t%s\n' "$row" "$tok" >> "$tmp/filenames"
  elif [[ "$tok" =~ $ident ]]; then
    name="${tok%()}"
    if [[ ${#name} -ge 3 && ( "$tok" == *'()' || "$name" == *_* || "$name" == *.* || "$name" =~ [a-z0-9][A-Z] ) ]]; then
      printf '%s\t%s\n' "$row" "$name" >> "$tmp/names"
    fi
  fi
done < "$tmp/spans"

# snake_case -> camelCase, for a name a serializer renames (`completed_at` -> `completedAt`).
camel() { awk -F_ '{ s = $1; for (i = 2; i <= NF; i++) s = s toupper(substr($i, 1, 1)) substr($i, 2); print s }' <<<"$1"; }

# 3. One git grep pass for every single word: each name, each part of a dotted name,
#    and the camelCase form of each snake_case word.
cut -f5 "$tmp/names" | tr '.' '\n' | grep -v '^$' | sort -u > "$tmp/words" || true
while read -r w; do
  [[ "$w" =~ ^[a-z][a-z0-9]*(_[a-z0-9]+)+$ ]] && camel "$w"
done < "$tmp/words" > "$tmp/camel"
cat "$tmp/words" "$tmp/camel" | sort -u > "$tmp/patterns"
: > "$tmp/found"
if [ -s "$tmp/patterns" ]; then
  git grep -h -o -w -F -f "$tmp/patterns" "$rev" "${pathspec[@]}" 2>/dev/null | sort -u > "$tmp/found" || true
fi
found() {
  grep -qxF -- "$1" "$tmp/found" && return 0
  [[ "$1" =~ ^[a-z][a-z0-9]*(_[a-z0-9]+)+$ ]] && grep -qxF -- "$(camel "$1")" "$tmp/found"
}

hits=0
report() {
  local where="$1:$2"; [ -n "$4" ] && where="$where (§ $4)"
  printf '%s\t%s\t%s\n' "$1" "$2" "$where: \`$5\` $6${3:+ ($3 mentions)}" >> "$tmp/report"
  hits=$((hits + 1))
}
: > "$tmp/report"
while IFS=$'\t' read -r doc line count head name; do
  [ "$count" -gt 1 ] || count=""
  if [[ "$name" != *.* ]]; then
    found "$name" || report "$doc" "$line" "$count" "$head" "$name" "not found at $rev"
    continue
  fi
  missing=""
  IFS=. read -ra parts <<<"$name"
  for p in "${parts[@]}"; do found "$p" || missing="$missing $p"; done
  if [ -n "$missing" ]; then
    report "$doc" "$line" "$count" "$head" "$name" "not found at $rev; missing:$missing"
  elif [[ "$name" =~ ^[_a-z] ]] && ! git grep -q -w -F -e "$name" "$rev" "${pathspec[@]}" 2>/dev/null; then
    # A lowercase receiver is a member chain the code would write as is. An uppercase
    # one (`Type.member`) is doc notation, fine once each part exists.
    report "$doc" "$line" "$count" "$head" "$name" "not found as written at $rev, though each part exists; check by hand"
  fi
done < "$tmp/names"

while IFS=$'\t' read -r doc line count head tok; do
  [ "$count" -gt 1 ] || count=""
  grep -qxF -- "$tok" "$tmp/basenames" || [ -e "$tok" ] || [ -e "$(dirname "$doc")/$tok" ] ||
    report "$doc" "$line" "$count" "$head" "$tok" "no file with this name at $rev"
done < "$tmp/filenames"

# A path counts when a tracked path equals it, ends with it, or holds it as a folder,
# because docs often write paths relative to a feature or package folder.
while IFS=$'\t' read -r doc line count head p; do
  [ "$count" -gt 1 ] || count=""
  awk -v p="$p" 'BEGIN { f = 0 }
    $0 == p || substr($0, length($0) - length(p)) == "/" p || index($0, p "/") == 1 || index($0, "/" p "/") { f = 1; exit }
    END { exit !f }' "$tmp/files" && continue
  [ -e "$p" ] || [ -e "$(dirname "$doc")/$p" ] ||
    report "$doc" "$line" "$count" "$head" "$p" "path not found at $rev"
done < "$tmp/paths"

sort -t $'\t' -k1,1 -k2,2n "$tmp/report" | cut -f3
if [ "$hits" -eq 0 ]; then echo "doc_refs: no stale references"; else echo "doc_refs: $hits stale reference(s)"; fi
