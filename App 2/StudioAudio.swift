import AVFoundation
import AudioToolbox
import Foundation
import os
import os
#if os(macOS)
import CoreAudio
#endif

/// One AVAudioEngine for the booth. Drum buffers are built once.
/// The input tap only stores the latest peak, so the UI can poll at 12 Hz.
final class StudioAudio {
    private let engine = AVAudioEngine()
    private let beatMixer = AVAudioMixerNode()
    private let kickNode = AVAudioPlayerNode()
    private let snareNode = AVAudioPlayerNode()
    private let hatNode = AVAudioPlayerNode()
    private let clickNode = AVAudioPlayerNode()
    private let clickMixer = AVAudioMixerNode()
    private let vocalMixer = AVAudioMixerNode()
    private let vocalPlayer = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let plate = AVAudioUnitReverb()
    private let nodes: [AVAudioPlayerNode]
    private var format: AVAudioFormat?
    private var kick = [String: AVAudioPCMBuffer]()
    private var snare: AVAudioPCMBuffer?
    private var hat: AVAudioPCMBuffer?
    private var clickDown: AVAudioPCMBuffer?
    private var clickUp: AVAudioPCMBuffer?
    private var timer: Timer?
    private var step = 0
    private var prepared = false
    private var startingEngine = false
    private var patternLive = false
    private var inputLive = false
    /// On macOS, pausing then restarting AVAudioEngine on every click freezes the UI.
    private var preferKeepRunning: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }
    private var tapTicks = 0
    private let lock = NSLock()
    private var peakDb = -60.0
    private var rmsDb = -60.0
    private var detectedHz = 0.0
    private var writer: AVAudioFile?
    private var writerURL: URL?
    private var recordStarted: Date?
    private var filePlayer: AVAudioPlayer?
    private var fileGain: Float = 1
    private var filePan: Float = 0
    private var masterLinear: Float = 1
    private var fileVoices: [(id: String, player: AVAudioPlayer, start: TimeInterval, gain: Float, pan: Float)] = []
    private var clipStops: [Timer] = []
    private var appliedCents: Float = 0
    private var vibratoPhase: Double = 0
    private var driftPhase: Double = 0
    private var humanizeOffset: Float = 0
    private var recordTuned = false
    private var vocalFileLive = false
    private var stripPlayers: [(id: String, player: AVAudioPlayerNode, mixer: AVAudioMixerNode)] = []
    private var stripFX: [String: (AutomationEffect, Float)] = [:]
    private var clickTimer: Timer?
    private var clickAnchorHost: UInt64?
    private var clickAnchorBeat = 0.0
    private var clickArmedBPM = 0
    private var clickWatchPlayhead: Double?
    private var clickWatchPlaying = false
    private var lastScheduledBeat = -999999
    private var suspended = false
    private let padMixer = AVAudioMixerNode()
    private var padPlayers: [AVAudioPlayerNode] = []
    private var padBoosts: [AVAudioUnitEQ] = []
    private let pianoMixer = AVAudioMixerNode()
    private let pianoEQ = AVAudioUnitEQ(numberOfBands: 1)
    private let pianoPlate = AVAudioUnitReverb()
    private var padKits: [AVAudioPCMBuffer] = []
    private var pianoPlayers: [AVAudioPlayerNode] = []
    private let pianoSampler = AVAudioUnitSampler()
    private var pianoDynamics: AVAudioUnitEffect?
    private var padDynamics: AVAudioUnitEffect?
    private var masterDynamics: AVAudioUnitEffect?
    private var masterLimiter: AVAudioUnitEffect?
    private weak var outputTapNode: AVAudioNode?
    private let busMeter = BusMeter()
    private var hostedInstrument: AVAudioUnit?
    private var hostedInstrumentID: String?
    private var hostedEffects: [String: AVAudioUnit] = [:]
    private var trackDynamics: [String: (compress: Bool, limit: Bool, amount: Float)] = [:]
    private var dynamicsTimer: Timer?
    private var activeBank: String?
    private var bankHold: [Int: UUID] = [:]
    private var pianoCursor = 0
    private var pianoCache: [String: AVAudioPCMBuffer] = [:]

    var onStep: ((Int) -> Void)?
    var pattern = "trap"
    var clickOn = true
    var clickGain: Float = 0.8
    var bpm = 142

    init() {
        nodes = [kickNode, snareNode, hatNode]
    }

    private var preparingGraph = false
    private var pendingCutoff: Float = 1
    private var pendingReverb: Float = 0
    private var pendingTune: Float = 0.5
    private var pendingMod: Float = 0

    func prepareIfNeeded() {
        guard !prepared, !preparingGraph else { return }
        preparingGraph = true
        defer { preparingGraph = false }
        let running = engine.isRunning
        if running { engine.pause() }
        let mono = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)
        guard let mono else { return }
        format = mono
        kick["trap"] = Self.kick(mono, start: 132)
        kick["westcoast"] = Self.kick(mono, start: 155)
        kick["drill"] = Self.kick(mono, start: 118)
        snare = Self.noise(mono, seconds: 0.11, amp: 0.55)
        hat = Self.noise(mono, seconds: 0.03, amp: 0.22)
        clickDown = Self.blip(mono, frequency: 1760, amp: 0.72)
        clickUp = Self.blip(mono, frequency: 1175, amp: 0.28)
        engine.attach(beatMixer)
        engine.attach(clickMixer)
        engine.attach(clickNode)
        for node in nodes {
            engine.attach(node)
            engine.connect(node, to: beatMixer, format: mono)
        }
        engine.connect(beatMixer, to: engine.mainMixerNode, format: mono)
        engine.connect(clickNode, to: clickMixer, format: mono)
        engine.connect(clickMixer, to: engine.mainMixerNode, format: mono)
        attachVocalChain(format: mono)
        engine.attach(padMixer)
        if let dynamics = appleEffect(kAudioUnitSubType_DynamicsProcessor) {
            engine.attach(dynamics)
            engine.connect(padMixer, to: dynamics, format: mono)
            engine.connect(dynamics, to: engine.mainMixerNode, format: mono)
            padDynamics = dynamics
            setDynamics(dynamics, enabled: false, amount: 0.45)
        } else {
            engine.connect(padMixer, to: engine.mainMixerNode, format: mono)
        }
        padKits = Self.padKit(mono)
        for _ in 0..<8 {
            let node = AVAudioPlayerNode()
            let boost = Self.makePadBoost()
            padPlayers.append(node)
            padBoosts.append(boost)
            engine.attach(node)
            engine.attach(boost)
            engine.connect(node, to: boost, format: mono)
            engine.connect(boost, to: padMixer, format: mono)
        }
        for _ in 0..<8 {
            let node = AVAudioPlayerNode()
            pianoPlayers.append(node)
            engine.attach(node)
        }
        engine.attach(pianoSampler)
        wirePiano(format: mono)
        installMasterDynamics()
        if outputTapNode == nil {
            installOutputTap(on: engine.mainMixerNode)
        }
        engine.prepare()
        prepared = true
        applyPendingPianoTone()
        applyEngineDynamics()
        ensureDynamicsTimer()
        // Do not auto-start on prepare — engine.start() during launch froze the Mac window.
        if running { try? engine.start() }
    }

    /// Keeps the metronome on the quarter-note grid of `bpm`. While transport is running, a seek or loop re-locks it to the playhead.
    /// Loop wraps keep the host clock running when `allowReanchor` is true and the playhead only moved backward by a cycle.
    func setClick(on: Bool, gain: Double, bpm: Int, playhead: Double, playing: Bool, allowReanchor: Bool = true) {
        let gain = Float(max(0, min(1, gain)))
        clickGain = gain
        // Do not build the audio graph just to silence the metronome — that froze macOS on RMPad / Start New.
        guard on, playing else {
            clickOn = false
            transportClick = false
            if prepared {
                clickNode.volume = 1
                clickMixer.outputVolume = 0
                silenceClick()
            }
            clickWatchPlayhead = playhead
            clickWatchPlaying = false
            return
        }
        prepareIfNeeded()
        clickNode.volume = 1
        clickMixer.outputVolume = gain
        let becameOn = !clickOn
        clickOn = true
        transportClick = true
        self.bpm = max(1, bpm)
        startEngine()
        let beat = (playhead - 1) * 4
        let step = (Double(self.bpm) / 60.0 / 4.0) / 30.0
        let jumped: Bool = {
            guard let previous = clickWatchPlayhead else { return true }
            let delta = playhead - previous
            if abs(delta - step) <= 0.45 { return false }
            // Loop wrap: playhead jumped backward by one or more bars while transport stayed live.
            if delta < -0.2, clickWatchPlaying { return false }
            return true
        }()
        if becameOn || clickAnchorHost == nil || clickArmedBPM != self.bpm || playing != clickWatchPlaying || (playing && jumped && allowReanchor) {
            reanchorClick(beat: beat)
        }
        clickWatchPlayhead = playhead
        clickWatchPlaying = playing
        scheduleUpcomingClicks()
    }

    /// Light path used by the 30 Hz UI clock — schedules ahead without re-arming/restarting the click.
    func advanceClickSchedule(playhead: Double) {
        guard clickOn, transportClick, clickAnchorHost != nil else { return }
        clickWatchPlayhead = playhead
        scheduleUpcomingClicks()
    }

    private func reanchorClick(beat: Double) {
        clickNode.stop()
        clickNode.play()
        clickAnchorHost = mach_absolute_time()
        clickAnchorBeat = beat
        clickArmedBPM = bpm
        clickQuarterIndex = max(0, Int(floor(beat)))
        clickBeatNow = beat
        clickLead = 0
        lastScheduledBeat = clickQuarterIndex - 1
    }

    /// Hard stop — flush scheduled metronome buffers so click cannot ring after pause/stop.
    private func silenceClick() {
        clickTimer?.invalidate()
        clickTimer = nil
        transportClick = false
        clickOn = false
        clickWatchPlaying = false
        if prepared {
            clickMixer.outputVolume = 0
            clickNode.stop()
            clickNode.reset()
        }
        clickAnchorHost = nil
        clickWatchPlayhead = nil
        lastScheduledBeat = -999999
        clickLead = 0
    }

    /// Public kill used by transport so metronome dies the instant pause/stop is pressed.
    func killClick() {
        silenceClick()
    }

    /// Quarter-note index of the running click. Beat 1 of every bar is `index % 4 == 0`.
    private(set) var clickQuarterIndex: Int = 0
    private(set) var clickBeatNow: Double = 0
    private(set) var transportClick = false
    /// Same offset on every click, so the first beat does not pull the next beat early.
    private var clickLead: Double = 0

    private func scheduleUpcomingClicks() {
        guard clickOn, let anchorHost = clickAnchorHost, let down = clickDown, let up = clickUp else { return }
        if !clickNode.isPlaying { clickNode.play() }
        let spb = 60.0 / Double(max(bpm, 1))
        let elapsed = hostSeconds(mach_absolute_time()) - hostSeconds(anchorHost)
        let beatNow = clickAnchorBeat + elapsed / spb
        clickBeatNow = beatNow
        clickQuarterIndex = max(0, Int(floor(beatNow + 0.001)))
        let due = (Double(clickQuarterIndex) - clickAnchorBeat) * spb - elapsed
        if lastScheduledBeat < clickQuarterIndex, due < 0.012 {
            clickLead = 0.012 - due
        }
        var index = clickQuarterIndex
        let horizon = beatNow + 2
        while Double(index) < horizon {
            if index >= 0, index > lastScheduledBeat {
                let delay = (Double(index) - clickAnchorBeat) * spb - elapsed + clickLead
                if delay >= 0.004 {
                    let buffer = index % 4 == 0 ? down : up
                    clickNode.scheduleBuffer(buffer, at: hostTime(after: delay), options: [], completionHandler: nil)
                    lastScheduledBeat = index
                }
            }
            index += 1
        }
    }

    private func hostSeconds(_ ticks: UInt64) -> Double {
        var scale = mach_timebase_info_data_t()
        mach_timebase_info(&scale)
        return Double(ticks) * Double(scale.numer) / Double(scale.denom) / 1_000_000_000
    }

    /// Moves the live vocal toward the scale note. Retune time is how fast the pitch catches.
    func chasePitch(
        sourceHz: Double,
        targetHz: Double,
        retuneMs: Int,
        formant: Int,
        reverb: Double,
        enabled: Bool,
        monitor: Bool,
        strength: Double = 1,
        flexTune: Double = 0,
        humanize: Double = 0,
        vibrato: Double = 0,
        pitchDrift: Double = 0,
        modern: Bool = true,
        leadTracking: Bool = false,
        tenorRange: Bool = false
    ) {
        prepareIfNeeded()
        var amount = Float(max(0, min(1, strength)))
        // Flex-Tune softens hard snaps when the singer is already near the note.
        if enabled, sourceHz > 55, targetHz > 55, flexTune > 0.5 {
            let centsOff = abs(1200 * log2(sourceHz / targetHz))
            let flex = Float(min(1, max(0, flexTune / 100)))
            let near = Float(max(0, min(1, 1 - (centsOff / 80))))
            amount *= max(0.25, 1 - flex * near * 0.55)
        }
        // Range gate — Alto favors mid register; Tenor allows lower fundamentals.
        if enabled, sourceHz > 55 {
            let lo = tenorRange ? 90.0 : 140.0
            let hi = leadTracking ? 1200.0 : 980.0
            if sourceHz < lo || sourceHz > hi {
                amount *= 0.35
            }
        }
        let desired: Float
        if enabled, amount > 0.01, sourceHz > 55, targetHz > 55 {
            let raw = 1200 * log2(targetHz / sourceHz)
            desired = Float(max(-800, min(800, raw))) * amount
        } else {
            desired = 0
        }
        var follow = retuneMs <= 1 ? 1 : Float(min(1, (1.0 / 30.0) / (Double(retuneMs) / 1000.0)))
        if modern { follow = min(1, follow * 1.35) }
        if leadTracking { follow = min(1, follow * 1.2) }
        // Humanize: slow random offset so snaps feel less robotic.
        let humanAmt = Float(min(1, max(0, humanize / 100)))
        if enabled, humanAmt > 0.01 {
            humanizeOffset += (Float.random(in: -12...12) * humanAmt - humanizeOffset) * 0.08
        } else {
            humanizeOffset *= 0.85
        }
        vibratoPhase += 0.18 + (vibrato / 100) * 0.35
        driftPhase += 0.03 + (pitchDrift / 100) * 0.05
        let vibCents = enabled ? Float(sin(vibratoPhase) * (vibrato / 100) * 18) : 0
        let driftCents = enabled ? Float(sin(driftPhase * 0.37) * (pitchDrift / 100) * 10) : 0
        appliedCents += (desired - appliedCents) * follow
        if abs(appliedCents) < 1 { appliedCents = 0 }
        let out = appliedCents + humanizeOffset + vibCents + driftCents
        timePitch.pitch = enabled ? out : 0
        timePitch.overlap = max(3, min(32, 8 + Float(formant) * 1.5))
        // Plate stays dry unless monitoring/recording with plate dialed in.
        if enabled || monitor {
            plate.wetDryMix = Float(max(0, min(100, reverb)))
        }
    }

    func setMonitorGain(drive: Double, pad: Bool, open: Bool) {
        let padDb = pad ? -12.0 : 0
        let driveDb = (drive - 28) * 0.35
        let level = Float(min(1.4, CoachFormat.linear(db: driveDb + padDb)))
        if !vocalFileLive {
            vocalMixer.outputVolume = open ? level : 0
        }
    }

    struct StripVoice {
        var id: String
        var url: URL
        var delay: Double
        var offset: Double
        var length: Double
        var volume: Float
        var pan: Float
        var loops: Bool = false
    }

    @discardableResult
    func playStrips(_ voices: [StripVoice], silenceClick: Bool = true) -> Int {
        prepareIfNeeded()
        stopPattern()
        stopFile()
        clearStrips()
        activatePlaybackSession()
        var armed: [(StripVoice, AVAudioPlayer)] = []
        for voice in voices {
            guard let player = openStripPlayer(voice.url), player.duration > 0.05 else { continue }
            player.volume = min(1, voice.volume)
            player.pan = max(-1, min(1, voice.pan))
            player.enableRate = true
            player.rate = 1
            player.isMeteringEnabled = true
            player.prepareToPlay()
            if voice.offset > 0.05, voice.offset < player.duration {
                player.currentTime = voice.offset
            }
            armed.append((voice, player))
        }
        guard let clock = armed.first?.1.deviceCurrentTime else { return 0 }
        let lead = 0.06
        let start = clock + lead
        for (voice, player) in armed {
            let when = start + max(0, voice.delay)
            player.volume = heard(voice.volume)
            player.pan = max(-1, min(1, voice.pan))
            player.numberOfLoops = voice.loops ? -1 : 0
            player.play(atTime: when)
            fileVoices.append((voice.id, player, when, voice.volume, voice.pan))
            let span = lead + max(0, voice.delay) + max(0.05, voice.length)
            let timer = Timer(timeInterval: span, repeats: false) { [weak player] _ in
                player?.stop()
            }
            RunLoop.main.add(timer, forMode: .common)
            clipStops.append(timer)
        }
        startEngine()
        if silenceClick { self.silenceClick() }
        return armed.count
    }

    /// Moves already-playing strip files to a new playhead without tearing down the click clock.
    func retargetStrips(_ voices: [StripVoice]) {
        prepareIfNeeded()
        activatePlaybackSession()
        let alive = Set(voices.map(\.id))
        for index in fileVoices.indices.reversed() where alive.contains(fileVoices[index].id) == false {
            fileVoices[index].player.stop()
            fileVoices.remove(at: index)
        }
        for timer in clipStops { timer.invalidate() }
        clipStops.removeAll()
        for voice in voices {
            if let index = fileVoices.firstIndex(where: { $0.id == voice.id }) {
                let player = fileVoices[index].player
                let target = min(max(0, voice.offset), max(0, player.duration - 0.01))
                player.currentTime = target
                player.volume = heard(voice.volume)
                player.pan = max(-1, min(1, voice.pan))
                player.numberOfLoops = voice.loops ? -1 : 0
                if player.isPlaying == false { player.play() }
                fileVoices[index].gain = voice.volume
                fileVoices[index].pan = voice.pan
                let span = max(0.05, voice.length)
                let timer = Timer(timeInterval: span, repeats: false) { [weak player] _ in
                    player?.stop()
                }
                RunLoop.main.add(timer, forMode: .common)
                clipStops.append(timer)
            } else if let player = openStripPlayer(voice.url), player.duration > 0.05 {
                player.enableRate = true
                player.rate = 1
                player.isMeteringEnabled = true
                player.prepareToPlay()
                player.currentTime = min(max(0, voice.offset), max(0, player.duration - 0.01))
                player.volume = heard(voice.volume)
                player.pan = max(-1, min(1, voice.pan))
                player.numberOfLoops = voice.loops ? -1 : 0
                player.play()
                fileVoices.append((voice.id, player, 0, voice.volume, voice.pan))
                let timer = Timer(timeInterval: max(0.05, voice.length), repeats: false) { [weak player] _ in
                    player?.stop()
                }
                RunLoop.main.add(timer, forMode: .common)
                clipStops.append(timer)
            }
        }
        startEngine()
    }

    func setStrip(trackID: String, volume: Float, pan: Float) {
        let pan = max(-1, min(1, pan))
        for item in stripPlayers where item.id.hasPrefix(trackID + "|") {
            item.mixer.outputVolume = volume
            item.mixer.pan = pan
        }
        if trackID == "trk-beat" {
            fileGain = volume
            filePan = pan
        }
        for index in fileVoices.indices where fileVoices[index].id.hasPrefix(trackID + "|") {
            fileVoices[index].gain = volume
            fileVoices[index].pan = pan
            fileVoices[index].player.volume = heard(volume)
            fileVoices[index].player.pan = pan
        }
        applyFileBus()
    }

    func setStripRate(trackID: String, rate: Float) {
        let rate = max(0.5, min(2.0, rate))
        for index in fileVoices.indices where fileVoices[index].id.hasPrefix(trackID + "|") {
            fileVoices[index].player.enableRate = true
            fileVoices[index].player.rate = rate
        }
    }

    /// Bus 1 drives the plate as verb. Bus 2 drives it as delay. The louder send wins the mix.
    func setBusSends(verbDB: Float, delayDB: Float, extraDB: Float = -60) {
        func amount(_ db: Float) -> Float {
            // −60 dB and below is fully dry / send off.
            guard db > -59.5 else { return 0 }
            return min(1, max(0, (db + 60) / 66))
        }
        let wet = max(amount(verbDB), amount(delayDB), amount(extraDB))
        plate.wetDryMix = wet * 70
    }

    func setStripFX(trackID: String, effect: AutomationEffect, amount: Float) {
        let amount = max(0, min(1, amount))
        // Zero amount = tool off — do not leave a filter/EQ duck on the play path.
        guard amount > 0.02 else {
            stripFX.removeValue(forKey: trackID)
            setStripRate(trackID: trackID, rate: 1)
            applyFileBus()
            return
        }
        stripFX[trackID] = (effect, amount)
        switch effect {
        case .reverb, .chorus:
            plate.wetDryMix = max(plate.wetDryMix, amount * (effect == .chorus ? 28 : 45))
        case .echo, .delay:
            plate.wetDryMix = max(plate.wetDryMix, amount * 32)
            setStripRate(trackID: trackID, rate: 1)
        case .filter, .eq:
            // Mild low-pass feel via rate/timbre on the strip player.
            setStripRate(trackID: trackID, rate: max(0.85, 1 - amount * 0.12))
        case .compressor:
            // Soft makeup — strip gain is nudged in applyFileBus via stripFX lookup.
            break
        case .distortion:
            break
        }
        applyFileBus()
    }

    /// Applies insert stack wetness for a track (mixer FX slots).
    /// Dynamics / Peak Limiter are handled by `setTrackDynamics` — they must not duck strip playback here.
    func applyInsertStack(trackID: String, names: [String], amounts: [Float] = []) {
        let colorNames = names.filter { name in
            isCompressorName(name) == false && isLimiterName(name) == false
        }
        if colorNames.isEmpty {
            stripFX.removeValue(forKey: trackID)
            setStripRate(trackID: trackID, rate: 1)
            applyFileBus()
            return
        }
        var wet: Float = 0
        for (index, name) in colorNames.enumerated() {
            let amount = amounts.indices.contains(index) ? amounts[index] : 0.35
            guard let effect = AutomationEffect(rawValue: name) else { continue }
            setStripFX(trackID: trackID, effect: effect, amount: amount)
            wet = max(wet, amount)
        }
        if wet > 0.02 {
            plate.wetDryMix = max(plate.wetDryMix, wet * 20)
        }
        applyFileBus()
    }

    /// Apple Dynamics Processor on each bus, plus Peak Limiter on the master. Third-party Audio Units attach beside them.
    func setTrackDynamics(trackID: String, names: [String]) {
        let compress = names.contains { isCompressorName($0) }
        let limit = names.contains { isLimiterName($0) }
        if let current = trackDynamics[trackID], current.compress == compress, current.limit == limit {
            return
        }
        trackDynamics[trackID] = (compress, limit, compress || limit ? 0.55 : 0)
        guard prepared else { return }
        applyEngineDynamics()
        ensureDynamicsTimer()
    }

    func useHostedInstrument(_ id: String?) {
        guard let id else {
            hostedInstrumentID = nil
            if let unit = hostedInstrument, engine.attachedNodes.contains(unit) {
                engine.disconnectNodeOutput(unit)
            }
            hostedInstrument = nil
            return
        }
        if hostedInstrumentID == id, hostedInstrument != nil { return }
        hostedInstrumentID = id
        let pluginID = id
        Task { @MainActor in
            AUHostManager.shared.instantiate(id: pluginID) { [weak self] unit in
                guard let self, self.hostedInstrumentID == pluginID, let unit else { return }
                self.connectHostedInstrument(unit)
            }
        }
    }

    func attachHostedEffect(trackID: String, unit: AVAudioUnit?) {
        guard prepared, let unit else { return }
        if engine.attachedNodes.contains(unit) == false { engine.attach(unit) }
        hostedEffects[trackID] = unit
        let running = engine.isRunning
        if running { engine.pause() }
        if trackID == "trk-master" {
            rebuildMasterChain()
        } else if trackID == "trk-piano" {
            reconnect(pianoPlate, through: unit, then: pianoDynamics)
        } else if trackID == "trk-rmpad" || trackID.hasPrefix("trk-pad-") {
            reconnect(padMixer, through: unit, then: padDynamics)
        } else {
            rebuildMasterChain()
        }
        if running { try? engine.start() }
    }

    private func appleEffect(_ subtype: OSType) -> AVAudioUnitEffect? {
        let desc = AudioComponentDescription(
            componentType: kAudioUnitType_Effect,
            componentSubType: subtype,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        )
        return AVAudioUnitEffect(audioComponentDescription: desc)
    }

    private func installMasterDynamics() {
        guard masterDynamics == nil,
              let dynamics = appleEffect(kAudioUnitSubType_DynamicsProcessor),
              let limiter = appleEffect(kAudioUnitSubType_PeakLimiter) else { return }
        engine.attach(dynamics)
        engine.attach(limiter)
        masterDynamics = dynamics
        masterLimiter = limiter
        setDynamics(dynamics, enabled: false, amount: 0.45)
        setLimiter(limiter, enabled: false, amount: 0)
        rebuildMasterChain()
    }

    private func rebuildMasterChain() {
        guard let dynamics = masterDynamics, let limiter = masterLimiter else { return }
        removeOutputTap()
        engine.disconnectNodeOutput(engine.mainMixerNode)
        engine.disconnectNodeOutput(dynamics)
        engine.disconnectNodeOutput(limiter)
        var source: AVAudioNode = engine.mainMixerNode
        for (trackID, unit) in hostedEffects where trackID != "trk-piano" && trackID != "trk-rmpad" && trackID.hasPrefix("trk-pad-") == false {
            if engine.attachedNodes.contains(unit) == false { engine.attach(unit) }
            engine.disconnectNodeOutput(unit)
            engine.connect(source, to: unit, format: nil)
            source = unit
        }
        engine.connect(source, to: dynamics, format: nil)
        engine.connect(dynamics, to: limiter, format: nil)
        engine.connect(limiter, to: engine.outputNode, format: nil)
        installOutputTap(on: limiter)
    }

    private func removeOutputTap() {
        outputTapNode?.removeTap(onBus: 0)
        outputTapNode = nil
    }

    /// Hears the master bus: pads, piano, clicks, and arrangement files.
    private func installOutputTap(on node: AVAudioNode) {
        removeOutputTap()
        guard node.engine != nil else { return }
        let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return }
        node.installTap(onBus: 0, bufferSize: 512, format: format) { [weak self] buffer, _ in
            self?.captureBus(buffer)
        }
        outputTapNode = node
    }

    private func captureBus(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return }
        let count = min(2, Int(buffer.format.channelCount))
        guard count > 0 else { return }
        var peak0: Float = 0
        var peak1: Float = 0
        var energy = 0.0
        let leftSamples = channels[0]
        for index in 0..<frames {
            let sample = abs(leftSamples[index])
            if sample > peak0 { peak0 = sample }
            energy += Double(sample * sample)
        }
        if count > 1 {
            let rightSamples = channels[1]
            for index in 0..<frames {
                let sample = abs(rightSamples[index])
                if sample > peak1 { peak1 = sample }
                energy += Double(sample * sample)
            }
        } else {
            peak1 = peak0
        }
        let left = Self.linearToDb(peak0)
        let right = Self.linearToDb(peak1)
        let rms = Self.linearToDb(Float(sqrt(energy / Double(frames * count))))
        busMeter.store(left: left, right: right, rms: rms)
    }

    private static func linearToDb(_ linear: Float) -> Double {
        let value = Double(linear)
        guard value > 0.000001 else { return -60 }
        return min(0, max(-60, 20 * log10(value)))
    }

    private func reconnect(_ source: AVAudioNode, through unit: AVAudioUnit, then next: AVAudioNode?) {
        engine.disconnectNodeOutput(source)
        engine.disconnectNodeOutput(unit)
        engine.connect(source, to: unit, format: nil)
        if let next {
            engine.disconnectNodeOutput(next)
            engine.connect(unit, to: next, format: nil)
            engine.connect(next, to: engine.mainMixerNode, format: nil)
        } else {
            engine.connect(unit, to: engine.mainMixerNode, format: nil)
        }
    }

    private func connectHostedInstrument(_ unit: AVAudioUnit) {
        if engine.attachedNodes.contains(unit) == false { engine.attach(unit) }
        let running = engine.isRunning
        if running { engine.pause() }
        engine.disconnectNodeOutput(unit)
        engine.connect(unit, to: pianoMixer, format: nil)
        hostedInstrument = unit
        if running { try? engine.start() }
    }

    private func sendHosted(note: Int, velocity: Float, on: Bool) {
        guard let unit = hostedInstrument else { return }
        if let midi = unit as? AVAudioUnitMIDIInstrument {
            if on {
                midi.startNote(UInt8(clamping: note), withVelocity: UInt8(max(1, min(127, Int(velocity * 127)))), onChannel: 0)
            } else {
                midi.stopNote(UInt8(clamping: note), onChannel: 0)
            }
            return
        }
        let status: UInt8 = on ? 0x90 : 0x80
        let vel = on ? UInt8(max(1, min(127, Int(velocity * 127)))) : 0
        var bytes: [UInt8] = [status, UInt8(clamping: note), vel]
        guard let block = unit.auAudioUnit.scheduleMIDIEventBlock else { return }
        bytes.withUnsafeMutableBufferPointer { pointer in
            guard let base = pointer.baseAddress else { return }
            block(AUEventSampleTimeImmediate, 0, 3, base)
        }
    }

    private func applyEngineDynamics() {
        if let unit = masterDynamics {
            let dyn = trackDynamics["trk-master"]
            setDynamics(unit, enabled: dyn?.compress == true, amount: dyn?.amount ?? 0.45)
        }
        if let unit = masterLimiter {
            let dyn = trackDynamics["trk-master"]
            // Limiter stays off until the user arms Peak Limiter on the master.
            let limiting = dyn?.limit == true
            setLimiter(unit, enabled: limiting, amount: limiting ? (dyn?.amount ?? 0.2) : 0)
        }
        if let unit = pianoDynamics {
            let dyn = trackDynamics["trk-piano"]
            setDynamics(unit, enabled: dyn?.compress == true, amount: dyn?.amount ?? 0.45)
        }
        let padOn = trackDynamics.contains { key, value in
            (key == "trk-rmpad" || key.hasPrefix("trk-pad-")) && value.compress
        }
        if let unit = padDynamics {
            setDynamics(unit, enabled: padOn, amount: 0.55)
        }
    }

    private func setDynamics(_ unit: AVAudioUnit, enabled: Bool, amount: Float) {
        setGlobal(unit, 0, enabled ? (-24 + (1 - amount) * 14) : 20)
        setGlobal(unit, 1, enabled ? 5 : 40)
        setGlobal(unit, 2, 1)
        setGlobal(unit, 4, 0.01)
        setGlobal(unit, 5, enabled ? 0.16 : 0.05)
        setGlobal(unit, 6, enabled ? amount * 3 : 0)
    }

    private func setLimiter(_ unit: AVAudioUnit, enabled: Bool, amount: Float) {
        setGlobal(unit, 0, 0.01)
        setGlobal(unit, 1, 0.06)
        setGlobal(unit, 2, enabled ? amount * 8 : 0)
    }

    private func setGlobal(_ unit: AVAudioUnit, _ param: AudioUnitParameterID, _ value: Float) {
        AudioUnitSetParameter(unit.audioUnit, param, kAudioUnitScope_Global, 0, value, 0)
    }

    private func ensureDynamicsTimer() {
        let needs = trackDynamics.values.contains { $0.compress || $0.limit }
        if needs == false {
            dynamicsTimer?.invalidate()
            dynamicsTimer = nil
            return
        }
        if dynamicsTimer != nil { return }
        dynamicsTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.tickDynamics()
        }
    }

    private func tickDynamics() {
        for index in fileVoices.indices {
            let id = fileVoices[index].id
            let trackID = id.split(separator: "|").first.map(String.init) ?? id
            guard let dyn = trackDynamics[trackID], dyn.compress || dyn.limit else { continue }
            let player = fileVoices[index].player
            player.isMeteringEnabled = true
            player.updateMeters()
            let db = player.averagePower(forChannel: 0)
            var gain = fileVoices[index].gain
            if dyn.compress {
                let threshold: Float = -22 + (1 - dyn.amount) * 10
                let over = db - threshold
                if over > 0 { gain *= pow(10, -(over * 0.7) / 20) }
            }
            if dyn.limit, db > -0.5 {
                gain *= pow(10, (-0.5 - db) / 20)
            }
            player.volume = heard(max(0, gain))
        }
    }

    private func isCompressorName(_ name: String) -> Bool {
        let value = name.lowercased()
        return value.contains("comp") || value.contains("dynamics") || value.contains("kotelnikov")
            || value.contains("roughrider") || value.contains("rough rider") || value.contains("mjuc")
            || value.contains("ott") || value.contains("dirty la")
    }

    private func isLimiterName(_ name: String) -> Bool {
        name.lowercased().contains("limit")
    }

    private func hostTime(after seconds: Double) -> AVAudioTime {
        var scale = mach_timebase_info_data_t()
        mach_timebase_info(&scale)
        let nanos = seconds * 1_000_000_000
        let ticks = nanos * Double(scale.denom) / Double(scale.numer)
        return AVAudioTime(hostTime: mach_absolute_time() + UInt64(max(0, ticks)))
    }

    private func clearStrips() {
        for item in stripPlayers {
            item.player.stop()
            engine.disconnectNodeOutput(item.mixer)
            if engine.attachedNodes.contains(item.player) { engine.detach(item.player) }
            if engine.attachedNodes.contains(item.mixer) { engine.detach(item.mixer) }
        }
        stripPlayers.removeAll()
    }

    /// Opens a strip file, rewriting wav/mp3/aiff into PCM when the player cannot read the original.
    private func openStripPlayer(_ url: URL) -> AVAudioPlayer? {
        if let player = try? AVAudioPlayer(contentsOf: url), player.duration > 0.05 { return player }
        let safe = url.lastPathComponent.replacingOccurrences(of: "|", with: "-")
        let caf = FileManager.default.temporaryDirectory.appendingPathComponent("play-\(safe).caf")
        try? FileManager.default.removeItem(at: caf)
        guard transcodeForPlayback(from: url, to: caf),
              let player = try? AVAudioPlayer(contentsOf: caf), player.duration > 0.05 else { return nil }
        return player
    }

    /// Writes a linear PCM CAF so arrangement and bank playback can open wav, mp3, and aiff.
    @discardableResult
    func transcodeForPlayback(from source: URL, to destination: URL) -> Bool {
        guard let input = try? AVAudioFile(forReading: source) else { return false }
        let inFormat = input.processingFormat
        guard inFormat.channelCount > 0, inFormat.sampleRate > 0,
              let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: inFormat.sampleRate, channels: inFormat.channelCount, interleaved: true),
              let output = try? AVAudioFile(forWriting: destination, settings: outFormat.settings, commonFormat: .pcmFormatFloat32, interleaved: true) else { return false }
        let chunk: AVAudioFrameCount = 8192
        guard let inBuffer = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: chunk) else { return false }
        let same = inFormat.commonFormat == outFormat.commonFormat
            && inFormat.sampleRate == outFormat.sampleRate
            && inFormat.channelCount == outFormat.channelCount
            && inFormat.isInterleaved == outFormat.isInterleaved
        if same {
            while true {
                inBuffer.frameLength = 0
                do { try input.read(into: inBuffer) } catch { break }
                if inBuffer.frameLength == 0 { break }
                do { try output.write(from: inBuffer) } catch { return false }
            }
            return input.length > 0
        }
        guard let converter = AVAudioConverter(from: inFormat, to: outFormat),
              let outBuffer = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: chunk) else { return false }
        var wrote = false
        while true {
            inBuffer.frameLength = 0
            do { try input.read(into: inBuffer) } catch { break }
            if inBuffer.frameLength == 0 { break }
            var fed = false
            var error: NSError?
            converter.convert(to: outBuffer, error: &error) { _, status in
                if fed {
                    status.pointee = .noDataNow
                    return nil
                }
                fed = true
                status.pointee = .haveData
                return inBuffer
            }
            if error != nil || outBuffer.frameLength == 0 { return wrote }
            do { try output.write(from: outBuffer) } catch { return false }
            wrote = true
        }
        return wrote
    }

    func setMix(beatDb: Double, beatPan: Double, beatMute: Bool, masterDb: Double, masterMute: Bool) {
        prepareIfNeeded()
        let beat = beatMute ? 0 : CoachFormat.linear(db: beatDb)
        let master = masterMute ? 0 : CoachFormat.linear(db: masterDb)
        beatMixer.outputVolume = Float(min(1.4, beat))
        beatMixer.pan = Float(max(-1, min(1, beatPan / 64)))
        masterLinear = Float(min(1, master))
        engine.mainMixerNode.outputVolume = Float(min(1.2, master))
        applyFileBus()
    }

    private func heard(_ strip: Float) -> Float {
        min(1, max(0, strip * masterLinear))
    }

    private func applyFileBus() {
        filePlayer?.volume = heard(fileGain)
        filePlayer?.pan = filePan
        for index in fileVoices.indices {
            var gain = fileVoices[index].gain
            let trackID = fileVoices[index].id.split(separator: "|").first.map(String.init) ?? fileVoices[index].id
            if let fx = stripFX[trackID] {
                switch fx.0 {
                case .compressor:
                    gain *= 1 + fx.1 * 0.35
                case .distortion:
                    gain *= 1 + fx.1 * 0.55
                case .filter, .eq:
                    gain *= max(0.4, 1 - fx.1 * 0.25)
                default:
                    break
                }
            }
            fileVoices[index].player.volume = heard(gain)
            fileVoices[index].player.pan = fileVoices[index].pan
        }
    }

    func playPattern() {
        prepareIfNeeded()
        stopFile()
        activatePlaybackSession()
        startEngine()
        armNodes()
        patternLive = true
        step = 0
        scheduleTimer()
        fire()
    }

    @discardableResult
    func playFile(_ url: URL) -> Bool {
        stopPattern()
        stopFile()
        activatePlaybackSession()
        guard let player = try? AVAudioPlayer(contentsOf: url), player.duration > 0.05 else { return false }
        player.numberOfLoops = 0
        fileGain = 1
        filePan = 0
        player.volume = heard(fileGain)
        player.pan = filePan
        player.isMeteringEnabled = true
        player.prepareToPlay()
        player.play()
        filePlayer = player
        return true
    }

    func stopAll() {
        stopPattern()
        stopFile()
        silenceClick()
        guard prepared else { return }
        // iOS can pause to save power. macOS keeps the graph running so the next
        // pad/transport click never blocks on engine.start().
        if preferKeepRunning == false, engine.isRunning {
            engine.pause()
        }
        clearStrips()
        lock.lock()
        writer = nil
        lock.unlock()
    }

    func stopPattern() {
        patternLive = false
        timer?.invalidate()
        timer = nil
        guard prepared else {
            step = 0
            return
        }
        nodes.forEach { $0.stop() }
        step = 0
        onStep?(-1)
    }

    func setTempo(_ bpm: Int) {
        self.bpm = bpm
        guard patternLive else { return }
        scheduleTimer()
    }

    func enableInput() throws {
        prepareIfNeeded()
        #if os(iOS)
        try prepareCaptureSession()
        #else
        applyPreferredInputDevice()
        #endif
        if engine.isRunning { engine.stop() }
        engine.reset()
        rewire()
        try engine.start()
        if patternLive { armNodes() }
        let input = engine.inputNode
        let fmt = input.inputFormat(forBus: 0)
        let outFmt = input.outputFormat(forBus: 0)
        let tapFmt = (fmt.sampleRate > 0 && fmt.channelCount > 0) ? fmt : outFmt
        guard tapFmt.sampleRate > 0, tapFmt.channelCount > 0 else {
            inputLive = false
            throw CocoaError(.fileReadUnknown)
        }
        engine.connect(input, to: vocalMixer, format: tapFmt)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 512, format: tapFmt) { [weak self] buffer, _ in
            self?.ingest(buffer)
        }
        inputLive = true
        vocalMixer.outputVolume = 0.9
    }

    func startWriter(url: URL, tuned: Bool) throws {
        if !inputLive { try enableInput() }
        guard let fmt = format ?? AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let hardware = engine.inputNode.outputFormat(forBus: 0)
        let printed = plate.outputFormat(forBus: 0)
        let usePrint = tuned && printed.sampleRate > 0 && printed.channelCount > 0
        recordTuned = usePrint
        let fileFormat = usePrint ? printed : (hardware.sampleRate > 0 ? hardware : fmt)
        let file = try AVAudioFile(forWriting: url, settings: fileFormat.settings)
        lock.lock()
        writer = file
        writerURL = url
        recordStarted = Date()
        lock.unlock()
        if usePrint { installPrintTap() }
    }

    func stopWriter() -> (URL?, Int) {
        lock.lock()
        let url = writerURL
        let started = recordStarted
        writer = nil
        writerURL = nil
        recordStarted = nil
        recordTuned = false
        lock.unlock()
        plate.removeTap(onBus: 0)
        let seconds = max(1, Int(Date().timeIntervalSince(started ?? Date()).rounded()))
        return (url, seconds)
    }

    func disableInput() {
        if inputLive {
            engine.inputNode.removeTap(onBus: 0)
            inputLive = false
        }
    }

    func snapshot() -> (peak: Double, rms: Double, hz: Double) {
        lock.lock()
        defer { lock.unlock() }
        return (peakDb, rmsDb, detectedHz)
    }

    /// Post-fader stereo level of whatever is actually reaching the speakers.
    /// The output tap hears pads, piano, and arrangement files. File meters are only a fallback.
    func outputLevels() -> (left: Double, right: Double, rms: Double, playing: Bool) {
        let bus = busMeter.read()
        if bus.fresh {
            let playing = bus.left > -59 || bus.right > -59
            return (bus.left, bus.right, bus.rms, playing)
        }
        var leftPower = 0.0
        var rightPower = 0.0
        var rmsPower = 0.0
        var playing = false
        if let filePlayer {
            accumulate(filePlayer, start: 0, into: &leftPower, &rightPower, &rmsPower, &playing)
        }
        for item in fileVoices {
            accumulate(item.player, start: item.start, into: &leftPower, &rightPower, &rmsPower, &playing)
        }
        return (powerToDb(leftPower), powerToDb(rightPower), powerToDb(rmsPower), playing)
    }

    /// Post-channel-fader level for each strip. Master is not folded in, so a channel fader moves only that meter.
    func stripLevels() -> [String: (left: Double, right: Double, rms: Double, playing: Bool)] {
        var power: [String: (left: Double, right: Double, rms: Double, playing: Bool)] = [:]
        if let filePlayer {
            addStrip("trk-beat", player: filePlayer, start: 0, gain: fileGain, pan: filePan, into: &power)
        }
        for item in fileVoices {
            let trackID = item.id.split(separator: "|").first.map(String.init) ?? item.id
            addStrip(trackID, player: item.player, start: item.start, gain: item.gain, pan: item.pan, into: &power)
        }
        return power.mapValues { value in
            (powerToDb(value.left), powerToDb(value.right), powerToDb(value.rms), value.playing)
        }
    }

    private func addStrip(_ id: String, player: AVAudioPlayer, start: TimeInterval, gain: Float, pan: Float, into power: inout [String: (left: Double, right: Double, rms: Double, playing: Bool)]) {
        var left = power[id]?.left ?? 0
        var right = power[id]?.right ?? 0
        var rms = power[id]?.rms ?? 0
        var playing = power[id]?.playing ?? false
        guard player.isPlaying else {
            power[id] = (left, right, rms, playing)
            return
        }
        if start > 0, player.deviceCurrentTime + 0.01 < start {
            power[id] = (left, right, rms, playing)
            return
        }
        player.updateMeters()
        let channels = max(1, Int(player.numberOfChannels))
        let peakL = meterLinear(player.peakPower(forChannel: 0))
        let peakR = channels > 1 ? meterLinear(player.peakPower(forChannel: 1)) : peakL
        let avgL = meterLinear(player.averagePower(forChannel: 0))
        let avgR = channels > 1 ? meterLinear(player.averagePower(forChannel: 1)) : avgL
        let volume = Double(max(0, gain))
        let pan = Double(max(-1, min(1, pan)))
        let leftGain = volume * (pan > 0 ? 1 - pan : 1)
        let rightGain = volume * (pan < 0 ? 1 + pan : 1)
        let leftPeak = peakL * leftGain
        let rightPeak = peakR * rightGain
        left += leftPeak * leftPeak
        right += rightPeak * rightPeak
        let mean = (avgL + avgR) * 0.5 * volume
        rms += mean * mean
        playing = true
        power[id] = (left, right, rms, playing)
    }

    private func accumulate(_ player: AVAudioPlayer, start: TimeInterval, into left: inout Double, _ right: inout Double, _ rms: inout Double, _ playing: inout Bool) {
        guard player.isPlaying else { return }
        if start > 0, player.deviceCurrentTime + 0.01 < start { return }
        player.updateMeters()
        let channels = max(1, Int(player.numberOfChannels))
        let peakL = meterLinear(player.peakPower(forChannel: 0))
        let peakR = channels > 1 ? meterLinear(player.peakPower(forChannel: 1)) : peakL
        let avgL = meterLinear(player.averagePower(forChannel: 0))
        let avgR = channels > 1 ? meterLinear(player.averagePower(forChannel: 1)) : avgL
        let volume = Double(max(0, player.volume))
        let pan = Double(max(-1, min(1, player.pan)))
        let leftGain = volume * (pan > 0 ? 1 - pan : 1)
        let rightGain = volume * (pan < 0 ? 1 + pan : 1)
        let leftPeak = peakL * leftGain
        let rightPeak = peakR * rightGain
        left += leftPeak * leftPeak
        right += rightPeak * rightPeak
        let mean = (avgL + avgR) * 0.5 * volume
        rms += mean * mean
        playing = true
    }

    private func meterLinear(_ db: Float) -> Double {
        let value = Double(db)
        guard value.isFinite, value > -120 else { return 0 }
        return pow(10, value / 20)
    }

    private func powerToDb(_ power: Double) -> Double {
        guard power > 1e-12 else { return -160 }
        return 20 * log10(sqrt(power))
    }

    private func stopFile() {
        clipStops.forEach { $0.invalidate() }
        clipStops.removeAll()
        filePlayer?.stop()
        filePlayer = nil
        if prepared, engine.attachedNodes.contains(vocalPlayer) {
            vocalPlayer.stop()
        }
        vocalFileLive = false
        fileVoices.forEach { $0.player.stop() }
        fileVoices.removeAll()
    }

    private func attachVocalChain(format: AVAudioFormat) {
        if engine.attachedNodes.contains(vocalMixer) == false { engine.attach(vocalMixer) }
        if engine.attachedNodes.contains(vocalPlayer) == false { engine.attach(vocalPlayer) }
        if engine.attachedNodes.contains(timePitch) == false { engine.attach(timePitch) }
        if engine.attachedNodes.contains(plate) == false { engine.attach(plate) }
        plate.loadFactoryPreset(.largeHall2)
        plate.wetDryMix = 0
        timePitch.rate = 1
        timePitch.pitch = 0
        engine.connect(vocalPlayer, to: vocalMixer, format: format)
        engine.connect(vocalMixer, to: timePitch, format: format)
        engine.connect(timePitch, to: plate, format: format)
        engine.connect(plate, to: engine.mainMixerNode, format: format)
        vocalMixer.outputVolume = 0
    }

    private func installPrintTap() {
        plate.removeTap(onBus: 0)
        let fmt = plate.outputFormat(forBus: 0)
        guard fmt.sampleRate > 0, fmt.channelCount > 0 else { return }
        plate.installTap(onBus: 0, bufferSize: 4096, format: fmt) { [weak self] buffer, _ in
            guard let self else { return }
            self.lock.lock()
            let file = self.writer
            let tuned = self.recordTuned
            self.lock.unlock()
            if tuned { try? file?.write(from: buffer) }
        }
    }

    private func activatePlaybackSession() {
        #if os(iOS)
        if inputLive { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setPreferredSampleRate(48_000)
        try? session.setActive(true)
        startEngine()
        #else
        // macOS uses the default Core Audio output (built-in / USB / Thunderbolt).
        keepEngineRunning()
        #endif
    }

    func renderPadTake(_ events: [(slot: Int, seconds: Double, velocity: Float)], files: [URL?], trims: [(Double, Double)] = [], to url: URL) throws {
        prepareIfNeeded()
        guard let format, padKits.count == 8 else { throw CocoaError(.fileWriteUnknown) }
        let end = (events.map(\.seconds).max() ?? 0) + 1.2
        let frames = AVAudioFrameCount(format.sampleRate * max(0.4, end))
        guard let mix = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let destination = mix.floatChannelData?[0] else { throw CocoaError(.fileWriteUnknown) }
        mix.frameLength = frames
        for event in events {
            let trim = trims.indices.contains(event.slot) ? trims[event.slot] : (0, 1)
            let kit = buffer(for: event.slot, file: files.indices.contains(event.slot) ? files[event.slot] : nil, trimStart: trim.0, trimEnd: trim.1)
            guard let source = kit.floatChannelData?[0] else { continue }
            let start = Int(event.seconds * format.sampleRate)
            for index in 0..<Int(kit.frameLength) {
                let sample = start + index
                if sample >= 0, sample < Int(frames) {
                    destination[sample] += source[index] * event.velocity
                }
            }
        }
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: mix)
    }

    /// Live piano tone. Cutoff 0 is closed, 1 is open. Reverb mix 0 is dry, 1 is fully wet.
    /// Never builds the engine graph from a slider drag — that froze macOS.
    func setPianoTone(cutoff: Float, reverb: Float) {
        pendingCutoff = max(0, min(1, cutoff))
        pendingReverb = max(0, min(1, reverb))
        guard prepared else { return }
        applyPendingPianoTone()
    }

    /// Tune 0.5 = center. 0 = −100¢, 1 = +100¢. Mod opens the filter slightly.
    func setPianoPerformance(tune: Float, mod: Float) {
        pendingTune = max(0, min(1, tune))
        pendingMod = max(0, min(1, mod))
        guard prepared else { return }
        applyPendingPianoTone()
        let bend = UInt16(max(0, min(16_383, Int(8192 + (pendingTune - 0.5) * 8191))))
        pianoSampler.sendPitchBend(bend, onChannel: 0)
    }

    private func applyPendingPianoTone() {
        guard prepared else { return }
        let open = max(0, min(1, pendingCutoff + pendingMod * 0.35))
        let hz = 120 * pow(16000 / 120, open)
        let band = pianoEQ.bands[0]
        band.filterType = .lowPass
        band.frequency = hz
        band.bandwidth = 0.7
        band.gain = 0
        // Fully open cutoff = bypass so the natural sample is not low-passed.
        band.bypass = open >= 0.995
        pianoPlate.wetDryMix = max(0, min(100, pendingReverb * 100))
    }

    private func wirePiano(format: AVAudioFormat) {
        if engine.attachedNodes.contains(pianoMixer) == false { engine.attach(pianoMixer) }
        if engine.attachedNodes.contains(pianoEQ) == false { engine.attach(pianoEQ) }
        if engine.attachedNodes.contains(pianoPlate) == false { engine.attach(pianoPlate) }
        pianoPlate.loadFactoryPreset(.mediumHall)
        pianoPlate.wetDryMix = 0
        let band = pianoEQ.bands[0]
        band.filterType = .lowPass
        band.frequency = 16000
        band.bandwidth = 0.7
        band.gain = 0
        band.bypass = true
        for node in pianoPlayers {
            if engine.attachedNodes.contains(node) == false { engine.attach(node) }
            engine.connect(node, to: pianoMixer, format: format)
        }
        if engine.attachedNodes.contains(pianoSampler) == false { engine.attach(pianoSampler) }
        engine.connect(pianoSampler, to: pianoMixer, format: nil)
        engine.connect(pianoMixer, to: pianoEQ, format: format)
        engine.connect(pianoEQ, to: pianoPlate, format: format)
        if let dynamics = appleEffect(kAudioUnitSubType_DynamicsProcessor) {
            engine.attach(dynamics)
            engine.connect(pianoPlate, to: dynamics, format: format)
            engine.connect(dynamics, to: engine.mainMixerNode, format: format)
            pianoDynamics = dynamics
            setDynamics(dynamics, enabled: false, amount: 0.45)
        } else {
            engine.connect(pianoPlate, to: engine.mainMixerNode, format: format)
        }
    }

    func loadPianoBank(_ fileName: String?) {
        guard prepared else {
            // Defer until the graph is warm — never prepare from a bank switch click.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.warmUpIfNeeded()
                guard self.prepared else { return }
                self.loadPianoBank(fileName)
            }
            return
        }
        guard let fileName, let url = bundledBank(fileName) else {
            activeBank = nil
            return
        }
        if activeBank == fileName { return }
        for note in bankHold.keys {
            pianoSampler.stopNote(UInt8(clamping: note), onChannel: 0)
        }
        bankHold.removeAll()
        let electric = fileName.lowercased().contains("ep")
            || fileName.lowercased().contains("rhodes")
            || fileName.lowercased().contains("wurli")
            || fileName.lowercased().contains("electric")
        let program: UInt8 = electric ? 4 : 0
        do {
            do {
                try pianoSampler.loadSoundBankInstrument(
                    at: url,
                    program: program,
                    bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB),
                    bankLSB: UInt8(kAUSampler_DefaultBankLSB)
                )
            } catch {
                try pianoSampler.loadSoundBankInstrument(
                    at: url,
                    program: 0,
                    bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB),
                    bankLSB: UInt8(kAUSampler_DefaultBankLSB)
                )
            }
            activeBank = fileName
            let sampleFormat = pianoSampler.outputFormat(forBus: 0)
            if sampleFormat.sampleRate > 0, sampleFormat.channelCount > 0 {
                engine.connect(pianoSampler, to: pianoMixer, format: sampleFormat)
            }
        } catch {
            activeBank = nil
        }
    }

    func releasePianoNote(_ midi: Int) {
        bankHold[midi] = nil
        if hostedInstrument != nil {
            sendHosted(note: midi, velocity: 0, on: false)
        }
        guard activeBank != nil else { return }
        pianoSampler.stopNote(UInt8(clamping: midi), onChannel: 0)
    }

    func playPianoNote(_ midi: Int, velocity: Float, kind: String, filter: Float = 1, bankFile: String? = nil, hold: Bool = false) {
        if prepared == false { prepareIfNeeded() }
        guard prepared else { return }
        suspended = false
        activatePlaybackSession()
        pianoMixer.outputVolume = 1
        keepEngineRunning()
        applyPendingPianoTone()
        if hostedInstrumentID != nil {
            sendHosted(note: midi, velocity: velocity, on: true)
            if hold == false {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
                    self?.sendHosted(note: midi, velocity: 0, on: false)
                }
            }
            return
        }
        // Never load a multi‑hundred‑MB SF2 on the note-on path (freezes macOS).
        if let bankFile, activeBank != bankFile {
            scheduleBankLoad(bankFile)
        } else if bankFile == nil {
            activeBank = nil
        }
        if activeBank != nil {
            let token = UUID()
            bankHold[midi] = token
            let vel = UInt8(max(1, min(127, Int(velocity * 127))))
            let bend = UInt16(max(0, min(16_383, Int(8192 + (pendingTune - 0.5) * 8191))))
            pianoSampler.sendPitchBend(bend, onChannel: 0)
            pianoSampler.startNote(UInt8(clamping: midi), withVelocity: vel, onChannel: 0)
            if hold == false {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
                    guard let self, self.bankHold[midi] == token else { return }
                    self.bankHold[midi] = nil
                    self.pianoSampler.stopNote(UInt8(clamping: midi), onChannel: 0)
                }
            }
            return
        }
        // Fine tune ±1 semitone via buffer pitch for the built-in piano engine.
        let tuneSemis = Int(((pendingTune - 0.5) * 2).rounded())
        let playMidi = midi + tuneSemis
        guard pianoPlayers.isEmpty == false, let buffer = pianoTone(midi: playMidi, kind: kind, filter: max(0, min(1, filter + pendingMod * 0.25))) else { return }
        let node = pianoPlayers[pianoCursor % pianoPlayers.count]
        pianoCursor += 1
        node.volume = max(0.05, min(1, velocity))
        node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !node.isPlaying { node.play() }
    }

    private var pendingBank: String?

    private func scheduleBankLoad(_ fileName: String) {
        guard pendingBank != fileName, activeBank != fileName else { return }
        pendingBank = fileName
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Touch the file off the main thread so Finder/Lexar I/O does not stall UI.
            _ = FileManager.default.fileExists(atPath: self?.bundledBank(fileName)?.path ?? "")
            DispatchQueue.main.async {
                self?.loadPianoBank(fileName)
                if self?.pendingBank == fileName { self?.pendingBank = nil }
            }
        }
    }

    func renderPianoTake(_ events: [(midi: Int, seconds: Double, velocity: Float)], kind: String, filter: Float = 1, to url: URL) throws {
        prepareIfNeeded()
        guard let format else { throw CocoaError(.fileWriteUnknown) }
        let end = (events.map(\.seconds).max() ?? 0) + 1.4
        let frames = AVAudioFrameCount(format.sampleRate * max(0.4, end))
        guard let mix = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let destination = mix.floatChannelData?[0] else { throw CocoaError(.fileWriteUnknown) }
        mix.frameLength = frames
        for event in events {
            guard let tone = pianoTone(midi: event.midi, kind: kind, filter: filter), let source = tone.floatChannelData?[0] else { continue }
            let start = Int(event.seconds * format.sampleRate)
            for index in 0..<Int(tone.frameLength) {
                let sample = start + index
                if sample >= 0, sample < Int(frames) {
                    destination[sample] += source[index] * event.velocity
                }
            }
        }
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: mix)
    }

    private func bundledBank(_ name: String) -> URL? {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        if let url = Bundle.main.url(forResource: base, withExtension: ext.isEmpty ? "sf2" : ext) { return url }
        if let url = Bundle.main.url(forResource: base, withExtension: ext.isEmpty ? "sf2" : ext, subdirectory: "Sounds/Banks") { return url }
        if let imported = importedSoundFont(name) { return imported }
        guard let root = Bundle.main.resourceURL else { return nil }
        let manager = FileManager.default
        var match: URL?
        func walk(_ url: URL, depth: Int) {
            if match != nil { return }
            var isDirectory: ObjCBool = false
            guard manager.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return }
            if isDirectory.boolValue == false {
                if url.lastPathComponent == name, url.lastPathComponent.hasPrefix("._") == false { match = url }
                return
            }
            guard depth < 4, let children = try? manager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else { return }
            for child in children { walk(child, depth: depth + 1) }
        }
        walk(root, depth: 0)
        return match
    }

    private func importedSoundFont(_ name: String) -> URL? {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        let url = root?.appendingPathComponent("RMC136C/SoundFonts", isDirectory: true).appendingPathComponent(name)
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    private func pianoTone(midi: Int, kind: String, filter: Float = 1) -> AVAudioPCMBuffer? {
        let bright = max(0.15, min(1, filter))
        let key = "\(kind)-\(midi)-\(Int((bright * 4).rounded()))"
        if let cached = pianoCache[key] { return cached }
        guard let format else { return nil }
        let frequency = 440 * pow(2, Float(midi - 69) / 12)
        let seconds = kind == "bass" ? 0.9 : 1.35
        let buffer = Self.render(format, seconds: seconds) { index, _, sampleRate in
            let t = Float(index) / sampleRate
            let phase = 2 * Float.pi * frequency * t
            switch kind {
            case "brass":
                return (sin(phase) * 0.45 + sin(phase * 2) * 0.28 * bright + sin(phase * 3) * 0.16 * bright) * exp(-t * 1.6)
            case "strings":
                return (sin(phase) * 0.4 + sin(phase * 2.01) * 0.25 * bright + sin(phase * 3.02) * 0.12 * bright) * (1 - exp(-t * 3)) * exp(-t * 0.8)
            case "lead":
                return (sin(phase) * 0.35 + sin(phase * 2) * 0.3 * bright + sin(phase * 4) * 0.15 * bright) * exp(-t * 1.2)
            case "bass":
                return sin(phase) * 0.8 * exp(-t * 2.2) + sin(phase * 2) * 0.15 * bright * exp(-t * 4)
            case "keys":
                return sin(phase) * 0.55 * exp(-t * 2.4) + sin(phase * 4) * 0.22 * bright * exp(-t * 6)
            case "ep":
                let strike = 1 - exp(-t * 90)
                let tine = sin(phase) * 0.5 * exp(-t * 1.7)
                let bell = sin(phase * 3.01) * 0.2 * bright * exp(-t * 5.2)
                let body = sin(phase * 0.5) * 0.12 * exp(-t * 1.15)
                return (tine + bell + body) * strike
            case "wurli":
                let strike = 1 - exp(-t * 70)
                let reed = (sin(phase) * 0.46 + sin(phase * 2) * 0.28 * bright + sin(phase * 3) * 0.1 * bright) * exp(-t * 2.5)
                let bark = sin(phase * 5.2) * 0.05 * bright * exp(-t * 9)
                return (reed + bark) * strike
            default:
                return sin(phase) * 0.62 * exp(-t * 2.1) + sin(phase * 2) * 0.22 * bright * exp(-t * 4.5) + sin(phase * 3) * 0.08 * bright * exp(-t * 7)
            }
        }
        if let buffer { pianoCache[key] = buffer }
        return buffer
    }

    /// Unity is 0 dB. Gain above that is applied here so the player node can stay at 1 and the sound still gets louder.
    private static func makePadBoost() -> AVAudioUnitEQ {
        let boost = AVAudioUnitEQ(numberOfBands: 1)
        boost.bands[0].bypass = true
        boost.globalGain = 0
        return boost
    }

    /// Plays one pad through the studio engine. The pad nodes are part of the original graph.
    func playStudioPad(_ slot: Int, velocity: Float, file: URL? = nil, pan: Float = 0, trimStart: Double = 0, trimEnd: Double = 1) {
        if prepared == false { prepareIfNeeded() }
        if padKits.count < 8, let format { padKits = Self.padKit(format) }
        guard prepared, padPlayers.isEmpty == false, padKits.isEmpty == false else { return }
        suspended = false
        padMixer.outputVolume = 1
        keepEngineRunning()
        let index = slot % 8
        let node = padPlayers[index]
        let linear = max(0, velocity)
        let unity: Float = 1
        if linear <= unity {
            node.volume = max(0.05, linear)
            if padBoosts.indices.contains(index) { padBoosts[index].globalGain = 0 }
        } else {
            node.volume = 1
            let db = min(Float(CoachFormat.gainCeilingDb), 20 * log10(linear))
            if padBoosts.indices.contains(index) { padBoosts[index].globalGain = db }
        }
        node.pan = max(-1, min(1, pan))
        // Live pad hits: real sample only — never synthetic kit clicks/beeps.
        guard let buf = livePadBuffer(for: index, file: file, trimStart: trimStart, trimEnd: trimEnd) else { return }
        node.scheduleBuffer(buf, at: nil, options: .interrupts, completionHandler: nil)
        if !node.isPlaying { node.play() }
    }

    /// One-shot file only. Missing samples stay silent (kit buffers are for offline mixdown).
    private func livePadBuffer(for slot: Int, file: URL?, trimStart: Double, trimEnd: Double) -> AVAudioPCMBuffer? {
        guard let file, let loaded = loadPadFile(file) else { return nil }
        let lo = min(0.98, max(0, trimStart))
        let hi = min(1, max(lo + 0.02, trimEnd))
        if lo <= 0.0001, hi >= 0.999 { return loaded }
        return trimmedBuffer(loaded, start: lo, end: hi)
    }

    /// Plays one pad sample across the piano. MIDI 60 is the sample's original pitch.
    func playPitchedPad(_ slot: Int, midi: Int, velocity: Float, file: URL?) {
        if prepared == false { prepareIfNeeded() }
        guard prepared, pianoPlayers.isEmpty == false else { return }
        suspended = false
        startEngine()
        let source = buffer(for: slot, file: file)
        let pitched = pitchedBuffer(source, semitones: midi - 60, key: "\(file?.path ?? "kit-\(slot)")#\(midi)")
        let node = pianoPlayers[abs(midi) % pianoPlayers.count]
        node.volume = max(0.05, min(1, velocity))
        node.pan = 0
        node.scheduleBuffer(pitched, at: nil, options: .interrupts, completionHandler: nil)
        if !node.isPlaying { node.play() }
    }

    private var pitchedPads: [String: AVAudioPCMBuffer] = [:]

    private func pitchedBuffer(_ buffer: AVAudioPCMBuffer, semitones: Int, key: String) -> AVAudioPCMBuffer {
        if semitones == 0 { return buffer }
        if let cached = pitchedPads[key] { return cached }
        let inFrames = Int(buffer.frameLength)
        guard inFrames > 2, let src = buffer.floatChannelData else { return buffer }
        let rate = pow(2.0, Double(semitones) / 12.0)
        let outFrames = max(1, Int(Double(inFrames) / rate))
        guard let out = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: AVAudioFrameCount(outFrames)),
              let dst = out.floatChannelData else { return buffer }
        out.frameLength = AVAudioFrameCount(outFrames)
        let channels = Int(buffer.format.channelCount)
        for channel in 0..<channels {
            for index in 0..<outFrames {
                let source = Double(index) * rate
                let left = min(inFrames - 1, Int(source))
                let right = min(inFrames - 1, left + 1)
                let mix = Float(source - Double(left))
                dst[channel][index] = src[channel][left] * (1 - mix) + src[channel][right] * mix
            }
        }
        if pitchedPads.count > 64 { pitchedPads.removeAll() }
        pitchedPads[key] = out
        return out
    }

    private var padFiles: [String: AVAudioPCMBuffer] = [:]
    private var padTrims: [String: AVAudioPCMBuffer] = [:]

    private func buffer(for slot: Int, file: URL?, trimStart: Double = 0, trimEnd: Double = 1) -> AVAudioPCMBuffer {
        let full: AVAudioPCMBuffer
        if let file, let loaded = loadPadFile(file) {
            full = loaded
        } else {
            full = padKits[slot % padKits.count]
        }
        let lo = min(0.98, max(0, trimStart))
        let hi = min(1, max(lo + 0.02, trimEnd))
        if lo <= 0.0001, hi >= 0.999 { return full }
        let key = "\(file?.path ?? "kit-\(slot % 8)")|\(lo)|\(hi)"
        if let cached = padTrims[key] { return cached }
        let piece = trimmedBuffer(full, start: lo, end: hi)
        if padTrims.count > 48 { padTrims.removeAll() }
        padTrims[key] = piece
        return piece
    }

    private func trimmedBuffer(_ buffer: AVAudioPCMBuffer, start: Double, end: Double) -> AVAudioPCMBuffer {
        let frames = Int(buffer.frameLength)
        guard frames > 1, let src = buffer.floatChannelData else { return buffer }
        let a = min(frames - 2, max(0, Int((start * Double(frames)).rounded(.down))))
        let b = min(frames, max(a + 1, Int((end * Double(frames)).rounded(.up))))
        let count = AVAudioFrameCount(b - a)
        guard let out = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: count),
              let dst = out.floatChannelData else { return buffer }
        out.frameLength = count
        for channel in 0..<Int(buffer.format.channelCount) {
            dst[channel].update(from: src[channel].advanced(by: a), count: b - a)
        }
        return out
    }

    private func loadPadFile(_ url: URL) -> AVAudioPCMBuffer? {
        if let cached = padFiles[url.path] { return cached }
        guard let format, let file = try? AVAudioFile(forReading: url) else { return nil }
        let count = AVAudioFrameCount(file.length)
        guard count > 0, let source = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count) else { return nil }
        do { try file.read(into: source) } catch { return nil }
        let buffer: AVAudioPCMBuffer?
        if source.format.sampleRate == format.sampleRate, source.format.channelCount == format.channelCount {
            buffer = source
        } else {
            buffer = convert(source, to: format) ?? resample(source, to: format)
        }
        guard let buffer, buffer.frameLength > 0 else { return nil }
        padFiles[url.path] = buffer
        return buffer
    }

    private func convert(_ source: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let capacity = AVAudioFrameCount(format.sampleRate * Double(source.frameLength) / max(1, source.format.sampleRate)) + 32
        guard capacity > 0,
              let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity),
              let converter = AVAudioConverter(from: source.format, to: format) else { return nil }
        var used = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if used {
                status.pointee = .noDataNow
                return nil
            }
            used = true
            status.pointee = .haveData
            return source
        }
        guard error == nil, output.frameLength > 0 else { return nil }
        return output
    }

    /// Used when a 24-bit or odd-rate one-shot will not pass through AVAudioConverter.
    private func resample(_ source: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let srcCount = Int(source.frameLength)
        guard srcCount > 0, let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(srcCount) * format.sampleRate / max(1, source.format.sampleRate)) + 8) else { return nil }
        var samples = [Float](repeating: 0, count: srcCount)
        if let channel = source.floatChannelData?[0] {
            for index in 0..<srcCount { samples[index] = channel[index] }
        } else if let channel = source.int16ChannelData?[0] {
            for index in 0..<srcCount { samples[index] = Float(channel[index]) / 32768 }
        } else {
            return nil
        }
        guard output.floatChannelData != nil else { return nil }
        let ratio = format.sampleRate / max(1, source.format.sampleRate)
        let dstCount = max(1, Int(Double(srcCount) * ratio))
        let channels = Int(format.channelCount)
        for index in 0..<dstCount {
            let position = Double(index) / ratio
            let left = min(srcCount - 1, Int(position))
            let right = min(srcCount - 1, left + 1)
            let mix = Float(position - Double(left))
            let value = samples[left] * (1 - mix) + samples[right] * mix
            for channel in 0..<max(1, channels) {
                output.floatChannelData?[channel][index] = value
            }
        }
        output.frameLength = AVAudioFrameCount(dstCount)
        return output
    }

    func suspend() {
        suspended = true
        stopPattern()
        stopFile()
        silenceClick()
        if engine.isRunning { engine.pause() }
    }

    func resume() {
        suspended = false
        startEngine()
    }

    private func startEngine() {
        guard !suspended else { return }
        guard prepared, !engine.isRunning, !startingEngine else { return }
        startingEngine = true
        defer { startingEngine = false }
        do {
            try engine.start()
        } catch {
            // Output device may be busy; keepRunning retry happens on the next play.
        }
    }

    /// Builds the graph off the click/launch path so the Mac window stays responsive.
    func warmUpIfNeeded() {
        if prepared {
            if preferKeepRunning, engine.isRunning == false {
                startEngine()
            }
            return
        }
        guard preparingGraph == false else { return }
        Task { @MainActor [weak self] in
            guard let self, self.prepared == false else { return }
            await Task.yield()
            self.prepareIfNeeded()
            await Task.yield()
            if self.preferKeepRunning {
                self.startEngine()
            }
        }
    }

    /// Leaves Core Audio running so meters and buttons never wait on engine.start().
    func keepEngineRunning() {
        guard prepared else {
            warmUpIfNeeded()
            return
        }
        suspended = false
        startEngine()
        // Never arm the click player unless transport click is live — that left
        // scheduled metronome buffers ringing after stop.
        if transportClick, clickNode.engine != nil, clickNode.isPlaying == false {
            clickNode.play()
        }
    }

    /// Drum-kit fallbacks only — never sine blips (those sounded like beeps/clicks).
    private static func padKit(_ format: AVAudioFormat) -> [AVAudioPCMBuffer] {
        [
            kick(format, start: 52),
            kick(format, start: 140),
            noise(format, seconds: 0.12, amp: 0.55),
            noise(format, seconds: 0.08, amp: 0.42),
            noise(format, seconds: 0.03, amp: 0.28),
            noise(format, seconds: 0.18, amp: 0.32),
            noise(format, seconds: 0.22, amp: 0.38),
            kick(format, start: 90)
        ].compactMap { $0 }
    }

    private func armNodes() {
        for node in nodes where !node.isPlaying {
            node.play()
        }
    }

    private func rewire() {
        guard let format else { return }
        if engine.attachedNodes.contains(beatMixer) == false { engine.attach(beatMixer) }
        for node in nodes {
            if engine.attachedNodes.contains(node) == false { engine.attach(node) }
            engine.connect(node, to: beatMixer, format: format)
        }
        engine.connect(beatMixer, to: engine.mainMixerNode, format: format)
        if engine.attachedNodes.contains(clickMixer) == false { engine.attach(clickMixer) }
        if engine.attachedNodes.contains(clickNode) == false { engine.attach(clickNode) }
        engine.connect(clickNode, to: clickMixer, format: format)
        engine.connect(clickMixer, to: engine.mainMixerNode, format: format)
        if engine.attachedNodes.contains(padMixer) == false { engine.attach(padMixer) }
        engine.connect(padMixer, to: engine.mainMixerNode, format: format)
        for (node, boost) in zip(padPlayers, padBoosts) {
            if engine.attachedNodes.contains(node) == false { engine.attach(node) }
            if engine.attachedNodes.contains(boost) == false { engine.attach(boost) }
            engine.connect(node, to: boost, format: format)
            engine.connect(boost, to: padMixer, format: format)
        }
        for node in pianoPlayers {
            if engine.attachedNodes.contains(node) == false { engine.attach(node) }
        }
        wirePiano(format: format)
        attachVocalChain(format: format)
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let interval = 60.0 / Double(max(bpm, 1)) / 4.0
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.fire()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func fire() {
        guard patternLive, let snare, let hat, let clickDown, let clickUp else { return }
        startEngine()
        armNodes()
        let index = step % 16
        if clickOn, transportClick == false, index % 4 == 0 {
            clickNode.volume = index == 0 ? min(1, clickGain * 1.25) : clickGain
            clickNode.scheduleBuffer(index == 0 ? clickDown : clickUp, at: nil, options: .interrupts, completionHandler: nil)
        }
        if [0, 3, 10].contains(index), let buffer = kick[pattern] ?? kick["trap"] {
            kickNode.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        }
        if [4, 12].contains(index) {
            snareNode.scheduleBuffer(snare, at: nil, options: .interrupts, completionHandler: nil)
        }
        if index % 2 == 0 || index == 11 {
            hatNode.scheduleBuffer(hat, at: nil, options: .interrupts, completionHandler: nil)
        }
        onStep?(index)
        step = (step + 1) % 16
    }

    private func ingest(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData else { return }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        var sum: Float = 0
        var peak: Float = 0
        let samples = channels[0]
        for index in 0..<count {
            let value = samples[index]
            let absValue = abs(value)
            if absValue > peak { peak = absValue }
            sum += value * value
        }
        let rms = sqrt(sum / Float(count))
        let peakOut = peak > 0.00001 ? 20 * log10(peak) : -60
        let rmsOut = rms > 0.00001 ? 20 * log10(rms) : -60
        tapTicks += 1
        let hz: Double
        if tapTicks % 4 == 0 {
            hz = Self.pitch(samples, count: count, sampleRate: buffer.format.sampleRate)
        } else {
            hz = -1
        }
        lock.lock()
        peakDb = Double(peakOut)
        rmsDb = Double(rmsOut)
        if hz >= 0 { detectedHz = hz }
        if let writer, !recordTuned {
            try? writer.write(from: buffer)
        }
        lock.unlock()
    }

    private static func pitch(_ samples: UnsafePointer<Float>, count: Int, sampleRate: Double) -> Double {
        guard sampleRate > 0, count > 64 else { return 0 }
        let minLag = max(1, Int(sampleRate / 420))
        let maxLag = min(count / 2, Int(sampleRate / 70))
        guard maxLag > minLag else { return 0 }
        var bestLag = 0
        var best: Float = 0
        var lag = minLag
        while lag < maxLag {
            var sum: Float = 0
            var index = 0
            let limit = count - lag
            while index < limit {
                sum += samples[index] * samples[index + lag]
                index += 2
            }
            if sum > best {
                best = sum
                bestLag = lag
            }
            lag += 1
        }
        guard bestLag > 0, best > 0.02 else { return 0 }
        return sampleRate / Double(bestLag)
    }

    private static func kick(_ format: AVAudioFormat, start: Float) -> AVAudioPCMBuffer? {
        render(format, seconds: 0.30) { index, count, sampleRate in
            let t = Float(index) / Float(count)
            let freq = start * pow(38 / start, t)
            let phase = 2 * Float.pi * freq * Float(index) / sampleRate
            return sin(phase) * exp(-t * 8) * 0.85
        }
    }

    private static func blip(_ format: AVAudioFormat, frequency: Float, amp: Float) -> AVAudioPCMBuffer? {
        render(format, seconds: 0.04) { index, _, sampleRate in
            let t = Float(index) / sampleRate
            return sin(2 * Float.pi * frequency * t) * exp(-t * 70) * amp
        }
    }

    private static func noise(_ format: AVAudioFormat, seconds: Double, amp: Float) -> AVAudioPCMBuffer? {
        var seed: UInt64 = 0xC0FFEE
        return render(format, seconds: seconds) { _, count, _ in
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            let unit = Float(seed >> 40) / Float(1 << 24) * 2 - 1
            return unit * amp
        }
    }

    private static func render(
        _ format: AVAudioFormat,
        seconds: Double,
        sample: (Int, Int, Float) -> Float
    ) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(max(1, format.sampleRate * seconds))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let data = buffer.floatChannelData else { return nil }
        buffer.frameLength = frames
        let count = Int(frames)
        let sampleRate = Float(format.sampleRate)
        for index in 0..<count {
            let env = exp(-Float(index) / Float(count) * 6)
            data[0][index] = sample(index, count, sampleRate) * (seconds < 0.05 ? 1 : env)
        }
        return buffer
    }

    // MARK: - Capture input (earphones and interface)

    struct CaptureInput: Identifiable, Hashable {
        var id: String
        var name: String
        var kind: String
    }

    private var preferredCaptureID: String?

    /// Remembers which earphones or interface should feed the next recording.
    func preferCapture(_ id: String) {
        guard id.isEmpty == false else { return }
        preferredCaptureID = id
        #if os(macOS)
        applyPreferredInputDevice()
        #else
        if let port = AVAudioSession.sharedInstance().availableInputs?.first(where: { $0.uid == id }) {
            try? AVAudioSession.sharedInstance().setPreferredInput(port)
        }
        #endif
    }

    /// Computer mic, earphones that have a microphone, and audio interfaces. Output-only headphones are skipped.
    func captureInputs() -> [CaptureInput] {
        #if os(macOS)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr else {
            return []
        }
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: max(0, count))
        guard count > 0, AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return []
        }
        var inputs: [CaptureInput] = []
        for deviceID in deviceIDs {
            var streamAddress = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(deviceID, &streamAddress, 0, nil, &streamSize) == noErr, streamSize > 0 else { continue }
            let name = audioDeviceName(deviceID)
            let kind = classifyInputDevice(name)
            inputs.append(CaptureInput(id: "\(deviceID)", name: name, kind: kind))
        }
        return inputs
        #else
        let session = AVAudioSession.sharedInstance()
        if session.category != .playAndRecord {
            try? session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetooth])
            try? session.setActive(true)
        }
        return (session.availableInputs ?? []).map { port in
            CaptureInput(id: port.uid, name: port.portName, kind: classifyInputPort(port.portType))
        }
        #endif
    }

    #if os(iOS)
    private func prepareCaptureSession() throws {
        let session = AVAudioSession.sharedInstance()
        // allowBluetooth keeps the Apple earphone mic. defaultToSpeaker would force the phone mic instead.
        try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetooth])
        try session.setPreferredSampleRate(48_000)
        try session.setPreferredIOBufferDuration(64.0 / 48_000.0)
        try session.setActive(true)
        let ports = session.availableInputs ?? []
        if let id = preferredCaptureID, let port = ports.first(where: { $0.uid == id }) {
            try? session.setPreferredInput(port)
        } else if let port = ports.first(where: { classifyInputPort($0.portType) == "Interface" })
                    ?? ports.first(where: { classifyInputPort($0.portType) == "Earphones" }) {
            try? session.setPreferredInput(port)
        }
    }

    private func classifyInputPort(_ port: AVAudioSession.Port) -> String {
        switch port {
        case .usbAudio, .lineIn: return "Interface"
        case .headsetMic, .headphones, .bluetoothHFP: return "Earphones"
        case .builtInMic: return "Computer"
        default:
            if port.rawValue.lowercased().contains("usb") || port.rawValue.lowercased().contains("thunder") { return "Interface" }
            if port.rawValue.lowercased().contains("head") || port.rawValue.lowercased().contains("ear") { return "Earphones" }
            return "Computer"
        }
    }
    #endif

    #if os(macOS)
    private func applyPreferredInputDevice() {
        guard let id = preferredCaptureID, let number = UInt32(id) else { return }
        var deviceID = AudioDeviceID(number)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        _ = AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &deviceID)
    }

    private func classifyInputDevice(_ name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("headphone") || lower.contains("earphone") || lower.contains("earpod") || lower.contains("airpod") || lower.contains("headset") || lower.contains("beats") || lower.contains("external microphone") || lower.contains("earbud") {
            return "Earphones"
        }
        if lower.contains("macbook") || lower.contains("built-in") || lower.contains("imac") || lower.contains("internal microphone") || lower.contains("mac studio") || lower.contains("mac mini") || lower.contains("mac pro") {
            return "Computer"
        }
        return "Interface"
    }
    #endif

    // MARK: - Playback output (macOS)

    struct PlaybackDevice: Identifiable, Hashable {
        var id: UInt32
        var name: String
        var kind: String
    }

    /// Lists Core Audio output devices (speakers, headphones, interface, Bluetooth).
    func listPlaybackDevices() -> [PlaybackDevice] {
        #if os(macOS)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr else {
            return [PlaybackDevice(id: 0, name: "System Default", kind: "Computer Speakers")]
        }
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return [PlaybackDevice(id: 0, name: "System Default", kind: "Computer Speakers")]
        }
        var devices: [PlaybackDevice] = [PlaybackDevice(id: 0, name: "System Default", kind: "Computer Speakers")]
        for deviceID in deviceIDs {
            var streamAddress = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(deviceID, &streamAddress, 0, nil, &streamSize) == noErr, streamSize > 0 else { continue }
            let name = audioDeviceName(deviceID)
            let kind = classifyOutputDevice(name)
            devices.append(PlaybackDevice(id: deviceID, name: name, kind: kind))
        }
        return devices
        #else
        return [
            PlaybackDevice(id: 0, name: "iPhone Speakers", kind: "Computer Speakers"),
            PlaybackDevice(id: 1, name: "Headphones / Bluetooth", kind: "Earphones")
        ]
        #endif
    }

    func currentPlaybackDeviceID() -> UInt32 {
        #if os(macOS)
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
        return deviceID
        #else
        return 0
        #endif
    }

    /// Routes studio playback to the chosen output (system default when id == 0).
    @discardableResult
    func setPlaybackDevice(id: UInt32) -> Bool {
        #if os(macOS)
        prepareIfNeeded()
        let target: AudioDeviceID
        if id == 0 {
            target = currentPlaybackDeviceID()
        } else {
            target = AudioDeviceID(id)
        }
        if id != 0 {
            var deviceID = AudioDeviceID(id)
            let size = UInt32(MemoryLayout<AudioDeviceID>.size)
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let status = AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &deviceID)
            guard status == noErr else { return false }
        }
        // Re-arm the engine on the new default output.
        if engine.isRunning { engine.stop() }
        try? engine.start()
        _ = target
        return true
        #else
        return true
        #endif
    }

    #if os(macOS)
    private func audioDeviceName(_ deviceID: AudioDeviceID) -> String {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: CFString = "" as CFString
        var size = UInt32(MemoryLayout<CFString?>.size)
        let status = withUnsafeMutablePointer(to: &name) { pointer in
            AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, pointer)
        }
        if status == noErr { return name as String }
        return "Output \(deviceID)"
    }

    private func classifyOutputDevice(_ name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("bluetooth") || lower.contains("airpod") || lower.contains("beats") { return "Bluetooth Speakers" }
        if lower.contains("headphone") || lower.contains("earphone") || lower.contains("headset") { return "Earphones" }
        if lower.contains("macbook") || lower.contains("imac") || lower.contains("built-in") || lower.contains("speakers") || lower.contains("display") {
            return "Computer Speakers"
        }
        return "Interface"
    }
    #endif
}

/// Latest master-bus peak. Written on the audio thread, read by the meter.
/// The UI never waits on this lock, so a debugger pause cannot stall on it.
private final class BusMeter: @unchecked Sendable {
    private struct Sample {
        var left = -60.0
        var right = -60.0
        var rms = -60.0
        var heard = Date.distantPast
    }

    private let gate = OSAllocatedUnfairLock(initialState: Sample())

    func store(left: Double, right: Double, rms: Double) {
        gate.withLock { sample in
            sample.left = left
            sample.right = right
            sample.rms = rms
            sample.heard = Date()
        }
    }

    func read() -> (left: Double, right: Double, rms: Double, fresh: Bool) {
        guard let sample = gate.withLockIfAvailable({ $0 }) else {
            return (-60, -60, -60, false)
        }
        // Keep pad/piano peaks visible long enough for the 20 Hz SessionPeakBar clock.
        return (sample.left, sample.right, sample.rms, Date().timeIntervalSince(sample.heard) < 0.45)
    }
}
