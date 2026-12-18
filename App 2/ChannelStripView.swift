import SwiftUI

/// Fixed-width (120pt) hardware-glass channel strip. Pure UI — bind a `ChannelModel`.
struct ChannelStripView: View {
    @Binding var channel: ChannelModel
    var showsIOMenu: Bool = true
    var onSelect: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            channel.accent
                .frame(height: 3)
                .shadow(color: channel.accent.opacity(0.8), radius: 3, y: 1)

            VStack(spacing: 4) {
                header
                if showsIOMenu { ioRow }
                moduleDivider
                trimRow
                MiniEQGraph(points: $channel.eqPoints, accent: ConsoleTheme.amber, height: 52)
                filterRow
                dynamicsModule
                insertsModule
                auxModule
                RotaryKnob(value: $channel.pan, size: 34, accent: ConsoleTheme.textPrimary, label: "L   C   R")
                    .padding(.vertical, 1)
                faderModule
                footerButtons
                nameFooter
            }
            .padding(.horizontal, 5)
            .padding(.top, 4)
            .padding(.bottom, 5)
        }
        .frame(width: ConsoleTheme.channelWidth)
        .background(
            LinearGradient(
                colors: [ConsoleTheme.stripTop, ConsoleTheme.stripBottom],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .overlay { brushedTexture.allowsHitTesting(false) }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(ConsoleTheme.stripBorder, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { onSelect?() }
    }

    private var header: some View {
        HStack(spacing: 2) {
            Text("\(channel.code) \(channel.name)")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(channel.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Image(systemName: channel.icon)
                .font(.system(size: 8.5))
                .foregroundStyle(channel.accent.opacity(0.9))
        }
    }

    private var ioRow: some View {
        HStack {
            Text("I/O ›")
                .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(ConsoleTheme.textSecondary)
            Spacer(minLength: 0)
            Text(channel.sampleRate)
                .font(.system(size: 7, design: .monospaced))
                .foregroundStyle(ConsoleTheme.textSecondary.opacity(0.85))
                .monospacedDigit()
        }
    }

    private var trimRow: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 1) {
                Text("TRIM")
                    .font(.system(size: 6.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.textSecondary)
                Text(String(format: "%+.0fdB", (channel.trim - 0.5) * 24))
                    .font(.system(size: 7, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            RotaryKnob(value: $channel.trim, size: 28, accent: channel.accent)
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                Button { channel.phaseInvert.toggle() } label: {
                    Text("Ø")
                        .font(.system(size: 7.5, weight: .bold))
                        .frame(width: 26, height: 13)
                        .background(channel.phaseInvert ? ConsoleTheme.amber : Color(consoleHex: 0x1D202A))
                        .foregroundStyle(channel.phaseInvert ? .black : ConsoleTheme.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
                Button { channel.phantom48V.toggle() } label: {
                    Text("+48V")
                        .font(.system(size: 6, weight: .bold, design: .monospaced))
                        .frame(width: 26, height: 13)
                        .background(channel.phantom48V ? ConsoleTheme.red.opacity(0.9) : Color(consoleHex: 0x1D202A))
                        .foregroundStyle(channel.phantom48V ? .white : ConsoleTheme.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var filterRow: some View {
        HStack {
            RotaryKnob(
                value: $channel.hpf,
                size: 26,
                accent: ConsoleTheme.cyan,
                label: "HPF",
                readout: "\(Int(20 + channel.hpf * 280))"
            )
            Spacer(minLength: 0)
            RotaryKnob(
                value: $channel.lpf,
                size: 26,
                accent: ConsoleTheme.cyan,
                label: "LPF",
                readout: String(format: "%.1fk", 2 + channel.lpf * 18)
            )
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var dynamicsModule: some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                DynamicsGraph(threshold: channel.threshold, accent: ConsoleTheme.amber)
                    .frame(height: 44)
                SegmentedLEDMeter(level: channel.grLevel, segments: 10, width: 4.5)
                    .frame(width: 10, height: 44)
            }
            HStack {
                Text(String(format: "Atk %.0f", channel.attack * 100))
                Spacer()
                Text(String(format: "Rel %.0f", channel.release * 100))
                Spacer()
                Text(String(format: "Thr %.0f", channel.threshold * -24))
            }
            .font(.system(size: 6.2, weight: .medium, design: .monospaced))
            .foregroundStyle(ConsoleTheme.textSecondary)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
        .padding(4)
        .frame(height: 62)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var insertsModule: some View {
        VStack(alignment: .leading, spacing: 2.5) {
            Text("› INSERTS")
                .font(.system(size: 6.5, weight: .bold, design: .monospaced))
                .foregroundStyle(ConsoleTheme.textSecondary)
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 3), GridItem(.flexible(), spacing: 3)],
                spacing: 3
            ) {
                ForEach($channel.inserts) { $plugin in
                    InsertPill(plugin: $plugin)
                }
            }
        }
        .padding(4)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var auxModule: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("› AUX")
                .font(.system(size: 6.5, weight: .bold, design: .monospaced))
                .foregroundStyle(ConsoleTheme.textSecondary)
            HStack(spacing: 2) {
                ForEach(0..<min(4, channel.auxSends.count), id: \.self) { idx in
                    RotaryKnob(value: $channel.auxSends[idx], size: 18, accent: channel.accent)
                    if idx < 3 { Spacer(minLength: 0) }
                }
            }
        }
        .padding(4)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var faderModule: some View {
        HStack(spacing: 4) {
            VStack(spacing: 3) {
                StripToggleButton(title: "S", isOn: $channel.solo, activeColor: ConsoleTheme.amber, height: 20)
                    .frame(width: 20)
                StripToggleButton(title: "M", isOn: $channel.mute, activeColor: ConsoleTheme.cyan, height: 20)
                    .frame(width: 20)
                Spacer(minLength: 0)
            }
            .frame(width: 20)

            HardwareFader(value: $channel.fader)
                .frame(maxWidth: .infinity)

            HStack(spacing: 2) {
                SegmentedLEDMeter(level: channel.mute ? 0 : channel.meterL, segments: 22, width: 5)
                SegmentedLEDMeter(level: channel.mute ? 0 : channel.meterR, segments: 22, width: 5)
            }
            .padding(.vertical, 4)
        }
        .frame(height: 145)
        .padding(4)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var footerButtons: some View {
        HStack(spacing: 2.5) {
            StripToggleButton(title: "S", isOn: $channel.solo, activeColor: ConsoleTheme.amber)
            StripToggleButton(title: "M", isOn: $channel.mute, activeColor: ConsoleTheme.cyan)
            StripToggleButton(title: "R", isOn: $channel.recordArm, activeColor: ConsoleTheme.red)
            StripToggleButton(title: "I", isOn: $channel.inputMonitor, activeColor: ConsoleTheme.green)
        }
    }

    private var nameFooter: some View {
        Text(channel.name)
            .font(.system(size: 8.5, weight: .bold))
            .foregroundStyle(ConsoleTheme.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .frame(height: 18)
            .background(channel.accent.opacity(0.28))
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(channel.accent.opacity(0.6), lineWidth: 0.6))
    }

    private var moduleDivider: some View {
        Rectangle()
            .fill(ConsoleTheme.moduleBorder)
            .frame(height: 1)
    }

    private var brushedTexture: some View {
        Canvas { ctx, size in
            for x in stride(from: 0, through: size.width, by: 3) {
                var line = Path()
                line.move(to: CGPoint(x: x, y: 0))
                line.addLine(to: CGPoint(x: x, y: size.height))
                ctx.stroke(line, with: .color(Color.white.opacity(0.012)), lineWidth: 1)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
