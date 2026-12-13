#!/usr/bin/env bash
# Fails when a release version bumps less than its commits require, or is not
# the exact next version of the previous stable tag. A bigger bump is allowed.
# Required bump: breaking (type!: or BREAKING CHANGE footer) = major, feat = minor, else patch.
# Usage: check-semver-bump.sh <version, with optional v and -rc/-nightly suffix> [ref=HEAD]
set -euo pipefail

version=${1:-}
ref=${2:-HEAD}

fail() {
  echo "::error::$1"
  exit 1
}

[[ $version =~ ^v?([0-9]+)\.([0-9]+)\.([0-9]+)(-.+)?$ ]] || fail "Not a version: '$version'"
version="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.${BASH_REMATCH[3]}"

# Highest stable tag below the version; rc and nightly tags are skipped. Reachability
# is no test: release tags often sit on side branches that main never merges.
# Sorted by version, not by name: `sort -V` puts every unprefixed tag before a `v` one.
previous_tag() {
  git tag --list | grep -E '^v?[0-9]+\.[0-9]+\.[0-9]+$' |
    while read -r tag; do
      [ "$(printf '%s\n%s\n' "${tag#v}" "$version" | sort -V | head -n 1)" = "${tag#v}" ] &&
        [ "${tag#v}" != "$version" ] && echo "${tag#v} $tag"
    done | sort -V | tail -n 1 | cut -d ' ' -f 2 || true
}

# Rank of the bump a commit asks for: 3 major, 2 minor, 1 patch.
commit_rank() {
  local subject body bang='^[a-z]+(\([^)]*\))?!:' feat='^feat(\([^)]*\))?:'
  subject=$(git log -1 --format=%s "$1")
  body=$(git log -1 --format=%b "$1")
  if [[ $subject =~ $bang ]] || grep -qE '^BREAKING[ -]CHANGE: ' <<<"$body"; then
    echo 3
  elif [[ $subject =~ $feat ]]; then
    echo 2
  else
    echo 1
  fi
}

# Rank of the bump from $1 to $2 (both X.Y.Z); 0 when it is not the exact next version.
actual_rank() {
  local a b c x y z
  IFS=. read -r a b c <<<"$1"
  IFS=. read -r x y z <<<"$2"
  if [ "$x" -eq $((a + 1)) ] && [ "$y" -eq 0 ] && [ "$z" -eq 0 ]; then echo 3
  elif [ "$x" -eq "$a" ] && [ "$y" -eq $((b + 1)) ] && [ "$z" -eq 0 ]; then echo 2
  elif [ "$x" -eq "$a" ] && [ "$y" -eq "$b" ] && [ "$z" -eq $((c + 1)) ]; then echo 1
  else echo 0
  fi
}

# Next version after $1 (X.Y.Z) for a bump of rank $2.
next_version() {
  local a b c
  IFS=. read -r a b c <<<"$1"
  case $2 in
    3) echo "$((a + 1)).0.0" ;;
    2) echo "$a.$((b + 1)).0" ;;
    *) echo "$a.$b.$((c + 1))" ;;
  esac
}

names=(invalid patch minor major)

previous=$(previous_tag)
if [ -z "$previous" ]; then
  fail "No stable tag below $version: fetch the tags (fetch-depth: 0)"
fi

required=1
commits=$(git rev-list --no-merges "$previous..$ref")
for commit in $commits; do
  rank=$(commit_rank "$commit")
  [ "$rank" -le "$required" ] || required=$rank
done

actual=$(actual_rank "${previous#v}" "$version")
if [ "$actual" -eq 0 ]; then
  fail "$version is not the next version of $previous (expected a patch, minor or major bump)"
fi

echo "$previous -> $version: required ${names[$required]}, actual ${names[$actual]}"
if [ "$actual" -lt "$required" ]; then
  for commit in $commits; do
    [ "$(commit_rank "$commit")" -eq "$required" ] && echo "  $(git log -1 --format=%s "$commit")"
  done
  fail "$version is a ${names[$actual]} bump since $previous but the commits require a ${names[$required]} bump: set the version to $(next_version "${previous#v}" "$required")"
fi
