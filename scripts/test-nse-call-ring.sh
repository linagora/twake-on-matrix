#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
swiftc -o "$out/call_ring_tests" ios/NSE/Sources/CallRing.swift ios/NSE/Tests/CallRingTests/main.swift
"$out/call_ring_tests"
