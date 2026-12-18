import AVFoundation
import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Pointer sample for faders / knobs — same fields call sites already read from DragGesture.Value.
struct ControlDragValue {
    var location: CGPoint
    var translation: CGSize
    var startLocation: CGPoint
}

/// Claims a drag immediately and tells the studio to freeze scrolling until the pointer lifts.
/// On macOS, AppKit owns the mouse path so NSScrollView cannot steal mixer / fader drags.
struct ControlGrab: ViewModifier {
    @Environment(CoachStore.self) private var store
    @GestureState private var grabbing = false
    var onChanged: (ControlDragValue) -> Void
    var onEnded: () -> Void
    var onDoubleTap: (() -> Void)?

    func body(content: Content) -> some View {
        #if os(macOS)
        content
            .overlay {
                MacControlDragView(
                    onBegan: { store.grabControl() },
                    onChanged: onChanged,
                    onEnded: {
                        onEnded()
                        store.releaseControl()
                    },
                    onDoubleTap: onDoubleTap
                )
            }
        #else
        content
            .highPriorityGesture(
                // Distance > 0 so a plain click can still reach Buttons / HardwareClick.
                DragGesture(minimumDistance: 3)
                    .updating($grabbing) { _, state, _ in state = true }
                    .onChanged { value in
                        store.grabControl()
                        onChanged(
                            ControlDragValue(
                                location: value.location,
                                translation: value.translation,
                                startLocation: value.startLocation
                            )
                        )
                    }
                    .onEnded { _ in
                        store.releaseControl()
                        onEnded()
                    }
            )
            .onChange(of: grabbing) { _, held in
                if held == false { store.releaseControl() }
            }
            .simultaneousGesture(
                TapGesture(count: 2).onEnded { onDoubleTap?() }
            )
        #endif
    }
}

#if os(macOS)
/// Transparent AppKit hit target — receives mouseDown/Dragged before enclosing SwiftUI ScrollViews.
private struct MacControlDragView: NSViewRepresentable {
    var onBegan: () -> Void
    var onChanged: (ControlDragValue) -> Void
    var onEnded: () -> Void
    var onDoubleTap: (() -> Void)?

    func makeNSView(context: Context) -> MacControlDragNSView {
        let view = MacControlDragNSView()
        view.onBegan = onBegan
        view.onChanged = onChanged
        view.onEnded = onEnded
        view.onDoubleTap = onDoubleTap
        return view
    }

    func updateNSView(_ nsView: MacControlDragNSView, context: Context) {
        nsView.onBegan = onBegan
        nsView.onChanged = onChanged
        nsView.onEnded = onEnded
        nsView.onDoubleTap = onDoubleTap
    }
}

private final class MacControlDragNSView: NSView {
    var onBegan: (() -> Void)?
    var onChanged: ((ControlDragValue) -> Void)?
    var onEnded: (() -> Void)?
    var onDoubleTap: (() -> Void)?

    private var startAppKit: CGPoint?
    private var active = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true } // Match SwiftUI: y grows downward
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        startAppKit = local
        active = true
        window?.makeFirstResponder(self)
        onBegan?()
        // Absolute-position faders jump on click; translation-based knobs see zero delta.
        onChanged?(
            ControlDragValue(location: local, translation: .zero, startLocation: local)
        )
    }

    override func mouseDragged(with event: NSEvent) {
        guard active, let start = startAppKit else { return }
        let local = convert(event.locationInWindow, from: nil)
        let translation = CGSize(width: local.x - start.x, height: local.y - start.y)
        onChanged?(
            ControlDragValue(location: local, translation: translation, startLocation: start)
        )
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            startAppKit = nil
            active = false
        }
        guard active else { return }
        if event.clickCount >= 2 {
            onDoubleTap?()
        }
        onEnded?()
    }
}

/// Full-bleed AppKit scrubber for arrangement rulers — ScrollView never eats the drag.
struct MacPlayheadScrubView: NSViewRepresentable {
    var onScrub: (CGPoint) -> Void
    var onEnded: () -> Void = {}

    func makeNSView(context: Context) -> MacPlayheadScrubNSView {
        let view = MacPlayheadScrubNSView()
        view.onScrub = onScrub
        view.onEnded = onEnded
        return view
    }

    func updateNSView(_ nsView: MacPlayheadScrubNSView, context: Context) {
        nsView.onScrub = onScrub
        nsView.onEnded = onEnded
    }
}

final class MacPlayheadScrubNSView: NSView {
    var onScrub: ((CGPoint) -> Void)?
    var onEnded: (() -> Void)?
    private var active = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        active = true
        window?.makeFirstResponder(self)
        let local = convert(event.locationInWindow, from: nil)
        onScrub?(local)
    }

    override func mouseDragged(with event: NSEvent) {
        guard active else { return }
        onScrub?(convert(event.locationInWindow, from: nil))
    }

    override func mouseUp(with event: NSEvent) {
        guard active else { return }
        active = false
        onScrub?(convert(event.locationInWindow, from: nil))
        onEnded?()
    }
}

/// Empty-lane AppKit click target — selects tracks when SwiftUI onTapGesture dies inside ScrollView.
struct MacLaneHitView: NSViewRepresentable {
    var onClick: () -> Void
    var onDoubleClick: (() -> Void)? = nil

    func makeNSView(context: Context) -> MacLaneHitNSView {
        let view = MacLaneHitNSView()
        view.onClick = onClick
        view.onDoubleClick = onDoubleClick
        return view
    }

    func updateNSView(_ nsView: MacLaneHitNSView, context: Context) {
        nsView.onClick = onClick
        nsView.onDoubleClick = onDoubleClick
    }
}

final class MacLaneHitNSView: NSView {
    var onClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount >= 2 {
            onDoubleClick?()
        } else {
            onClick?()
        }
    }
}
#endif

extension View {
    func controlGrab(
        onChanged: @escaping (ControlDragValue) -> Void,
        onEnded: @escaping () -> Void = {},
        onDoubleTap: (() -> Void)? = nil
    ) -> some View {
        modifier(ControlGrab(onChanged: onChanged, onEnded: onEnded, onDoubleTap: onDoubleTap))
    }

    /// macOS arrangement ruler scrub — no-op overlay on iOS (SwiftUI gesture stays).
    @ViewBuilder
    func macPlayheadScrub(onScrub: @escaping (CGPoint) -> Void, onEnded: @escaping () -> Void = {}) -> some View {
        #if os(macOS)
        self.overlay {
            MacPlayheadScrubView(onScrub: onScrub, onEnded: onEnded)
        }
        #else
        self
        #endif
    }

    /// macOS empty-lane track pick — drawn under content so clips / buttons keep priority.
    @ViewBuilder
    func macLaneHit(onClick: @escaping () -> Void, onDoubleClick: (() -> Void)? = nil) -> some View {
        #if os(macOS)
        ZStack {
            MacLaneHitView(onClick: onClick, onDoubleClick: onDoubleClick)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            self
        }
        #else
        self
        #endif
    }
}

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

    static func load(url: URL, buckets: Int = 480) -> [CGFloat] {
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
    var meter: MeterState = MeterState()
    var live: Bool
    var playback = false
    var followsTransport = false
    var onClear: () -> Void
    @Environment(CoachStore.self) private var store

    var body: some View {
        let running = followsTransport && (playback || live)
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !running)) { _ in
            peakCard(followsTransport ? store.meter : meter)
        }
    }

    private func peakCard(_ meter: MeterState) -> some View {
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

struct LivePlayheadLine: View {
    var barWidth: CGFloat
    var color: Color = Color(red: 0, green: 191/255, blue: 222/255)
    var lineWidth: CGFloat = 2
    var height: CGFloat? = nil
    var scrub: Double? = nil
    var limit: CGFloat? = nil
    @Environment(CoachStore.self) private var store

    var body: some View {
        // Pause the 30 Hz clock while a control is dragged so the studio page does not stutter.
        let paused = store.controlHeld
            || (store.playingBeatId == nil && store.isRecording == false && scrub == nil)
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: paused)) { _ in
            let head = scrub ?? store.playhead
            let raw = CGFloat(max(0, head - 1)) * barWidth
            let x = limit.map { min(max(0, $0 - lineWidth), max(0, raw)) } ?? max(0, raw)
            Rectangle()
                .fill(color)
                .frame(width: lineWidth, height: height)
                .frame(maxHeight: height == nil ? .infinity : nil, alignment: .top)
                .offset(x: x)
        }
        // Entire clock must pass clicks — otherwise tracks/timeline never receive hits.
        .allowsHitTesting(false)
    }
}

private final class PeakLatch {
    var holdL = -60.0
    var holdR = -60.0
    var stampL = 0.0
    var stampR = 0.0
    var clipL = false
    var clipR = false

    func paint(left rawLeft: Double, right rawRight: Double, rms: Double) -> MeterState {
        let left = min(0, max(-60, rawLeft))
        let right = min(0, max(-60, rawRight))
        let now = Date().timeIntervalSince1970
        if left >= holdL || now - stampL > 1.4 {
            holdL = left
            stampL = now
        }
        if right >= holdR || now - stampR > 1.4 {
            holdR = right
            stampR = now
        }
        if left >= -0.2 { clipL = true }
        if right >= -0.2 { clipR = true }
        return MeterState(left: left, right: right, rms: min(0, max(-60, rms)), holdL: holdL, holdR: holdR, clipL: clipL, clipR: clipR, hz: 0)
    }
}

struct SessionPeakBar: View {
    var full = false
    /// Sits inside a menu row. Fixed size, no full-width bar.
    var inline = false
    var onClear: () -> Void
    @Environment(CoachStore.self) private var store
    @State private var latch = PeakLatch()
    @State private var clipped = false

    var body: some View {
        // Meter paint ticks alone. CLIP / chrome buttons stay outside TimelineView
        // so 20 Hz rebuilds never recreate HardwareClick hit targets.
        let meterWidth: CGFloat = inline ? 88 : (full ? 200 : 140)
        let rowHeight: CGFloat = inline ? 30 : (full ? 40 : 36)
        return HStack(spacing: inline ? 6 : 8) {
            TimelineView(.periodic(from: .now, by: 1.0 / 20.0)) { _ in
                let sample = sampled()
                meterPaint(sample.meter, playback: sample.playback, mic: sample.mic, width: meterWidth)
                    .onChange(of: sample.meter.clipL || sample.meter.clipR) { _, next in
                        clipped = next
                    }
            }
            .allowsHitTesting(false)
            if clipped {
                HardwareClick {
                    latch.clipL = false
                    latch.clipR = false
                    clipped = false
                    onClear()
                } label: {
                    Text("CLIP")
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.coachRose, in: Capsule())
                }
            }
        }
        .padding(.horizontal, inline ? 8 : 10)
        .padding(.vertical, inline ? 3 : 4)
        .frame(width: inline ? 240 : (full ? 312 : 260), height: rowHeight, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: inline || full ? 8 : 0, style: .continuous)
                .fill(Color(red: 13/255, green: 17/255, blue: 26/255))
        }
        .overlay(alignment: .bottom) {
            if inline == false && full == false {
                Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
            }
        }
        .allowsHitTesting(clipped) // Only the CLIP chip receives hits; meter is paint-only.
    }

    private func meterPaint(_ meter: MeterState, playback: Bool, mic: Bool, width: CGFloat) -> some View {
        HStack(spacing: inline ? 6 : 8) {
            Text(playback ? "OUT" : (mic ? "MIC" : "PK"))
                .font(.system(size: inline ? 8 : 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(playback || mic ? Color.coachMint : .white.opacity(0.55))
                .frame(width: inline ? 22 : 28, alignment: .leading)
            MeterScale(meter: meter, compact: false)
                .frame(width: width, height: full ? 28 : 22)
            Text(CoachFormat.dbfs(max(meter.left, meter.right)))
                .font(.system(size: inline ? 9 : 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: inline ? 44 : 52, alignment: .trailing)
        }
    }

    /// Reads the engine on the meter clock. Pads, piano, and arrangement share the master bus tap.
    private func sampled() -> (meter: MeterState, playback: Bool, mic: Bool) {
        let mic = store.monitorOn || store.isRecording
        let output = store.audio.outputLevels()
        if output.playing {
            return (latch.paint(left: output.left, right: output.right, rms: output.rms), true, mic)
        }
        // Live pad hits paint before the bus tap settles (ObservationIgnored peaks).
        let levels = (0..<min(8, store.padHitPeak.count)).map { store.padHitLevel(slot: $0) }
        if let level = levels.max(), level > 0.04 {
            let linear = max(0.0001, min(1, level))
            let db = max(-60, min(0, 20 * log10(linear)))
            return (latch.paint(left: db, right: db, rms: db - 6), true, mic)
        }
        if mic {
            let sample = store.audio.snapshot()
            let quiet = sample.peak < -55
            return (latch.paint(left: quiet ? -60 : sample.peak, right: quiet ? -60 : sample.peak, rms: quiet ? -60 : sample.rms), false, quiet == false)
        }
        return (latch.paint(left: -60, right: -60, rms: -60), false, false)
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
            .controlGrab { value in
                if origin == nil { origin = pan }
                let next = (origin ?? pan) + Double(-value.translation.height) * 0.7
                onChange(min(64, max(-64, next.rounded())))
            } onEnded: {
                origin = nil
            } onDoubleTap: {
                onChange(0)
            }
        }
    }
}

struct StudioFader: View {
    var db: Double
    var color: Color
    var meter: MeterState = MeterState()
    var meterTrackID: String? = nil
    var compact = false
    var horizontal = false
    var travelOverride: CGFloat? = nil
    var onChange: (Double) -> Void
    @Environment(CoachStore.self) private var store
    @State private var origin: Double?

    private var travel: CGFloat {
        if let travelOverride { return max(48, travelOverride) }
        return horizontal ? 108 : (compact ? 40 : 150)
    }
    private var capHeight: CGFloat { compact ? 12 : 20 }
    private var fraction: CGFloat { CGFloat((min(6, max(-60, db)) + 60) / 66) }

    private var meterRunning: Bool {
        meterTrackID != nil && (store.playingBeatId != nil || store.monitorOn || store.isRecording)
    }

    private func sampledMeter() -> MeterState {
        if let meterTrackID, let live = store.stripMeters[meterTrackID] { return live }
        return meter
    }

    private func polled<V: View>(@ViewBuilder _ content: @escaping (MeterState) -> V) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !meterRunning)) { _ in
            content(sampledMeter())
        }
    }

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
                    polled { level in
                        HStack(spacing: 2) {
                            meterColumn(level.left)
                            meterColumn(level.right)
                        }
                        .padding(.horizontal, compact ? 3 : 6)
                        .frame(width: compact ? 28 : 36, height: travel)
                        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 3))
                        .overlay(alignment: .bottom) {
                            Text(CoachFormat.dbfs(max(level.left, level.right)))
                                .font(.system(size: compact ? 7 : 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                                .shadow(color: .black.opacity(0.85), radius: 1, y: 0)
                                .padding(.bottom, compact ? 1 : 4)
                        }
                    }
                    sslCap
                        .offset(y: (0.5 - fraction) * (travel - capHeight))
                }
                .frame(width: compact ? 32 : 46, height: travel)
                .contentShape(Rectangle())
                .controlGrab { value in
                    if origin == nil { origin = db }
                    let next = (origin ?? db) + Double(-value.translation.height) * (66 / Double(travel))
                    let clamped = min(6, max(-60, next))
                    onChange(abs(clamped) < 0.25 ? 0 : (clamped * 10).rounded() / 10)
                } onEnded: {
                    origin = nil
                }
            }
        }
    }

    private var sideways: some View {
        ZStack {
            polled { level in
                VStack(spacing: 2) {
                    meterRow(level.left)
                    meterRow(level.right)
                }
                .padding(.vertical, 4)
                .frame(width: travel, height: 28)
                .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 3))
                .overlay {
                    Text(CoachFormat.dbfs(max(level.left, level.right)))
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.8), radius: 1, y: 0)
                }
            }
            sslCapSideways
                .offset(x: (fraction - 0.5) * (travel - 12))
        }
        .frame(width: travel, height: 32)
        .contentShape(Rectangle())
        .controlGrab { value in
            if origin == nil { origin = db }
            let next = (origin ?? db) + Double(value.translation.width) * (66 / Double(travel))
            let clamped = min(6, max(-60, next))
            onChange(abs(clamped) < 0.25 ? 0 : (clamped * 10).rounded() / 10)
        } onEnded: {
            origin = nil
        }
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
            .controlGrab { drag in
                if origin == nil { origin = value }
                let next = (origin ?? value) + Double(-drag.translation.height) * 0.45
                onChange(min(100, max(0, next.rounded())))
            } onEnded: {
                origin = nil
            }
        }
    }
}

/// Compact meter/fader control. Gestures use plain hit targets so macOS clicks stay live.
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
            .controlGrab { drag in
                if origin == nil { origin = value }
                let delta = Double(drag.translation.width / span) * (range.upperBound - range.lowerBound)
                var next = min(range.upperBound, max(range.lowerBound, (origin ?? value) + delta))
                if let step, step > 0 { next = (next / step).rounded() * step }
                value = next
            } onEnded: {
                origin = nil
            }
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

#if os(iOS)
struct ActivityView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#elseif os(macOS)
struct ActivityView: View {
    let url: URL

    var body: some View {
        VStack(spacing: 16) {
            Text(url.lastPathComponent)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            ShareLink(item: url) {
                Label("Share / Export", systemImage: "square.and.arrow.up")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.coachAmber, in: Capsule())
            }
            .buttonStyle(.plain)
            Button("Reveal in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
        .background(Color.coachBG)
    }
}
#endif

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


enum TrackActionRole {
    case automation
    case mute
    case solo
    case record
}

/// A / M / S / R keycap. Inactive is brushed charcoal. Record lights red.
struct TrackActionButton: View {
    var title: String
    var active: Bool
    var role: TrackActionRole
    var action: () -> Void

    var body: some View {
        HardwareClick(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(glyph)
                .frame(width: 26, height: 26)
                .background { face }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay { bevel }
                .overlay { HardwareGrain().clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous)) }
                .shadow(color: glow, radius: active && role == .record ? 5 : 0)
        }
    }

    private var glyph: Color {
        switch role {
        case .record where active:
            return Color(hex: "FFFFFF")
        case .mute where active:
            return Color(hex: "1A1204")
        case .solo where active, .automation where active:
            return Color(hex: "FFFFFF")
        default:
            return Color(hex: "E8EAED")
        }
    }

    private var glow: Color {
        if active == false { return .clear }
        if role == .record { return Color(hex: "FF2A44").opacity(0.85) }
        if role == .automation { return Color(hex: "1D4ED8").opacity(0.85) }
        return .clear
    }

    @ViewBuilder private var face: some View {
        if active {
            switch role {
            case .record:
                LinearGradient(
                    colors: [Color(hex: "FF5267"), Color(hex: "FF2A44"), Color(hex: "C81229")],
                    startPoint: .top,
                    endPoint: .bottom
                )
            case .mute:
                LinearGradient(
                    colors: [Color(hex: "FFC038"), Color(hex: "F5A623"), Color(hex: "C48412")],
                    startPoint: .top,
                    endPoint: .bottom
                )
            case .solo:
                LinearGradient(
                    colors: [Color(hex: "5ED0FF"), Color(hex: "1DB2FF"), Color(hex: "0E7BB8")],
                    startPoint: .top,
                    endPoint: .bottom
                )
            case .automation:
                LinearGradient(
                    colors: [Color(hex: "5ED0FF"), Color(hex: "1D4ED8"), Color(hex: "1E3A8A")],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        } else {
            LinearGradient(
                colors: [Color(hex: "2A2E36"), Color(hex: "1E2127"), Color(hex: "242830")],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var bevel: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(
                LinearGradient(
                    colors: active && role == .record
                        ? [Color.white.opacity(0.55), Color(hex: "8E1020")]
                        : [Color(hex: "525866"), Color(hex: "0E1013")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
    }
}

struct AutoModeButton: View {
    var active: Bool

    var body: some View {
        Text("AUTO")
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(Color(hex: "D5D9E0"))
            .frame(maxWidth: .infinity)
            .frame(height: 16)
            .background(
                LinearGradient(
                    colors: [Color(hex: "272B33"), Color(hex: "1E2228")],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color(hex: "3A3F48"), Color(hex: "121519")],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color.white.opacity(active ? 0.28 : 0.12))
                    .frame(height: 1)
                    .padding(.horizontal, 4)
            }
    }
}

struct TrackColorPill: View {
    var color: Color
    var width: CGFloat = 6
    var height: CGFloat = 50

    var body: some View {
        Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: [color.opacity(0.78), color, color.opacity(0.7)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: width, height: height)
            .overlay(
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.38), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .padding(.vertical, 3)
                    .padding(.trailing, width * 0.45)
            )
            .shadow(color: color.opacity(0.4), radius: 2, y: 0)
    }
}

struct MetallicArcKnob: View {
    var pan: Double
    var color: Color
    var onChange: (Double) -> Void
    @State private var origin: Double?

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(hex: "F4F6F8"), Color(hex: "C5CAD1"), Color(hex: "8E949E")],
                        center: .init(x: 0.35, y: 0.28),
                        startRadius: 1,
                        endRadius: 18
                    )
                )
            Circle()
                .stroke(Color.black.opacity(0.45), lineWidth: 1)
            Circle()
                .trim(from: 0.12, to: 0.88)
                .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(90))
                .padding(1)
            Capsule()
                .fill(Color.white)
                .frame(width: 2, height: 8)
                .offset(y: -8)
                .rotationEffect(.degrees(pan / 64 * 135))
        }
        .frame(width: 32, height: 32)
        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
        .contentShape(Circle())
        .controlGrab { value in
            if origin == nil { origin = pan }
            let next = (origin ?? pan) + Double(value.translation.width - value.translation.height) * 0.7
            onChange(min(64, max(-64, next.rounded())))
        } onEnded: {
            origin = nil
        } onDoubleTap: {
            onChange(0)
        }
    }
}

struct ArrangementFaderBay: View {
    var db: Double
    var meterTrackID: String
    var onChange: (Double) -> Void
    @Environment(CoachStore.self) private var store
    @State private var span: CGFloat = 160

    private var fraction: CGFloat { CGFloat((min(6, max(-60, db)) + 60) / 66) }
    private var meterRunning: Bool {
        store.playingBeatId != nil || store.monitorOn || store.isRecording
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !meterRunning)) { _ in
            bay(meter())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .controlGrab { value in
            let travel = max(span - 8, 1)
            let x = min(travel, max(0, value.location.x - 4))
            let next = -60 + Double(x / travel) * 66
            let clamped = min(6, max(-60, next))
            onChange(abs(clamped) < 0.25 ? 0 : (clamped * 10).rounded() / 10)
        } onDoubleTap: {
            onChange(0)
        }
    }

    private func meter() -> MeterState {
        store.stripMeters[meterTrackID] ?? MeterState()
    }

    private func bay(_ level: MeterState) -> some View {
        GeometryReader { geo in
            let width = geo.size.width
            let thumbW: CGFloat = 8
            ZStack(alignment: .leading) {
                VStack(spacing: 1) {
                    bar(level.left)
                    bar(level.right)
                }
                .padding(.vertical, 2)
                .padding(.horizontal, 1)
                .frame(width: width, height: geo.size.height)
                .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                thumb
                    .offset(x: fraction * max(0, width - thumbW))
            }
            .onAppear { span = width }
            .onChange(of: width) { _, next in span = next }
        }
    }

    private func bar(_ level: Double) -> some View {
        Canvas { context, size in
            let count = max(12, Int(size.width / 5))
            let gap: CGFloat = 1
            let width = max(1, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            let lit = Int((CoachFormat.percent(dbfs: level) / 100) * Double(count))
            for index in 0..<count {
                let segDb = -60 + (Double(index + 1) / Double(count)) * 60
                let color: Color
                if index < lit {
                    color = segDb >= -3 ? Color(hex: "FF2A44") : segDb >= -12 ? Color(hex: "F5A623") : Color(hex: "3DDC97")
                } else {
                    color = Color.white.opacity(0.08)
                }
                let rect = CGRect(x: CGFloat(index) * (width + gap), y: 0, width: width, height: size.height)
                context.fill(Path(roundedRect: rect, cornerRadius: 0.5), with: .color(color))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var thumb: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color(hex: "EEF1F5"), Color(hex: "D8DCE2"), Color(hex: "9BA1AA")],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: 8, height: 14)
            .overlay(Rectangle().fill(Color.black.opacity(0.55)).frame(width: 1.5, height: 10))
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.black.opacity(0.4), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.45), radius: 1, y: 1)
    }
}

struct ArrangementTrackCardView: View {
    var track: DawTrack
    var selected: Bool
    var isRenaming: Bool
    @Binding var renameDraft: String
    var nameFocused: FocusState<Bool>.Binding
    var onCommitName: () -> Void
    var onStartRename: () -> Void
    /// Opens the Delete / Mute popup anchored on this track.
    var onOpenTrackMenu: (() -> Void)? = nil
    @Environment(CoachStore.self) private var store

    var body: some View {
        HStack(spacing: 6) {
            HardwareClick {
                store.pickTrack(track.id)
                onOpenTrackMenu?()
            } label: {
                TrackColorPill(color: track.color, height: 48)
            }
            VStack(spacing: 2) {
                HStack(spacing: 3) {
                    nameField
                    actionRow
                        .coachButtonLayer(3_000)
                    if track.id == "trk-rmpad" {
                        Button { store.openPadGroupMixer() } label: {
                            TrackColorPill(color: Color(hex: "FFB81C"), width: 6, height: 26)
                        }
                        .buttonStyle(.plain)
                        .help("Opens the RMPad pad mixer. Those pads feed this track.")
                        .coachButtonLayer(3_000)
                    }
                    HStack(spacing: 2) {
                        MetallicArcKnob(pan: track.pan, color: track.color) { value in
                            if store.selectedTrackId != track.id { store.pickTrack(track.id) }
                            store.updateTrack(track.id) { $0.pan = value }
                        }
                        Text(CoachFormat.pan(track.pan))
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.coachSky)
                            .frame(width: 28, alignment: .leading)
                    }
                    .coachFaderLayer()
                }
                HStack(spacing: 4) {
                    ArrangementFaderBay(db: track.faderDb, meterTrackID: track.id) { value in
                        if store.selectedTrackId != track.id { store.pickTrack(track.id) }
                        store.updateTrack(track.id) { $0.faderDb = value }
                    }
                    .frame(height: 18)
                    .coachFaderLayer()
                    Text(CoachFormat.db(track.faderDb))
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(track.faderDb == 0 ? Color.coachMint : .white)
                        .frame(width: 36, alignment: .trailing)
                    autoMenu
                        .frame(width: 44, height: 16)
                        .coachButtonLayer(3_000)
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay { cardBorder }
    }

    private var actionRow: some View {
        HStack(spacing: 3) {
            TrackActionButton(title: "A", active: track.showAutomation, role: .automation) {
                store.pickTrack(track.id)
                store.toggleTrackAutomation(track.id)
            }
            TrackActionButton(title: "M", active: track.mute, role: .mute) {
                store.pickTrack(track.id)
                store.updateTrack(track.id) { $0.mute.toggle() }
            }
            TrackActionButton(title: "S", active: track.solo, role: .solo) {
                store.pickTrack(track.id)
                store.updateTrack(track.id) { $0.solo.toggle() }
            }
            if track.id != "trk-master" {
                TrackActionButton(title: "R", active: track.arm, role: .record) {
                    store.pickTrack(track.id)
                    store.arm(track.id)
                }
            }
        }
        .fixedSize()
    }

    private var autoMenu: some View {
        Menu {
            Button(track.showAutomation ? "Turn Automation Off" : "Turn Automation On") {
                store.pickTrack(track.id)
                store.toggleTrackAutomation(track.id)
            }
            Button("Volume") { store.armTrackAutomation(track.id, kind: .volume) }
            Button("Speed") { store.armTrackAutomation(track.id, kind: .speed) }
            ForEach(AutomationEffect.allCases) { effect in
                Button(effect.rawValue) { store.armTrackAutomation(track.id, kind: .effect, effect: effect) }
            }
        } label: {
            AutoModeButton(active: track.showAutomation)
        }
        .menuStyle(.borderlessButton)
        .buttonStyle(.plain)
    }

    @ViewBuilder private var nameField: some View {
        if isRenaming {
            TextField("Name", text: $renameDraft)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color(hex: "E8EAED"))
                .textFieldStyle(.plain)
                .submitLabel(.done)
                .focused(nameFocused)
                .onSubmit(onCommitName)
        } else {
            Text(track.name)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color(hex: "E8EAED"))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(count: 2, perform: onStartRename)
                .onTapGesture {
                    store.pickTrack(track.id)
                    onOpenTrackMenu?()
                }
        }
    }

    private var cardFill: LinearGradient {
        LinearGradient(
            colors: [Color(hex: "1A1D24"), Color(hex: "14161B")],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(selected ? track.color : Color(hex: "3A3F48"), lineWidth: selected ? 1.5 : 1)
    }
}

private struct HardwareGrain: View {
    var body: some View {
        Canvas { context, size in
            var y: CGFloat = 0
            while y < size.height {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                let bright = y.truncatingRemainder(dividingBy: 4) < 1
                context.stroke(path, with: .color(.white.opacity(bright ? 0.06 : 0.02)), lineWidth: 0.5)
                y += 2
            }
        }
        .allowsHitTesting(false)
    }
}
