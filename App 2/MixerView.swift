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
            // Preview console only — idle meters stay dark (no fake/random paint).
            guard isPlaying else {
                for i in channels.indices {
                    channels[i].meterL = 0
                    channels[i].meterR = 0
                    channels[i].grLevel = 0
                }
                master.meterL = 0
                master.meterR = 0
                master.lufs = -70
                return
            }
            phase += 0.14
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

#Preview("HD Mixer Demo") {
    MixerConsoleView()
        .frame(width: 1420, height: 720)
}
