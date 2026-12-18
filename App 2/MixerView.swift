import Combine
import SwiftUI

// MARK: - Standalone demo console (preview / design reference)

struct MixerConsoleView: View {
    @State private var channels: [ChannelModel] = ChannelModel.defaultRack()
    @State private var master = ChannelModel.defaultMaster()
    @State private var isPlaying = true
    @State private var phase: Double = 0

    private let timer = Timer.publish(every: 0.08, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            ConsoleTopTransportBar(isPlaying: $isPlaying, bpm: 142)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: ConsoleTheme.stripSpacing) {
                    ForEach($channels) { $channel in
                        ChannelStripView(channel: $channel)
                    }
                    MasterStripView(master: $master, phase: phase)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
            }
            .background(ConsoleTheme.bg)
        }
        .background(ConsoleTheme.bg)
        .preferredColorScheme(.dark)
        .onReceive(timer) { _ in
            guard isPlaying else { return }
            phase += 0.14
            var maxL = 0.0
            var maxR = 0.0
            for i in channels.indices {
                let target = Double.random(in: 0.30...0.92) * channels[i].fader
                channels[i].meterL = (channels[i].meterL * 0.55) + (target * 0.45)
                channels[i].meterR = (channels[i].meterR * 0.55) + (Double.random(in: 0.28...0.90) * channels[i].fader * 0.45)
                channels[i].grLevel = Double.random(in: 0.15...0.72)
                if channels[i].mute == false {
                    maxL = max(maxL, channels[i].meterL)
                    maxR = max(maxR, channels[i].meterR)
                }
            }
            master.meterL = min(1.0, maxL * master.fader * 1.15)
            master.meterR = min(1.0, maxR * master.fader * 1.15)
            master.lufs = -8 - (1 - master.meterL) * 12
        }
    }
}

/// Compact transport chrome for the standalone mixer preview only.
/// Live studio keeps `StudioDeck` transport — this does not replace it.
struct ConsoleTopTransportBar: View {
    @Binding var isPlaying: Bool
    var bpm: Int = 142

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                transportIcon("backward.end.fill")
                Button { isPlaying.toggle() } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(isPlaying ? ConsoleTheme.green : ConsoleTheme.textPrimary)
                        .frame(width: 24, height: 24)
                        .background(Color(consoleHex: 0x1D202B))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                transportIcon("stop.fill")
                transportIcon("record.circle", color: ConsoleTheme.red)
            }

            Text("Untitled")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ConsoleTheme.textPrimary)
                .padding(.horizontal, 8)

            HStack(spacing: 12) {
                lcd("BAR", "000.1.00", ConsoleTheme.amber)
                lcd("TIME", "00:00.00", ConsoleTheme.green)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(bpm)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(ConsoleTheme.textPrimary)
                        .monospacedDigit()
                    Text("BPM")
                        .font(.system(size: 6, design: .monospaced))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(ConsoleTheme.moduleBorder, lineWidth: 0.7))

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                modeTab("slider.vertical.3", label: "Channel", active: true)
                modeTab("waveform", label: "FX", active: false)
                modeTab("square.grid.2x2", label: "RMPAD", active: false)
                modeTab("pianokeys", label: "Piano", active: false)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(Color(consoleHex: 0x13151C))
        .overlay(Rectangle().frame(height: 1).foregroundStyle(ConsoleTheme.moduleBorder), alignment: .bottom)
    }

    private func lcd(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 6, design: .monospaced))
                .foregroundStyle(ConsoleTheme.textSecondary)
            Text(value)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
                .monospacedDigit()
        }
    }

    private func transportIcon(_ name: String, color: Color = ConsoleTheme.textPrimary) -> some View {
        Image(systemName: name)
            .font(.system(size: 11))
            .foregroundStyle(color)
            .frame(width: 24, height: 24)
            .background(Color(consoleHex: 0x1D202B))
            .clipShape(Circle())
    }

    private func modeTab(_ icon: String, label: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9))
            Text(label).font(.system(size: 9, weight: .semibold))
        }
        .foregroundStyle(active ? ConsoleTheme.cyan : ConsoleTheme.textSecondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(active ? ConsoleTheme.cyan.opacity(0.16) : Color(consoleHex: 0x1B1E28))
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(active ? ConsoleTheme.cyan.opacity(0.5) : ConsoleTheme.moduleBorder, lineWidth: 0.7)
        )
    }
}

// MARK: - Live studio mixer (wired to CoachStore)

/// Edge-to-edge HD strip rack used by `RMCMixerConsoleView`.
/// Preserves solo / mute / arm / fader / SSL / insert workflow via `ConsoleBridge`.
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
        .onAppear {
            store.sync.attach(store)
        }
        .onReceive(Timer.publish(every: 1.0 / 24.0, on: .main, in: .common).autoconnect()) { _ in
            if store.playingBeatId != nil || store.isRecording {
                phase += 0.11
            }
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
            for id in recorded where ids.contains(id) == false {
                ids.append(id)
            }
            ids.append(contentsOf: store.tracks.filter { $0.id.hasPrefix("trk-group-") }.map(\.id).sorted())
            return ids
        }
        var ids = store.studioArrangementTracks.map(\.id)
        ids.append(contentsOf: store.tracks.filter { $0.id.hasPrefix("trk-group-") }.map(\.id).sorted())
        if ids.contains("trk-master") == false { ids.append("trk-master") }
        return ids
    }
}

/// Single selected-track HD strip for the arrangement Channel side panel.
struct LiveHDSideStrip: View {
    let trackID: String
    var columnHeight: CGFloat
    @Environment(CoachStore.self) private var store

    var body: some View {
        LiveHDStripHost(trackID: trackID, phase: 0, columnHeight: columnHeight)
            .frame(maxHeight: .infinity, alignment: .top)
            .clipped()
    }
}

/// One live strip: snapshot ↔ ChannelModel binding, write-through on edit, meters from store.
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
            // Refresh meters / GR without stomping an in-progress control grab.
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
        var model = ConsoleBridge.model(store: store, trackID: trackID)
        // Keep local knob positions during grab; only replace when idle.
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

#Preview("HD Mixer Demo") {
    MixerConsoleView()
        .frame(width: 1420, height: 720)
}
