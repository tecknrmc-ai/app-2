import SwiftUI

// MARK: - Live bridge helpers (CoachStore ↔ ChannelModel)

@MainActor
enum ConsoleBridge {
    static func accent(for track: DawTrack) -> Color {
        let name = track.name.lowercased()
        if track.id == "trk-master" || (track.kind == .bus && name.contains("master")) { return ConsoleTheme.cyan }
        if name.contains("lead") || name.contains("vox") || name.contains("vocal") || track.kind == .vocal { return ConsoleTheme.orange }
        if name.contains("bass") || name.contains("808") { return ConsoleTheme.gold }
        if name.contains("kick") || name.contains("snare") || name.contains("hat") { return ConsoleTheme.teal }
        if name.contains("synth") || name.contains("pad") { return ConsoleTheme.blue }
        if name.contains("guitar") || name.contains("gtr") { return ConsoleTheme.purple }
        if name.contains("key") || name.contains("piano") { return ConsoleTheme.magenta }
        if name.contains("drum") || name.contains("beat") { return ConsoleTheme.gold }
        if name.contains("fx") || name.contains("verb") || name.contains("delay") { return ConsoleTheme.indigo }
        if let hex = UInt(track.hex, radix: 16) { return Color(consoleHex: hex) }
        return ConsoleTheme.amber
    }

    static func icon(for track: DawTrack) -> String {
        let name = track.name.lowercased()
        if track.id == "trk-master" { return "slider.vertical.3" }
        if track.kind == .vocal || name.contains("vox") { return "mic.fill" }
        if name.contains("bass") { return "waveform.path.ecg" }
        if name.contains("kick") || name.contains("snare") || name.contains("drum") { return "circle.dashed.inset.filled" }
        if name.contains("guitar") { return "guitars" }
        if name.contains("piano") || name.contains("key") { return "pianokeys" }
        if name.contains("synth") || name.contains("pad") { return "square.grid.2x2" }
        if name.contains("fx") { return "sparkles" }
        return track.kind == .instrument ? "waveform" : "waveform.circle"
    }

    /// Map fader dB (-60…+12) ↔ 0…1 with 0 dB ≈ 0.833.
    static func faderNorm(fromDB db: Double) -> Double {
        min(1, max(0, (db + 60) / 72))
    }

    static func faderDB(fromNorm norm: Double) -> Double {
        -60 + min(1, max(0, norm)) * 72
    }

    /// Track pan is roughly -64…64.
    static func panNorm(fromPan pan: Double) -> Double {
        min(1, max(0, (pan + 64) / 128))
    }

    static func panValue(fromNorm norm: Double) -> Double {
        -64 + min(1, max(0, norm)) * 128
    }

    static func peakNorm(_ db: Double) -> Double {
        min(1, max(0, (db + 60) / 60))
    }

    static func model(store: CoachStore, trackID: String) -> ChannelModel {
        let track = store.tracks.first(where: { $0.id == trackID })
        let strip = store.sync.strip(for: trackID)
        let ssl = track?.ssl ?? SSLChannel()
        let meter = store.stripMeters[trackID] ?? MeterState()
        let isMaster = trackID == "trk-master" || strip?.type == .master
        let name = track?.name ?? strip?.name ?? "Channel"
        let code = track?.num.isEmpty == false ? track!.num : (isMaster ? "MASTER" : "CH")
        let accent = track.map(accent(for:)) ?? ConsoleTheme.amber

        let inserts: [InsertPlugin] = {
            let slots = strip?.audioFX ?? []
            if slots.isEmpty {
                return [
                    InsertPlugin(id: "\(trackID)-ins-0", name: "INS 1", isActive: false, color: accent),
                    InsertPlugin(id: "\(trackID)-ins-1", name: "INS 2", isActive: false, color: accent)
                ]
            }
            return slots.prefix(6).enumerated().map { index, slot in
                InsertPlugin(
                    id: "\(trackID)-ins-\(index)",
                    name: shortPlugin(slot.pluginName) ?? "INS \(index + 1)",
                    isActive: slot.pluginName != nil && slot.isBypassed == false,
                    color: accent
                )
            }
        }()

        let sends = (strip?.sends ?? []).prefix(4).map { send -> Double in
            min(1, max(0, Double((send.sendLevelDB + 60) / 60)))
        }
        var aux = Array(sends)
        while aux.count < 4 { aux.append(0) }

        let eqPoints = [
            min(1, max(0, ssl.lf)),
            min(1, max(0, ssl.lmf)),
            min(1, max(0, ssl.hmf)),
            min(1, max(0, ssl.hf)),
            min(1, max(0, (ssl.lf + ssl.hf) * 0.5))
        ]

        let volumeDB = Double(strip?.volumeDB ?? Float(track?.faderDb ?? 0))
        let pan = Double(strip?.pan ?? Float(track?.pan ?? 0))
        // Prefer track mute/solo/arm when present so arrangement stays in sync.
        let mute = track?.mute ?? strip?.isMuted ?? false
        let solo = track?.solo ?? strip?.isSoloed ?? false
        let arm = track?.arm ?? strip?.isRecordArmed ?? false
        let typeLabel: String = {
            if isMaster { return "MASTER" }
            if trackID.hasPrefix("trk-pad-") || trackID == "trk-rmpad" { return "MIDI" }
            if trackID == "trk-piano" || track?.kind == .instrument { return "INSTRUMENT" }
            if track?.kind == .vocal { return "VOCAL" }
            if track?.kind == .bus || trackID.hasPrefix("trk-group-") { return "BUS" }
            return strip?.type == .instrument ? "INSTRUMENT" : "AUDIO"
        }()

        return ChannelModel(
            id: trackID,
            code: code,
            name: name,
            icon: track.map(icon(for:)) ?? "waveform",
            accent: isMaster ? ConsoleTheme.cyan : accent,
            sampleRate: "48 kHz",
            trim: min(1, max(0, Double((strip?.inputGainDB ?? 0) + 20) / 40)),
            phaseInvert: strip?.phaseInverted ?? false,
            phantom48V: strip?.phantomPower ?? store.phantomOn,
            eqPoints: eqPoints,
            hpf: min(1, max(0, (ssl.hpfHz - 20) / 330)),
            lpf: min(1, max(0, (ssl.lpfHz - 3000) / 19000)),
            attack: ssl.fastAttack ? 0.2 : 0.55,
            release: ssl.release,
            threshold: ssl.threshold,
            inserts: inserts,
            auxSends: aux,
            pan: panNorm(fromPan: pan),
            fader: faderNorm(fromDB: volumeDB),
            solo: solo,
            mute: mute,
            recordArm: arm,
            inputMonitor: strip?.isInputMonitoring ?? false,
            meterL: mute ? 0 : peakNorm(meter.left),
            meterR: mute ? 0 : peakNorm(meter.right),
            grLevel: min(1, max(0, Double(strip?.gainReductionDB ?? 0) / 24)),
            isMaster: isMaster,
            // Live loudness estimate from the real peak bus — never a canned fake value.
            lufs: mute ? -70 : liveLUFS(meter: meter),
            channelType: typeLabel
        )
    }

    /// Rough integrated-loudness stand-in from live peak/RMS (dBFS → LUFS-ish).
    static func liveLUFS(meter: MeterState) -> Double {
        let peak = max(meter.left, meter.right, meter.holdL, meter.holdR)
        let rms = meter.rms
        let source = max(peak, rms)
        if source <= -70 { return -70 }
        // K-weighting-ish offset from peak/RMS bus reading.
        return max(-70, min(0, source - 3.0))
    }

    static func apply(_ model: ChannelModel, store: CoachStore, trackID: String) {
        let db = faderDB(fromNorm: model.fader)
        let pan = panValue(fromNorm: model.pan)
        let trimDB = Float(model.trim * 40 - 20)
        // Prefer updateSSL so filter / dynamics hit the audio engine the same way as the old strip.
        store.updateSSL(trackID) { ssl in
            ssl.hpfHz = 20 + model.hpf * 330
            ssl.lpfHz = 3000 + model.lpf * 19000
            ssl.filterIn = model.hpf > 0.02 || model.lpf < 0.98
            ssl.threshold = model.threshold
            ssl.release = model.release
            ssl.fastAttack = model.attack < 0.4
            ssl.dynIn = model.threshold < 0.95
            if model.eqPoints.count >= 4 {
                ssl.lf = model.eqPoints[0]
                ssl.lmf = model.eqPoints[1]
                ssl.hmf = model.eqPoints[2]
                ssl.hf = model.eqPoints[3]
                ssl.eqIn = true
            }
        }
        if store.tracks.contains(where: { $0.id == trackID }) {
            store.updateTrack(trackID) { track in
                track.faderDb = db
                track.pan = pan
                track.mute = model.mute
                track.solo = model.solo
                track.arm = model.recordArm
            }
        }
        // Phantom is session-global (same as the old channel chrome).
        if model.phantom48V != store.phantomOn {
            store.phantomOn = model.phantom48V
        }
        store.sync.updateStrip(trackID) { strip in
            strip.volumeDB = Float(db)
            strip.pan = Float(pan)
            strip.isMuted = model.mute
            strip.isSoloed = model.solo
            strip.isRecordArmed = model.recordArm
            strip.isInputMonitoring = model.inputMonitor
            strip.phaseInverted = model.phaseInvert
            strip.phantomPower = model.phantom48V
            strip.inputGainDB = trimDB
            for index in strip.sends.indices where index < model.auxSends.count {
                strip.sends[index].sendLevelDB = Float(model.auxSends[index] * 60 - 60)
                strip.sends[index].isBypassed = model.auxSends[index] < 0.02
            }
            for index in strip.audioFX.indices where index < model.inserts.count {
                let plugin = model.inserts[index]
                if plugin.name.hasPrefix("INS") == false {
                    strip.audioFX[index].pluginName = plugin.name
                }
                strip.audioFX[index].isBypassed = plugin.isActive == false
            }
        }
        // Trim + phase ride into strip gain (same path DAWSyncCoordinator.pushMix uses).
        let trimLin = Float(min(2.0, max(0.05, CoachFormat.linear(db: Double(trimDB)))))
        let faderLin = Float(min(1.4, CoachFormat.linear(db: db)))
        let muteGain: Float = model.mute ? 0 : 1
        let phaseGain: Float = model.phaseInvert ? -1 : 1
        store.audio.setStrip(
            trackID: trackID,
            volume: faderLin * trimLin * muteGain * phaseGain,
            pan: Float(max(-1, min(1, pan / 64)))
        )
        // Aux / insert activity maps onto the quick FX bus used by arrangement playback.
        if let send = model.auxSends.first {
            store.audio.setStripFX(trackID: trackID, effect: .reverb, amount: Float(send))
        }
        if model.auxSends.count > 1 {
            store.audio.setStripFX(trackID: trackID, effect: .delay, amount: Float(model.auxSends[1]))
        }
        // EQ curve → track shelves so arrangement / pad / piano hear the same shape.
        if model.eqPoints.count >= 4 {
            let low = model.eqPoints[0]
            let mid = (model.eqPoints[1] + model.eqPoints[2]) * 0.5
            let high = model.eqPoints[3]
            store.updateTrack(trackID) { track in
                track.eqLow = low
                track.eqMid = mid
                track.eqHigh = high
            }
            let tilt = Float(max(0, min(1, (high - low) * 0.5 + 0.5)))
            store.audio.setStripFX(trackID: trackID, effect: .eq, amount: tilt)
        }
        // Compression insert follows threshold so dyn actually ducks the strip.
        store.audio.setTrackDynamics(
            trackID: trackID,
            names: model.threshold < 0.95 ? ["Dynamics Processor"] : []
        )
        store.pushMixNow()
    }

    private static func shortPlugin(_ name: String?) -> String? {
        guard let name, name.isEmpty == false else { return nil }
        switch name {
        case "Channel EQ": return "EQ-8"
        case "Dynamics Processor": return "Tube Comp"
        case "Peak Limiter": return "Limiter"
        case "Reverb": return "Reverb"
        case "Delay": return "Delay"
        case "Tape Sat": return "Tape Sat"
        case "RMC Comp": return "Tube Comp"
        default:
            if name.count <= 10 { return name }
            return String(name.prefix(9))
        }
    }
}
