import AVFoundation
import AVKit
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

/// Video Edit / Film mode — preview locked to the arrangement playhead, with in/out + markers.
struct FilmEditPage: View {
    @Environment(CoachStore.self) private var store
    @State private var showPageMenu = false
    @State private var player: AVPlayer = AVPlayer()
    @State private var duration: Double = 0
    @State private var exporting = false
    @State private var importPresented = false
    @State private var lastSeekBar: Double = -1

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0.05, green: 0.06, blue: 0.08).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                preview
                timelineStrip
                toolRow
            }
            if showPageMenu {
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.001)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { showPageMenu = false }
                    RMPadMenuPanel { showPageMenu = false }
                        .padding(.top, 52)
                        .padding(.leading, 12)
                }
            }
        }
        .onAppear {
            store.warmStudioAudio()
            if let url = store.filmClipURL {
                load(url)
            }
        }
        .onChange(of: store.playhead) { _, bar in
            syncPlayer(to: bar)
        }
        .onChange(of: store.playingBeatId) { _, id in
            if id == nil {
                player.pause()
            } else if store.filmClipURL != nil {
                player.play()
            }
        }
        .fileImporter(
            isPresented: $importPresented,
            allowedContentTypes: [.movie, .mpeg4Movie, .quickTimeMovie, .audiovisualContent],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            importVideo(url)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            RMPadMenuButton(open: $showPageMenu)
            HardwareClick { store.closeFilmScreen() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Studio")
                }
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.coachAmber, in: Capsule())
            }
            Text("VIDEO EDIT")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            SessionPeakBar(full: true, onClear: { store.clearClips() })
            Spacer(minLength: 4)
            PageTransport()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(red: 13/255, green: 17/255, blue: 26/255).opacity(0.95))
    }

    private var preview: some View {
        ZStack {
            Color.black
            if store.filmClipURL != nil {
                FilmPlayerView(player: player)
                    .aspectRatio(16 / 9, contentMode: .fit)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "film")
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(.white.opacity(0.45))
                    Text("Import a video clip to edit against the arrangement")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                    HardwareClick { importPresented = true } label: {
                        Text("Import Video")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Color.coachAmber, in: Capsule())
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(12)
    }

    private var timelineStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                    if duration > 0.05 {
                        let inX = CGFloat(store.filmInPoint / duration) * width
                        let outX = CGFloat(max(store.filmInPoint, store.filmOutPoint) / duration) * width
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.coachAmber.opacity(0.35))
                            .frame(width: max(4, outX - inX))
                            .offset(x: inX)
                        ForEach(Array(store.filmMarkers.enumerated()), id: \.offset) { _, mark in
                            Rectangle()
                                .fill(Color.coachMint)
                                .frame(width: 2, height: geo.size.height)
                                .offset(x: CGFloat(mark / duration) * width)
                        }
                    }
                    Rectangle()
                        .fill(Color.coachSky)
                        .frame(width: 2, height: geo.size.height)
                        .offset(x: playheadX(in: width))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let bar = bar(at: value.location.x, width: width)
                            store.seekArrangement(to: bar)
                            syncPlayer(to: bar, force: true)
                        }
                )
            }
            .frame(height: 36)
            HStack {
                Text(timeLabel(secondsFromPlayhead()))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
                Spacer()
                Text("IN \(timeLabel(store.filmInPoint))  OUT \(timeLabel(store.filmOutPoint))")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var toolRow: some View {
        HStack(spacing: 8) {
            HardwareClick { importPresented = true } label: {
                chip("Import", "square.and.arrow.down")
            }
            HardwareClick { markIn() } label: {
                chip("Mark In", "arrow.left.to.line")
            }
            HardwareClick { markOut() } label: {
                chip("Mark Out", "arrow.right.to.line")
            }
            HardwareClick { addMarker() } label: {
                chip("Marker", "flag.fill")
            }
            HardwareClick { clearMarkers() } label: {
                chip("Clear Marks", "trash")
            }
            Spacer(minLength: 4)
            HardwareClick { exportFilm() } label: {
                Text(exporting ? "Exporting…" : "Export Cut")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(exporting ? .white.opacity(0.5) : .black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(exporting ? Color.white.opacity(0.12) : Color.coachAmber, in: Capsule())
            }
            .disabled(exporting || store.filmClipURL == nil)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    private func chip(_ title: String, _ system: String) -> some View {
        Label(title, systemImage: system)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.08), in: Capsule())
    }

    private func importVideo(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let dest = store.filmFileURL("film-\(UUID().uuidString).\(url.pathExtension.isEmpty ? "mp4" : url.pathExtension)")
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.copyItem(at: url, to: dest)
            store.filmClipURL = dest
            store.filmMarkers = []
            load(dest)
            store.flash("Video loaded — drag the strip to scrub with the playhead")
        } catch {
            store.flash("Could not import that video")
        }
    }

    private func load(_ url: URL) {
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        player.isMuted = false
        Task {
            let asset = item.asset
            if let seconds = try? await asset.load(.duration).seconds, seconds.isFinite, seconds > 0 {
                await MainActor.run {
                    duration = seconds
                    if store.filmOutPoint <= 0.05 || store.filmOutPoint > seconds {
                        store.filmOutPoint = seconds
                    }
                    store.filmInPoint = min(store.filmInPoint, max(0, seconds - 0.1))
                    syncPlayer(to: store.playhead, force: true)
                }
            }
        }
    }

    private func syncPlayer(to bar: Double, force: Bool = false) {
        guard duration > 0.05 else { return }
        if force == false, abs(bar - lastSeekBar) < 0.01 { return }
        lastSeekBar = bar
        let songSeconds = max(0.1, Double(store.songBars) * 4 * 60 / Double(max(store.bpm, 1)))
        let progress = min(1, max(0, (bar - 1) / max(1, Double(store.songBars))))
        let span = max(0.05, store.filmOutPoint - store.filmInPoint)
        let mapped = store.filmInPoint + progress * min(span, duration)
        let target = min(duration - 0.01, max(0, mapped))
        let time = CMTime(seconds: target, preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        _ = songSeconds
    }

    private func playheadX(in width: CGFloat) -> CGFloat {
        let progress = min(1, max(0, (store.playhead - 1) / max(1, Double(store.songBars))))
        return progress * width
    }

    private func bar(at x: CGFloat, width: CGFloat) -> Double {
        let progress = min(1, max(0, Double(x / max(1, width))))
        return 1 + progress * Double(max(1, store.songBars))
    }

    private func secondsFromPlayhead() -> Double {
        guard duration > 0.05 else { return 0 }
        let progress = min(1, max(0, (store.playhead - 1) / max(1, Double(store.songBars))))
        let span = max(0.05, store.filmOutPoint - store.filmInPoint)
        return store.filmInPoint + progress * min(span, duration)
    }

    private func timeLabel(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func markIn() {
        store.filmInPoint = min(secondsFromPlayhead(), max(0, store.filmOutPoint - 0.05))
        store.flash("In point set")
    }

    private func markOut() {
        store.filmOutPoint = max(secondsFromPlayhead(), store.filmInPoint + 0.05)
        store.flash("Out point set")
    }

    private func addMarker() {
        let mark = secondsFromPlayhead()
        store.filmMarkers.append(mark)
        store.filmMarkers.sort()
        store.flash("Marker at \(timeLabel(mark))")
    }

    private func clearMarkers() {
        store.filmMarkers.removeAll()
        store.filmInPoint = 0
        store.filmOutPoint = duration
        store.flash("Marks cleared")
    }

    private func exportFilm() {
        guard let url = store.filmClipURL, exporting == false else { return }
        exporting = true
        let asset = AVURLAsset(url: url)
        let start = CMTime(seconds: store.filmInPoint, preferredTimescale: 600)
        let end = CMTime(seconds: max(store.filmInPoint + 0.05, store.filmOutPoint), preferredTimescale: 600)
        let range = CMTimeRange(start: start, end: end)
        let dest = store.filmFileURL("film-export-\(UUID().uuidString).mp4")
        try? FileManager.default.removeItem(at: dest)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            exporting = false
            store.flash("Export unavailable on this clip")
            return
        }
        session.outputURL = dest
        session.outputFileType = .mp4
        session.timeRange = range
        session.exportAsynchronously {
            DispatchQueue.main.async {
                exporting = false
                if session.status == .completed {
                    store.flash("Exported cut to Film folder")
                    #if os(macOS)
                    NSWorkspace.shared.activateFileViewerSelecting([dest])
                    #endif
                } else {
                    store.flash("Export failed")
                }
            }
        }
    }
}

#if os(iOS)
private struct FilmPlayerView: UIViewControllerRepresentable {
    var player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        controller.player = player
    }
}
#else
private struct FilmPlayerView: NSViewRepresentable {
    var player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        view.player = player
    }
}
#endif
