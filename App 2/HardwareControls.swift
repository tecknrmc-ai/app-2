import SwiftUI

// MARK: - RotaryKnob

struct RotaryKnob: View {
    @Binding var value: Double
    var size: CGFloat = 28
    var accent: Color = ConsoleTheme.amber
    var label: String? = nil
    var readout: String? = nil

    @State private var dragStart: Double = 0

    var body: some View {
        VStack(spacing: 2) {
            if let label {
                Text(label)
                    .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            ZStack {
                Circle()
                    .trim(from: 0.125, to: 0.875)
                    .stroke(Color(consoleHex: 0x262A36), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .frame(width: size, height: size)

                Circle()
                    .trim(from: 0.125, to: 0.125 + 0.75 * max(0.01, min(1, value)))
                    .stroke(accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .frame(width: size, height: size)
                    .shadow(color: accent.opacity(0.55), radius: 2)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(consoleHex: 0x3D4254), Color(consoleHex: 0x1E212B)],
                            center: .topLeading,
                            startRadius: 1,
                            endRadius: size * 0.6
                        )
                    )
                    .frame(width: size - 6, height: size - 6)
                    .overlay(Circle().stroke(Color.black.opacity(0.6), lineWidth: 0.7))

                Rectangle()
                    .fill(accent)
                    .frame(width: 1.5, height: (size - 8) * 0.42)
                    .offset(y: -(size - 8) * 0.24)
                    .rotationEffect(.degrees(-135 + value * 270))
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .controlGrab { drag in
                if drag.translation == .zero {
                    dragStart = value
                }
                let delta = -Double(drag.translation.height) / 110
                value = min(1, max(0, dragStart + delta))
            } onEnded: {
                dragStart = value
            } onDoubleTap: {
                value = 0.5
            }

            if let readout {
                Text(readout)
                    .font(.system(size: 7.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(ConsoleTheme.textPrimary.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
    }
}

// MARK: - MiniEQGraph

struct MiniEQGraph: View {
    @Binding var points: [Double]
    var accent: Color = ConsoleTheme.amber
    var height: CGFloat = 52

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                let gridColor = Color(consoleHex: 0x252834).opacity(0.6)
                for i in 1..<4 {
                    let y = size.height * CGFloat(i) / 4
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: size.width, y: y))
                    ctx.stroke(p, with: .color(gridColor), lineWidth: 0.5)
                }
                for i in 1..<5 {
                    let x = size.width * CGFloat(i) / 5
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: 0))
                    p.addLine(to: CGPoint(x: x, y: size.height))
                    ctx.stroke(p, with: .color(gridColor), lineWidth: 0.5)
                }

                let pts: [CGPoint] = points.enumerated().map { idx, val in
                    let x = size.width * CGFloat(idx) / CGFloat(max(1, points.count - 1))
                    let y = size.height * (1 - CGFloat(min(1, max(0, val))))
                    return CGPoint(x: x, y: y)
                }
                guard pts.count >= 2 else { return }

                var curve = Path()
                curve.move(to: pts[0])
                for i in 1..<pts.count {
                    let prev = pts[i - 1]
                    let curr = pts[i]
                    let midX = (prev.x + curr.x) / 2
                    curve.addCurve(
                        to: curr,
                        control1: CGPoint(x: midX, y: prev.y),
                        control2: CGPoint(x: midX, y: curr.y)
                    )
                }

                var fill = curve
                fill.addLine(to: CGPoint(x: size.width, y: size.height))
                fill.addLine(to: CGPoint(x: 0, y: size.height))
                fill.closeSubpath()
                ctx.fill(
                    fill,
                    with: .linearGradient(
                        Gradient(colors: [accent.opacity(0.28), accent.opacity(0.0)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )
                ctx.stroke(curve, with: .color(accent), lineWidth: 1.5)

                for pt in pts {
                    let dotRect = CGRect(x: pt.x - 2.3, y: pt.y - 2.3, width: 4.6, height: 4.6)
                    ctx.fill(Path(ellipseIn: dotRect), with: .color(accent))
                    ctx.stroke(
                        Path(ellipseIn: dotRect.insetBy(dx: -1.5, dy: -1.5)),
                        with: .color(accent.opacity(0.35)),
                        lineWidth: 1
                    )
                }
            }
            .contentShape(Rectangle())
            .controlGrab { drag in
                guard points.isEmpty == false else { return }
                let count = max(1, points.count - 1)
                let idx = min(points.count - 1, max(0, Int((drag.location.x / max(1, geo.size.width)) * CGFloat(count) + 0.5)))
                let next = 1 - Double(drag.location.y / max(1, geo.size.height))
                points[idx] = min(1, max(0, next))
            }
        }
        .frame(height: height)
        .background(ConsoleTheme.moduleDeep)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 1))
    }
}

// MARK: - DynamicsGraph

struct DynamicsGraph: View {
    @Binding var threshold: Double
    var accent: Color = ConsoleTheme.amber

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                let gridColor = Color(consoleHex: 0x252834).opacity(0.55)
                for i in 1..<3 {
                    let y = size.height * CGFloat(i) / 3
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: size.width, y: y))
                    ctx.stroke(p, with: .color(gridColor), lineWidth: 0.5)
                    let x = size.width * CGFloat(i) / 3
                    var pv = Path()
                    pv.move(to: CGPoint(x: x, y: 0))
                    pv.addLine(to: CGPoint(x: x, y: size.height))
                    ctx.stroke(pv, with: .color(gridColor), lineWidth: 0.5)
                }

                var unity = Path()
                unity.move(to: CGPoint(x: 0, y: size.height))
                unity.addLine(to: CGPoint(x: size.width, y: 0))
                ctx.stroke(unity, with: .color(Color.white.opacity(0.12)), style: StrokeStyle(lineWidth: 0.6, dash: [2, 2]))

                let tx = size.width * CGFloat(min(1, max(0, threshold)))
                let ty = size.height * (1 - CGFloat(min(1, max(0, threshold))))
                var comp = Path()
                comp.move(to: CGPoint(x: 0, y: size.height))
                comp.addLine(to: CGPoint(x: tx, y: ty))
                comp.addLine(to: CGPoint(x: size.width, y: ty * 0.42))
                ctx.stroke(comp, with: .color(accent), lineWidth: 1.4)
            }
            .contentShape(Rectangle())
            .controlGrab { drag in
                let next = 1 - Double(drag.location.y / max(1, geo.size.height))
                threshold = min(1, max(0, next))
            }
        }
        .background(ConsoleTheme.moduleDeep)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(ConsoleTheme.moduleBorder, lineWidth: 0.6))
    }
}

// MARK: - SegmentedLEDMeter

struct SegmentedLEDMeter: View {
    var level: Double
    var segments: Int = 22
    var width: CGFloat = 5

    var body: some View {
        // Real levels only — idle (≤ floor) lights nothing, including the bottom segment.
        let live = max(0, min(1, level))
        let floor = 0.02
        return VStack(spacing: 1.2) {
            ForEach((0..<segments).reversed(), id: \.self) { idx in
                let ratio = Double(idx + 1) / Double(max(1, segments))
                let lit = live > floor && live >= ratio
                let color: Color = {
                    if ratio > 0.88 { return ConsoleTheme.red }
                    if ratio > 0.70 { return ConsoleTheme.amber }
                    if ratio > 0.45 { return ConsoleTheme.lime }
                    return ConsoleTheme.green
                }()
                RoundedRectangle(cornerRadius: 0.6, style: .continuous)
                    .fill(lit ? color : Color(consoleHex: 0x1D202A))
                    .frame(width: width)
                    .frame(maxHeight: .infinity)
                    .shadow(color: lit && ratio > 0.7 ? color.opacity(0.55) : .clear, radius: 1.2)
            }
        }
    }
}

// MARK: - VectorscopeView

struct VectorscopeView: View {
    var phase: Double

    var body: some View {
        Canvas { ctx, size in
            let midX = size.width / 2
            let midY = size.height / 2

            var cross = Path()
            cross.move(to: CGPoint(x: midX, y: 4))
            cross.addLine(to: CGPoint(x: midX, y: size.height - 4))
            cross.move(to: CGPoint(x: 4, y: midY))
            cross.addLine(to: CGPoint(x: size.width - 4, y: midY))
            ctx.stroke(cross, with: .color(ConsoleTheme.cyan.opacity(0.22)), lineWidth: 0.6)

            var ellipse = Path()
            let steps = 120
            for i in 0...steps {
                let t = Double(i) / Double(steps) * .pi * 2
                let x = midX + sin(t * 2 + phase) * (size.width * 0.19)
                let y = midY + cos(t + phase * 0.4) * (size.height * 0.38)
                if i == 0 {
                    ellipse.move(to: CGPoint(x: x, y: y))
                } else {
                    ellipse.addLine(to: CGPoint(x: x, y: y))
                }
            }
            ctx.stroke(ellipse, with: .color(ConsoleTheme.cyan.opacity(0.85)), lineWidth: 1.1)

            var core = Path()
            for i in 0...60 {
                let t = Double(i) / 60.0 * .pi * 2
                let x = midX + sin(t + phase) * (size.width * 0.08)
                let y = midY + cos(t) * (size.height * 0.24)
                if i == 0 {
                    core.move(to: CGPoint(x: x, y: y))
                } else {
                    core.addLine(to: CGPoint(x: x, y: y))
                }
            }
            ctx.stroke(core, with: .color(Color.white.opacity(0.55)), lineWidth: 0.8)
        }
        .background(ConsoleTheme.moduleDeep)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ConsoleTheme.moduleBorder, lineWidth: 0.7))
    }
}

// MARK: - HardwareFader

struct HardwareFader: View {
    @Binding var value: Double

    var body: some View {
        GeometryReader { geo in
            let height = max(geo.size.height, 40)
            // Smaller cap so a short travel still reads as an SSL fader.
            let capHeight: CGFloat = min(22, max(14, height * 0.32))
            let usableHeight = max(1, height - capHeight)
            let yPos = (1 - min(1, max(0, value))) * usableHeight
            let tickLabels = height < 56
                ? ["+12", "0", "-12", "-60"]
                : ["+12", "+6", "0", "-6", "-12", "-24", "-36", "-60"]

            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    ForEach(tickLabels, id: \.self) { label in
                        HStack(spacing: 2) {
                            Text(label)
                                .font(.system(size: height < 56 ? 6 : 7, weight: .medium, design: .monospaced))
                                .foregroundStyle(ConsoleTheme.textSecondary.opacity(0.75))
                                .frame(width: 16, alignment: .trailing)
                                .monospacedDigit()
                            Spacer(minLength: 0)
                            Rectangle()
                                .fill(Color.white.opacity(label == "0" ? 0.35 : 0.14))
                                .frame(width: label == "0" ? 7 : 4, height: 0.5)
                        }
                        if label != tickLabels.last { Spacer(minLength: 0) }
                    }
                }
                .padding(.vertical, capHeight / 2)
                .allowsHitTesting(false)

                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.black.opacity(0.85))
                    .frame(width: 4, height: max(8, height - 6))
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.white.opacity(0.1), lineWidth: 0.5))
                    .padding(.top, 2)
                    .allowsHitTesting(false)

                ZStack {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(consoleHex: 0xD2D6E0),
                                    Color(consoleHex: 0x8F95A6),
                                    Color(consoleHex: 0xC8CCD6),
                                    Color(consoleHex: 0x6F7585)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 22, height: capHeight)
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.black.opacity(0.75), lineWidth: 0.8))
                        .shadow(color: .black.opacity(0.7), radius: 2, y: 1)

                    Rectangle()
                        .fill(Color(consoleHex: 0x1E2028))
                        .frame(width: 14, height: 1.5)
                }
                .offset(y: yPos)
                .allowsHitTesting(false)
            }
            .frame(width: geo.size.width, height: height)
            .contentShape(Rectangle())
            .controlGrab { drag in
                let newValue = 1 - (drag.location.y - capHeight / 2) / usableHeight
                value = min(1, max(0, Double(newValue)))
            } onDoubleTap: {
                withAnimation(.spring(response: 0.2)) { value = 60.0 / 72.0 }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - InsertPill / StripToggleButton

struct InsertPill: View {
    @Binding var plugin: InsertPlugin

    var body: some View {
        Button {
            plugin.isActive.toggle()
        } label: {
            HStack(spacing: 3) {
                Circle()
                    .fill(plugin.isActive ? plugin.color : Color.gray.opacity(0.4))
                    .frame(width: 4.5, height: 4.5)
                    .shadow(color: plugin.isActive ? plugin.color.opacity(0.8) : .clear, radius: 1.5)
                Text(plugin.name)
                    .font(.system(size: 7.5, weight: .medium, design: .rounded))
                    .foregroundStyle(plugin.isActive ? ConsoleTheme.textPrimary : ConsoleTheme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            .frame(height: 18)
            .background(Color(consoleHex: plugin.isActive ? 0x1E222D : 0x14161D))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(consoleHex: 0x353B4D), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}

struct StripToggleButton: View {
    var title: String
    @Binding var isOn: Bool
    var activeColor: Color
    var height: CGFloat = 16

    var body: some View {
        HardwareClick {
            isOn.toggle()
        } label: {
            Text(title)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(isOn ? .black : ConsoleTheme.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(isOn ? activeColor : Color(consoleHex: 0x1B1E28))
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(isOn ? activeColor : Color(consoleHex: 0x2F3444), lineWidth: 0.6)
                )
                .shadow(color: isOn ? activeColor.opacity(0.45) : .clear, radius: 2)
        }
    }
}
