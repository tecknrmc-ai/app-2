#!/bin/bash
# Restore RMCChannelStripView from last known-good commit, then apply mobile one-section patch.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
git checkout 623dbbdc9e567b76af9a06931dce8626a90f3107 -- "App 2/RMCChannelStripView.swift"
git apply channel-strip-mobile-onesection.patch
git add "App 2/RMCChannelStripView.swift"
git commit -m "iOS mobile: channel strips remain one continuous section (height < 520)"
echo "Done. Push when ready: git push"
