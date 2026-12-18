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
            let columnH = max(200, geo.size.height - headerH - 8)
            let mini = ConsoleTheme.stripMini(forHeight: columnH)
            let mode: ChannelStripMode = mini ? .mini : .full
            // Pad full mixer ~25% fader; studio full mixer ~20%; mini keeps a short fader.
            let faderRatio: CGFloat = {
                if mini { return 0.28 }
                return scope == .padGroup ? 0.25 : 0.20
            }()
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
                                    mode: mode,
                                    faderRatio: faderRatio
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
        // Studio side strip: full modules, fader ~20% so EQ/dyn stay visible.
        LiveHDStripHost(
            trackID: trackID,
            phase: 0,
            columnHeight: columnHeight,
            mode: .full,
            faderRatio: 0.20,
            forceSideWidth: true
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
    }
}

struct LiveHDStripHost: View {
    let trackID: String
    var phase: Double
    var columnHeight: CGFloat
    var mode: ChannelStripMode = .full
    var faderRatio: CGFloat = 0.25
    var forceSideWidth: Bool = false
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
        if forceSideWidth || mode == .mini { return ConsoleTheme.sideChannelWidth }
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
                MasterStripView(
                    master: binding,
                    phase: phase,
                    stripWidth: stripWidth,
                    mode: mode,
                    faderRatio: faderRatio
                )
            } else {
                ChannelStripView(
                    channel: binding,
                    showsIOMenu: mode == .full,
                    stripWidth: stripWidth,
                    mode: mode,
                    faderRatio: faderRatio,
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

/// Section chips — full-width card strip matching track cards on iOS.
/// Upload / Section / tools live in `StudioDeck.studioMenu`.
struct ArrangementSignatureBar: View {
    @Environment(CoachStore.self) private var store
    var onUpload: () -> Void = {}

    var body: some View {
        let marks = store.songSections.isEmpty == false ? store.songSections : store.sync.sections.map {
            SongMark(id: $0.id, name: $0.name, startBar: Int($0.startBar), lengthBars: Int($0.lengthBars), colorHex: "A855F7")
        }
        return Group {
            if marks.isEmpty {
                HStack {
                    Text("SECTIONS")
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.4))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(marks) { section in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(section.name.uppercased())
                                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text("\(section.lengthBars) bars · @\(section.startBar)")
                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(minWidth: 96, minHeight: 44, alignment: .leading)
                            .background(
                                LinearGradient(
                                    colors: [Color(hex: section.colorHex).opacity(0.45), Color(hex: "1A1D24")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color(hex: section.colorHex).opacity(0.75), lineWidth: 1.2)
                            )
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(hex: "1A1D24"), Color(hex: "14161B")],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .overlay(Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1), alignment: .bottom)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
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
