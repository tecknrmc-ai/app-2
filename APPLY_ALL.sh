#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

echo "==> Restore RMCChannelStripView from 623dbbdc"
git checkout 623dbbdc9e567b76af9a06931dce8626a90f3107 -- "App 2/RMCChannelStripView.swift" 2>/dev/null || true
if [ -f channel-strip-mobile-onesection.patch ] && ! grep -q "useSingleSection" "App 2/RMCChannelStripView.swift" 2>/dev/null; then
  git apply channel-strip-mobile-onesection.patch || true
fi

if [ -f wire-audio-control-bus.py ]; then
  echo "==> Wire AudioControlBus"
  python3 wire-audio-control-bus.py || true
fi

if [ -f patch-startup-hub.py ]; then
  echo "==> Startup hub layout (news bounds, toggles, smaller tabs)"
  python3 patch-startup-hub.py
fi

echo "==> Patch StudioAudio volume/pads if needed"
python3 - <<'PY' || true
from pathlib import Path
p = Path("App 2/StudioAudio.swift")
if not p.exists():
    raise SystemExit(0)
text = p.read_text()
old_mix = """        masterLinear = Float(min(1, master))
        engine.mainMixerNode.outputVolume = Float(min(1.2, master))
        applyFileBus()"""
new_mix = """        if masterMute {
            masterLinear = 0
            engine.mainMixerNode.outputVolume = 0
        } else {
            let g = Float(min(1.2, max(0, master)))
            masterLinear = max(0.5, g == 0 ? 1 : g)
            engine.mainMixerNode.outputVolume = masterLinear
        }
        padMixer.outputVolume = 1
        applyFileBus()"""
if old_mix in text:
    text = text.replace(old_mix, new_mix, 1)
    print("setMix patched")
old_pad = """        suspended = false
        padMixer.outputVolume = 1
        keepEngineRunning()
        let index = slot % 8
        let node = padPlayers[index]
        let linear = max(0, velocity)
        let unity: Float = 1
        if linear <= unity {
            node.volume = max(0.05, linear)"""
new_pad = """        suspended = false
        activatePlaybackSession()
        padMixer.outputVolume = 1
        if engine.mainMixerNode.outputVolume < 0.35 {
            engine.mainMixerNode.outputVolume = max(0.5, masterLinear == 0 ? 1 : masterLinear)
            if masterLinear < 0.35 { masterLinear = 0.5 }
        }
        keepEngineRunning()
        startEngine()
        let index = ((slot % 8) + 8) % 8
        let node = padPlayers[index]
        let linear = max(0.12, min(1.5, velocity))
        let unity: Float = 1
        if linear <= unity {
            node.volume = max(0.12, linear)"""
if old_pad in text:
    text = text.replace(old_pad, new_pad, 1)
    print("playStudioPad patched")
p.write_text(text)
PY

git add -A
git status
echo "Commit when ready:"
echo "  git commit -m 'Startup hub layout + audio/pad fixes'"
echo "  git push"
