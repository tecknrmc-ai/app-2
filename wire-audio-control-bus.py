#!/usr/bin/env python3
"""Wire AudioControlBus into CoachStore without changing pad/playback paths."""
from pathlib import Path

p = Path("App 2/CoachStore.swift")
text = p.read_text()

if "import Combine" not in text:
    text = text.replace(
        "import AVFoundation\nimport Foundation\nimport Observation",
        "import AVFoundation\nimport Combine\nimport Foundation\nimport Observation",
        1,
    )
    print("added Combine import")

if "audioControlBus" not in text:
    old = "    @ObservationIgnored let audio = StudioAudio()"
    new = (
        "    @ObservationIgnored let audio = StudioAudio()\n"
        "    /// Combine control plane (meters / route). Does not sit on the realtime audio path.\n"
        "    @ObservationIgnored let audioControlBus = AudioControlBus()\n"
        "    @ObservationIgnored private var audioControlBag = Set<AnyCancellable>()"
    )
    if old not in text:
        raise SystemExit("StudioAudio property not found")
    text = text.replace(old, new, 1)
    print("added audioControlBus")

old_warm = """    func warmStudioAudio() {
        audio.warmUpIfNeeded()
        audio.keepEngineRunning()
    }"""
new_warm = """    func warmStudioAudio() {
        audio.warmUpIfNeeded()
        audio.keepEngineRunning()
        startAudioControlPipeline()
    }

    /// Control-plane only: 30 Hz meters + iOS route refresh. Does not change pad/playback paths.
    private func startAudioControlPipeline() {
        audioControlBus.bindMeters(to: audio)
        audioControlBus.bindRouteChanges { [weak self] in
            self?.refreshCaptureInputs()
            self?.refreshPlaybackDevices()
        }
        if audioControlBag.isEmpty {
            audioControlBus.loadErrors
                .receive(on: DispatchQueue.main)
                .sink { [weak self] message in
                    self?.flash(message)
                }
                .store(in: &audioControlBag)
        }
    }"""

if "startAudioControlPipeline" not in text:
    if old_warm not in text:
        raise SystemExit("warmStudioAudio not found")
    text = text.replace(old_warm, new_warm, 1)
    print("wired startAudioControlPipeline")
else:
    print("pipeline already wired")

p.write_text(text)
print("CoachStore updated")
