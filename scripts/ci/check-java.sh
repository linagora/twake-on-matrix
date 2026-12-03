#!/usr/bin/env bash
# Fails unless JAVA_HOME holds the given Java major version.
# setup-java can exit green without installing anything; Gradle then runs on
# the Java of the runner image.
# Usage: check-java.sh <major>
set -euo pipefail

expected=$1

fail() {
  echo "::error::Expected Java $expected: $1"
  exit 1
}

[ -n "${JAVA_HOME:-}" ] || fail "JAVA_HOME is not set, Setup Java installed nothing"
[ -x "$JAVA_HOME/bin/java" ] || fail "no java in JAVA_HOME ($JAVA_HOME)"

output=$("$JAVA_HOME/bin/java" -version 2>&1) || fail "java -version failed"
# JAVA_TOOL_OPTIONS adds a "Picked up ..." line before the version.
version=$(grep -m1 ' version "' <<<"$output") || version=${output%%$'\n'*}
[[ $version =~ version\ \"${expected}[.\"] ]] || fail "found $version"

echo "$version"
