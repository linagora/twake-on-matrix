#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
swiftc -o "$out/notification_text_tests" ios/NSE/Sources/NotificationText.swift ios/NSE/Tests/NotificationTextTests/main.swift
"$out/notification_text_tests"
