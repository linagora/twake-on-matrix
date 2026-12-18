#!/bin/sh -ve
# Called from macos/. Same Sentry flow as the Android release: write the config into
# pubspec.yaml, build (obfuscated, in the fastlane lane), then upload the symbols.
test -n "$MACOS_CERTIFICATE_P12_BASE64" && test -n "$MACOS_PROVISIONING_PROFILE_BASE64" || {
  echo "::error::MACOS_CERTIFICATE_P12_BASE64 and MACOS_PROVISIONING_PROFILE_BASE64 are required: run macos-testflight.yaml once with seed_match=true"
  exit 1
}
(cd .. && ./scripts/configure-sentry.sh)
bundle exec fastlane beta
(cd .. && ./scripts/run-sentry.sh)
