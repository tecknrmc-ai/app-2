import SwiftUI

struct RMCMixerConsoleView: View {
    enum Scope { case studio, padGroup }
    var scope: Scope = .studio
    @Environment(CoachStore.self) private var store

    var body: some View {
        // Next-gen HD channel strips (fixed 120pt / Master 136pt) wired to CoachStore.
        // Legacy ChannelStripColumnView remains available for compact side chrome.
        LiveHDMixerRack(scope: scope == .padGroup ? .padGroup : .studio)
            .onAppear {
                store.sync.attach(store)
            }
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
