//
//  App_2App.swift
//  App 2
//
//  Created by Kymeyka brown on 11/30/26.
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct App_2App: App {
    /// Not `@State` — observing the whole `CoachStore` at the App/Scene layer
    /// rebuilt the window on every meter/pad tick and froze macOS clicks.
    private let store = CoachStore()

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .environment(store)
                .preferredColorScheme(.dark)
                .coachMacMinWindow(minWidth: 1100, minHeight: 720)
        }
        #if os(macOS)
        .defaultSize(width: 1280, height: 820)
        .commands { StudioCommands(store: store) }
        #else
        .commands { DesktopWindowCommands(store: store) }
        #endif

        #if os(macOS)
        toolScene("RMPad", id: "rmpad", width: 1020, height: 700, minWidth: 900, minHeight: 620) {
            PadDetachedWindow()
        }
        toolScene("Piano", id: "piano", width: 1180, height: 520, minWidth: 980, minHeight: 420) {
            PianoDetachedWindow()
        }
        toolScene("Mixer", id: "mixer", width: 1440, height: 860, minWidth: 1100, minHeight: 640) {
            MixerDetachedWindow(fullScreen: false)
        }
        toolScene("Mixer Full Screen", id: "mixer-full", width: 1440, height: 860, minWidth: 1100, minHeight: 640) {
            MixerDetachedWindow(fullScreen: true)
        }
        toolScene("Notes", id: "notes", width: 1100, height: 680, minWidth: 880, minHeight: 520) {
            NotesDetachedWindow()
        }
        toolScene("Tune", id: "tune", width: 460, height: 560, minWidth: 420, minHeight: 480) {
            TuneDetachedWindow()
        }
        toolScene("AutoTune", id: "autotune-full", width: 1320, height: 860, minWidth: 1020, minHeight: 680) {
            AutoTuneFullWindow()
        }
        toolScene("FX", id: "fx", width: 480, height: 620, minWidth: 420, minHeight: 480) {
            FXDetachedWindow()
        }
        #endif
    }

    #if os(macOS)
    private func toolScene<Content: View>(
        _ title: String,
        id: String,
        width: CGFloat,
        height: CGFloat,
        minWidth: CGFloat,
        minHeight: CGFloat,
        @ViewBuilder content: @escaping () -> Content
    ) -> some Scene {
        WindowGroup(title, id: id) {
            content()
                .environment(store)
                .preferredColorScheme(.dark)
                .coachMacMinWindow(minWidth: minWidth, minHeight: minHeight)
        }
        .defaultSize(width: width, height: height)
    }
    #endif
}

#if os(macOS)
private struct StudioCommands: Commands {
    let store: CoachStore

    var body: some Commands {
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { store.undo() }
                .keyboardShortcut("z", modifiers: .command)
        }
        CommandMenu("Transport") {
            Button("Play/Pause") { store.toggleArrangement() }
            Button("Record") { store.toggleRecord() }
            Button("Stop") { store.stopTransport(rewind: true) }
        }
        StudioWindowMenu()
        CommandMenu("Pads") {
            Button("Pad 1") { store.playPad(slot: 0, velocity: 0.9) }
            Button("Pad 2") { store.playPad(slot: 1, velocity: 0.9) }
            Button("Pad 3") { store.playPad(slot: 2, velocity: 0.9) }
            Button("Pad 4") { store.playPad(slot: 3, velocity: 0.9) }
            Button("Pad 5") { store.playPad(slot: 4, velocity: 0.9) }
            Button("Pad 6") { store.playPad(slot: 5, velocity: 0.9) }
            Button("Pad 7") { store.playPad(slot: 6, velocity: 0.9) }
            Button("Pad 8") { store.playPad(slot: 7, velocity: 0.9) }
        }
    }
}

private struct StudioWindowMenu: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Divider()
            Button("Open AutoTune") { openWindow(id: "autotune-full") }
                .keyboardShortcut("t", modifiers: [.command, .shift])
            Button("Open AutoTune Full Window") { openWindow(id: "autotune-full") }
            Divider()
            Menu("Window") {
                Button("New RMPad Window") { openWindow(id: "rmpad") }
                Button("New Piano Window") { openWindow(id: "piano") }
                Button("New Mixer Window") { openWindow(id: "mixer") }
                Button("New Notes Window") { openWindow(id: "notes") }
                Button("New Tune Window") { openWindow(id: "tune") }
                Button("New AutoTune Full Window") { openWindow(id: "autotune-full") }
                Button("New FX Window") { openWindow(id: "fx") }
                Divider()
                Button("Full Screen") { StudioFullScreen.toggleFrontWindow() }
            }
        }
    }
}

enum StudioFullScreen {
    fileprivate static var busy = false

    static func toggleFrontWindow() {
        // Wait until the File menu has closed. Toggling full screen on the menu window freezes the app.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            guard busy == false else { return }
            let window = NSApp.mainWindow
                ?? NSApp.windows.first { $0.isVisible && $0.styleMask.contains(.titled) && $0.level == .normal }
            guard let window else { return }
            busy = true
            window.collectionBehavior.formUnion([.fullScreenPrimary, .fullScreenAllowsTiling])
            window.toggleFullScreen(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { busy = false }
        }
    }
}
#endif

#if os(iOS)
private struct DesktopWindowCommands: Commands {
    let store: CoachStore

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Menu("Window") {
                Button(store.desktopFullScreen ? "Exit Full Screen" : "Full Screen") {
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { store.desktopFullScreen.toggle() }
                }
            }
        }
    }
}
#endif

#if os(macOS)
/// Full separate RMPad window — stays open beside the studio.
struct PadDetachedWindow: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("RMPad")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.coachAmber)
                Spacer(minLength: 0)
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
                .help("Close RMPad window")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.coachCard)
            BeatPadView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if store.showPadArrangement {
                PadArrangementStrip()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background(Color.coachBG.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { store.warmStudioAudio() }
    }
}

/// Full separate Piano window — stays open beside the studio.
struct PianoDetachedWindow: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("Piano")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.coachSky)
                Spacer(minLength: 0)
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
                .help("Close Piano window")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.coachCard)
            SidewaysPiano()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if store.showPadArrangement {
                PadArrangementStrip()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background(Color.coachBG.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear {
            store.warmStudioAudio()
            store.ensurePianoTrack()
        }
    }
}

/// Enters full screen only after this window exists, off the current layout pass.
private struct MacFullScreenOnce: NSViewRepresentable {
    func makeNSView(context: Context) -> FullScreenView { FullScreenView() }
    func updateNSView(_ nsView: FullScreenView, context: Context) {}

    final class FullScreenView: NSView {
        private var armed = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard armed == false, window != nil else { return }
            armed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let window = self?.window, window.styleMask.contains(.fullScreen) == false else { return }
                guard StudioFullScreen.busy == false else { return }
                window.collectionBehavior.formUnion([.fullScreenPrimary, .fullScreenAllowsTiling])
                window.toggleFullScreen(nil)
            }
        }
    }
}

struct MixerDetachedWindow: View {
    @Environment(CoachStore.self) private var store
    var fullScreen: Bool

    var body: some View {
        RMCMixerConsoleView()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(red: 13/255, green: 17/255, blue: 26/255).ignoresSafeArea())
            .background {
                if fullScreen {
                    MacFullScreenOnce()
                }
            }
            .onAppear {
                store.sync.attach(store)
            }
    }
}

struct NotesDetachedWindow: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        NoteEditPage()
            .onAppear {
                if store.noteEditTrackID == nil {
                    store.noteEditTrackID = store.selectedTrackId
                }
            }
    }
}

struct TuneDetachedWindow: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: 14) {
            Text("TUNE")
                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color(red: 0, green: 191/255, blue: 222/255))
            Toggle("Autotune", isOn: $store.tuneOn)
            Picker("Key", selection: $store.tuneKey) {
                ForEach(CoachCatalog.roots, id: \.self, content: Text.init)
            }
            Picker("Scale", selection: $store.tuneScale) {
                ForEach(CoachCatalog.scales, id: \.self, content: Text.init)
            }
            labeledSlider("Strength", value: $store.tuneStrength, range: 0...100)
            labeledSlider("Retune ms", value: Binding(get: { Double(store.retuneMs) }, set: { store.retuneMs = Int($0.rounded()) }), range: 0...120)
            labeledSlider("Formant", value: Binding(get: { Double(store.formant) }, set: { store.formant = Int($0.rounded()) }), range: -6...6)
            labeledSlider("Plate", value: $store.reverb, range: 0...100)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 13/255, green: 17/255, blue: 26/255).ignoresSafeArea())
        .foregroundStyle(.white)
    }

    private func labeledSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value.wrappedValue.rounded()))")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
            }
            Slider(value: value, in: range)
                .tint(Color(red: 242/255, green: 162/255, blue: 44/255))
        }
    }
}

/// Full-window AutoTune (File menu) — dedicated space, no overlapping chrome.
struct AutoTuneFullWindow: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("AutoTune Window")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer(minLength: 0)
                Button {
                    store.subview = .auv3
                    store.sessionOpen = true
                } label: {
                    Text("Show in Studio")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .buttonStyle(.plain)
                .help("Close AutoTune window")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(red: 0.05, green: 0.055, blue: 0.07))
            .overlay(Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1), alignment: .bottom)

            RMC136CAutoTuneView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.07, green: 0.08, blue: 0.11).ignoresSafeArea())
        .onAppear {
            store.tuneOn = true
            store.tuneBypass = false
            if let vocal = store.tracks.first(where: { $0.kind == .vocal && $0.id != "trk-master" }) {
                store.applyTune(to: vocal.id)
                store.selectedTrackId = vocal.id
            }
        }
    }
}

struct FXDetachedWindow: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        let track = store.tracks.first { $0.id == store.selectedTrackId }
        VStack(alignment: .leading, spacing: 12) {
            Text("FX")
                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color(red: 242/255, green: 162/255, blue: 44/255))
            Text(track?.name ?? "No track")
                .font(.system(size: 16, weight: .bold, design: .rounded))
            if let track {
                ForEach(0..<3, id: \.self) { slot in
                    HStack {
                        Menu(track.quickFX[slot].isEmpty ? "FX \(slot + 1)" : track.quickFX[slot]) {
                            Button("None") { store.assignQuickFX(track.id, slot: slot, name: "") }
                            ForEach(AutomationEffect.allCases) { effect in
                                Button(effect.rawValue) { store.assignQuickFX(track.id, slot: slot, name: effect.rawValue) }
                            }
                        }
                        Slider(
                            value: Binding(
                                get: { track.quickFXLevel[slot] },
                                set: { store.setQuickFXLevel(track.id, slot: slot, value: $0) }
                            ),
                            in: 0...1
                        )
                        .tint(Color(red: 0, green: 191/255, blue: 222/255))
                    }
                }
                Text(track.insertFX.isEmpty ? "No inserts on this channel." : track.insertFX.joined(separator: "  ·  "))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 13/255, green: 17/255, blue: 26/255).ignoresSafeArea())
        .foregroundStyle(.white)
    }
}
#endif
