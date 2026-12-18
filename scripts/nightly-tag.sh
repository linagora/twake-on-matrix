#!/usr/bin/env bash
# Prints the nightly tag to create on HEAD, or nothing if HEAD already has one.
# Creates and pushes nothing. NIGHTLY_STAMP overrides the UTC minute stamp.
set -euo pipefail

if [ -n "$(git tag --points-at HEAD --list 'v*-nightly.*')" ]; then
  exit 0
fi

# Even tags not reachable from HEAD count. A stable X.Y.Z gives X.Y.(Z+1); an
# rc of a version with no stable tag yet gives its own version, so that
# nightlies of an rc period are not older than the rc.
tags=$(git tag --list | sed 's/^v//')
stable=$({ grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' || true; } <<<"$tags" | sort)
rc=$(sed -nE 's/^([0-9]+\.[0-9]+\.[0-9]+)-rc[0-9]+$/\1/p' <<<"$tags" | sort -u)
next=$(
  {
    while IFS=. read -r major minor patch; do
      [ -n "$major" ] && echo "$major.$minor.$((patch + 1))"
    done <<<"$stable"
    comm -23 <(echo "$rc") <(echo "$stable")
  } | { grep . || true; } | sort -V | tail -n 1
)
if [ -z "$next" ]; then
  echo "nightly-tag: no stable or rc release tag found" >&2
  exit 1
fi

echo "v$next-nightly.${NIGHTLY_STAMP:-$(date -u +%Y%m%d%H%M)}"
