#!/bin/bash
# Build the canonical Lexar App 2 project only.
# DerivedData matches WorkspaceSettings.xcsettings:
#   macOS → /Volumes/Lexar/App2Build
#   iOS   → /Volumes/Lexar/App2BuildIOS
# Usage:
#   scripts/build_lexar.sh            # macOS + iOS
#   scripts/build_lexar.sh mac        # macOS only
#   scripts/build_lexar.sh ios        # iOS only
#   scripts/build_lexar.sh clean mac  # wipe DerivedData then mac build (fixes Xcode "invalid reuse…")
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CANONICAL_ROOT="/Volumes/Lexar/App 2"
LEXAR="/Volumes/Lexar"
# App2Build is the Xcode workspace DerivedData pin (WorkspaceSettings.xcsettings).
MAC_DD="${LEXAR}/App2Build"
MAC_MIRROR="${LEXAR}/App2BuildMac"
IOS_DD="${LEXAR}/App2BuildIOS"
SCHEME="App 2"
TARGET="${1:-all}"
DO_CLEAN=0
if [[ "${TARGET}" == "clean" ]]; then
  DO_CLEAN=1
  TARGET="${2:-all}"
fi

# Lexar is typically exFAT/FAT — disable AppleDouble (._*) forks that break codesign.
export COPYFILE_DISABLE=1
export COPY_EXTENDED_ATTRIBUTES_DISABLE=1

if [[ ! -d "/Volumes/Lexar" ]]; then
  echo "error: Lexar drive is not mounted at /Volumes/Lexar" >&2
  exit 1
fi

if [[ "$ROOT" != "$CANONICAL_ROOT" ]]; then
  echo "error: refusing to build from '$ROOT'" >&2
  echo "       canonical App 2 project is only: $CANONICAL_ROOT" >&2
  exit 1
fi

if [[ ! -d "${ROOT}/App 2.xcodeproj" ]]; then
  echo "error: missing ${ROOT}/App 2.xcodeproj" >&2
  exit 1
fi

mkdir -p "$MAC_DD" "$MAC_MIRROR" "$IOS_DD"

stamp_info() {
  local dir="$1"
  cat >"${dir}/info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>LastAccessedDate</key>
	<date>$(date -u +"%Y-%m-%dT%H:%M:%SZ")</date>
	<key>WorkspacePath</key>
	<string>${CANONICAL_ROOT}/App 2.xcodeproj</string>
</dict>
</plist>
EOF
  # Ownership marker — other App 2 copies must not share this DerivedData.
  cat >"${dir}/OWNED_BY_LEXAR_APP2.txt" <<EOF
Canonical App 2 project only:
  ${CANONICAL_ROOT}/App 2.xcodeproj
Do not point Desktop backups or worktrees at this folder.
EOF
}

strip_appledouble() {
  local root="$1"
  [[ -e "$root" ]] || return 0
  # Remove AppleDouble / Finder junk that codesign rejects on non-APFS volumes.
  find "$root" \( -name '._*' -o -name '.DS_Store' \) -print -delete 2>/dev/null | head -5 || true
  local leftover
  leftover="$(find "$root" \( -name '._*' -o -name '.DS_Store' \) 2>/dev/null | wc -l | tr -d ' ')"
  if [[ "${leftover}" != "0" ]]; then
    find "$root" \( -name '._*' -o -name '.DS_Store' \) -delete 2>/dev/null || true
  fi
}

codesign_identity() {
  # Prefer the project's Apple Development identity when available.
  security find-identity -v -p codesigning 2>/dev/null \
    | awk -F'"' '/Apple Development/ { print $2; exit }'
}

resign_app() {
  local app="$1"
  local platform="${2:-macos}"
  strip_appledouble "$app"
  local id
  id="$(codesign_identity || true)"
  if [[ -z "${id}" ]]; then
    echo "warning: no Apple Development identity; signing with ad-hoc (-)" >&2
    id="-"
  fi
  echo "==> codesign (${platform}): ${id}"
  if [[ "$platform" == "macos" ]]; then
    codesign --force --sign "$id" -o runtime --timestamp=none "$app"
  else
    codesign --force --sign "$id" --timestamp=none "$app"
  fi
  # codesign itself can recreate AppleDouble sidecars on exFAT; drop them again.
  strip_appledouble "$app"
  codesign --verify --verbose=2 "$app" 2>&1 | tail -5 || true
}

build_mac() {
  echo "==> macOS → ${MAC_DD} (canonical Lexar project only)"
  stamp_info "$MAC_DD"
  strip_appledouble "${MAC_DD}/Build/Products"
  # Sign after strip — Lexar AppleDouble files break in-Xcode CodeSign.
  xcodebuild \
    -project "${ROOT}/App 2.xcodeproj" \
    -scheme "$SCHEME" \
    -destination 'platform=macOS' \
    -derivedDataPath "$MAC_DD" \
    -configuration Debug \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGN_IDENTITY="" \
    build
  local app="${MAC_DD}/Build/Products/Debug/App 2.app"
  if [[ -d "$app" ]]; then
    resign_app "$app" macos
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app" || true
    # Keep App2BuildMac in sync for any older paths that still look there.
    mkdir -p "${MAC_MIRROR}/Build/Products/Debug"
    stamp_info "$MAC_MIRROR"
    rm -rf "${MAC_MIRROR}/Build/Products/Debug/App 2.app"
    ditto --norsrc --noextattr "$app" "${MAC_MIRROR}/Build/Products/Debug/App 2.app"
    strip_appledouble "${MAC_MIRROR}/Build/Products/Debug/App 2.app"
    echo "==> macOS product: $app"
    echo "==> macOS mirror:  ${MAC_MIRROR}/Build/Products/Debug/App 2.app"
  else
    echo "error: macOS app missing at $app" >&2
    exit 1
  fi
}

build_ios() {
  echo "==> iOS → ${IOS_DD} (canonical Lexar project only)"
  stamp_info "$IOS_DD"
  strip_appledouble "${IOS_DD}/Build/Products"
  xcodebuild \
    -project "${ROOT}/App 2.xcodeproj" \
    -scheme "$SCHEME" \
    -destination 'generic/platform=iOS' \
    -derivedDataPath "$IOS_DD" \
    -configuration Debug \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGN_IDENTITY="" \
    build
  local app="${IOS_DD}/Build/Products/Debug-iphoneos/App 2.app"
  if [[ -d "$app" ]]; then
    resign_app "$app" ios
    # Keep a copy at the Lexar iOS folder root for quick install/drag.
    rm -rf "${IOS_DD}/App 2.app"
    ditto --norsrc --noextattr "$app" "${IOS_DD}/App 2.app"
    strip_appledouble "${IOS_DD}/App 2.app"
    echo "==> iOS product: ${IOS_DD}/App 2.app"
  else
    echo "error: iOS app missing at $app" >&2
    exit 1
  fi
}

clean_derived() {
  echo "==> cleaning Lexar DerivedData + Library App_2 caches (invalid-reuse recovery)"
  # Stale Library DerivedData fights the WorkspaceSettings pin and corrupts XCBuildData.
  rm -rf /Users/teckn/Library/Developer/Xcode/DerivedData/App_2-* 2>/dev/null || true
  case "$TARGET" in
    mac|macos)
      rm -rf "${MAC_DD}/Build" "${MAC_DD}/Index.noindex" "${MAC_DD}/Logs" "${MAC_DD}/ModuleCache.noindex" \
             "${MAC_MIRROR}/Build" 2>/dev/null || true
      ;;
    ios|iphone)
      rm -rf "${IOS_DD}/Build" "${IOS_DD}/Index.noindex" "${IOS_DD}/Logs" "${IOS_DD}/ModuleCache.noindex" 2>/dev/null || true
      ;;
    all)
      rm -rf "${MAC_DD}/Build" "${MAC_DD}/Index.noindex" "${MAC_DD}/Logs" "${MAC_DD}/ModuleCache.noindex" \
             "${MAC_MIRROR}/Build" \
             "${IOS_DD}/Build" "${IOS_DD}/Index.noindex" "${IOS_DD}/Logs" "${IOS_DD}/ModuleCache.noindex" 2>/dev/null || true
      ;;
  esac
}

cd "$ROOT"
if [[ "$DO_CLEAN" == "1" ]]; then
  clean_derived
fi
case "$TARGET" in
  mac|macos) build_mac ;;
  ios|iphone) build_ios ;;
  all)
    build_mac
    build_ios
    ;;
  *)
    echo "usage: $0 [all|mac|ios|clean mac|clean ios|clean all]" >&2
    exit 2
    ;;
esac

echo "==> Lexar builds finished (only ${CANONICAL_ROOT})"
