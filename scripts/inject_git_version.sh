#!/usr/bin/env bash
set -euo pipefail

# Fleet conditional version stamper (only writes when changed so incremental
# CodeSign seals remain valid).
PLIST="${1:-${TARGET_BUILD_DIR:-}/${INFOPLIST_PATH:-}}"
if [[ -z "${PLIST}" || ! -f "${PLIST}" ]]; then
  echo "inject_git_version: Info.plist not found at '${PLIST}'" >&2
  exit 0
fi

REPO_ROOT="${SRCROOT:-$(pwd)}"
COMMIT_DATE="$(git -C "${REPO_ROOT}" log -1 --format=%cd --date=format:'%Y.%-m.%-d' 2>/dev/null || echo '2026.12.29')"
DATE_PREFIX="$(git -C "${REPO_ROOT}" log -1 --format=%cd --date=format:'%Y%m%d' 2>/dev/null || echo '20261229')"
ISO_DAY="$(git -C "${REPO_ROOT}" log -1 --format=%cd --date=format:'%Y-%m-%d' 2>/dev/null || echo '2026-12-29')"
COMMIT_COUNT="$(git -C "${REPO_ROOT}" log --since="${ISO_DAY} 00:00:00" --until="${ISO_DAY} 23:59:59" --oneline 2>/dev/null | wc -l | tr -d ' ')"
if [[ -z "${COMMIT_COUNT}" || "${COMMIT_COUNT}" -lt 1 ]]; then COMMIT_COUNT=1; fi
BUILD_NUM="$(printf '%s%02d' "${DATE_PREFIX}" "${COMMIT_COUNT}")"
SHORT_HASH="$(git -C "${REPO_ROOT}" rev-parse --short HEAD 2>/dev/null || echo 'dev')"

set_if_changed() {
  local key="$1"
  local value="$2"
  local current=""
  current="$(/usr/libexec/PlistBuddy -c "Print :${key}" "${PLIST}" 2>/dev/null || true)"
  if [[ "${current}" != "${value}" ]]; then
    if /usr/libexec/PlistBuddy -c "Set :${key} ${value}" "${PLIST}" 2>/dev/null; then
      :
    else
      /usr/libexec/PlistBuddy -c "Add :${key} string ${value}" "${PLIST}"
    fi
    echo "inject_git_version: updated ${key} -> ${value}"
  fi
}

set_if_changed "CFBundleShortVersionString" "${COMMIT_DATE}"
set_if_changed "CFBundleVersion" "${BUILD_NUM}"
set_if_changed "GitCommit" "${SHORT_HASH}"
