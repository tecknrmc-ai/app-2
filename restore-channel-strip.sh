#!/bin/bash
# Restore full RMCChannelStripView from last good commit, apply iOS one-section patch, commit.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

echo "Restoring App 2/RMCChannelStripView.swift from 623dbbdc..."
git checkout 623dbbdc9e567b76af9a06931dce8626a90f3107 -- "App 2/RMCChannelStripView.swift"

if grep -q "useSingleSection" "App 2/RMCChannelStripView.swift"; then
  echo "Patch already present."
else
  echo "Applying channel-strip-mobile-onesection.patch..."
  git apply channel-strip-mobile-onesection.patch
fi

if ! grep -q "useSingleSection" "App 2/RMCChannelStripView.swift"; then
  echo "ERROR: useSingleSection not found after restore/patch"
  exit 1
fi
if ! grep -q "struct SSLChannelChassis" "App 2/RMCChannelStripView.swift"; then
  echo "ERROR: file still incomplete"
  exit 1
fi

git add "App 2/RMCChannelStripView.swift"
git status
echo ""
echo "Ready to commit and push:"
echo "  git commit -m \"iOS mobile: channel strips one continuous section (height < 520)\""
echo "  git push"
