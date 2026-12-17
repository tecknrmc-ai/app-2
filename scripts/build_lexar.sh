#!/bin/bash
# Build App 2 with DerivedData on the Lexar drive so products always land there.
# Usage:
#   scripts/build_lexar.sh            # macOS + iOS
#   scripts/build_lexar.sh mac        # macOS only
#   scripts/build_lexar.sh ios        # iOS only
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LEXAR="$(dirname "$ROOT")"
MAC_DD="${LEXAR}/App2BuildMac"
IOS_DD="${LEXAR}/App2BuildIOS"
SCHEME="App 2"
TARGET="${1:-all}"

# Lexar is typically exFAT/FAT — disable AppleDouble (._*) forks that break codesign.
export COPYFILE_DISABLE=1
export COPY_EXTENDED_ATTRIBUTES_DISABLE=1

if [[ ! -d "/Volumes/Lexar" ]]; then
  echo "error: Lexar drive is not mounted at /Volumes/Lexar" >&2
  exit 1
fi

mkdir -p "$MAC_DD" "$IOS_DD"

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
	<string>${ROOT}/App 2.xcodeproj</string>
</dict>
</plist>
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
  echo "==> macOS → ${MAC_DD}"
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
    echo "==> macOS product: $app"
  else
    echo "error: macOS app missing at $app" >&2
    exit 1
  fi
}

build_ios() {
  echo "==> iOS → ${IOS_DD}"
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

cd "$ROOT"
case "$TARGET" in
  mac|macos) build_mac ;;
  ios|iphone) build_ios ;;
  all)
    build_mac
    build_ios
    ;;
  *)
    echo "usage: $0 [all|mac|ios]" >&2
    exit 2
    ;;
esac

echo "==> Lexar builds finished"
