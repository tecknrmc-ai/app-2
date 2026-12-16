import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class DAWSyncCoordinator {
    var selectedTrackID = "trk-lead"
    var selectedPadIndex = 0
    var bpm = 120.0
    var playheadBeats = 0.0
    var isPlaying = false
    var isRecording = false
    var quantizeDivision = 16
    var activeAutomationParam: AutomationParam = .volume
    var tracks: [ChannelStripState] = []
    var arrangementClips: [ArrangementClip] = []
    var sections: [ArrangementSection] = []
    var destination: DestinationFocus = .master
    var clipboard: ChannelStripState?
    var pluginTrackID: String?
    var pluginSlotID: UUID?
    var showEQEditor = false
    var ghostNotes = true
    var sidechainDuck = false
    var stacksCollapsed = false
    var meterTick = 0

    enum DestinationFocus: Equatable {
        case master
        case aux(Int)
        case vca
    }

    private weak var store: CoachStore?
    private var appliedFX: [String: String] = [:]

    func attach(_ store: CoachStore) {
        self.store = store
        // Strip data only. Audio Unit scans and DSP writes stay off this path so the mixer can open.
        pullFromStore(syncAudio: false)
    }

    func pullFromStore(syncAudio: Bool = true) {
        guard let store else { return }
        selectedTrackID = store.selectedTrackId
        selectedPadIndex = store.selectedPad
        bpm = Double(store.bpm)
        playheadBeats = max(0, store.playhead - 1) * 4
        isPlaying = store.playingBeatId != nil
        isRecording = store.isRecording
        quantizeDivision = store.padInputDivision
        rebuildStrips(from: store)
        arrangementClips = store.tracks.flatMap { track in
            track.clips.map {
                ArrangementClip(
                    id: $0.id,
                    trackID: track.id,
                    startBar: $0.startBar,
                    lengthBars: $0.lenBars,
                    name: $0.label,
                    fadeIn: 0.05,
                    fadeOut: 0.08,
                    gain: 1,
                    transpose: 0
                )
            }
        }
        guard syncAudio else { return }
        rmc_dsp_set_playhead(Float(playheadBeats))
        meterTick &+= 1
        publishTelemetry(from: store)
    }

    func selectTrack(_ id: String) {
        guard let store else { return }
        store.pickTrack(id)
        selectedTrackID = id
        if id.hasPrefix("trk-pad-"), let slot = Int(id.dropFirst("trk-pad-".count)) {
            selectedPadIndex = slot
            store.selectedPad = slot
        }
        destination = .master
    }

    func selectPad(_ index: Int) {
        guard let store else { return }
        let slot = min(7, max(0, index))
        selectedPadIndex = slot
        store.selectedPad = slot
        store.ensurePadTracks()
        let padID = "trk-pad-\(slot)"
        if store.tracks.contains(where: { $0.id == padID }) {
            selectTrack(padID)
        }
    }

    func mirrorTrack(_ track: DawTrack) {
        guard let index = tracks.firstIndex(where: { $0.trackID == track.id }) else { return }
        tracks[index].name = track.name
        tracks[index].accentHex = track.hex
        tracks[index].isMuted = track.mute
        tracks[index].isSoloed = track.solo
        tracks[index].isRecordArmed = track.arm
        tracks[index].volumeDB = Float(track.faderDb)
        tracks[index].pan = Float(track.pan / 64)
        tracks[index].format = track.stereo ? .stereo : .mono
    }

    func strip(for trackID: String) -> ChannelStripState? {
        tracks.first { $0.trackID == trackID }
    }

    func updateStrip(_ trackID: String, _ patch: (inout ChannelStripState) -> Void) {
        if tracks.contains(where: { $0.trackID == trackID }) == false {
            if let store, let index = store.tracks.firstIndex(where: { $0.id == trackID }) {
                let track = store.tracks[index]
                tracks.append(
                    ChannelStripState.make(
                        trackID: track.id,
                        number: index + 1,
                        name: track.name,
                        hex: track.hex,
                        type: track.id == "trk-master" ? .master : (track.kind == .instrument ? .instrument : (track.kind == .vocal ? .audio : .bus)),
                        stereo: track.stereo,
                        instrument: track.kind == .instrument
                    )
                )
            } else if trackID.hasPrefix("aux") {
                tracks.append(ChannelStripState.make(trackID: trackID, number: 1, name: "Aux 1 Reverb", hex: "A855F7", type: .aux, stereo: true, instrument: false))
            } else if trackID.hasPrefix("vca") {
                tracks.append(ChannelStripState.make(trackID: trackID, number: 1, name: "VCA 1", hex: "22D3EE", type: .vca, stereo: true, instrument: false))
            } else {
                return
            }
        }
        guard let index = tracks.firstIndex(where: { $0.trackID == trackID }) else { return }
        patch(&tracks[index])
        applyStripToStore(tracks[index])
    }

    func renameStrip(_ trackID: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return }
        if store?.tracks.contains(where: { $0.id == trackID }) == true {
            store?.renameTrack(trackID, to: trimmed)
        }
        if let index = tracks.firstIndex(where: { $0.trackID == trackID }) {
            tracks[index].name = trimmed
        }
    }

    func targetAutomation(_ param: AutomationParam) {
        activeAutomationParam = param
        guard let store else { return }
        switch param {
        case .volume: store.automationKind = .volume
        case .pan: store.automationKind = .volume
        case .filterCutoff, .eq, .bus1Send, .bus2Send: store.automationKind = .effect
        }
        if let index = store.tracks.firstIndex(where: { $0.id == selectedTrackID }) {
            store.tracks[index].showAutomation = true
        }
    }

    func copyStrip(_ trackID: String) {
        clipboard = strip(for: trackID)
    }

    func pasteStrip(_ trackID: String) {
        guard var clip = clipboard else { return }
        clip.trackID = trackID
        clip.id = strip(for: trackID)?.id ?? UUID()
        if let index = tracks.firstIndex(where: { $0.trackID == trackID }) {
            tracks[index] = clip
            applyStripToStore(clip)
        }
    }

    func savePreset(_ trackID: String) {
        updateStrip(trackID) { state in
            state.presetName = "\(state.name.uppercased()) SET"
            state.snapshotA = try? JSONEncoder().encode(state)
        }
        store?.flash("Channel strip preset saved")
    }

    func loadPreset(_ trackID: String) {
        guard let data = strip(for: trackID)?.snapshotA,
              var loaded = try? JSONDecoder().decode(ChannelStripState.self, from: data) else {
            store?.flash("No saved strip preset yet")
            return
        }
        loaded.trackID = trackID
        if let index = tracks.firstIndex(where: { $0.trackID == trackID }) {
            tracks[index] = loaded
            applyStripToStore(loaded)
        }
    }

    func toggleAB(_ trackID: String) {
        updateStrip(trackID) { state in
            if state.usingSnapshotB {
                if let data = state.snapshotA, let snap = try? JSONDecoder().decode(ChannelStripState.self, from: data) {
                    let keepB = state.snapshotB
                    state = snap
                    state.snapshotB = keepB
                    state.usingSnapshotB = false
                }
            } else {
                state.snapshotA = try? JSONEncoder().encode(state)
                if let data = state.snapshotB, let snap = try? JSONDecoder().decode(ChannelStripState.self, from: data) {
                    let keepA = state.snapshotA
                    state = snap
                    state.snapshotA = keepA
                    state.usingSnapshotB = true
                } else {
                    state.snapshotB = try? JSONEncoder().encode(state)
                    state.usingSnapshotB = true
                }
            }
        }
    }

    func addInsert(_ trackID: String, name: String, auID: String? = nil, slotID: UUID? = nil) {
        updateStrip(trackID) { state in
            if let slotID, let index = state.audioFX.firstIndex(where: { $0.id == slotID }) {
                state.audioFX[index].pluginName = name
                state.audioFX[index].isBypassed = false
                state.audioFX[index].isHostedAU = auID != nil
                state.audioFX[index].auIdentifier = auID
            } else if let empty = state.audioFX.firstIndex(where: { $0.pluginName == nil }) {
                state.audioFX[empty].pluginName = name
                state.audioFX[empty].isBypassed = false
                state.audioFX[empty].isHostedAU = auID != nil
                state.audioFX[empty].auIdentifier = auID
            } else if state.audioFX.count < 15 {
                state.audioFX.append(InsertSlot(pluginName: name, isHostedAU: auID != nil, auIdentifier: auID))
            }
        }
        store?.addMixerInsert(trackID: trackID, name: mappedFX(name))
        let names = (strip(for: trackID)?.audioFX ?? []).compactMap { $0.isBypassed ? nil : $0.pluginName }
        store?.audio.setTrackDynamics(trackID: trackID, names: names)
        if let auID {
            AUHostManager.shared.instantiate(id: auID) { unit in
                guard let unit else { return }
                if let info = AUHostManager.shared.info(for: auID), info.kind == "Instrument" || info.kind == "Music Effect" {
                    self.store?.audio.useHostedInstrument(auID)
                } else {
                    self.store?.audio.attachHostedEffect(trackID: trackID, unit: unit)
                }
            }
        }
    }

    func openEQ(_ trackID: String) {
        selectTrack(trackID)
        if strip(for: trackID)?.audioFX.contains(where: { $0.pluginName == "Channel EQ" }) != true {
            addInsert(trackID, name: "Channel EQ")
        }
        showEQEditor = true
        targetAutomation(.eq)
    }

    var destinationStrip: ChannelStripState {
        switch destination {
        case .master:
            return strip(for: "trk-master") ?? ChannelStripState.make(trackID: "trk-master", number: 0, name: "MASTER OUT", hex: "10B981", type: .master, stereo: true, instrument: false)
        case .aux(let bus):
            let id = "aux-\(bus)"
            return strip(for: id) ?? ChannelStripState.make(trackID: id, number: bus, name: bus == 1 ? "Aux 1 Reverb" : "Aux \(bus)", hex: "A855F7", type: .aux, stereo: true, instrument: false)
        case .vca:
            return strip(for: "vca-1") ?? ChannelStripState.make(trackID: "vca-1", number: 1, name: "VCA 1", hex: "22D3EE", type: .vca, stereo: true, instrument: false)
        }
    }

    func explodePattern() {
        guard let store else { return }
        store.ensurePadTracks()
        store.padLanesOpen = true
        let source = store.tracks.first(where: { $0.id == selectedTrackID }) ?? store.tracks.first(where: { $0.id == "trk-rmpad" })
        let clips = source?.clips ?? []
        for slot in 0..<8 {
            let id = "trk-pad-\(slot)"
            guard let index = store.tracks.firstIndex(where: { $0.id == id }) else { continue }
            if store.tracks[index].clips.isEmpty {
                let name = store.padChannels.indices.contains(slot) ? store.padChannels[slot].name : "Pad \(slot + 1)"
                let copies = clips.isEmpty
                    ? [DawClip(id: "cl-\(id)", startBar: 1, lenBars: 4, label: name, seed: id)]
                    : clips.map { clip in
                        var copy = clip
                        copy.id = "cl-\(UUID().uuidString)"
                        copy.label = name
                        return copy
                    }
                store.tracks[index].clips = copies
            }
        }
        store.flash("Pattern split to pad tracks")
        pullFromStore()
    }

    func buildSections() {
        let bars = Double(store?.songBars ?? 16)
        sections = [
            ArrangementSection(id: "sec-intro", name: "Intro", startBar: 1, lengthBars: min(4, bars), transition: "Filter Sweep"),
            ArrangementSection(id: "sec-verse", name: "Verse", startBar: min(5, bars), lengthBars: min(8, bars), transition: "Half-Time"),
            ArrangementSection(id: "sec-hook", name: "Hook", startBar: min(13, bars), lengthBars: min(8, bars), transition: "Mute Drop")
        ]
        store?.flash("Intro / Verse / Hook sections queued")
    }

    func applyTransition(_ name: String) {
        guard let store else { return }
        switch name {
        case "Mute Drop":
            store.updateTrack(selectedTrackID) { $0.mute = true }
        case "Tape Stop":
            store.audio.setStripRate(trackID: selectedTrackID, rate: 0.5)
        case "Half-Time":
            store.audio.setStripRate(trackID: selectedTrackID, rate: 0.5)
        case "Filter Sweep":
            store.audio.setStripFX(trackID: selectedTrackID, effect: .filter, amount: 0.7)
        default:
            break
        }
        store.flash(name)
    }

    func autoDuck808() {
        sidechainDuck = true
        store?.flash("AUTO-DUCK 808 armed")
    }

    func freezeSelected() {
        updateStrip(selectedTrackID) { $0.frozen.toggle() }
        store?.flash(strip(for: selectedTrackID)?.frozen == true ? "Stem frozen" : "Stem unfrozen")
    }

    func splitStems() {
        store?.flash("Stem split queued: Drums, Bass, Melody, Vocals")
    }

    private func rebuildStrips(from store: CoachStore) {
        var next: [ChannelStripState] = []
        for (index, track) in store.tracks.enumerated() {
            var state = tracks.first(where: { $0.trackID == track.id }) ?? ChannelStripState.make(
                trackID: track.id,
                number: index + 1,
                name: track.name,
                hex: track.hex,
                type: track.id == "trk-master" ? .master : (track.kind == .vocal || track.kind == .instrument ? (track.kind == .instrument ? .instrument : .audio) : .bus),
                stereo: track.stereo,
                instrument: track.kind == .instrument
            )
            state.name = track.name
            state.accentHex = track.hex
            state.volumeDB = Float(track.faderDb)
            state.pan = Float(track.pan / 64)
            state.isMuted = track.mute
            state.isSoloed = track.solo
            state.isRecordArmed = track.arm
            state.format = track.stereo ? .stereo : .mono
            if track.insertFX.isEmpty == false {
                for name in track.insertFX where state.audioFX.contains(where: { $0.pluginName == name }) == false {
                    if let empty = state.audioFX.firstIndex(where: { $0.pluginName == nil }) {
                        state.audioFX[empty].pluginName = name
                    }
                }
            }
            let meter = store.stripMeters[track.id] ?? MeterState()
            state.currentPeakDB = Float(max(meter.left, meter.right))
            state.maxPeakHoldDB = max(state.maxPeakHoldDB, state.currentPeakDB)
            next.append(state)
        }
        if next.contains(where: { $0.trackID == "aux-1" }) == false {
            next.append(ChannelStripState.make(trackID: "aux-1", number: 1, name: "Aux 1 Reverb", hex: "A855F7", type: .aux, stereo: true, instrument: false))
        }
        if next.contains(where: { $0.trackID == "vca-1" }) == false {
            next.append(ChannelStripState.make(trackID: "vca-1", number: 1, name: "VCA 1", hex: "22D3EE", type: .vca, stereo: true, instrument: false))
        }
        tracks = next
    }

    private func applyStripToStore(_ state: ChannelStripState) {
        guard let store else { return }
        let ssl = store.tracks.first(where: { $0.id == state.trackID })?.ssl
        var names = state.audioFX.compactMap { $0.isBypassed ? nil : $0.pluginName }
        if ssl?.insertIn == false {
            names = names.filter { $0 == "Peak Limiter" && state.type == .master }
        }
        if let ssl {
            if ssl.dynIn {
                if names.contains("Dynamics Processor") == false { names.append("Dynamics Processor") }
            } else {
                names.removeAll { $0 == "Dynamics Processor" }
            }
        }
        let signature = names.joined(separator: "|") + (state.highPassEnabled ? "|hpf" : "")
        if appliedFX[state.trackID] != signature {
            appliedFX[state.trackID] = signature
            store.audio.setTrackDynamics(trackID: state.trackID, names: names)
            if store.tracks.contains(where: { $0.id == state.trackID }) {
                // Only color with real insert FX — never map Dynamics/Limiter onto strip ducking.
                let color = names
                    .map(mappedFX)
                    .filter { $0 != AutomationEffect.compressor.rawValue }
                store.audio.applyInsertStack(trackID: state.trackID, names: color)
                if state.highPassEnabled {
                    store.audio.setStripFX(trackID: state.trackID, effect: .filter, amount: 0.65)
                } else {
                    store.audio.setStripFX(trackID: state.trackID, effect: .filter, amount: 0)
                }
            }
        }
        guard store.tracks.contains(where: { $0.id == state.trackID }) else { return }
        store.updateTrack(state.trackID) { track in
            track.faderDb = Double(state.volumeDB)
            track.pan = Double(state.pan * 64)
            track.mute = state.isMuted
            track.solo = state.isSoloed
            track.arm = state.isRecordArmed
            track.stereo = state.format == .stereo
            track.hex = state.accentHex
            track.name = state.name
        }
        let audible = state.powered && state.isMuted == false
        var gain = audible ? Float(CoachFormat.linear(db: Double(state.volumeDB + state.inputGainDB))) : 0
        if state.phaseInverted { gain *= -1 }
        store.audio.setStrip(trackID: state.trackID, volume: gain, pan: state.pan)
        let verb = state.sends.first { $0.busIndex == 1 && $0.isBypassed == false }?.sendLevelDB ?? -60
        let delay = state.sends.first { $0.busIndex == 2 && $0.isBypassed == false }?.sendLevelDB ?? -60
        let extra = max(
            state.sends.first { $0.busIndex == 3 && $0.isBypassed == false }?.sendLevelDB ?? -60,
            state.sends.first { $0.busIndex == 4 && $0.isBypassed == false }?.sendLevelDB ?? -60
        )
        store.audio.setBusSends(verbDB: verb, delayDB: delay, extraDB: extra)
        if sidechainDuck, state.trackID == "trk-pad-1" || state.name.localizedCaseInsensitiveContains("808") {
            let kick = store.stripMeters["trk-pad-0"] ?? store.stripMeters["trk-beat"] ?? MeterState()
            let peak = Float(max(0, (max(kick.left, kick.right) + 60) / 60))
            let gain = rmc_dsp_sidechain(peak, 0.85)
            store.audio.setStrip(trackID: state.trackID, volume: Float(CoachFormat.linear(db: Double(state.volumeDB))) * gain, pan: state.pan)
        }
    }

    private func publishTelemetry(from store: CoachStore) {
        var next = tracks
        for (index, track) in store.tracks.enumerated() {
            let meter = store.stripMeters[track.id] ?? MeterState()
            let left = Float(pow(10, meter.left / 20))
            let right = Float(pow(10, meter.right / 20))
            rmc_dsp_set_peak(Int32(index), left, right)
            let hasComp = (next.first { $0.trackID == track.id }?.audioFX.contains { ($0.pluginName ?? "").localizedCaseInsensitiveContains("Comp") || ($0.pluginName ?? "") == "Limiter" } ?? false)
            let gr = hasComp ? max(0, Float(-min(0, meter.rms + 12)) * 0.35) : 0
            rmc_dsp_set_gr(Int32(index), gr)
            if let stripIndex = next.firstIndex(where: { $0.trackID == track.id }) {
                next[stripIndex].gainReductionDB = gr
                next[stripIndex].currentPeakDB = Float(max(meter.left, meter.right))
            }
        }
        tracks = next
    }

    private func mappedFX(_ name: String) -> String {
        switch name {
        case "Channel EQ", "EQ": return AutomationEffect.eq.rawValue
        case "RMC Comp", "RMC Compressor", "Compressor": return AutomationEffect.compressor.rawValue
        case "Tape Sat", "808 Sat", "Distortion": return AutomationEffect.distortion.rawValue
        case "Delay": return AutomationEffect.delay.rawValue
        case "Chorus": return AutomationEffect.chorus.rawValue
        case "Reverb": return AutomationEffect.reverb.rawValue
        case "Limiter", "Peak Limiter", "Dynamics Processor": return AutomationEffect.compressor.rawValue
        default: return AutomationEffect(rawValue: name)?.rawValue ?? AutomationEffect.filter.rawValue
        }
    }
}
