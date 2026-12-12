#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

echo "==> Restore RMCChannelStripView from 623dbbdc"
git checkout 623dbbdc9e567b76af9a06931dce8626a90f3107 -- "App 2/RMCChannelStripView.swift"
if ! grep -q "useSingleSection" "App 2/RMCChannelStripView.swift"; then
  git apply channel-strip-mobile-onesection.patch
fi

echo "==> Patch StudioAudio (clear volume + reliable pads)"
python3 - <<'PY'
from pathlib import Path
p = Path("App 2/StudioAudio.swift")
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
else:
    print("setMix already patched or missing")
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
else:
    print("playStudioPad already patched or missing")
p.write_text(text)
PY

echo "==> Patch CareerViews (Step Sequencer button + warm audio)"
python3 - <<'PY'
from pathlib import Path
p = Path("App 2/CareerViews.swift")
text = p.read_text()
old = '''            padBarTitle("Mixer", on: store.showPadArrangement && store.showPadGroupMixer) {
                openPadArrangement(mixer: true)
            }
            if store.padFull || store.padSession {
                PadTransportButton(icon: "xmark", glow: .white.opacity(0.35), active: false) {
                    store.closePadScreen()
                }
            }'''
new = '''            padBarTitle("Mixer", on: store.showPadArrangement && store.showPadGroupMixer) {
                openPadArrangement(mixer: true)
            }
            padBarTitle("Step Sequencer", on: store.showSequencer) {
                store.showSequencer = true
                store.showPadArrangement = false
            }
            if store.padFull || store.padSession {
                PadTransportButton(icon: "xmark", glow: .white.opacity(0.35), active: false) {
                    store.closePadScreen()
                }
            }'''
if old in text:
    text = text.replace(old, new, 1)
    print("sequencer button added")
else:
    print("sequencer button already present or section missing")
marker = '''        .background(PadChassisBackground().ignoresSafeArea())
        .animation(.easeInOut(duration: 0.2), value: showChannel)'''
repl = '''        .background(PadChassisBackground().ignoresSafeArea())
        .onAppear {
            store.warmStudioAudio()
            store.audio.prepareIfNeeded()
            store.audio.keepEngineRunning()
        }
        .animation(.easeInOut(duration: 0.2), value: showChannel)'''
if marker in text and 'store.warmStudioAudio()' not in text[text.find('struct BeatPadView'):text.find('struct BeatPadView')+9000]:
    text = text.replace(marker, repl, 1)
    print("warm on appear added")
p.write_text(text)
PY

echo "==> Wire AudioControlBus (Combine control plane) into CoachStore"
python3 wire-audio-control-bus.py

git add "App 2/RMCChannelStripView.swift" "App 2/StudioAudio.swift" "App 2/CareerViews.swift" "App 2/CoachStore.swift" "App 2/AudioControlBus.swift" || true
git status
echo ""
echo "Done applying. Commit and push:"
echo "  git commit -m \"Combine control plane + pad volume + step sequencer + mobile one-section strips\""
echo "  git push"
