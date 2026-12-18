import SwiftUI
import UniformTypeIdentifiers
import Combine
import AVFoundation
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

enum PlatformHaptics {
    #if os(iOS)
    private static let mediumGen = UIImpactFeedbackGenerator(style: .medium)
    private static let heavyGen = UIImpactFeedbackGenerator(style: .heavy)
    #endif

    static func medium() {
        #if os(iOS)
        mediumGen.impactOccurred()
        #endif
    }

    static func heavy(intensity: CGFloat = 1) {
        #if os(iOS)
        heavyGen.impactOccurred(intensity: intensity)
        #endif
    }
}

enum AudioFilePicker {
    /// Copies chosen files into a temp folder while security scope is live, then calls `done`.
    /// Prefer `CoachStore.importingArrangement` + root `.fileImporter` for studio Upload.
    static func open(_ done: @escaping ([URL]) -> Void) {
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.wav, .aiff, .mp3, .mpeg4Audio, .audio]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.prompt = "Add"
        panel.message = "Choose audio to add"
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        NSApp.activate(ignoringOtherApps: true)

        let finish: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK else { return }
            let copies = panel.urls.compactMap(localAudioCopy)
            guard copies.isEmpty == false else { return }
            DispatchQueue.main.async { done(copies) }
        }

        // Sheet when possible; runModal otherwise — `begin` alone often never appears.
        if let window = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first(where: \.isVisible) {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            finish(panel.runModal())
        }
        #else
        _ = done
        #endif
    }

    #if os(macOS)
    /// Durable copy so callers never race security-scope teardown.
    private static func localAudioCopy(_ url: URL) -> URL? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.isEmpty ? "wav" : url.pathExtension
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent("rmc-pick-\(UUID().uuidString).\(ext)")
        try? FileManager.default.removeItem(at: dest)
        if (try? FileManager.default.copyItem(at: url, to: dest)) != nil { return dest }
        guard let data = try? Data(contentsOf: url), data.count > 32 else { return nil }
        do {
            try data.write(to: dest, options: .atomic)
            return dest
        } catch {
            return nil
        }
    }
    #endif
}

enum PlatformPasteboard {
    static func copy(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

// MARK: - Combine audio control plane (same module as CoachStore)

/// Meter snapshot for UI only. Not used on the realtime render path.
struct AudioMeterSample: Equatable {
    var left: Double
    var right: Double
    var rms: Double
    var playing: Bool

    static let silent = AudioMeterSample(left: -60, right: -60, rms: -60, playing: false)
}

/// Control-plane bus: meters / route / load errors.
/// Pad hits and mix stay imperative on StudioAudio for latency.
@MainActor
final class AudioControlBus {
    let meters = CurrentValueSubject<AudioMeterSample, Never>(.silent)
    let routeChanged = PassthroughSubject<Void, Never>()
    let loadErrors = PassthroughSubject<String, Never>()

    private var bag = Set<AnyCancellable>()
    private var meterTimer: Timer?
    private var lastMeter = AudioMeterSample.silent
    private weak var audio: StudioAudio?
    private var routeObserver: NSObjectProtocol?

    func bindMeters(to audio: StudioAudio) {
        self.audio = audio
        guard meterTimer == nil else { return }
        // Plain Timer + explicit helper avoids Combine chains that fail type-checking.
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.publishMeter()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        meterTimer = timer
    }

    private func publishMeter() {
        guard let audio else {
            meters.send(.silent)
            return
        }
        let levels = audio.outputLevels()
        let sample = AudioMeterSample(
            left: levels.left,
            right: levels.right,
            rms: levels.rms,
            playing: levels.playing
        )
        let same =
            abs(sample.left - lastMeter.left) < 0.45
            && abs(sample.right - lastMeter.right) < 0.45
            && sample.playing == lastMeter.playing
        guard same == false else { return }
        lastMeter = sample
        meters.send(sample)
    }

    func bindRouteChanges(onChange: @escaping () -> Void) {
        #if os(iOS)
        guard routeObserver == nil else { return }
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.routeChanged.send(())
                onChange()
            }
        }
        #endif
    }

    func reportLoadError(_ message: String) {
        loadErrors.send(message)
    }

    func stop() {
        meterTimer?.invalidate()
        meterTimer = nil
        bag.removeAll()
        if let routeObserver {
            NotificationCenter.default.removeObserver(routeObserver)
            self.routeObserver = nil
        }
        audio = nil
        lastMeter = .silent
        meters.send(.silent)
    }
}

extension View {
    /// iOS keeps the compact nav bar; macOS ignores this API.
    @ViewBuilder
    func coachInlineNavTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// Number-pad keyboard is iOS-only.
    @ViewBuilder
    func coachNumberPad() -> some View {
        #if os(iOS)
        self.keyboardType(.numberPad)
        #else
        self
        #endif
    }

    /// Disable autocapitalization where iOS offers it.
    @ViewBuilder
    func coachNoAutocap() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    @ViewBuilder
    func coachScrollDismissesKeyboard() -> some View {
        #if os(iOS)
        self.scrollDismissesKeyboard(.interactively)
        #else
        self
        #endif
    }

    /// Sheet height hints — no-op on platforms that don't support detents.
    @ViewBuilder
    func coachPresentationDetents(_ detents: Set<PresentationDetent>) -> some View {
        #if os(iOS)
        self.presentationDetents(detents)
        #elseif os(macOS)
        if #available(macOS 13.0, *) {
            self.presentationDetents(detents)
        } else {
            self
        }
        #else
        self
        #endif
    }

    /// Full-screen project drawer on phone; standard sheet on Mac.
    @ViewBuilder
    func coachFullCover<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        #if os(iOS)
        self.fullScreenCover(isPresented: isPresented, content: content)
        #else
        self.sheet(isPresented: isPresented, content: content)
        #endif
    }

    #if os(macOS)
    func coachMacMinWindow(minWidth: CGFloat = 1100, minHeight: CGFloat = 720) -> some View {
        self.frame(minWidth: minWidth, minHeight: minHeight)
            .background(MacWindowFullScreenSupport().allowsHitTesting(false))
    }
    #else
    func coachMacMinWindow(minWidth: CGFloat = 1100, minHeight: CGFloat = 720) -> some View {
        self
    }
    #endif
}

#if os(macOS)
/// Finder file drop that ignores ordinary clicks, so the arrangement stays usable.
struct ArrangementFileDrop: NSViewRepresentable {
    @Binding var isTargeted: Bool
    var onFiles: ([URL]) -> Void

    func makeNSView(context: Context) -> ArrangementDropNSView {
        let view = ArrangementDropNSView()
        view.onTarget = { targeted in
            DispatchQueue.main.async { isTargeted = targeted }
        }
        view.onFiles = { urls in
            DispatchQueue.main.async { onFiles(urls) }
        }
        return view
    }

    func updateNSView(_ view: ArrangementDropNSView, context: Context) {
        view.onTarget = { targeted in
            DispatchQueue.main.async { isTargeted = targeted }
        }
        view.onFiles = { urls in
            DispatchQueue.main.async { onFiles(urls) }
        }
    }
}

final class ArrangementDropNSView: NSView {
    var onFiles: ([URL]) -> Void = { _ in }
    var onTarget: (Bool) -> Void = { _ in }
    private let audioExtensions: Set<String> = ["mp3", "wav", "wave", "aif", "aiff", "m4a", "caf", "flac", "aac", "mp4", "m4b"]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Never steal normal clicks — only file drags from Finder.
        // Also ignore empty/non-audio drags so track buttons stay fluent.
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let board = NSPasteboard(name: .drag)
        guard board.canReadObject(forClasses: [NSURL.self], options: options) else {
            return nil
        }
        let urls = board.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        guard urls.contains(where: { audioExtensions.contains($0.pathExtension.lowercased()) }) else {
            return nil
        }
        return bounds.contains(point) ? self : nil
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard fileURLs(from: sender).contains(where: isAudio) else { return [] }
        onTarget(true)
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileURLs(from: sender).contains(where: isAudio) ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onTarget(false)
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        onTarget(false)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onTarget(false)
        let urls = fileURLs(from: sender).filter(isAudio)
        let copies = urls.compactMap(localCopy)
        guard copies.isEmpty == false else { return false }
        onFiles(copies)
        return true
    }

    private func fileURLs(from sender: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        return sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
    }

    private func isAudio(_ url: URL) -> Bool {
        audioExtensions.contains(url.pathExtension.lowercased())
    }

    private func localCopy(_ url: URL) -> URL? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.isEmpty ? "wav" : url.pathExtension
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("rmc-drop-\(UUID().uuidString).\(ext)")
        try? FileManager.default.removeItem(at: dest)
        if (try? FileManager.default.copyItem(at: url, to: dest)) != nil {
            return dest
        }
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            try data.write(to: dest, options: .atomic)
            return dest
        } catch {
            return nil
        }
    }
}

struct MacPlayKeys: NSViewRepresentable {
    var store: CoachStore

    func makeCoordinator() -> Coordinator { Coordinator(store: store) }

    func makeNSView(context: Context) -> KeyView {
        context.coordinator.start()
        return KeyView(frame: .zero)
    }

    final class KeyView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func updateNSView(_ nsView: KeyView, context: Context) {
        context.coordinator.store = store
    }

    static func dismantleNSView(_ nsView: KeyView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class Coordinator {
        var store: CoachStore
        private var monitor: Any?

        init(store: CoachStore) { self.store = store }

        func start() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
                self?.handle(event) ?? event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        func handle(_ event: NSEvent) -> NSEvent? {
            MainActor.assumeIsolated {
                if event.modifierFlags.intersection(.deviceIndependentFlagsMask).contains(.command) { return event }
                if Self.isTyping(event) { return event }
                let characters = Self.musicalCharacter(event)
                if characters.isEmpty == false {
                    let used: Bool
                    if event.type == .keyDown {
                        used = store.handleComputerKeyDown(characters, isRepeat: event.isARepeat)
                    } else {
                        used = store.handleComputerKeyUp(characters)
                    }
                    if used { return nil }
                    // Swallow unused pad/piano musical keys so macOS never NSBeeps.
                    if store.padsFromNumberKeys || store.pianoComputerLive {
                        return nil
                    }
                }
                return event
            }
        }

        private static func isTyping(_ event: NSEvent) -> Bool {
            guard let editor = event.window?.firstResponder as? NSTextView else { return false }
            return editor.isFieldEditor
        }

        private static func musicalCharacter(_ event: NSEvent) -> String {
            if event.keyCode == 49 { return " " }
            if let raw = event.charactersIgnoringModifiers?.lowercased(), raw.count == 1,
               let scalar = raw.unicodeScalars.first, CharacterSet.alphanumerics.contains(scalar) {
                return raw
            }
            let codes: [UInt16: String] = [
                18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8",
                83: "1", 84: "2", 85: "3", 86: "4", 87: "5", 88: "6", 89: "7", 91: "8",
                0: "a", 13: "w", 1: "s", 14: "e", 2: "d", 3: "f", 17: "t", 5: "g",
                16: "y", 4: "h", 32: "u", 38: "j", 40: "k", 6: "z", 7: "x",
                15: "r", 8: "c", 46: "m", 49: " "
            ]
            return codes[event.keyCode] ?? ""
        }
    }
}

private struct MacWindowFullScreenSupport: NSViewRepresentable {
    func makeNSView(context: Context) -> SupportView { SupportView() }
    func updateNSView(_ nsView: SupportView, context: Context) {}

    final class SupportView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.collectionBehavior.insert(.fullScreenPrimary)
        }
    }
}
#endif
