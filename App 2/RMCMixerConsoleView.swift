import SwiftUI

struct RMCMixerConsoleView: View {
    enum Scope { case studio, padGroup }
    var scope: Scope = .studio
    @Environment(CoachStore.self) private var store

    var body: some View {
        // Next-gen HD channel strips (fixed 120pt / Master 136pt) wired to CoachStore.
        LiveHDMixerRack(scope: scope == .padGroup ? .padGroup : .studio)
            .onAppear {
                store.sync.attach(store)
            }
    }
}

// MARK: - Live HD mixer rack (kept in this file so the mixer page always resolves the type)

struct LiveHDMixerRack: View {
    enum Scope { case studio, padGroup }
    var scope: Scope = .studio
    @Environment(CoachStore.self) private var store
    @State private var phase: Double = 0

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(scope == .padGroup ? "RMPAD PADS" : "MIXER")
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundStyle(scope == .padGroup ? ConsoleTheme.cyan : ConsoleTheme.amber)
                    if scope == .padGroup {
                        Text("Routes into RMPAD")
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .foregroundStyle(ConsoleTheme.textSecondary)
                    }
                    Text("\(stripIDs.filter { $0 != "trk-master" }.count) CH + Master")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                        .monospacedDigit()
                    Spacer(minLength: 0)
                }
                .padding(.leading, 12)
                .padding(.trailing, 8)

                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(alignment: .top, spacing: ConsoleTheme.stripSpacing) {
                        ForEach(stripIDs, id: \.self) { id in
                            LiveHDStripHost(trackID: id, phase: phase, columnHeight: geo.size.height - 28)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                    .frame(minHeight: max(420, geo.size.height - 28), alignment: .top)
                }
                .scrollDisabled(store.controlHeld)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ConsoleTheme.bg)
        .onAppear { store.sync.attach(store) }
        .onReceive(Timer.publish(every: 1.0 / 24.0, on: .main, in: .common).autoconnect()) { _ in
            if store.playingBeatId != nil || store.isRecording { phase += 0.11 }
        }
    }

    private var stripIDs: [String] {
        if scope == .padGroup {
            store.ensurePadTracks()
            store.ensurePianoTrack()
            var ids: [String] = []
            if store.pianoFull || store.padPianoMode || store.tracks.contains(where: { $0.id == "trk-piano" }) {
                ids.append("trk-piano")
            }
            ids.append(contentsOf: (0..<8).map { "trk-pad-\($0)" })
            if ids.contains("trk-rmpad") == false { ids.append("trk-rmpad") }
            let recorded = store.tracks
                .filter { track in
                    track.clips.isEmpty == false
                        && (track.id.hasPrefix("trk-pad-")
                            || track.id == "trk-piano"
                            || track.id == "trk-rmpad"
                            || track.parentId == "trk-rmpad"
                            || track.parentId == "trk-piano")
                }
                .map(\.id)
            for id in recorded where ids.contains(id) == false { ids.append(id) }
            ids.append(contentsOf: store.tracks.filter { $0.id.hasPrefix("trk-group-") }.map(\.id).sorted())
            return ids
        }
        var ids = store.studioArrangementTracks.map(\.id)
        ids.append(contentsOf: store.tracks.filter { $0.id.hasPrefix("trk-group-") }.map(\.id).sorted())
        if ids.contains("trk-master") == false { ids.append("trk-master") }
        return ids
    }
}

struct LiveHDSideStrip: View {
    let trackID: String
    var columnHeight: CGFloat

    var body: some View {
        LiveHDStripHost(trackID: trackID, phase: 0, columnHeight: columnHeight)
            .frame(maxHeight: .infinity, alignment: .top)
            .clipped()
    }
}

struct LiveHDStripHost: View {
    let trackID: String
    var phase: Double
    var columnHeight: CGFloat
    @Environment(CoachStore.self) private var store
    @State private var draft: ChannelModel?
    @State private var writing = false

    var body: some View {
        Group {
            if let binding = draftBinding {
                if trackID == "trk-master" || binding.wrappedValue.isMaster {
                    MasterStripView(master: binding, phase: phase)
                        .frame(height: max(420, columnHeight), alignment: .top)
                } else {
                    ChannelStripView(channel: binding, onSelect: { store.pickTrack(trackID) })
                        .frame(height: max(420, columnHeight), alignment: .top)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(
                                    store.selectedTrackId == trackID ? ConsoleTheme.cyan.opacity(0.7) : Color.clear,
                                    lineWidth: 1.5
                                )
                        )
                }
            } else {
                Color.clear
                    .frame(width: trackID == "trk-master" ? ConsoleTheme.masterWidth : ConsoleTheme.channelWidth)
            }
        }
        .onAppear { pull() }
        .onChange(of: store.selectedTrackId) { _, _ in
            if writing == false { pull() }
        }
        .onReceive(Timer.publish(every: 1.0 / 20.0, on: .main, in: .common).autoconnect()) { _ in
            guard store.controlHeld == false, writing == false else {
                refreshMetersOnly()
                return
            }
            pull()
        }
    }

    private var draftBinding: Binding<ChannelModel>? {
        guard draft != nil else { return nil }
        return Binding(
            get: { draft ?? ConsoleBridge.model(store: store, trackID: trackID) },
            set: { next in
                writing = true
                draft = next
                ConsoleBridge.apply(next, store: store, trackID: trackID)
                writing = false
            }
        )
    }

    private func pull() {
        let model = ConsoleBridge.model(store: store, trackID: trackID)
        if store.controlHeld, var current = draft {
            current.meterL = model.meterL
            current.meterR = model.meterR
            current.grLevel = model.grLevel
            current.lufs = model.lufs
            draft = current
        } else {
            draft = model
        }
    }

    private func refreshMetersOnly() {
        guard var current = draft else { return }
        let live = ConsoleBridge.model(store: store, trackID: trackID)
        current.meterL = live.meterL
        current.meterR = live.meterR
        current.grLevel = live.grLevel
        current.lufs = live.lufs
        draft = current
    }
}

/// Section chips only. Upload / Section / tools live in `StudioDeck.studioMenu`
/// so this bar cannot freeze or cover the timeline with overlays.
struct ArrangementSignatureBar: View {
    @Environment(CoachStore.self) private var store
    var onUpload: () -> Void = {}

    var body: some View {
        let sync = store.sync
        return HStack(spacing: 6) {
            if sync.sections.isEmpty {
                Text("SECTIONS")
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.35))
            } else {
                ForEach(sync.sections) { section in
                    Text("\(section.name) · \(Int(section.lengthBars))")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(RMCTheme.violet.opacity(0.25), in: Capsule())
                        .help("\(section.name) · bar \(Int(section.startBar)) · \(section.transition)")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
        .background(Color(red: 22/255, green: 28/255, blue: 38/255).opacity(0.55))
        .overlay(Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1), alignment: .bottom)
        .allowsHitTesting(false)
    }
}

struct ArrangementSyncHeader: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        let sync = store.sync
        HStack(spacing: 10) {
            Text(String(format: "%.2f BPM", sync.bpm == 0 ? Double(store.bpm) : sync.bpm))
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(RMCTheme.amber)
            TimelineView(.periodic(from: .now, by: 1.0 / 15.0)) { _ in
                Text(CoachFormat.barClock(store.playhead, bars: store.songBars))
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundStyle(RMCTheme.cyan)
            }
            Text(store.playingBeatId == nil ? "STOP" : "PLAY")
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(store.playingBeatId == nil ? .white.opacity(0.5) : RMCTheme.emerald)
            Text("Q: 1/\(sync.quantizeDivision)")
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
            Text(sync.activeAutomationParam.rawValue)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(RMCTheme.violet)
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
    }
}
