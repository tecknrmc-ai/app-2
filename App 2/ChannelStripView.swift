import SwiftUI

/// Hardware-glass channel strip. Top EQ/dyn/inserts own ~55% of height; fader/meter ~45%.
struct ChannelStripView: View {
    @Binding var channel: ChannelModel
    var showsIOMenu: Bool = true
    var stripWidth: CGFloat = ConsoleTheme.channelWidth
    var compact: Bool = false
    var onSelect: (() -> Void)? = nil

    private var knobSize: CGFloat { compact ? 24 : 30 }
    private var panSize: CGFloat { compact ? 28 : 34 }

    var body: some View {
        GeometryReader { geo in
            let footerH: CGFloat = compact ? 42 : 48
            let faderH = max(88, geo.size.height * 0.45)
            let topH = max(140, geo.size.height - faderH - footerH)

            VStack(spacing: 0) {
                channel.accent
                    .frame(height: 3)
                    .shadow(color: channel.accent.opacity(0.8), radius: 2, y: 1)

                topSection
                    .frame(height: topH - 3, alignment: .top)
                    .clipped()

                faderModule(height: faderH - 8)
                    .frame(height: faderH - 8)
                    .padding(.horizontal, compact ? 4 : 6)
                    .coachFaderLayer()

                footerButtons
                    .padding(.horizontal, compact ? 4 : 6)
                    .padding(.top, 3)
                    .coachButtonLayer(2_000)

                typeFooter
                    .padding(.horizontal, compact ? 4 : 6)
                    .padding(.bottom, 4)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .frame(width: stripWidth)
        .frame(maxHeight: .infinity)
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

    private var topSection: some View {
        VStack(spacing: compact ? 4 : 6) {
            header
            if showsIOMenu { ioRow }
            moduleDivider
            trimRow
            MiniEQGraph(points: $channel.eqPoints, accent: ConsoleTheme.amber, height: compact ? 52 : 72)
                .frame(maxHeight: .infinity)
                .coachFaderLayer()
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
                .coachFaderLayer()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, compact ? 4 : 6)
        .padding(.top, 5)
    }

    private var header: some View {
        HardwareClick {
            onSelect?()
        } label: {
            HStack(spacing: 3) {
                Text(channel.name)
                    .font(.system(size: compact ? 11 : 13, weight: .bold))
                    .foregroundStyle(channel.accent)
                    .lineLimit(2)
                    .minimumScaleFactor(0.55)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: channel.icon)
                    .font(.system(size: compact ? 10 : 12))
                    .foregroundStyle(channel.accent.opacity(0.9))
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
    }

    private var ioRow: some View {
        HStack {
            Text(channel.code)
                .font(.system(size: compact ? 8 : 9, weight: .bold, design: .monospaced))
                .foregroundStyle(ConsoleTheme.textSecondary)
            Spacer(minLength: 0)
            Text(channel.sampleRate)
                .font(.system(size: 8, design: .monospaced))
                .foregroundStyle(ConsoleTheme.textSecondary.opacity(0.85))
                .monospacedDigit()
        }
    }

    private var trimRow: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 1) {
                Text("TRIM")
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.textSecondary)
                Text(String(format: "%+.0fdB", (channel.trim - 0.5) * 24))
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            RotaryKnob(value: $channel.trim, size: knobSize, accent: channel.accent)
                .coachFaderLayer()
            Spacer(minLength: 0)
            VStack(spacing: 3) {
                StripToggleButton(title: "Ø", isOn: $channel.phaseInvert, activeColor: ConsoleTheme.amber, height: compact ? 16 : 18)
                    .frame(width: compact ? 28 : 32)
                    .coachButtonLayer(2_000)
                StripToggleButton(title: "+48V", isOn: $channel.phantom48V, activeColor: ConsoleTheme.amber, height: compact ? 16 : 18)
                    .frame(width: compact ? 36 : 42)
                    .coachButtonLayer(2_000)
            }
        }
    }

    private var filterRow: some View {
        HStack(spacing: 8) {
            RotaryKnob(
                value: $channel.hpf,
                size: knobSize,
                accent: ConsoleTheme.cyan,
                label: "HPF",
                readout: compact ? nil : String(format: "%.0f", 20 + channel.hpf * 330)
            )
            .coachFaderLayer()
            RotaryKnob(
                value: $channel.lpf,
                size: knobSize,
                accent: ConsoleTheme.cyan,
                label: "LPF",
                readout: compact ? nil : String(format: "%.1fk", 2 + channel.lpf * 18)
            )
            .coachFaderLayer()
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var dynamicsModule: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                DynamicsGraph(threshold: $channel.threshold, accent: ConsoleTheme.amber)
                    .frame(minHeight: 48)
                    .frame(maxHeight: .infinity)
                    .coachFaderLayer()
                SegmentedLEDMeter(level: channel.grLevel, segments: 10, width: 5)
                    .frame(width: 12)
                    .frame(maxHeight: .infinity)
            }
            HStack {
                Text(String(format: "Atk %.0f", channel.attack * 100))
                Spacer()
                Text(String(format: "Rel %.0f", channel.release * 100))
                Spacer()
                Text(String(format: "Thr %.0f", channel.threshold * -24))
            }
            .font(.system(size: 7, weight: .medium, design: .monospaced))
            .foregroundStyle(ConsoleTheme.textSecondary)
            .monospacedDigit()
            HStack(spacing: 8) {
                RotaryKnob(value: $channel.attack, size: 20, accent: ConsoleTheme.amber, label: "ATK")
                RotaryKnob(value: $channel.release, size: 20, accent: ConsoleTheme.amber, label: "REL")
                RotaryKnob(value: $channel.threshold, size: 20, accent: ConsoleTheme.amber, label: "THR")
            }
            .coachFaderLayer()
        }
        .padding(5)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var insertsModule: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("› INSERTS")
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .foregroundStyle(ConsoleTheme.textSecondary)
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 3), GridItem(.flexible(), spacing: 3)],
                spacing: 3
            ) {
                ForEach($channel.inserts) { $plugin in
                    InsertPill(plugin: $plugin)
                        .coachButtonLayer(2_000)
                }
            }
        }
        .padding(5)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var auxModule: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("› AUX")
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .foregroundStyle(ConsoleTheme.textSecondary)
            HStack(spacing: 4) {
                ForEach(0..<min(4, channel.auxSends.count), id: \.self) { idx in
                    RotaryKnob(value: $channel.auxSends[idx], size: 20, accent: channel.accent)
                    if idx < 3 { Spacer(minLength: 0) }
                }
            }
            .coachFaderLayer()
        }
        .padding(5)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var compactDynamicsRow: some View {
        HStack(spacing: 6) {
            DynamicsGraph(threshold: $channel.threshold, accent: ConsoleTheme.amber)
                .frame(minHeight: 44)
                .frame(maxHeight: .infinity)
            RotaryKnob(value: $channel.threshold, size: 22, accent: ConsoleTheme.amber, label: "THR")
        }
        .padding(5)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .coachFaderLayer()
    }

    private var compactAuxRow: some View {
        HStack(spacing: 4) {
            ForEach(0..<min(2, channel.auxSends.count), id: \.self) { idx in
                RotaryKnob(value: $channel.auxSends[idx], size: 20, accent: channel.accent, label: idx == 0 ? "A1" : "A2")
                if idx == 0 { Spacer(minLength: 0) }
            }
        }
        .padding(5)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .coachFaderLayer()
    }

    private func faderModule(height: CGFloat) -> some View {
        HStack(spacing: 5) {
            VStack(spacing: 3) {
                StripToggleButton(title: "S", isOn: $channel.solo, activeColor: ConsoleTheme.amber, height: 18)
                    .frame(width: 20)
                    .coachButtonLayer(2_500)
                StripToggleButton(title: "M", isOn: $channel.mute, activeColor: ConsoleTheme.cyan, height: 18)
                    .frame(width: 20)
                    .coachButtonLayer(2_500)
                Spacer(minLength: 0)
            }
            .frame(width: 20)

            HardwareFader(value: $channel.fader)
                .frame(maxWidth: .infinity)
                .frame(height: max(40, height - 8))

            HStack(spacing: 2) {
                SegmentedLEDMeter(level: channel.mute ? 0 : channel.meterL, segments: compact ? 12 : 14, width: compact ? 5 : 6)
                SegmentedLEDMeter(level: channel.mute ? 0 : channel.meterR, segments: compact ? 12 : 14, width: compact ? 5 : 6)
            }
            .frame(height: max(36, height - 12))
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 3)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }

    private var footerButtons: some View {
        HStack(spacing: 3) {
            StripToggleButton(title: "S", isOn: $channel.solo, activeColor: ConsoleTheme.amber)
            StripToggleButton(title: "M", isOn: $channel.mute, activeColor: ConsoleTheme.cyan)
            StripToggleButton(title: "R", isOn: $channel.recordArm, activeColor: ConsoleTheme.red)
            StripToggleButton(title: "I", isOn: $channel.inputMonitor, activeColor: ConsoleTheme.green)
        }
        .coachButtonLayer(2_500)
    }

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
