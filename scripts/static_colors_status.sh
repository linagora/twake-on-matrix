#!/usr/bin/env bash
# Counts the colours that do not follow the theme (dark mode migration).
#
# Usage:
#   scripts/static_colors_status.sh                 print the metrics of the working tree
#   scripts/static_colors_status.sh --check <ref>   fail if a metric grew since <ref>
#
# Only tracked files are measured: `git add` new files before a check.

set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

EXCLUDES=(':!*.g.dart' ':!*.freezed.dart' ':!*.mocks.dart')
# Where colours are defined or fixed in both modes: the theme, media viewers,
# stories, QR codes, calls.
ALLOWED=(
  ':!lib/pages/image_viewer/' ':!lib/pages/media_viewer/' ':!lib/pages/story/'
  ':!lib/config/themes.dart' ':!lib/pages/add_story/' ':!lib/pages/personal_qr/' ':!lib/pages/call/'
)

# Style classes of the design system that bake light colours (`ListItemStyle.titleTextStyle()`
# painted room titles near-black in dark mode). Read the theme instead.
BAKED_STYLES='ListItemStyle|Linagora(Divider|SearchBar|Sidebar|SidebarConfirmPopover|AccountSwitcher|Dialog|EmptyCard|FileTransfer|PersonTile|SegmentedTabs|StatusBadge|DismissibleChip)Style|TwakeWelcomeScreenStyle'
DS_PATTERN="Linagora(Sys|Ref)Colors\\.material\\(\\)|LinagoraStateLayer\\(|LinagoraHoverStyle\\.material\\(\\)|(^|[^A-Za-z])($BAKED_STYLES)\\."


METRICS=(design_system_colors hard_coded_colors)

label() {
  case "$1" in
    design_system_colors) echo '`LinagoraSysColors` / `LinagoraRefColors` / `LinagoraStateLayer` / `LinagoraHoverStyle` reads, and baked-colour style classes (`ListItemStyle`…)' ;;
    hard_coded_colors) echo 'named `Colors.…` (not `transparent`), `Color(0x…)`, `Color.fromARGB` or `fromRGBO`' ;;
  esac
}

# Perl patterns (`-P`) for the lookahead. `git grep` exits 1 when nothing matches: that is a count of zero.
count() {
  local ref="$1" pattern="$2" status=0
  shift 2
  if [ -n "$ref" ]; then
    git grep -hP "$pattern" "$ref" -- "$@" || status=$?
  else
    git grep -hP "$pattern" -- "$@" || status=$?
  fi
  [ "$status" -le 1 ]
}

metric() {
  local ref="$1"
  case "$2" in
    design_system_colors) count "$ref" "$DS_PATTERN" lib "${EXCLUDES[@]}" | wc -l | tr -d ' ' ;;
    hard_coded_colors) count "$ref" '\bColors\.(?!transparent\b)[a-z][A-Za-z0-9]*|Color\(0x|Color\.from(ARGB|RGBO)\(' lib "${EXCLUDES[@]}" "${ALLOWED[@]}" | wc -l | tr -d ' ' ;;
  esac
}

check() {
  local base="$1" failed=0 name before after
  # Strict: every design-system read is gone, whatever the base had.
  if [ "$(metric "" design_system_colors)" -gt 0 ]; then
    echo '❌ Static `LinagoraSysColors` / `LinagoraRefColors` / `LinagoraStateLayer` / `LinagoraHoverStyle` read or baked-colour style class (`ListItemStyle`…) found:'
    git grep -nE "$DS_PATTERN" -- lib "${EXCLUDES[@]}"
    echo 'Read colours from Theme.of(context).colorScheme or TwakeUiColors.of(context).'
    return 1
  fi
  echo "| Metric | Base | This branch | |"
  echo '|---|---:|---:|---|'
  for name in "${METRICS[@]}"; do
    before=$(metric "$base" "$name")
    after=$(metric "" "$name")
    if [ "$after" -gt "$before" ]; then
      echo "| $(label "$name") | $before | $after | ❌ grew |"
      failed=1
    elif [ "$after" -lt "$before" ]; then
      echo "| $(label "$name") | $before | $after | ✅ shrank |"
    else
      echo "| $(label "$name") | $before | $after | |"
    fi
  done
  if [ "$failed" -eq 1 ]; then
    echo
    echo 'A static colour was added. Read colours from Theme.of(context).colorScheme or TwakeUiColors.of(context).'
  fi
  return "$failed"
}

case "${1:-}" in
  --check) check "${2:?usage: --check <ref>}" ;;
  "") for name in "${METRICS[@]}"; do echo "$(label "$name"): $(metric "" "$name")"; done ;;
  *) echo "usage: $0 [--check <ref>]" >&2; exit 2 ;;
esac
