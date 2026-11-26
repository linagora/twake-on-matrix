#!/usr/bin/env bash
# Prints the nightly tag to create on HEAD, or nothing if HEAD already has one.
# Creates and pushes nothing. NIGHTLY_STAMP overrides the UTC minute stamp.
set -euo pipefail

if [ -n "$(git tag --points-at HEAD --list 'v*-nightly.*')" ]; then
  exit 0
fi

# Highest stable release of the repository, even if not reachable from HEAD.
latest=$(git tag --list | sed 's/^v//' | { grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' || true; } | sort -V | tail -n 1)
if [ -z "$latest" ]; then
  echo "nightly-tag: no stable release tag found" >&2
  exit 1
fi

IFS=. read -r major minor patch <<<"$latest"
echo "v$major.$minor.$((patch + 1))-nightly.${NIGHTLY_STAMP:-$(date -u +%Y%m%d%H%M)}"
