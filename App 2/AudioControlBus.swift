import AVFoundation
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

    /// Starts a 30 Hz meter publisher. Safe to call more than once.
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

    /// iOS route changes. Does not touch playback graph.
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
