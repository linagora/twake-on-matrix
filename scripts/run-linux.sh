#!/usr/bin/env bash
# Builds and runs Twake Chat on Linux (a desktop or WSL 2 with WSLg).
#
# Usage (from the repository root):
#   ./scripts/run-linux.sh             # debug, with hot reload
#   ./scripts/run-linux.sh --release   # release build, then launch it
#
# Requirements (see README, "Linux"):
#   - the apt packages of the README
#   - Flutter of the version in .fvmrc, on the PATH or installed with fvm
#   - Rust (vodozemac): https://rustup.rs
set -euo pipefail
cd "$(dirname "$0")/.."

release=false
case "${1:-}" in
  '') ;;
  --release) release=true ;;
  *) echo "Unknown option: $1" >&2; exit 2 ;;
esac

wanted=$(sed -n 's/.*"flutter": *"\([^"]*\)".*/\1/p' .fvmrc)

# Flutter: the fvm copy of the pinned version first, then the PATH.
if [ -x "$HOME/fvm/versions/$wanted/bin/flutter" ]; then
  export PATH="$HOME/fvm/versions/$wanted/bin:$PATH"
fi
# rustup installs cargo here without always adding it to the PATH.
if [ -d "$HOME/.cargo/bin" ]; then
  export PATH="$HOME/.cargo/bin:$PATH"
fi

require() {
  command -v "$1" >/dev/null || { echo "$1 not found: $2" >&2; exit 1; }
}
require flutter "install Flutter $wanted (fvm install $wanted) or add it to the PATH."
require cargo 'install Rust from https://rustup.rs.'
for tool in clang++ cmake ninja pkg-config; do
  require "$tool" 'install the packages the README lists for Linux.'
done

# WSL: systemd mounts its own runtime directory over the one that holds the
# Wayland socket of WSLg, and the window could not open. Called right before the
# launch: while WSL still starts, the socket is not hidden yet.
use_wslg() {
  local socket=/mnt/wslg/runtime-dir/wayland-0
  [ -S "$socket" ] || return 0
  export WAYLAND_DISPLAY="$socket"
  # Mesa draws on the CPU unless told to use the graphics card of Windows.
  if [ -e /dev/dxg ]; then export GALLIUM_DRIVER="${GALLIUM_DRIVER:-d3d12}"; fi
  # The keyring prompt and the notifications are windows of other services.
  dbus-update-activation-environment --systemd WAYLAND_DISPLAY DISPLAY || true
}

[ -f config.json ] || cp config.sample.json config.json

flutter pub get

# The generated sources (*.g.dart, *.freezed.dart, ...) are not committed: run
# every time, the build is incremental and a pull may have made them stale.
dart run build_runner build --delete-conflicting-outputs

# Sentry is configured at build time, as on the mobile builds.
defines=()
for name in SENTRY_DSN SENTRY_ENVIRONMENT; do
  if [ -n "${!name:-}" ]; then defines+=("--dart-define=$name=${!name}"); fi
done

if $release; then
  flutter build linux --release "${defines[@]}"
  use_wslg
  exec ./build/linux/*/release/bundle/twake_chat
else
  use_wslg
  flutter run -d linux "${defines[@]}"
fi
