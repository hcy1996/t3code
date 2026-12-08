#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="T3 Code (Personal)"
APP_PATH="/Applications/${APP_NAME}.app"
DATA_HOME="${HOME}/.t3-personal"
BACKUP_ROOT="${HOME}/.t3-personal-backups"
RUST_TOOLCHAIN="${RUST_TOOLCHAIN:-1.95.0}"
XCODE_TOOLCHAIN="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin"
MACOS_SDK="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"

log() {
  printf '\n==> %s\n' "$*"
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

trap 'printf "failed at line %s: %s\n" "${LINENO}" "${BASH_COMMAND}" >&2' ERR

cd "${REPO_DIR}"

log "Checking prerequisites"
for cmd in git sqlite3 hdiutil ditto osascript open; do
  command -v "${cmd}" >/dev/null 2>&1 || die "missing command: ${cmd}"
done
[ -x "${XCODE_TOOLCHAIN}/clang" ] || die "Xcode clang not found at ${XCODE_TOOLCHAIN}"
[ -d "${MACOS_SDK}" ] || die "macOS SDK not found at ${MACOS_SDK}"
command -v rustup >/dev/null 2>&1 || die "rustup not found"
rustup toolchain list | grep -q "^${RUST_TOOLCHAIN}" || die "Rust ${RUST_TOOLCHAIN} missing; run: rustup toolchain install ${RUST_TOOLCHAIN} --profile minimal"

if [ -f "${HOME}/.config/vite-plus/env" ]; then
  . "${HOME}/.config/vite-plus/env"
fi
command -v vp >/dev/null 2>&1 || die "vp not found; install Vite+ first"

log "Checking git state"
BRANCH="$(git branch --show-current)"
[ "${BRANCH}" = "personal" ] || die "must be on branch 'personal' (currently '${BRANCH}')"
if [ -n "$(git status --porcelain)" ]; then
  git status --short
  die "working tree is dirty; commit or stash your personal changes first"
fi

log "Fetching upstream tags"
git fetch upstream --tags --prune

TARGET="$(git tag --sort=-v:refname -l 'v*' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -1)"
[ -n "${TARGET}" ] || die "no stable semver tag found"
log "Latest stable tag: ${TARGET}"

if git merge-base --is-ancestor "${TARGET}" HEAD; then
  log "HEAD already contains ${TARGET}; skipping rebase"
else
  BACKUP_BRANCH="personal-backup-$(date +%Y%m%d-%H%M%S)"
  git branch "${BACKUP_BRANCH}"
  log "Backup branch: ${BACKUP_BRANCH}"
  log "Rebasing onto ${TARGET}"
  if ! git rebase "${TARGET}"; then
    printf '\nRebase stopped. Resolve conflicts, run: git rebase --continue\nThen rerun this script.\n' >&2
    exit 1
  fi
fi

log "Verifying personal branding survived the update"
grep -q 'com.t3tools.t3code.personal' scripts/build-desktop-artifact.ts || die "personal app id missing after update"
grep -q 'T3 Code (Personal)' apps/desktop/package.json || die "personal product name missing after update"
grep -q '\.t3-personal' apps/desktop/src/app/DesktopStatePaths.ts || die "personal data home missing after update"
grep -q 't3code-personal' apps/desktop/src/app/DesktopUserData.ts || die "personal Electron userData missing after update"

log "Verifying telemetry stays disabled"
grep -q 'PERSONAL FORK: product analytics is permanently disabled' apps/server/src/telemetry/AnalyticsService.ts || die "telemetry kill-switch missing after update (see docs/personal/personal-fork.md)"
grep -q 'const enabledAtStartup: boolean = false;' apps/server/src/telemetry/AnalyticsService.ts || die "telemetry kill-switch changed after update (see docs/personal/personal-fork.md)"
grep -q 'T3CODE_OTEL_SDK_DISABLED' apps/desktop/src/main.ts || die "desktop telemetry opt-out missing after update (see docs/personal/personal-fork.md)"
grep -q 'DO_NOT_TRACK' apps/desktop/src/backend/DesktopBackendConfiguration.ts || die "backend telemetry opt-out missing after update (see docs/personal/personal-fork.md)"
[ ! -e apps/server/src/telemetry/AnalyticsService.test.ts ] || die "upstream telemetry tests returned after update; delete them (see docs/personal/personal-fork.md)"

log "Typechecking web"
vp run --filter @t3tools/web typecheck
log "Typechecking desktop"
vp run --filter @t3tools/desktop typecheck

app_pids() {
  ps ax -o pid=,command= | grep -F "${APP_PATH}/Contents/MacOS" | grep -v grep | awk '{print $1}'
}

log "Quitting running app"
osascript -e "tell application \"${APP_NAME}\" to quit" >/dev/null 2>&1 || true
for _ in $(seq 1 15); do
  [ -z "$(app_pids)" ] && break
  sleep 1
done
[ -n "$(app_pids)" ] && die "app did not quit; close it manually and rerun"

STAMP="$(date +%Y%m%d-%H%M%S)"
log "Backing up personal data to ${BACKUP_ROOT}/${STAMP}"
mkdir -p "${BACKUP_ROOT}/${STAMP}"
if [ -f "${DATA_HOME}/userdata/statev2.sqlite" ]; then
  sqlite3 "${DATA_HOME}/userdata/statev2.sqlite" ".backup '${BACKUP_ROOT}/${STAMP}/statev2.sqlite'"
fi
for file in settings.json client-settings.json desktop-settings.json; do
  if [ -f "${DATA_HOME}/userdata/${file}" ]; then
    cp -p "${DATA_HOME}/userdata/${file}" "${BACKUP_ROOT}/${STAMP}/"
  fi
done

log "Building DMG"
CC="${XCODE_TOOLCHAIN}/clang" \
  CXX="${XCODE_TOOLCHAIN}/clang++" \
  SDKROOT="${MACOS_SDK}" \
  RUSTUP_TOOLCHAIN="${RUST_TOOLCHAIN}" \
  T3CODE_DESKTOP_VERSION="${TARGET#v}" \
  vp run dist:desktop:dmg

DMG="$(ls -t "${REPO_DIR}"/release/T3-Code-Personal-*-arm64.dmg 2>/dev/null | head -1 || true)"
[ -n "${DMG}" ] || die "built DMG not found under ${REPO_DIR}/release"
log "Installing $(basename "${DMG}")"

MOUNT_POINT=""
cleanup_mount() {
  if [ -n "${MOUNT_POINT}" ]; then
    hdiutil detach "${MOUNT_POINT}" >/dev/null 2>&1 || true
  fi
}
trap cleanup_mount EXIT

MOUNT_POINT="$(hdiutil attach "${DMG}" -nobrowse -readonly | grep -o '/Volumes/.*' | head -1)"
[ -n "${MOUNT_POINT}" ] || die "could not mount DMG"
SOURCE_APP="${MOUNT_POINT}/${APP_NAME}.app"
[ -d "${SOURCE_APP}" ] || die "app bundle not found inside DMG"

ditto "${SOURCE_APP}" "${APP_PATH}"
xattr -dr com.apple.quarantine "${APP_PATH}" >/dev/null 2>&1 || true
hdiutil detach "${MOUNT_POINT}" >/dev/null 2>&1
MOUNT_POINT=""

log "Launching ${APP_NAME}"
open -a "${APP_PATH}"

printf '\nUpdated to %s\n' "${TARGET}"
printf 'Data backup: %s\n' "${BACKUP_ROOT}/${STAMP}"
