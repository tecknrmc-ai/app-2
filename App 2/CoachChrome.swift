import AVFoundation
import SwiftUI
import UIKit

struct HardwareCard<Content: View>: View {
    var stroke: Color = .white.opacity(0.12)
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.coachCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(stroke, lineWidth: 1)
            )
    }
}

struct ScoreGauge: View {
    var label: String
    var score: Int
    var color: Color

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(.white.opacity(0.08), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: CGFloat(min(100, max(0, score))) / 100)
                    .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(CoachFormat.grade(score))
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    Text("\(score)")
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .frame(width: 48, height: 48)
            Text(label)
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

struct Waveform: View {
    var seed: String
    var color: Color

    var body: some View {
        WaveShape(peaks: PeakCache.peaks(seed).map { $0 / 100 }, color: color)
    }
}

struct FileWave: View {
    var url: URL?
    var color: Color
    @State private var peaks: [CGFloat] = []

    var body: some View {
        WaveShape(peaks: peaks, color: color)
            .task(id: url?.path) {
                guard let url else {
                    peaks = []
                    return
                }
                let loaded = await Task.detached(priority: .userInitiated) {
                    WavePeaks.load(url: url)
                }.value
                peaks = loaded
            }
    }
}

private struct WaveShape: View {
    var peaks: [CGFloat]
    var color: Color

    var body: some View {
        Canvas { context, size in
            guard !peaks.isEmpty else { return }
            let mid = size.height / 2
            var path = Path()
            path.move(to: CGPoint(x: 0, y: mid))
            let slot = size.width / CGFloat(peaks.count)
            for (index, peak) in peaks.enumerated() {
                let height = max(1, peak * (size.height * 0.92))
                let x = CGFloat(index) * slot
                path.addLine(to: CGPoint(x: x, y: mid - height / 2))
            }
            for index in peaks.indices.reversed() {
                let height = max(1, peaks[index] * (size.height * 0.92))
                let x = CGFloat(index) * slot
                path.addLine(to: CGPoint(x: x, y: mid + height / 2))
            }
            path.closeSubpath()
            context.fill(path, with: .color(color))
        }
    }
}

enum WavePeaks {
    private static let cache: NSCache<NSString, PeakBox> = {
        let cache = NSCache<NSString, PeakBox>()
        cache.countLimit = 80
        return cache
    }()

    static func load(url: URL, buckets: Int = 160) -> [CGFloat] {
        let key = "\(url.path)#\(buckets)#\(url.fileSize)" as NSString
        if let hit = cache.object(forKey: key) { return hit.values }
        guard let file = try? AVAudioFile(forReading: url), file.length > 0 else { return [] }
        let format = file.processingFormat
        guard format.channelCount > 0, format.sampleRate > 0 else { return [] }
        let total = Int(file.length)
        let chunk = AVAudioFrameCount(48_000)
        var peaks = [Float](repeating: 0, count: buckets)
        var frame = 0
        while frame < total {
            let count = min(Int(chunk), total - frame)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
                  let channels = buffer.floatChannelData else { break }
            file.framePosition = AVAudioFramePosition(frame)
            do { try file.read(into: buffer, frameCount: AVAudioFrameCount(count)) } catch { break }
            let read = Int(buffer.frameLength)
            let channelCount = Int(format.channelCount)
            for index in 0..<read {
                var sample: Float = 0
                for channel in 0..<channelCount {
                    sample = max(sample, abs(channels[channel][index]))
                }
                let bucket = min(buckets - 1, (frame + index) * buckets / max(total, 1))
                peaks[bucket] = max(peaks[bucket], sample)
            }
            frame += read
            if read == 0 { break }
        }
        let values = peaks.map { CGFloat(min(1, $0)) }
        cache.setObject(PeakBox(values), forKey: key)
        return values
    }
}

private final class PeakBox: NSObject {
    let values: [CGFloat]
    init(_ values: [CGFloat]) { self.values = values }
}

private extension URL {
    var fileSize: Int {
        (try? resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    }
}

struct PeakMeter: View {
    var meter: MeterState
    var live: Bool
    var playback = false
    var onClear: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(playback ? "OUT" : "IN") \(CoachFormat.dbfs(meter.left)) dBFS")
                Spacer()
                Text("PK \(CoachFormat.dbfs(meter.holdL))")
                Spacer()
                Text("RMS \(CoachFormat.dbfs(meter.rms))")
                Text(playback ? "LIVE" : (live ? "LIVE MIC" : "BUS"))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background((playback || live ? Color.coachMint : Color.white).opacity(playback || live ? 0.22 : 0.08), in: Capsule())
                    .foregroundStyle(playback ? Color.coachMint : (live ? Color.coachRose : .white.opacity(0.45)))
            }
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundStyle(.white.opacity(0.7))
            MeterScale(meter: meter)
            HStack {
                Text("-60")
                Spacer()
                Text("-12").foregroundStyle(Color.coachAmber)
                Text("-3").foregroundStyle(Color.coachRose)
                Text("0").foregroundStyle(Color.coachRose)
            }
            .font(.system(size: 8, weight: .medium, design: .monospaced))
            .foregroundStyle(.white.opacity(0.35))
            if meter.clipL || meter.clipR {
                Button("Reset CLIP", action: onClear)
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.coachRose, in: RoundedRectangle(cornerRadius: 6))
                    .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.12)))
    }

}

struct MeterScale: View {
    var meter: MeterState
    var compact = false

    var body: some View {
        VStack(spacing: compact ? 2 : 4) {
            meterRow("L", db: meter.left, hold: meter.holdL, clipped: meter.clipL)
            meterRow("R", db: meter.right, hold: meter.holdR, clipped: meter.clipR)
        }
    }

    private func meterRow(_ name: String, db: Double, hold: Double, clipped: Bool) -> some View {
        HStack(spacing: compact ? 3 : 6) {
            if !compact {
                Text(name)
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .frame(width: 12)
            }
            Canvas { context, size in
                let segments = compact ? 16 : 26
                let gap: CGFloat = compact ? 1 : 2
                let width = (size.width - gap * CGFloat(segments - 1)) / CGFloat(segments)
                let lit = Int((CoachFormat.percent(dbfs: db) / 100) * Double(segments))
                let holdIndex = min(segments - 1, max(0, Int((CoachFormat.percent(dbfs: hold) / 100) * Double(segments)) - 1))
                for index in 0..<segments {
                    let segDb = -60 + (Double(index + 1) / Double(segments)) * 60
                    let color: Color
                    if index == holdIndex && hold > -55 {
                        color = .white
                    } else if index < lit {
                        if segDb >= -3 { color = Color.coachRose }
                        else if segDb >= -12 { color = Color.coachAmber }
                        else { color = Color.coachMint }
                    } else {
                        color = .white.opacity(0.06)
                    }
                    let rect = CGRect(x: CGFloat(index) * (width + gap), y: 0, width: max(1, width), height: size.height)
                    context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(color))
                }
            }
            .frame(height: compact ? 7 : 12)
            if !compact {
                Text(CoachFormat.dbfs(db))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .frame(width: 36, alignment: .trailing)
                    .foregroundStyle(clipped ? Color.coachRose : .white)
            }
        }
    }
}

struct PanKnob: View {
    var pan: Double
    var color: Color
    var compact = false
    var onChange: (Double) -> Void
    @State private var origin: Double?

    var body: some View {
        VStack(spacing: compact ? 0 : 4) {
            if !compact {
                Button(CoachFormat.pan(pan)) { onChange(0) }
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(abs(pan) < 0.5 ? .white : Color.coachSky)
                    .buttonStyle(.plain)
            }
            ZStack {
                Circle().stroke(.white.opacity(0.16), lineWidth: compact ? 2 : 3)
                Circle()
                    .trim(from: 0.12, to: 0.88)
                    .stroke(color.opacity(0.9), style: StrokeStyle(lineWidth: compact ? 2 : 3, lineCap: .round))
                    .rotationEffect(.degrees(90))
                Capsule()
                    .fill(.white)
                    .frame(width: compact ? 2 : 3, height: compact ? 8 : 12)
                    .offset(y: compact ? -7 : -10)
                    .rotationEffect(.degrees(pan / 64 * 135))
            }
            .frame(width: compact ? 28 : 44, height: compact ? 28 : 44)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if origin == nil { origin = pan }
                        let next = (origin ?? pan) + Double(-value.translation.height) * 0.7
                        onChange(min(64, max(-64, next.rounded())))
                    }
                    .onEnded { _ in origin = nil }
            )
            .onTapGesture(count: 2) { onChange(0) }
        }
    }
}

struct StudioFader: View {
    var db: Double
    var color: Color
    var meter: MeterState = MeterState()
    var compact = false
    var horizontal = false
    var travelOverride: CGFloat? = nil
    var onChange: (Double) -> Void
    @State private var origin: Double?

    private var travel: CGFloat {
        if let travelOverride { return max(48, travelOverride) }
        return horizontal ? 108 : (compact ? 40 : 150)
    }
    private var capHeight: CGFloat { compact ? 12 : 20 }
    private var fraction: CGFloat { CGFloat((min(6, max(-60, db)) + 60) / 66) }
    private var meterReadout: String { CoachFormat.dbfs(max(meter.left, meter.right)) }

    var body: some View {
        if horizontal {
            sideways
        } else {
            upright
        }
    }

    private var upright: some View {
        VStack(spacing: compact ? 0 : 6) {
            if !compact {
                Button(CoachFormat.db(db)) { onChange(0) }
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(db == 0 ? Color.coachMint : (db > 0 ? Color.coachAmber : .white))
                    .buttonStyle(.plain)
            }
            HStack(alignment: .center, spacing: compact ? 0 : 6) {
                if !compact {
                    VStack(alignment: .trailing, spacing: 0) {
                        ForEach(["+5", "0", "−5", "−10", "−20", "−∞"], id: \.self) { mark in
                            Text(mark)
                                .font(.system(size: 8, weight: .medium, design: .rounded))
                                .foregroundStyle(mark == "0" ? Color.coachMint : .white.opacity(0.45))
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .frame(width: 22, height: travel)
                }
                ZStack {
                    HStack(spacing: 2) {
                        meterColumn(meter.left)
                        meterColumn(meter.right)
                    }
                    .padding(.horizontal, compact ? 3 : 6)
                    .frame(width: compact ? 28 : 36, height: travel)
                    .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 3))
                    sslCap
                        .offset(y: (0.5 - fraction) * (travel - capHeight))
                    Text(meterReadout)
                        .font(.system(size: compact ? 7 : 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.85), radius: 1, y: 0)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, compact ? 1 : 4)
                }
                .frame(width: compact ? 32 : 46, height: travel)
                .contentShape(Rectangle())
                .gesture(drag)
            }
        }
    }

    private var sideways: some View {
        ZStack {
            VStack(spacing: 2) {
                meterRow(meter.left)
                meterRow(meter.right)
            }
            .padding(.vertical, 4)
            .frame(width: travel, height: 28)
            .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 3))
            sslCapSideways
                .offset(x: (fraction - 0.5) * (travel - 12))
            Text(meterReadout)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.8), radius: 1, y: 0)
        }
        .frame(width: travel, height: 32)
        .contentShape(Rectangle())
        .gesture(sidewaysDrag)
    }

    private func meterRow(_ level: Double) -> some View {
        GeometryReader { geo in
            let segments = 14
            let gap: CGFloat = 1
            let width = max(1, (geo.size.width - gap * CGFloat(segments - 1)) / CGFloat(segments))
            let lit = Int((CoachFormat.percent(dbfs: level) / 100) * Double(segments))
            HStack(spacing: gap) {
                ForEach(0..<segments, id: \.self) { index in
                    let segDb = -60 + (Double(index + 1) / Double(segments)) * 60
                    let color: Color = index < lit
                        ? (segDb >= -3 ? .coachRose : segDb >= -12 ? .coachAmber : .coachMint)
                        : .white.opacity(0.08)
                    RoundedRectangle(cornerRadius: 0.5)
                        .fill(color)
                        .frame(width: width)
                }
            }
        }
    }

    private var sslCapSideways: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color(white: 0.97), Color(white: 0.72), Color(white: 0.9)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: 12, height: 24)
            .overlay(Rectangle().fill(Color.black.opacity(0.8)).frame(width: 1.5))
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.black.opacity(0.45), lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
    }

    private var sidewaysDrag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if origin == nil { origin = db }
                let next = (origin ?? db) + Double(value.translation.width) * (66 / Double(travel))
                let clamped = min(6, max(-60, next))
                onChange(abs(clamped) < 0.25 ? 0 : (clamped * 10).rounded() / 10)
            }
            .onEnded { _ in origin = nil }
    }

    private func meterColumn(_ level: Double) -> some View {
        GeometryReader { geo in
            let segments = compact ? 10 : 18
            let gap: CGFloat = 1
            let height = max(1, (geo.size.height - gap * CGFloat(segments - 1)) / CGFloat(segments))
            let lit = Int((CoachFormat.percent(dbfs: level) / 100) * Double(segments))
            VStack(spacing: gap) {
                ForEach((0..<segments).reversed(), id: \.self) { index in
                    let segDb = -60 + (Double(index + 1) / Double(segments)) * 60
                    let color: Color = index < lit
                        ? (segDb >= -3 ? .coachRose : segDb >= -12 ? .coachAmber : .coachMint)
                        : .white.opacity(0.08)
                    RoundedRectangle(cornerRadius: 0.5)
                        .fill(color)
                        .frame(height: height)
                }
            }
        }
    }

    private var sslCap: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color(white: 0.97), Color(white: 0.72), Color(white: 0.9)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: compact ? 26 : 34, height: capHeight)
            .overlay(Rectangle().fill(Color.black.opacity(0.8)).frame(height: compact ? 1.5 : 2))
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.black.opacity(0.45), lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if origin == nil { origin = db }
                let next = (origin ?? db) + Double(-value.translation.height) * (66 / Double(travel))
                let clamped = min(6, max(-60, next))
                onChange(abs(clamped) < 0.25 ? 0 : (clamped * 10).rounded() / 10)
            }
            .onEnded { _ in origin = nil }
    }
}

struct StrengthKnob: View {
    var value: Double
    var onChange: (Double) -> Void
    @State private var origin: Double?

    var body: some View {
        VStack(spacing: 4) {
            Text("STRENGTH")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))
            ZStack {
                Circle().stroke(.white.opacity(0.16), lineWidth: 3)
                Circle()
                    .trim(from: 0.15, to: 0.15 + 0.7 * value / 100)
                    .stroke(Color.coachRose, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(120))
                Capsule()
                    .fill(.white)
                    .frame(width: 3, height: 12)
                    .offset(y: -12)
                    .rotationEffect(.degrees(-135 + 270 * value / 100))
                Text("\(Int(value))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
            }
            .frame(width: 52, height: 52)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if origin == nil { origin = value }
                        let next = (origin ?? value) + Double(-drag.translation.height) * 0.45
                        onChange(min(100, max(0, next.rounded())))
                    }
                    .onEnded { _ in origin = nil }
            )
        }
    }
}

struct SSLSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double? = nil
    var tint: Color = .white
    @State private var origin: Double?

    var body: some View {
        GeometryReader { geo in
            let span = max(geo.size.width - 28, 1)
            let fraction = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.black)
                    .frame(height: 6)
                    .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                Capsule()
                    .fill(tint.opacity(0.85))
                    .frame(width: max(4, span * fraction), height: 2)
                    .padding(.leading, 4)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(
                        LinearGradient(colors: [Color(white: 0.97), Color(white: 0.75)], startPoint: .top, endPoint: .bottom)
                    )
                    .frame(width: 22, height: 16)
                    .overlay(Rectangle().fill(Color.black.opacity(0.7)).frame(width: 2, height: 10))
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.black.opacity(0.4), lineWidth: 1))
                    .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
                    .offset(x: span * min(1, max(0, fraction)))
            }
            .frame(height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if origin == nil { origin = value }
                        let delta = Double(drag.translation.width / span) * (range.upperBound - range.lowerBound)
                        var next = min(range.upperBound, max(range.lowerBound, (origin ?? value) + delta))
                        if let step, step > 0 { next = (next / step).rounded() * step }
                        value = next
                    }
                    .onEnded { _ in origin = nil }
            )
        }
        .frame(height: 22)
    }
}

struct StepLights: View {
    var step: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<16, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1)
                    .fill(fill(index))
                    .frame(height: 8)
            }
        }
        .padding(8)
        .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 8))
    }

    private func fill(_ index: Int) -> Color {
        if step == index { return index % 4 == 0 ? .coachAmber : .coachSky }
        return index % 4 == 0 ? .white.opacity(0.22) : .white.opacity(0.06)
    }
}

struct ActivityView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct FieldBox: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 14, weight: .semibold))
            .padding(10)
            .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.12)))
    }
}

extension View {
    func fieldBox() -> some View { modifier(FieldBox()) }
}
