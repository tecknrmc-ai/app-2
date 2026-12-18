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
