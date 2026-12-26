#!/usr/bin/env bash
# Stage a module repo's */build*.toml package configs as
# config/90-ext-<repo>-<pkg><variant>.toml pinned to <sha>, printing each staged
# basename. With a changed-files list, only packages owning a changed file stage.
set -euo pipefail

repo="$1"
sha="$2"
changed="${3:-}"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Use git instead of REST + raw URLs to avoid API rate limits and CDN blips.
git -C "$work" init -q
git -C "$work" remote add origin "https://github.com/IceDOS/$repo.git"
git -C "$work" fetch -q --depth=1 origin "$sha"

tree=$(git -C "$work" ls-tree -r --name-only "$sha")
matches=$(grep -E '(^|/)build(-[^/]+)?\.toml$' <<<"$tree" || true)
[ -n "$matches" ] || exit 0

# Nesting-agnostic (apps: modules/<pkg>; hardware: modules/<group>/modules/<pkg>).
# The filename suffix names the variant: build-rc.toml -> <pkg>-rc.
while read -r bt; do
  dir=$(dirname "$bt")
  if [ -n "$changed" ] && [ -s "$changed" ]; then
    grep -q "^$dir/" "$changed" || continue
  fi
  fname=$(basename "$bt")
  variant=${fname#build}
  variant=${variant%.toml}
  target="config/90-ext-$repo-$(basename "$dir")$variant.toml"

  git -C "$work" show "$sha:$bt" >"$target"
  sed -i "s|url = \"github:icedos/$repo\"|url = \"github:icedos/$repo/$sha\"|" "$target"
  # A silent no-op sed would float the staged config to main, building content
  # nobody asked for.
  grep -q "github:icedos/$repo/$sha" "$target" ||
    { echo "pin to $sha failed for $target" >&2; rm -f "$target"; exit 1; }
  basename "$target"
done <<<"$matches"
