import SwiftUI

/// Hardware-glass channel strip. Pure UI — bind a `ChannelModel`.
/// Short fixed fader/meter at the bottom; top EQ/dyn/inserts get the vertical room (SSL proportions).
struct ChannelStripView: View {
    @Binding var channel: ChannelModel
    var showsIOMenu: Bool = true
    var stripWidth: CGFloat = ConsoleTheme.channelWidth
    var compact: Bool = false
    var onSelect: (() -> Void)? = nil

    /// Compact fader travel — about half the old expanding meter well.
    private var faderHeight: CGFloat { compact ? 52 : 64 }
    private var eqHeight: CGFloat { compact ? 44 : 64 }
    private var dynHeight: CGFloat { compact ? 52 : 72 }
    private var knobSize: CGFloat { compact ? 22 : 28 }
    private var panSize: CGFloat { compact ? 26 : 32 }

    var body: some View {
        VStack(spacing: 0) {
            channel.accent
                .frame(height: 3)
                .shadow(color: channel.accent.opacity(0.8), radius: 2, y: 1)

            VStack(spacing: compact ? 3 : 5) {
                header
                if showsIOMenu { ioRow }
                moduleDivider
                trimRow
                MiniEQGraph(points: $channel.eqPoints, accent: ConsoleTheme.amber, height: eqHeight)
                    .frame(maxHeight: .infinity)
                filterRow
                if compact == false {
                    dynamicsModule
                        .frame(maxHeight: .infinity)
                    insertsModule
                    auxModule
                } else {
                    compactDynamicsRow
                        .frame(maxHeight: .infinity)
                    compactAuxRow
                }
                RotaryKnob(value: $channel.pan, size: panSize, accent: ConsoleTheme.textPrimary, label: compact ? nil : "L   C   R")
                    .padding(.vertical, 2)
                // Fixed short fader/meter — does not steal the top section’s height.
                faderModule
                footerButtons
                typeFooter
            }
            .padding(.horizontal, compact ? 4 : 6)
            .padding(.top, 5)
            .padding(.bottom, 5)
        }
        .frame(width: stripWidth)
        .frame(maxHeight: .infinity, alignment: .top)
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
    }

    private var header: some View {
        Button {
            onSelect?()
        } label: {
            HStack(spacing: 3) {
                Text(channel.name)
                    .font(.system(size: compact ? 10 : 12, weight: .bold))
                    .foregroundStyle(channel.accent)
                    .lineLimit(2)
                    .minimumScaleFactor(0.55)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: channel.icon)
                    .font(.system(size: compact ? 9 : 11))
                    .foregroundStyle(channel.accent.opacity(0.9))
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(channel.name)
    }

    private var ioRow: some View {
        HStack {
            Text(channel.code)
                .font(.system(size: compact ? 7 : 8, weight: .bold, design: .monospaced))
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
            RotaryKnob(value: $channel.trim, size: knobSize, accent: channel.accent)
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                Button { channel.phaseInvert.toggle() } label: {
                    Text("Ø")
                        .font(.system(size: 7.5, weight: .bold))
                        .frame(width: compact ? 22 : 26, height: 13)
                        .background(channel.phaseInvert ? ConsoleTheme.amber : Color(consoleHex: 0x1D202A))
                        .foregroundStyle(channel.phaseInvert ? .black : ConsoleTheme.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
                Button { channel.phantom48V.toggle() } label: {
                    Text("+48V")
                        .font(.system(size: 6, weight: .bold, design: .monospaced))
                        .frame(width: compact ? 22 : 26, height: 13)
                        .background(channel.phantom48V ? ConsoleTheme.red.opacity(0.9) : Color(consoleHex: 0x1D202A))
                        .foregroundStyle(channel.phantom48V ? .white : ConsoleTheme.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(compact ? 3 : 4)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var filterRow: some View {
        HStack {
            RotaryKnob(
                value: $channel.hpf,
                size: compact ? 20 : 26,
                accent: ConsoleTheme.cyan,
                label: "HPF",
                readout: compact ? nil : "\(Int(20 + channel.hpf * 280))"
            )
            Spacer(minLength: 0)
            RotaryKnob(
                value: $channel.lpf,
                size: compact ? 20 : 26,
                accent: ConsoleTheme.cyan,
                label: "LPF",
                readout: compact ? nil : String(format: "%.1fk", 2 + channel.lpf * 18)
            )
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var dynamicsModule: some View {
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                DynamicsGraph(threshold: $channel.threshold, accent: ConsoleTheme.amber)
                    .frame(minHeight: compact ? 40 : 52)
                    .frame(maxHeight: .infinity)
                SegmentedLEDMeter(level: channel.grLevel, segments: compact ? 8 : 10, width: 4.5)
                    .frame(width: 10)
                    .frame(maxHeight: .infinity)
            }
            HStack {
                Text(String(format: "Atk %.0f", channel.attack * 100))
                Spacer()
                Text(String(format: "Rel %.0f", channel.release * 100))
                Spacer()
                Text(String(format: "Thr %.0f", channel.threshold * -24))
            }
            .font(.system(size: compact ? 5.5 : 6.2, weight: .medium, design: .monospaced))
            .foregroundStyle(ConsoleTheme.textSecondary)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            if compact == false {
                HStack(spacing: 6) {
                    RotaryKnob(value: $channel.attack, size: 18, accent: ConsoleTheme.amber, label: "ATK")
                    RotaryKnob(value: $channel.release, size: 18, accent: ConsoleTheme.amber, label: "REL")
                    RotaryKnob(value: $channel.threshold, size: 18, accent: ConsoleTheme.amber, label: "THR")
                }
            }
        }
        .padding(4)
        .frame(height: dynHeight + (compact ? 0 : 28))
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

    private var compactDynamicsRow: some View {
        HStack(spacing: 6) {
            DynamicsGraph(threshold: $channel.threshold, accent: ConsoleTheme.amber)
                .frame(minHeight: 36)
                .frame(maxHeight: .infinity)
            RotaryKnob(value: $channel.threshold, size: 20, accent: ConsoleTheme.amber, label: "THR")
        }
        .padding(4)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private var compactAuxRow: some View {
        HStack(spacing: 4) {
            ForEach(0..<min(2, channel.auxSends.count), id: \.self) { idx in
                RotaryKnob(value: $channel.auxSends[idx], size: 18, accent: channel.accent, label: idx == 0 ? "A1" : "A2")
                if idx == 0 { Spacer(minLength: 0) }
            }
        }
        .padding(4)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private var faderModule: some View {
        HStack(spacing: 4) {
            VStack(spacing: 2) {
                StripToggleButton(title: "S", isOn: $channel.solo, activeColor: ConsoleTheme.amber, height: 16)
                    .frame(width: 18)
                StripToggleButton(title: "M", isOn: $channel.mute, activeColor: ConsoleTheme.cyan, height: 16)
                    .frame(width: 18)
                Spacer(minLength: 0)
            }
            .frame(width: 18)

            HardwareFader(value: $channel.fader)
                .frame(maxWidth: .infinity)
                .frame(height: faderHeight - 6)

            HStack(spacing: 2) {
                SegmentedLEDMeter(level: channel.mute ? 0 : channel.meterL, segments: compact ? 10 : 12, width: compact ? 4 : 5)
                SegmentedLEDMeter(level: channel.mute ? 0 : channel.meterR, segments: compact ? 10 : 12, width: compact ? 4 : 5)
            }
            .frame(height: faderHeight - 8)
        }
        .frame(height: faderHeight)
        .padding(.horizontal, compact ? 2 : 3)
        .padding(.vertical, 2)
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

    /// Channel type at the bottom (VOCAL / INSTRUMENT / MIDI / MASTER / …).
    private var typeFooter: some View {
        Text(channel.channelType)
            .font(.system(size: compact ? 8 : 9, weight: .heavy, design: .monospaced))
            .foregroundStyle(ConsoleTheme.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .frame(height: compact ? 16 : 18)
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
