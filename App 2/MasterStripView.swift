import SwiftUI

/// Master bus strip — same width/height as channel strips on full mixer pages.
struct MasterStripView: View {
    @Binding var master: ChannelModel
    var phase: Double
    var stripWidth: CGFloat = ConsoleTheme.masterWidth
    var compact: Bool = false

    var body: some View {
        GeometryReader { geo in
            let footerH: CGFloat = compact ? 42 : 48
            let faderH = max(88, geo.size.height * 0.45)
            let topH = max(140, geo.size.height - faderH - footerH)

            VStack(spacing: 0) {
                ConsoleTheme.cyan
                    .frame(height: 3)
                    .shadow(color: ConsoleTheme.cyan.opacity(0.9), radius: 3, y: 1)

                topSection
                    .frame(height: topH - 3, alignment: .top)
                    .clipped()

                faderRow(height: faderH - 8)
                    .frame(height: faderH - 8)
                    .padding(.horizontal, compact ? 4 : 6)
                    .coachFaderLayer()

                Text("MASTER")
                    .font(.system(size: compact ? 8 : 9, weight: .heavy, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.cyan)
                    .frame(maxWidth: .infinity)
                    .frame(height: compact ? 16 : 18)
                    .background(ConsoleTheme.cyan.opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(ConsoleTheme.cyan.opacity(0.6), lineWidth: 0.6))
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
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(ConsoleTheme.cyan.opacity(0.45), lineWidth: 1))
    }

    private var topSection: some View {
        VStack(spacing: compact ? 4 : 6) {
            HStack {
                Text(master.name.isEmpty ? "Master" : master.name)
                    .font(.system(size: compact ? 10 : 12, weight: .black, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.cyan)
                    .lineLimit(2)
                    .minimumScaleFactor(0.55)
                Spacer(minLength: 0)
                Image(systemName: "slider.vertical.3")
                    .font(.system(size: compact ? 9 : 11))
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
                .frame(maxHeight: .infinity)
            if compact == false {
                VectorscopeView(phase: phase)
                    .frame(minHeight: 56)
                    .frame(maxHeight: .infinity)
                DynamicsGraph(threshold: $master.threshold, accent: ConsoleTheme.amber)
                    .frame(minHeight: 48)
                    .frame(maxHeight: .infinity)
                    .coachFaderLayer()
            }
            RotaryKnob(value: $master.pan, size: compact ? 26 : 30, accent: ConsoleTheme.cyan, label: compact ? nil : "L   C   R")
                .coachFaderLayer()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, compact ? 4 : 6)
        .padding(.top, 5)
    }

    private var loudnessCard: some View {
        HStack(spacing: 4) {
            SegmentedLEDMeter(level: master.mute ? 0 : master.meterL, segments: compact ? 14 : 18, width: compact ? 7 : 9)
            SegmentedLEDMeter(level: master.mute ? 0 : master.meterR, segments: compact ? 14 : 18, width: compact ? 7 : 9)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(String(format: "%.1f", master.lufs))
                    .font(.system(size: compact ? 10 : 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.cyan)
                    .monospacedDigit()
                Text("LUFS")
                    .font(.system(size: 7, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.textSecondary)
            }
        }
        .frame(minHeight: compact ? 64 : 88)
        .padding(compact ? 4 : 6)
        .background(ConsoleTheme.moduleDeep)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 0.7))
    }

    private func faderRow(height: CGFloat) -> some View {
        HStack(spacing: 5) {
            VStack(spacing: 2) {
                StripToggleButton(title: "S", isOn: $master.solo, activeColor: ConsoleTheme.amber, height: 16)
                    .frame(width: 18)
                    .coachButtonLayer(2_500)
                StripToggleButton(title: "M", isOn: $master.mute, activeColor: ConsoleTheme.cyan, height: 16)
                    .frame(width: 18)
                    .coachButtonLayer(2_500)
                StripToggleButton(title: "R", isOn: $master.recordArm, activeColor: ConsoleTheme.red, height: 16)
                    .frame(width: 18)
                    .coachButtonLayer(2_500)
                Spacer(minLength: 0)
            }
            .frame(width: 18)

            HardwareFader(value: $master.fader)
                .frame(maxWidth: .infinity)
                .frame(height: max(40, height - 8))

            HStack(spacing: 3) {
                SegmentedLEDMeter(level: master.mute ? 0 : master.meterL, segments: compact ? 10 : 12, width: compact ? 5 : 6)
                SegmentedLEDMeter(level: master.mute ? 0 : master.meterR, segments: compact ? 10 : 12, width: compact ? 5 : 6)
            }
            .frame(height: max(36, height - 12))
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 3)
        .background(ConsoleTheme.moduleBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }
}
