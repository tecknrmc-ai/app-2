#!/usr/bin/env python3
"""Write AudioControlBus.swift and wire CoachStore without changing pad/playback."""
from pathlib import Path

ROOT = Path(__file__).resolve().parent
APP = ROOT / "App 2"
APP.mkdir(parents=True, exist_ok=True)

bus_path = APP / "AudioControlBus.swift"
bus_path.write_text('''import AVFoundation
import Combine
import Foundation

/// Control-plane audio events only. Never used inside AVAudioEngine taps or render callbacks.
/// Realtime playback stays in `StudioAudio` (imperative graph).
struct AudioMeterSample: Equatable {
    var left: Double
    var right: Double
    var rms: Double
    var playing: Bool

    static let silent = AudioMeterSample(left: -60, right: -60, rms: -60, playing: false)
}

/// Optional Combine bus for meters, route, and load errors.
/// Pad hits and mix changes stay direct (`playStudioPad` / `setMix`) for lowest latency.
@MainActor
final class AudioControlBus {
    let meters = CurrentValueSubject<AudioMeterSample, Never>(.silent)
    let routeChanged = PassthroughSubject<Void, Never>()
    let loadErrors = PassthroughSubject<String, Never>()

    private var bag = Set<AnyCancellable>()
    private var meterRunning = false
    private weak var audio: StudioAudio?

    func bindMeters(to audio: StudioAudio) {
        self.audio = audio
        guard meterRunning == false else { return }
        meterRunning = true
        Timer.publish(every: 1.0 / 30.0, on: .main, in: .common)
            .autoconnect()
            .map { [weak self] _ -> AudioMeterSample in
                guard let audio = self?.audio else { return .silent }
                let o = audio.outputLevels()
                return AudioMeterSample(left: o.left, right: o.right, rms: o.rms, playing: o.playing)
            }
            .removeDuplicates { a, b in
                abs(a.left - b.left) < 0.45
                    && abs(a.right - b.right) < 0.45
                    && a.playing == b.playing
            }
            .sink { [weak self] sample in
                self?.meters.send(sample)
            }
            .store(in: &bag)
    }

    func bindRouteChanges(onChange: @escaping () -> Void) {
        #if os(iOS)
        NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.routeChanged.send(())
                onChange()
            }
            .store(in: &bag)
        #endif
    }

    func reportLoadError(_ message: String) {
        loadErrors.send(message)
    }

    func stop() {
        bag.removeAll()
        meterRunning = false
        audio = nil
        meters.send(.silent)
    }
}
''')
print("wrote", bus_path)

p = APP / "CoachStore.swift"
if not p.exists():
    raise SystemExit(f"missing {p}")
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
        raise SystemExit("StudioAudio property not found in CoachStore")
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
print("CoachStore OK")
