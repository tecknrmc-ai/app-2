import SwiftUI

private final class MixerStripCache {
    static let shared = MixerStripCache()
    private var strips: [String: ChannelStripState] = [:]
    subscript(id: String) -> ChannelStripState? {
        get { strips[id] }
        set { strips[id] = newValue }
    }
}

struct RMCMixerConsoleView: View {
    enum Scope { case studio, padGroup }
    var scope: Scope = .studio
    @Environment(CoachStore.self) private var store

    var body: some View {
        let sync = store.sync
        GeometryReader { geo in
            let arrangementIDs = arrangementStripIDs
            let visibleCount = arrangementIDs.count
            let stripWidth = fittedStripWidth(available: geo.size.width, count: visibleCount)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(scope == .padGroup ? "RMPAD PADS" : "MIXER")
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundStyle(scope == .padGroup ? RMCTheme.cyan : RMCTheme.amber)
                    if scope == .padGroup {
                        Text("Routes into RMPAD")
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 16)
                .padding(.trailing, 8)
                GeometryReader { lane in
                    ScrollView(.horizontal, showsIndicators: true) {
                        LazyHStack(alignment: .top, spacing: 10) {
                            ForEach(arrangementIDs, id: \.self) { id in
                                mixerStrip(id, width: stripWidth, columnHeight: lane.size.height)
                            }
                        }
                        .padding(.leading, 18)
                        .padding(.trailing, 12)
                    }
                    .defaultScrollAnchor(.leading)
                    // Freeze lane scrolling while a fader/knob grab is live (macOS + iOS).
                    .scrollDisabled(store.controlHeld)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RMCTheme.obsidian)
        .onAppear {
            guard preparedMixer == false else { return }
            preparedMixer = true
            Task { @MainActor in
                await Task.yield()
                sync.attach(store)
            }
        }
    }

    @State private var preparedMixer = false

    private func mixerStrip(_ id: String, width: CGFloat, columnHeight: CGFloat) -> some View {
        ChannelStripColumnView(
            state: resolvedStrip(id),
            compact: false,
            mixerPage: true,
            stripWidth: width,
            stripHeight: max(120, columnHeight),
            selectionID: store.sync.selectedTrackID,
            tone: StripTone(track: store.tracks.first { $0.id == id }),
            ssl: store.tracks.first { $0.id == id }?.ssl ?? SSLChannel()
        )
        .equatable()
        .frame(width: width, height: max(120, columnHeight), alignment: .top)
        .background(SSLMetal.frame)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        )
    }

    private func resolvedStrip(_ id: String) -> ChannelStripState {
        if let strip = store.sync.strip(for: id) { return strip }
        if let cached = MixerStripCache.shared[id] { return cached }
        let made: ChannelStripState
        if id == "aux-1" {
            made = ChannelStripState.make(trackID: id, number: 1, name: "Aux 1 Reverb", hex: "A855F7", type: .aux, stereo: true, instrument: false)
        } else if let track = store.tracks.first(where: { $0.id == id }) {
            made = ChannelStripState.make(
                trackID: track.id,
                number: 1,
                name: track.name,
                hex: track.hex,
                type: track.id == "trk-master" ? .master : (track.kind == .instrument ? .instrument : .audio),
                stereo: track.stereo,
                instrument: track.kind == .instrument
            )
        } else {
            made = ChannelStripState.make(trackID: id, number: 1, name: "RMPad", hex: "F59E0B", type: .instrument, stereo: false, instrument: true)
        }
        MixerStripCache.shared[id] = made
        return made
    }

    private var arrangementStripIDs: [String] {
        if scope == .padGroup {
            // Pad + piano channel mixers (live pads and anything recorded onto those lanes).
            store.ensurePadTracks()
            store.ensurePianoTrack()
            var ids: [String] = []
            if store.pianoFull || store.padPianoMode || store.tracks.contains(where: { $0.id == "trk-piano" }) {
                ids.append("trk-piano")
            }
            ids.append(contentsOf: (0..<8).map { "trk-pad-\($0)" })
            if ids.contains("trk-rmpad") == false { ids.append("trk-rmpad") }
            // Keep recorded pad/piano child instrument lanes that belong to this session.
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
            for id in recorded where ids.contains(id) == false {
                ids.append(id)
            }
            let groups = store.tracks.filter { $0.id.hasPrefix("trk-group-") }.map(\.id).sorted()
            ids.append(contentsOf: groups)
            return ids
        }
        var ids = store.studioArrangementTracks.map(\.id)
        let groups = store.tracks.filter { $0.id.hasPrefix("trk-group-") }.map(\.id).sorted()
        ids.append(contentsOf: groups)
        if ids.contains("trk-master") == false { ids.append("trk-master") }
        return ids
    }

    private func strips(for ids: [String]) -> [ChannelStripState] {
        let sync = store.sync
        var seen = Set<String>()
        return ids.compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            if let strip = sync.strip(for: id) { return strip }
            if id == "aux-1" {
                return ChannelStripState.make(trackID: "aux-1", number: 1, name: "Aux 1 Reverb", hex: "A855F7", type: .aux, stereo: true, instrument: false)
            }
            guard let track = store.tracks.first(where: { $0.id == id }) else { return nil }
            return ChannelStripState.make(
                trackID: track.id,
                number: 1,
                name: track.name,
                hex: track.hex,
                type: track.id == "trk-master" ? .master : (track.kind == .instrument ? .instrument : .audio),
                stereo: track.stereo,
                instrument: track.kind == .instrument
            )
        }
    }

    private func fittedStripWidth(available: CGFloat, count: Int) -> CGFloat {
        _ = available
        _ = count
        return 196
    }
}

/// Additive arrangement tools. Existing timeline, clips, and track headers stay in place.
struct ArrangementSignatureBar: View {
    @Environment(CoachStore.self) private var store
    var onUpload: () -> Void = {}
    @State private var menuOpen = false
    @State private var hoverTitle: String?
    @State private var hoverDetail: String?

    var body: some View {
        let sync = store.sync
        return HStack(spacing: 8) {
            HardwareClick {
                menuOpen.toggle()
                hoverTitle = nil
                hoverDetail = nil
            } label: {
                Image(systemName: "line.3.horizontal.circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(RMCTheme.amber)
                    .frame(width: 28, height: 28)
                    .background(RMCTheme.amber.opacity(menuOpen ? 0.28 : 0.14), in: Circle())
            }
            .help("Opens arrangement tools: split drums onto tracks, build Intro/Hook/Verse, add transitions, duck the 808, freeze or split stems, and show ghost notes.")
            HardwareClick {
                onUpload()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 12, weight: .bold))
                    Text("Upload")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(Color.coachMint, in: Capsule())
                .contentShape(Capsule())
            }
            .help("Uploads an audio file onto its own arrangement track.")
            Menu {
                Button("Instrument · Mono") { store.addTrack(kind: .instrument, stereo: false) }
                Button("Instrument · Stereo") { store.addTrack(kind: .instrument, stereo: true) }
                Button("Vocal · Mono") { store.addTrack(kind: .vocal, stereo: false) }
                Button("Vocal · Stereo") { store.addTrack(kind: .vocal, stereo: true) }
                Divider()
                Button("Upload Audio File", systemImage: "square.and.arrow.up") {
                    // Wait for the menu to close before presenting the picker.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { onUpload() }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                    Text("Add")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                }
                .foregroundStyle(Color.coachMint)
                .padding(.horizontal, 8)
                .frame(height: 28)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .coachButtonLayer(10_000)
            .help("Adds a track, or uploads an audio file onto the arrangement.")
            HardwareClick {
                store.addSongSection(at: Int(store.playhead.rounded()), bars: 8)
            } label: {
                Text("Section")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(Color.coachAmber, in: Capsule())
            }
            .help("Labels the bars at the playhead. Tap a label to rename it, change its length, or pick a color.")
            ForEach(sync.sections) { section in
                Text("\(section.name) · \(section.transition)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RMCTheme.violet.opacity(0.25), in: Capsule())
                    .allowsHitTesting(false)
                    .help(sectionExplanation(section))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color(red: 22/255, green: 28/255, blue: 38/255).opacity(0.7))
        .overlay(Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1), alignment: .bottom)
        .overlay(alignment: .topLeading) {
            if menuOpen {
                arrangementDropdown(sync)
                    .padding(.top, 36)
                    .padding(.leading, 8)
                    .coachButtonLayer(10_500)
            }
        }
        .coachChromeLayer()
        .zIndex(menuOpen ? 40 : 1)
    }

    private func sectionExplanation(_ section: ArrangementSection) -> String {
        "\(section.name) starts at bar \(Int(section.startBar)), lasts \(Int(section.lengthBars)) bars, and uses \(section.transition) to move into the next section."
    }

    private func arrangementDropdown(_ sync: DAWSyncCoordinator) -> some View {
        let rows: [(String, String, () -> Void)] = [
            ("Split to Tracks", "Copies the selected drum pattern onto separate kick, 808, snare, rim, hat, and other pad tracks.", { sync.explodePattern() }),
            ("Intro / Hook / Verse", "Builds Intro, Verse, and Hook sections and marks the transition used to enter each one.", { sync.buildSections() }),
            ("Mute Drop", "Mutes the selected track so the next drop cuts out cleanly.", { sync.applyTransition("Mute Drop") }),
            ("Tape Stop", "Slows the selected track like a tape machine stopping, for a transition.", { sync.applyTransition("Tape Stop") }),
            ("Half-Time", "Plays the selected track at half speed for a half-time section.", { sync.applyTransition("Half-Time") }),
            ("Filter Sweep", "Sweeps the selected track filter as a transition into the next section.", { sync.applyTransition("Filter Sweep") }),
            ("Auto-Duck 808", "Ducks the 808 whenever the kick hits so the low end stays clear.", { sync.autoDuck808() }),
            ("Freeze", "Freezes or unfreezes the selected stem so it plays back without live processing.", { sync.freezeSelected() }),
            ("Stem Split", "Queues a split of the mix into drums, bass, melody, and vocals.", { sync.splitStems() }),
            (sync.ghostNotes ? "Hide Ghost Notes" : "Show Ghost Notes", "Shows or hides faint reference notes behind MIDI clips.", { sync.ghostNotes.toggle() })
        ]
        return VStack(alignment: .leading, spacing: 2) {
            ForEach(rows, id: \.0) { row in
                Button {
                    row.2()
                    menuOpen = false
                    hoverTitle = nil
                    hoverDetail = nil
                } label: {
                    Text(row.0)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(hoverTitle == row.0 ? Color.white.opacity(0.1) : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(row.1)
                .onHover { inside in
                    if inside {
                        hoverTitle = row.0
                        hoverDetail = row.1
                    } else if hoverTitle == row.0 {
                        hoverTitle = nil
                        hoverDetail = nil
                    }
                }
            }
        }
        .padding(6)
        .frame(maxWidth: 280, alignment: .leading)
        .background(Color.black.opacity(0.92), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(RMCTheme.amber.opacity(0.35), lineWidth: 1))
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
