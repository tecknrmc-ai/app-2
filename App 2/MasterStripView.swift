import SwiftUI

/// Dedicated master bus strip (~136pt) with loudness, vectorscope, and limiter curve.
struct MasterStripView: View {
    @Binding var master: ChannelModel
    var phase: Double

    var body: some View {
        VStack(spacing: 0) {
            ConsoleTheme.cyan
                .frame(height: 3)
                .shadow(color: ConsoleTheme.cyan.opacity(0.9), radius: 3, y: 1)

            VStack(spacing: 5) {
                HStack {
                    Text("MASTER")
                        .font(.system(size: 9.5, weight: .black, design: .monospaced))
                        .foregroundStyle(ConsoleTheme.cyan)
                    Spacer(minLength: 0)
                    Image(systemName: "slider.vertical.3")
                        .font(.system(size: 8.5))
                        .foregroundStyle(ConsoleTheme.cyan)
                }

                HStack {
                    Text("I/O ›")
                        .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                    Spacer(minLength: 0)
                    Text("48 kHz")
                        .font(.system(size: 7, design: .monospaced))
                        .foregroundStyle(ConsoleTheme.textSecondary)
                        .monospacedDigit()
                }

                loudnessCard
                VectorscopeView(phase: phase)
                    .frame(height: 72)
                DynamicsGraph(threshold: max(0.55, master.threshold), accent: ConsoleTheme.amber)
                    .frame(height: 52)
                RotaryKnob(value: $master.pan, size: 30, accent: ConsoleTheme.cyan, label: "L   C   R")
                faderRow
                Text("Master")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(ConsoleTheme.cyan)
                    .frame(maxWidth: .infinity)
                    .frame(height: 18)
                    .background(ConsoleTheme.cyan.opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(ConsoleTheme.cyan.opacity(0.6), lineWidth: 0.6))
            }
            .padding(.horizontal, 6)
            .padding(.top, 4)
            .padding(.bottom, 5)
        }
        .frame(width: ConsoleTheme.masterWidth)
        .background(
            LinearGradient(
                colors: [ConsoleTheme.stripTop, ConsoleTheme.stripBottom],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(ConsoleTheme.cyan.opacity(0.45), lineWidth: 1))
    }

    private var loudnessCard: some View {
        HStack(spacing: 4) {
            SegmentedLEDMeter(level: master.mute ? 0 : master.meterL, segments: 18, width: 9)
            SegmentedLEDMeter(level: master.mute ? 0 : master.meterR, segments: 18, width: 9)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(String(format: "%.1f", master.lufs))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.cyan)
                    .monospacedDigit()
                Text("LUFS")
                    .font(.system(size: 7, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.textSecondary)
            }
        }
        .frame(height: 82)
        .padding(6)
        .background(ConsoleTheme.moduleDeep)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 0.7))
    }

    private var faderRow: some View {
        HStack(spacing: 5) {
            VStack(spacing: 3) {
                StripToggleButton(title: "S", isOn: $master.solo, activeColor: ConsoleTheme.amber, height: 18)
                    .frame(width: 20)
                StripToggleButton(title: "M", isOn: $master.mute, activeColor: ConsoleTheme.cyan, height: 18)
                    .frame(width: 20)
                StripToggleButton(title: "R", isOn: $master.recordArm, activeColor: ConsoleTheme.red, height: 18)
                    .frame(width: 20)
                Spacer(minLength: 0)
            }
            .frame(width: 20)

            HardwareFader(value: $master.fader)
                .frame(maxWidth: .infinity)

            HStack(spacing: 3) {
                SegmentedLEDMeter(level: master.mute ? 0 : master.meterL, segments: 22, width: 6)
                SegmentedLEDMeter(level: master.mute ? 0 : master.meterR, segments: 22, width: 6)
            }
            .padding(.vertical, 4)
        }
        .frame(height: 145)
        .padding(4)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }
}
