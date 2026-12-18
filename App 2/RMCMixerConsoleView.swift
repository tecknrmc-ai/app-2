import SwiftUI

struct RMCMixerConsoleView: View {
    enum Scope { case studio, padGroup }
    var scope: Scope = .studio
    @Environment(CoachStore.self) private var store

    var body: some View {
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
            let headerH: CGFloat = 26
            // Fit the available column — never force taller-than-screen strips.
            let columnH = max(240, geo.size.height - headerH - 8)
            let dense = ConsoleTheme.stripCompact(forHeight: columnH)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(scope == .padGroup ? "RMPAD PADS" : "MIXER")
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundStyle(scope == .padGroup ? ConsoleTheme.cyan : ConsoleTheme.amber)
                    if scope == .padGroup {
                        Text("Routes into RMPAD")
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .foregroundStyle(ConsoleTheme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Text("\(max(0, stripIDs.count - (stripIDs.contains("trk-master") ? 1 : 0))) CH + Master")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                        .monospacedDigit()
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 10)
                .padding(.trailing, 6)
                .frame(height: headerH)

                if stripIDs.isEmpty {
                    Text("No mixer channels yet — open a session with tracks.")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.horizontal, showsIndicators: true) {
                        HStack(alignment: .top, spacing: ConsoleTheme.stripSpacing) {
                            ForEach(stripIDs, id: \.self) { id in
                                LiveHDStripHost(
                                    trackID: id,
                                    phase: phase,
                                    columnHeight: columnH,
                                    compact: dense
                                )
                                .frame(height: columnH, alignment: .top)
                            }
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                    }
                    .scrollDisabled(store.controlHeld)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .background(ConsoleTheme.bg)
        .onAppear {
            store.sync.attach(store)
            store.releaseControl()
        }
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
        LiveHDStripHost(
            trackID: trackID,
            phase: 0,
            columnHeight: columnHeight,
            compact: true
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
    }
}

struct LiveHDStripHost: View {
    let trackID: String
    var phase: Double
    var columnHeight: CGFloat
    var compact: Bool = false
    @Environment(CoachStore.self) private var store
    @State private var draft: ChannelModel = ChannelModel(
        id: "pending",
        code: "CH",
        name: "…",
        icon: "waveform",
        accent: ConsoleTheme.amber,
        eqPoints: [0.5, 0.5, 0.5, 0.5, 0.5],
        inserts: [],
        auxSends: [0, 0, 0, 0]
    )
    @State private var writing = false
    @State private var ready = false
    @State private var lastWrite = Date.distantPast

    private var stripWidth: CGFloat {
        if compact { return ConsoleTheme.sideChannelWidth }
        return (trackID == "trk-master" || draft.isMaster) ? ConsoleTheme.masterWidth : ConsoleTheme.channelWidth
    }

    private var binding: Binding<ChannelModel> {
        Binding(
            get: { draft },
            set: { next in
                writing = true
                lastWrite = Date()
                draft = next
                if ready {
                    ConsoleBridge.apply(next, store: store, trackID: trackID)
                }
                // Defer clear so the softPull timer cannot overwrite mid-gesture.
                writing = false
                lastWrite = Date()
            }
        )
    }

    var body: some View {
        Group {
            if trackID == "trk-master" || draft.isMaster {
                MasterStripView(master: binding, phase: phase, stripWidth: stripWidth, compact: compact)
            } else {
                ChannelStripView(
                    channel: binding,
                    showsIOMenu: true,
                    stripWidth: stripWidth,
                    compact: compact,
                    onSelect: { store.pickTrack(trackID) }
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(
                            store.selectedTrackId == trackID ? ConsoleTheme.cyan.opacity(0.7) : Color.clear,
                            lineWidth: 1.5
                        )
                )
            }
        }
        .frame(
            width: stripWidth,
            // Always match the host column so the whole strip stays on-screen.
            height: max(1, columnHeight),
            alignment: .top
        )
        .clipped()
        .onAppear {
            draft = ConsoleBridge.model(store: store, trackID: trackID)
            ready = true
        }
        .onChange(of: trackID) { _, _ in
            draft = ConsoleBridge.model(store: store, trackID: trackID)
        }
        .onChange(of: store.selectedTrackId) { _, _ in
            if writing == false, store.controlHeld == false {
                softPull()
            }
        }
        .onReceive(Timer.publish(every: 1.0 / 20.0, on: .main, in: .common).autoconnect()) { _ in
            guard ready else { return }
            if store.controlHeld || writing || Date().timeIntervalSince(lastWrite) < 0.55 {
                refreshMetersOnly()
            } else {
                softPull()
            }
        }
    }

    private func softPull() {
        if store.controlHeld || writing || Date().timeIntervalSince(lastWrite) < 0.55 {
            refreshMetersOnly()
            return
        }
        draft = ConsoleBridge.model(store: store, trackID: trackID)
    }

    private func refreshMetersOnly() {
        var current = draft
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
