import SwiftUI
import UniformTypeIdentifiers

private final class DropOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var open = true
    func take() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard open else { return false }
        open = false
        return true
    }
}

private final class ArrangementDropBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [URL] = []
    var urls: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
    func add(_ url: URL) {
        lock.lock()
        storage.append(url)
        lock.unlock()
    }
}

struct StudioDeck: View {
    @Environment(CoachStore.self) private var store
    @State private var showFX = false
    @State private var showRMXSounds = false
    @State private var scrubBar: Double?
    @State private var barZoom: CGFloat = 64
    @State private var trackZoom: CGFloat = 1
    @State private var pinchBase: CGFloat = 48
    @State private var pinching = false
    @State private var renamingID: String?
    @State private var renameDraft = ""
    @FocusState private var laneNameFocused: Bool
    @State private var audioDropHover = false
    @State private var dropPreview: [String] = []
    @State private var showBars = false
    @State private var barDragStart: Int?
    @State private var showGrid = true
    @State private var clipMenuID: String?
    @State private var showTakes = false
    @State private var showInspector = false
    @State private var showTrackRail = true
    @State private var showSettings = false
    @State private var showMetro = false
    @State private var cycleCapture: (Double, Double)?
    @State private var lassoBox: CGRect?
    /// Double-click MIDI/instrument track opens this bottom editor.
    @State private var focusEditorTrackID: String?
    @State private var autotuneEditTrackID: String?
    @State private var insertEditTrackID: String?
    @State private var showPageMenu = false
    @State private var showArrangementBank = false

    var body: some View {
        @Bindable var store = store
        arrangementScreen
        .foregroundStyle(.white)
        .onAppear {
            store.releaseControl()
            store.controlHeld = false
        }
        .sheet(isPresented: $showArrangementBank) {
            ArrangementSoundBank()
                .environment(store)
        }
        .sheet(isPresented: $showSettings) { settingsSheet }
        .onChange(of: store.showStudioSettings) { _, open in
            if open {
                showSettings = true
                store.showStudioSettings = false
            }
        }
        .onChange(of: store.showStudioMetro) { _, open in
            if open {
                showMetro = true
                store.showStudioMetro = false
            }
        }
        .sheet(isPresented: Binding(get: { store.noteEditTrackID != nil }, set: { if $0 == false { store.noteEditTrackID = nil } })) {
            NoteEditPage()
        }
        .sheet(isPresented: $showMetro) { MetroSheet { showMetro = false } }
        .sheet(isPresented: $showTakes) {
            NavigationStack {
                ScrollView {
                    takes
                        .padding(16)
                }
                .background(Color.coachBG)
                .navigationTitle("Takes")
                .coachInlineNavTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { showTakes = false }
                    }
                }
            }
            .coachPresentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: Binding(get: { autotuneEditTrackID != nil }, set: { if $0 == false { autotuneEditTrackID = nil } })) {
            AutotuneEditSheet(trackID: autotuneEditTrackID ?? "") { autotuneEditTrackID = nil }
        }
        .onChange(of: store.mixerAutotuneEditID) { _, id in
            if let id { autotuneEditTrackID = id }
            store.mixerAutotuneEditID = nil
        }
        .sheet(isPresented: Binding(get: { insertEditTrackID != nil }, set: { if $0 == false { insertEditTrackID = nil } })) {
            MixerInsertSheet(trackID: insertEditTrackID ?? "") { insertEditTrackID = nil }
        }
        .onAppear {
            store.warmStudioAudio()
            store.sync.attach(store)
            store.refreshCaptureInputs()
            store.refreshPlaybackDevices()
            store.setPlaybackOutput(store.playbackDeviceID, announce: false)
        }
        .task {
            while Task.isCancelled == false {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                store.refreshCaptureInputs()
            }
        }
        .sheet(isPresented: $showBars) { barSheet }
        #if os(iOS)
        .focusable()
        .onKeyPress(.delete) {
            guard laneNameFocused == false, renamingID == nil else { return .ignored }
            deleteFromKeyboard()
            return .handled
        }
        .onKeyPress(.deleteForward) {
            guard laneNameFocused == false, renamingID == nil else { return .ignored }
            deleteFromKeyboard()
            return .handled
        }
        .onKeyPress(.space, phases: .down) { press in
            guard store.sessionOpen, store.pianoFull == false, store.padPianoMode == false else { return .ignored }
            guard press.modifiers.contains(.command) == false else { return .ignored }
            guard store.claimTransportKey() else { return .handled }
            store.toggleArrangement()
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "rR"), phases: .down) { press in
            guard store.studioKeysActive, store.pianoFull == false, store.padPianoMode == false else { return .ignored }
            guard press.modifiers.contains(.command) == false else { return .ignored }
            guard store.claimTransportKey() else { return .handled }
            store.toggleRecord()
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "1234"), phases: .down) { press in
            guard store.studioKeysActive, let key = Int(press.characters) else { return .ignored }
            applyStudioNumberKey(key)
            return .handled
        }
        #endif
        .onChange(of: store.studioNumberKey) { _, key in
            guard key > 0 else { return }
            applyStudioNumberKey(key)
            store.studioNumberKey = 0
        }
    }

    private func applyStudioNumberKey(_ key: Int) {
        switch key {
        case 1:
            store.pickTrack("trk-master")
            store.sync.selectTrack("trk-master")
            store.sync.destination = .master
            store.studioChannelOpen = true
            showInspector = true
        case 2:
            store.subview = .mixer
        case 3:
            store.openPadScreen()
        case 4:
            store.openPianoScreen()
        default:
            break
        }
    }

    private func panel<Content: View>(_ title: String, close: @escaping () -> Void, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
        }
        .background(Color.coachCard)
    }

    private var commandBar: some View {
        @Bindable var store = store
        return HStack(spacing: 6) {
            RMPadMenuButton(open: $showPageMenu)
            transportButtons
            captureMenu
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Text(store.displaySongTitle)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .frame(maxWidth: 120)
                    if store.saveProgress > 0 {
                        ProgressView(value: min(1, store.saveProgress))
                            .frame(width: 48)
                    }
                    StudioToggle(system: "arrow.uturn.backward", title: "Undo", on: store.canUndo, tint: .white) {
                        store.undo()
                    }
                    StudioToggle(system: "arrow.uturn.forward", title: "Redo", on: store.canRedo, tint: .white) {
                        store.redo()
                    }
                    TimelineView(.periodic(from: .now, by: 1.0 / 8.0)) { _ in
                        HStack(spacing: 8) {
                            readout("BAR", CoachFormat.barClock(shownPlayhead, bars: store.songBars), .coachAmber)
                            readout("TIME", CoachFormat.timeClock(shownPlayhead, bpm: store.bpm), .coachMint)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { showBars = true }
                    .transaction { $0.animation = nil }
                    tempoStepper
                    Menu {
                        Picker("Key", selection: $store.tuneKey) {
                            ForEach(CoachCatalog.roots, id: \.self, content: Text.init)
                        }
                        Picker("Scale", selection: $store.tuneScale) {
                            ForEach(CoachCatalog.scales, id: \.self, content: Text.init)
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "music.note")
                                .font(.system(size: 11, weight: .bold))
                            Text(store.tuneKey)
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                        }
                        .foregroundStyle(Color.coachSky)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.08), in: Capsule())
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("\(store.tuneKey) \(store.tuneScale)")
                    // Page icons sit in front of the peak meter for arrangement space.
                    ForEach([DawSub.timeline, .mixer, .auv3, .lyrics]) { item in
                        HardwareClick {
                            store.subview = item
                            store.releaseControl()
                        } label: {
                            Image(systemName: item.symbol)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(store.subview == item ? .black : .white.opacity(0.85))
                                .frame(width: 30, height: 30)
                                .background(store.subview == item ? Color.coachAmber : Color.white.opacity(0.08), in: Circle())
                        }
                        .help(item.label)
                    }
                    // Upload / Section / tools moved up from the freezing signature bar.
                    Menu {
                        Button("Split to Tracks") { store.sync.explodePattern() }
                        Button("Intro / Hook / Verse") { store.sync.buildSections() }
                        Divider()
                        Button("Mute Drop") { store.sync.applyTransition("Mute Drop") }
                        Button("Tape Stop") { store.sync.applyTransition("Tape Stop") }
                        Button("Half-Time") { store.sync.applyTransition("Half-Time") }
                        Button("Filter Sweep") { store.sync.applyTransition("Filter Sweep") }
                        Divider()
                        Button("Auto-Duck 808") { store.sync.autoDuck808() }
                        Button("Freeze") { store.sync.freezeSelected() }
                        Button("Stem Split") { store.sync.splitStems() }
                        Button(store.sync.ghostNotes ? "Hide Ghost Notes" : "Show Ghost Notes") {
                            store.sync.ghostNotes.toggle()
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.coachAmber)
                            .frame(width: 28, height: 28)
                            .background(Color.coachAmber.opacity(0.16), in: Circle())
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Arrangement tools")
                    HardwareClick {
                        store.importingArrangement = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 28, height: 28)
                            .background(Color.coachMint, in: Circle())
                    }
                    .help("Upload audio onto the arrangement")
                    HardwareClick {
                        store.addSongSection(at: Int(store.playhead.rounded()), bars: 8)
                    } label: {
                        Image(systemName: "rectangle.split.3x1")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 28, height: 28)
                            .background(Color.coachAmber, in: Circle())
                    }
                    .help("Add section at the playhead")
                    SessionPeakBar(full: true, onClear: { store.clearClips() })
                    Spacer(minLength: 4)
                    HardwareClick { showRMXSounds.toggle() } label: {
                        Image(systemName: "waveform.circle.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(showRMXSounds ? Color.black : Color.coachMint)
                            .frame(width: 32, height: 32)
                            .background(showRMXSounds ? Color.coachAmber : Color.white.opacity(0.08), in: Circle())
                    }
                    .help("RMXSounds bank — drag a loop onto the arrangement")
                    StudioToggle(system: "slider.vertical.3", title: "Channel", on: store.studioChannelOpen, tint: .white) { store.studioChannelOpen.toggle() }
                    StudioToggle(system: "waveform", title: "FX", on: showFX, tint: .white) { showFX.toggle() }
                    StudioToggle(system: "square.grid.2x2.fill", title: "RMPAD", on: store.padFull, tint: .coachAmber) {
                        store.openPadScreen()
                    }
                    StudioToggle(system: "pianokeys", title: "Piano", on: store.pianoFull, tint: .coachSky) {
                        store.openPianoScreen()
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .padding(.horizontal, 8)
        #if os(iOS)
        .frame(minHeight: 56, maxHeight: 68)
        #else
        .frame(height: 72)
        #endif
        .background(Color(red: 13/255, green: 17/255, blue: 26/255).opacity(0.92))
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1).allowsHitTesting(false) }
        .clipped()
        .coachChromeLayer()
    }

    private var tempoStepper: some View {
        HStack(spacing: 0) {
            HardwareClick { store.nudgeTempo(-1) } label: {
                Image(systemName: "minus")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 28, height: 32)
            }
            VStack(spacing: 0) {
                Text("\(store.bpm)")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Text("BPM")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .frame(minWidth: 40)
            HardwareClick { store.nudgeTempo(1) } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 28, height: 32)
            }
        }
        .foregroundStyle(.white)
        .background(Color.white.opacity(0.08), in: Capsule())
    }

    private var captureMenu: some View {
        Menu {
            if store.captureInputs.isEmpty {
                Button("Plug in earphones or an interface") { store.refreshCaptureInputs() }
            }
            ForEach(store.captureInputs) { input in
                Button {
                    store.useCaptureInput(input.id)
                } label: {
                    if input.id == store.selectedCaptureID {
                        Label("\(input.name) · \(input.kind)", systemImage: "checkmark")
                    } else {
                        Text("\(input.name) · \(input.kind)")
                    }
                }
            }
            Divider()
            Button("Use on Vocal Track") { store.chooseExternalLane("vocal") }
            Button("Use Interface on Instrument") { store.chooseExternalLane("instrument") }
            Button("Refresh Inputs") { store.refreshCaptureInputs() }
        } label: {
            Image(systemName: store.captureKind == "None" ? "mic.slash.fill" : "mic.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(store.captureKind == "Interface" ? Color.coachMint : (store.captureKind == "Earphones" ? Color.coachSky : Color.white.opacity(0.55)))
                .frame(width: 34, height: 34)
                .background(Color.white.opacity(0.08), in: Circle())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(store.captureName.isEmpty ? "Input" : "\(store.captureKind) · \(store.captureName)")
        .onAppear { store.refreshCaptureInputs() }
    }

    private var transportButtons: some View {
        // Snapshot only transport flags so meter/playhead clocks cannot rebuild this cluster.
        TransportCluster(
            playing: store.playingBeatId != nil,
            recording: store.isRecording,
            monitoring: store.monitorOn,
            clickOn: store.clickOn,
            onSkip: { store.skipToStart() },
            onPlayPause: { store.toggleArrangement() },
            onStop: { store.stopTransport(rewind: true) },
            onMonitor: { store.toggleMonitor() },
            onRecord: { store.toggleRecord() },
            onClick: { store.toggleClick() },
            onAdd: { store.simulateTake() }
        )
        .equatable()
    }

    private var channelMenu: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { showInspector.toggle() } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(store.selectedTrack.color)
                        .frame(width: 8, height: 8)
                    Text(store.selectedTrack.name)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: showInspector ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .buttonStyle(.plain)
            if showInspector {
                inspector
            }
        }
        .padding(8)
        .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var settingsSheet: some View {
        @Bindable var store = store
        return NavigationStack {
            Form {
                Section("Project") {
                    TextField("Song title", text: $store.songTitle)
                }
                Section("Autotune") {
                    Toggle("Autotune", isOn: $store.tuneOn)
                    Stepper("Retune \(store.retuneMs) ms", value: $store.retuneMs, in: 0...120)
                    Stepper("Formant \(store.formant) st", value: $store.formant, in: -6...6)
                }
                Section("Mix") {
                    HStack {
                        Text("Plate")
                        Slider(value: $store.reverb, in: 0...100)
                    }
                    Toggle("Loop", isOn: $store.loopOn)
                }
                Section("Sound Output") {
                    Text(store.playbackDevices.contains { $0.kind == "Interface" } ? "An interface is connected. Choose it to play through the interface, or keep the computer speakers." : "Playing through the computer speakers.")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                    Button("Refresh Devices") {
                        store.refreshPlaybackDevices()
                        store.refreshCaptureInputs()
                    }
                    ForEach(store.playbackDevices) { device in
                        Button(store.playbackDeviceID == device.id ? "\(device.kind) · \(device.name)  ✓" : "\(device.kind) · \(device.name)") {
                            store.setPlaybackOutput(device.id)
                        }
                    }
                }
                Section("Sound Input") {
                    Text(store.captureKind == "Interface" ? "Interface connected. Use it on the vocal track or the external instrument track." : (store.captureKind == "Earphones" ? "Earphones connected. Record temporary vocals on the vocal track." : "Plug in Apple earphones or an interface."))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                    if store.captureInputs.isEmpty {
                        Button("Plug in earphones or an interface") { store.refreshCaptureInputs() }
                    }
                    ForEach(store.captureInputs) { input in
                        Button(input.id == store.selectedCaptureID ? "\(input.kind) · \(input.name)  ✓" : "\(input.kind) · \(input.name)") {
                            store.useCaptureInput(input.id)
                        }
                    }
                    Button("Use on Vocal Track") { store.chooseExternalLane("vocal") }
                    Button("Use Interface on Instrument") { store.chooseExternalLane("instrument") }
                }
            }
            .onAppear {
                store.refreshPlaybackDevices()
                store.refreshCaptureInputs()
            }
            .navigationTitle("Settings")
            .coachInlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showSettings = false }
                }
            }
        }
        .coachPresentationDetents([.medium, .large])
    }

    private let maxBarZoom: CGFloat = 480

    private var inspector: some View {
        @Bindable var store = store
        let track = store.selectedTrack
        return VStack(spacing: 8) {
            RMCChannelStripView()
                .frame(maxHeight: 460)
            Text(track.name)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .lineLimit(1)
            Text(track.num)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.45))
            PanKnob(pan: track.pan, color: track.color, compact: true) { value in
                store.updateTrack(track.id) { $0.pan = value }
            }
            StudioFader(db: track.faderDb, color: track.color, meterTrackID: track.id, compact: false, horizontal: false) { value in
                store.updateTrack(track.id) { $0.faderDb = value }
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 6) {
                mini("M", track.mute, .coachAmber) { store.updateTrack(track.id) { $0.mute.toggle() } }
                mini("S", track.solo, .coachSky) { store.updateTrack(track.id) { $0.solo.toggle() } }
                if track.id != "trk-master" {
                    mini("R", track.arm, .coachRose) { store.arm(track.id) }
                }
            }
            if track.takesMic {
                HStack(spacing: 4) {
                    toggle("48V", store.phantomOn) { store.phantomOn.toggle() }
                    toggle("HPF", store.hpfOn) { store.hpfOn.toggle() }
                    toggle("PAD", store.padOn) { store.padOn.toggle() }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.coachInset)
    }

    /// Compact track/grid/zoom row under the page icons. Upload / Section / ☰ live in the top chrome.
    private var studioMenu: some View {
        HStack(spacing: 6) {
            PressClick { showTrackRail.toggle() } label: {
                Image(systemName: showTrackRail ? "sidebar.left" : "sidebar.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(showTrackRail ? Color.coachAmber : .white.opacity(0.8))
                    .frame(width: 26, height: 24)
                    .background((showTrackRail ? Color.coachAmber : Color.white).opacity(showTrackRail ? 0.16 : 0.08), in: Capsule())
            }
            .help("Tracks list")
            ArrangeMenus(gridOn: showGrid) { showGrid.toggle() }
            arrangementZoomControls
            Spacer(minLength: 0)
        }
        .frame(height: 28)
        .contentShape(Rectangle())
    }

    private var effectsRail: some View {
        @Bindable var store = store
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("PLAYBACK")
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color.coachMint)
                if store.isRecording {
                    Text(store.meter.hz > 55 ? String(format: "LIVE  %.0f Hz", store.meter.hz) : "LIVE  waiting for input")
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Color.coachRose)
                }
                Toggle(isOn: $store.tuneOn) {
                    Text("AUTOTUNE")
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                }
                .tint(.coachRose)
                Text("Retune \(store.retuneMs) ms")
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                SSLSlider(value: Binding(get: { Double(store.retuneMs) }, set: { store.retuneMs = Int($0) }), range: 0...120, tint: .coachRose)
                    .tint(.coachRose)
                Text("Formant \(store.formant) st")
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                SSLSlider(value: Binding(get: { Double(store.formant) }, set: { store.formant = Int($0) }), range: -6...6, step: 1, tint: .coachSky)
                Text("Plate \(Int(store.reverb))%")
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.purple)
                SSLSlider(value: $store.reverb, range: 0...100, tint: .purple)
                Text(store.tuneOn ? "Tune, formant, and plate are on the vocal path while you record and play." : "Autotune and plate stay off until you turn them on — files play dry and full.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
        }
    }

    private func deleteSelection() {
        guard let clipID = store.selectedClipId,
              let track = store.tracks.first(where: { $0.clips.contains { $0.id == clipID } }) else { return }
        store.deleteClip(trackID: track.id, clipID: clipID)
    }

    /// Delete removes the selected clip. With no clip selected, it removes the selected track.
    private func deleteFromKeyboard() {
        if store.selectedClipId != nil {
            deleteSelection()
            return
        }
        store.deleteSelectedArrangementTrack()
    }

    private var subtabs: some View {
        HStack(spacing: 6) {
            ForEach(DawSub.allCases) { item in
                Button { store.subview = item } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 13, weight: .semibold))
                        Text(item.label)
                            .font(.system(size: 10, weight: .heavy))
                    }
                    .foregroundStyle(store.subview == item ? .black : .white.opacity(0.72))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(store.subview == item ? Color.coachAmber : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder private var lane: some View {
        switch store.subview {
        case .timeline: timeline
        case .mixer: mixer
        case .auv3: tuner
        case .lyrics: lyrics
        case .splits: splits
        }
    }

    /// Clean page stack: chrome (buttons) → page tabs → work surface.
    /// No full-screen overlays on top of transport / menus except the page menu itself.
    private var arrangementScreen: some View {
        VStack(spacing: 0) {
            commandBar
                .coachChromeLayer()
            studioMenu
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 4)
                .coachChromeLayer()
            ZStack(alignment: .topLeading) {
                arrangementWorkspace
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .zIndex(0)
                if showPageMenu {
                    Color.black.opacity(0.001)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { showPageMenu = false }
                        .zIndex(9_000)
                    RMPadMenuPanel { showPageMenu = false }
                        .padding(.top, 8)
                        .padding(.leading, 12)
                        .coachButtonLayer(9_500)
                        .zIndex(9_500)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var arrangementWorkspace: some View {
        GeometryReader { geo in
            let showSideStrip = store.studioChannelOpen
                && (store.subview == .timeline || store.subview == .splits || store.studioMixerSplit)
                && geo.size.width >= 420
            let fxWidth = min(220, max(160, geo.size.width * 0.28))
            HStack(spacing: 0) {
                if showSideStrip {
                    arrangementChannelStrip
                }
                Group {
                    if store.studioMixerSplit && (store.subview == .timeline || store.subview == .splits) {
                        VStack(spacing: 0) {
                            timeline
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            Rectangle()
                                .fill(Color.white.opacity(0.2))
                                .frame(height: 1)
                            mixer
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    } else if store.subview == .timeline || store.subview == .splits {
                        timeline
                    } else if store.subview == .mixer {
                        mixer
                    } else {
                        ScrollView { lane.padding(12) }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
                if showFX {
                    panel("FX", close: { showFX = false }) { effectsRail }
                        .frame(width: min(fxWidth, geo.size.width * 0.32))
                        .coachButtonLayer(2_000)
                }
                if showRMXSounds {
                    RMXSoundsPanel { showRMXSounds = false }
                        .frame(width: min(340, max(240, geo.size.width * 0.34)))
                        .coachButtonLayer(2_000)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    private var arrangementChannelStrip: some View {
        GeometryReader { geo in
            let id = store.sync.selectedTrackID
            let track = store.tracks.first { $0.id == id } ?? store.studioArrangementTracks.first
            let stripID = track?.id ?? id
            // Studio side strip fills the Channel column top→bottom — dense, fully visible.
            LiveHDSideStrip(trackID: stripID, columnHeight: geo.size.height)
                .frame(width: ConsoleTheme.sideChannelWidth + 4, height: geo.size.height, alignment: .top)
                .clipped()
        }
        .frame(width: ConsoleTheme.sideChannelWidth + 10)
        .frame(maxHeight: .infinity)
        .padding(.leading, 4)
        .clipped()
        .background(ConsoleTheme.bg)
    }

    private func arrangementStripState(_ id: String) -> ChannelStripState {
        if let strip = store.sync.strip(for: id) { return strip }
        if let track = store.tracks.first(where: { $0.id == id }) {
            return ChannelStripState.make(
                trackID: track.id,
                number: 1,
                name: track.name,
                hex: track.hex,
                type: track.id == "trk-master" ? .master : (track.kind == .instrument ? .instrument : .audio),
                stereo: track.stereo,
                instrument: track.kind == .instrument
            )
        }
        return ChannelStripState.make(trackID: id, number: 1, name: "Channel", hex: "38BDF8", type: .audio, stereo: false, instrument: false)
    }

    private var songGrid: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.displaySongTitle)
                    .font(.title3.weight(.semibold))
                Spacer()
                Button("Blank session") { store.blankProject() }
                    .buttonStyle(ChipStyle(on: false, tint: .white))
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                settingCell("BPM") {
                    HStack {
                        Button("−") { store.nudgeTempo(-1) }.buttonStyle(.plain)
                        Text("\(store.bpm)")
                            .font(.title2.weight(.semibold).monospacedDigit())
                            .frame(maxWidth: .infinity)
                        Button("+") { store.nudgeTempo(1) }.buttonStyle(.plain)
                    }
                }
                settingCell("SONG") {
                    TextField("Song title", text: $store.songTitle)
                        .font(.body.weight(.semibold))
                }
                settingCell("KEY") {
                    Picker("Key", selection: $store.tuneKey) {
                        ForEach(CoachCatalog.roots, id: \.self, content: Text.init)
                    }
                    .labelsHidden()
                }
                settingCell("SCALE") {
                    Picker("Scale", selection: $store.tuneScale) {
                        ForEach(CoachCatalog.scales, id: \.self, content: Text.init)
                    }
                    .labelsHidden()
                }
                settingCell("CLICK") {
                    Toggle(store.clickOn ? "On" : "Off", isOn: $store.clickOn)
                        .font(.body.weight(.semibold))
                        .tint(.coachAmber)
                }
                settingCell("CLICK LEVEL") {
                    SSLSlider(value: $store.clickGain, range: 0...1, tint: .coachAmber)
                }
                settingCell("LOOP") {
                    Toggle(store.loopOn ? "On" : "Off", isOn: $store.loopOn)
                        .font(.body.weight(.semibold))
                        .tint(.coachSky)
                }
                settingCell("COUNT-IN") {
                    HStack(spacing: 6) {
                        ForEach([1, 2, 4], id: \.self) { bars in
                            let on = store.countInBars == bars
                            Button(bars == 1 ? "1 Bar" : "\(bars) Bars") { store.countInBars = bars }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(on ? .black : .white.opacity(0.7))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(on ? Color.coachRose : Color.white.opacity(0.08), in: Capsule())
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func settingCell<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.55))
            content()
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var shownPlayhead: Double { scrubBar ?? store.playhead }
    private var barWidth: CGFloat { barZoom }
    private let minBarZoom: CGFloat = 10

    private var timeline: some View {
        VStack(spacing: 0) {
            // Toolbar chrome — never under file-drop / lane overlays.
            VStack(spacing: 0) {
                // Section chips only — Upload / Section / tools moved to studioMenu above.
                ArrangementSignatureBar()
                if let clipMenuID, let hit = clipMenuTarget(clipMenuID) {
                    clipActionBar(track: hit.0, clip: hit.1)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }

            ScrollView(.vertical, showsIndicators: true) {
                HStack(alignment: .top, spacing: 0) {
                    if showTrackRail || rollTrackID != nil {
                        VStack(spacing: 0) {
                            if showTrackRail {
                                Image("BAnner")
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: laneLabelWidth, height: rowHeight)
                                    .clipped()
                                    .allowsHitTesting(false)
                                ForEach(timelineTracks) { track in
                                    laneLabel(track)
                                    Rectangle().fill(.white.opacity(0.06)).frame(height: 1)
                                }
                            } else {
                                Color.clear.frame(height: tracksBlockHeight)
                            }
                            if let rollTrackID {
                                HStack {
                                    Text("EDIT")
                                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                                        .foregroundStyle(Color.coachSky)
                                    Spacer()
                                    HardwareClick { focusEditorTrackID = nil } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 11, weight: .bold))
                                            .frame(width: 28, height: 28)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .frame(height: 28)
                                ArrangeKeyColumn(trackID: rollTrackID, height: 220)
                                    .frame(height: 220)
                            }
                        }
                        .frame(width: showTrackRail ? laneLabelWidth : 92)
                        .padding(.leading, 8)
                        // Keep track labels clickable — do not raise above the lane hit targets.
                    }
                    ScrollView(.horizontal, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 0) {
                            ruler
                            ForEach(timelineTracks) { track in
                                timelineLane(track)
                                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                            }
                            if let rollTrackID {
                                Color.clear.frame(height: 28)
                                ArrangeRollGrid(trackID: rollTrackID, barWidth: barWidth, height: 220, showsPlayhead: false) { clipID, _ in
                                    clipMenuID = clipID
                                }
                                .frame(height: 220)
                            }
                        }
                        .frame(width: laneWidth, alignment: .leading)
                        .overlay { arrangementOverlay }
                        .animation(nil, value: store.songBars)
                        .transaction { txn in
                            if barDragStart != nil { txn.disablesAnimations = true }
                        }
                        // SwiftUI drop only — AppKit ArrangementFileDrop as a background was eating track clicks.
                        .onDrop(of: arrangementDropTypes, isTargeted: $audioDropHover, perform: arrangementDrop(providers:))
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .coordinateSpace(name: "arrangeViewport")
                    .contentMargins(.horizontal, 0, for: .scrollContent)
                    .defaultScrollAnchor(.leading)
                    // Pinch must not own clicks — simultaneous keeps track / ruler hits alive on macOS.
                    .simultaneousGesture(arrangementZoom)
                }
                .coordinateSpace(name: "studioArrange")
                .overlay {
                    if store.arrangeTool == .lasso || lassoBox != nil {
                        studioLassoLayer
                    }
                }
            }
            // Only lasso owns the surface — never freeze tracks/timeline on a stuck fader grab.
            .scrollDisabled(store.arrangeTool == .lasso)
            .contentMargins(0, for: .scrollContent)
        }
        .background(Color(red: 13/255, green: 17/255, blue: 26/255))
        .overlay {
            if audioDropHover {
                dropPreviewCard
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            store.releaseControl()
            store.arrangeTool = .arrow
            showTrackRail = true
            lassoBox = nil
        }
        .onChange(of: store.subview) { _, _ in
            store.releaseControl()
        }
        .onDisappear {
            store.releaseControl()
        }
    }

    private var arrangementAudioTypes: [UTType] {
        var types: [UTType] = [.audio, .wav, .mp3, .aiff, .mpeg4Audio]
        for ext in ["aif", "caf", "flac", "aac", "m4a", "mp4"] {
            if let type = UTType(filenameExtension: ext) { types.append(type) }
        }
        return types
    }

    private var arrangementDropTypes: [UTType] {
        var types = arrangementAudioTypes + [.fileURL, .audio, .data, .item]
        if let mpeg = UTType(filenameExtension: "m4a") { types.append(mpeg) }
        return types
    }

    private var dropPreviewCard: some View {
        let staged = store.pendingArrangementAudio
        let names = staged.map(\.displayName)
        let title = names.isEmpty ? (dropPreview.first ?? "Audio file") : names.joined(separator: ", ")
        return VStack(alignment: .leading, spacing: 8) {
            Text(audioDropHover ? "Drop to add" : "Audio ready")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.coachSky.opacity(0.85))
                    .frame(width: max(96, barWidth * 4), height: 36)
                    .overlay(alignment: .leading) {
                        Text(title)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(.black)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                    }
                if staged.isEmpty == false {
                    Text(staged.map { Self.clock($0.seconds) }.joined(separator: "  "))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
        }
        .padding(12)
        .background(Color(red: 16/255, green: 20/255, blue: 30/255).opacity(0.92), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.coachAmber, lineWidth: 1.5))
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func arrangementDrop(providers: [NSItemProvider]) -> Bool {
        guard providers.isEmpty == false else { return false }
        let hinted = providers.compactMap(\.suggestedName).filter { $0.isEmpty == false }
        dropPreview = hinted.isEmpty ? ["Audio file"] : hinted
        let box = ArrangementDropBox()
        let group = DispatchGroup()
        for provider in providers {
            group.enter()
            let gate = DropOnce()
            let finish: (URL?) -> Void = { url in
                guard gate.take() else { return }
                if let url { box.add(url) }
                group.leave()
            }
            Self.loadDroppedFile(provider, done: finish)
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { finish(nil) }
        }
        let urls = box
        group.notify(queue: .main) {
            let found = urls.urls
            Task { @MainActor in
                dropPreview = []
                audioDropHover = false
                if found.isEmpty {
                    store.flash("Could not read that file. Use wav, mp3, aiff, or m4a.")
                } else {
                    store.importArrangementFiles(found)
                    for url in found { try? FileManager.default.removeItem(at: url) }
                }
            }
        }
        return true
    }

    private static func loadDroppedFile(_ provider: NSItemProvider, done: @escaping (URL?) -> Void) {
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                if let url = fileURL(from: item) {
                    done(readableCopy(of: url))
                } else {
                    loadAudioFile(provider, done: done)
                }
            }
            return
        }
        loadAudioFile(provider, done: done)
    }

    /// Copies inside the provider callback. File-representation URLs disappear when that callback returns.
    private static func loadAudioFile(_ provider: NSItemProvider, done: @escaping (URL?) -> Void) {
        let candidates = [UTType.audio.identifier, UTType.wav.identifier, UTType.mp3.identifier, UTType.aiff.identifier, UTType.data.identifier]
        if let id = candidates.first(where: { provider.hasItemConformingToTypeIdentifier($0) }) {
            provider.loadFileRepresentation(forTypeIdentifier: id) { url, _ in
                if let url {
                    done(readableCopy(of: url))
                } else {
                    loadObjectURL(provider) { found in
                        done(found.flatMap { readableCopy(of: $0) })
                    }
                }
            }
            return
        }
        loadObjectURL(provider) { url in
            done(url.flatMap { readableCopy(of: $0) })
        }
    }

    private static func loadObjectURL(_ provider: NSItemProvider, done: @escaping (URL?) -> Void) {
        guard provider.canLoadObject(ofClass: URL.self) else {
            done(nil)
            return
        }
        _ = provider.loadObject(ofClass: URL.self) { object, _ in
            done(object)
        }
    }

    private static func fileURL(from item: NSSecureCoding?) -> URL? {
        if let url = item as? URL { return url }
        if let url = item as? NSURL { return url as URL }
        if let data = item as? Data {
            if let url = URL(dataRepresentation: data, relativeTo: nil) { return url }
            var stale = false
            #if os(macOS)
            let bookmarkOptions: URL.BookmarkResolutionOptions = [.withSecurityScope]
            #else
            let bookmarkOptions: URL.BookmarkResolutionOptions = []
            #endif
            if let url = try? URL(resolvingBookmarkData: data, options: bookmarkOptions, relativeTo: nil, bookmarkDataIsStale: &stale) {
                return url
            }
            if let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), text.isEmpty == false {
                if text.hasPrefix("file:") { return URL(string: text) }
                if text.hasPrefix("/") { return URL(fileURLWithPath: text) }
            }
        }
        if let string = item as? String {
            let text = string.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.hasPrefix("file:") { return URL(string: text) }
            if text.hasPrefix("/") { return URL(fileURLWithPath: text) }
            return URL(string: text)
        }
        return nil
    }

    private static func readableCopy(of url: URL) -> URL? {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.isEmpty ? "wav" : url.pathExtension
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("rmc-drop-\(UUID().uuidString).\(ext)")
        if FileManager.default.fileExists(atPath: temp.path) {
            try? FileManager.default.removeItem(at: temp)
        }
        if (try? FileManager.default.copyItem(at: url, to: temp)) != nil {
            return temp
        }
        if let data = try? Data(contentsOf: url) {
            do {
                try data.write(to: temp, options: .atomic)
                return temp
            } catch {
                return nil
            }
        }
        return nil
    }

    private var timelineTracks: [DawTrack] {
        store.studioArrangementTracks
    }

    private var laneWidth: CGFloat { CGFloat(max(1, store.songBars)) * barWidth }

    private var tracksBlockHeight: CGFloat {
        let rows = timelineTracks.reduce(CGFloat(0)) { partial, track in
            partial + rowHeight + (track.showAutomation ? automationLaneHeight : 0) + 1
        }
        return rowHeight + rows
    }

    /// Double-click MIDI/instrument track opens a full-width mini editor under the arrangement.
    private var rollTrackID: String? {
        guard let id = focusEditorTrackID else { return nil }
        guard id != "trk-master" else { return nil }
        return store.tracks.contains { $0.id == id } ? id : nil
    }

    private func openTrackEditor(_ track: DawTrack) {
        #if os(macOS)
        guard track.kind == .instrument || track.id == "trk-piano" || track.id.hasPrefix("trk-inst-") else { return }
        store.pickTrack(track.id)
        focusEditorTrackID = track.id
        #else
        store.noteEditTrackID = track.id
        #endif
    }

    private var arrangementOverlay: some View {
        ZStack(alignment: .topLeading) {
            if showGrid {
                Canvas { context, size in
                    let bars = max(1, store.songBars)
                    for bar in 0...bars {
                        let x = CGFloat(bar) * barWidth
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: 0))
                        line.addLine(to: CGPoint(x: x, y: size.height))
                        let strong = bar % 4 == 0
                        context.stroke(line, with: .color(.white.opacity(strong ? 0.22 : 0.08)), lineWidth: strong ? 1 : 0.5)
                        if bar < bars, barWidth >= 20 {
                            for beat in 1..<4 {
                                let bx = x + CGFloat(beat) * barWidth / 4
                                var beatLine = Path()
                                beatLine.move(to: CGPoint(x: bx, y: 0))
                                beatLine.addLine(to: CGPoint(x: bx, y: size.height))
                                context.stroke(beatLine, with: .color(.white.opacity(0.05)), lineWidth: 0.5)
                            }
                        }
                    }
                }
            }
            cycleShade
            LivePlayheadLine(barWidth: barWidth, scrub: scrubBar, limit: laneWidth)
                .shadow(color: Color(red: 0/255, green: 191/255, blue: 222/255).opacity(0.8), radius: 4)
        }
        // Paint-only — never steal track / clip / ruler clicks.
        .allowsHitTesting(false)
    }

    private var barSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("\(store.songBars)")
                    .font(.system(size: 56, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity)
                Text("bars in this song")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity)
                Slider(
                    value: Binding(
                        get: { Double(store.songBars) },
                        set: { store.setSongBars(Int($0.rounded())) }
                    ),
                    in: 4...128,
                    step: 1
                )
                .tint(Color.coachAmber)
                Text("Drag from 4 to 128 bars. That keeps the grid quick.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                HStack(spacing: 12) {
                    barStep("−1", -1)
                    barStep("+1", 1)
                    barStep("−4", -4)
                    barStep("+4", 4)
                }
                HStack(spacing: 12) {
                    barStep("−8", -8)
                    barStep("+8", 8)
                    barStep("16", 16 - store.songBars)
                    barStep("32", 32 - store.songBars)
                }
                Text("The arrangement starts at bar 0. Taking bars away trims clips that run past the new end.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
            }
            .padding(24)
            .background(Color.coachCard)
            .navigationTitle("Song length")
            .coachInlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showBars = false }
                }
            }
        }
        .coachPresentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear {
            if store.songBars > 128 { store.setSongBars(128) }
        }
    }

    private func barStep(_ title: String, _ delta: Int) -> some View {
        Button(title) { store.extendSong(by: delta) }
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .foregroundStyle(.white)
            .buttonStyle(.plain)
    }

    private var ruler: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 16) // section + cycle overlays sit here
            Color.clear.frame(height: 16)
            HStack(spacing: 0) {
                ForEach(0..<max(1, store.songBars), id: \.self) { bar in
                    Text(showsBarNumber(bar) ? "\(bar)" : "")
                        .font(.system(size: 12, weight: bar % 4 == 0 ? .semibold : .regular, design: .rounded))
                        .lineLimit(1)
                        .foregroundStyle(bar % 4 == 0 ? .white : .white.opacity(0.4))
                        .padding(.leading, 2)
                        .frame(width: barWidth, height: rowHeight - 32, alignment: .topLeading)
                }
            }
            .frame(width: laneWidth, alignment: .leading)
            .allowsHitTesting(false)
        }
        .frame(width: laneWidth, height: rowHeight, alignment: .topLeading)
        .background(Color.white.opacity(0.03))
        .contentShape(Rectangle())
        // AppKit scrub — nested ScrollViews swallow SwiftUI DragGesture on macOS.
        .macPlayheadScrub(
            onScrub: { point in
                store.releaseControl()
                let target = bar(at: point.x)
                scrubBar = target
                store.playhead = target
            },
            onEnded: {
                let target = scrubBar ?? store.playhead
                scrubBar = nil
                store.seekArrangement(to: target)
            }
        )
        .overlay(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                SongSectionLane(barWidth: barWidth, bars: store.songBars, originBar: 1)
                cycleRuler
            }
        }
        .overlay(alignment: .trailing) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color.coachAmber)
                .frame(width: 14, height: rowHeight - 16)
                .padding(.trailing, 1)
                .contentShape(Rectangle())
                .help("Drag to add or remove bars")
                .highPriorityGesture(barLengthDrag)
        }
        .coordinateSpace(name: "cycleLane")
        .animation(nil, value: store.songBars)
    }

    private var barLengthDrag: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named("arrangeViewport"))
            .onChanged { value in
                store.releaseControl()
                if barDragStart == nil {
                    barDragStart = store.songBars
                    store.remember()
                }
                let delta = Int((value.translation.width / max(barWidth, 1)).rounded())
                store.setSongBars((barDragStart ?? store.songBars) + delta, recordUndo: false, adjustClips: false)
            }
            .onEnded { _ in
                let origin = barDragStart ?? store.songBars
                barDragStart = nil
                store.finishSongBarsDrag(from: origin)
            }
    }

    private var studioLassoLayer: some View {
        ZStack(alignment: .topLeading) {
            if store.arrangeTool == .lasso {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(studioLasso)
            }
            if let lassoBox {
                Rectangle()
                    .stroke(Color.coachAmber, lineWidth: 1)
                    .background(Color.coachAmber.opacity(0.12))
                    .frame(width: lassoBox.width, height: lassoBox.height)
                    .offset(x: lassoBox.minX, y: lassoBox.minY)
                    .allowsHitTesting(false)
            }
        }
    }

    private var studioLasso: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("studioArrange"))
            .onChanged { value in
                let rect = CGRect(
                    x: min(value.startLocation.x, value.location.x),
                    y: min(value.startLocation.y, value.location.y),
                    width: abs(value.location.x - value.startLocation.x),
                    height: abs(value.location.y - value.startLocation.y)
                )
                lassoBox = rect
                let tracks = timelineTracks
                var ids = Set<String>()
                for (index, track) in tracks.enumerated() {
                    let top = rowHeight + CGFloat(index) * (rowHeight + 1)
                    let bottom = top + rowHeight
                    if bottom >= rect.minY, top <= rect.maxY { ids.insert(track.id) }
                }
                store.arrangeSelection = ids
                if let first = tracks.first(where: { ids.contains($0.id) }) {
                    store.selectedTrackId = first.id
                }
            }
            .onEnded { _ in lassoBox = nil }
    }

    private var cycleShade: some View {
        let x = CGFloat(store.loopStart - 1) * barWidth
        let w = CGFloat(store.loopBars) * barWidth
        return ZStack(alignment: .topLeading) {
            Rectangle()
                .fill((store.loopOn ? Color(red: 242/255, green: 162/255, blue: 44/255) : Color.white).opacity(store.loopOn ? 0.22 : 0.04))
                .frame(width: max(8, w))
                .offset(x: x)
            Rectangle()
                .fill(store.loopOn ? Color.coachSky : Color.white.opacity(0.35))
                .frame(width: 2)
                .offset(x: x)
            Rectangle()
                .fill(store.loopOn ? Color.coachSky : Color.white.opacity(0.35))
                .frame(width: 2)
                .offset(x: x + max(8, w) - 2)
        }
        .allowsHitTesting(false)
    }

    private var cycleRuler: some View {
        let x = CGFloat(store.loopStart - 1) * barWidth
        let w = max(28, CGFloat(store.loopBars) * barWidth)
        return ZStack(alignment: .topLeading) {
            Color.white.opacity(0.04)
            RoundedRectangle(cornerRadius: 3)
                .fill(store.loopOn ? Color.coachSky : Color.white.opacity(0.28))
                .frame(width: w, height: 12)
                .offset(x: x, y: 2)
            cycleHandles
                .frame(width: w, height: 16)
                .offset(x: x)
        }
        .frame(width: laneWidth, height: 16, alignment: .topLeading)
    }

    private var cycleHandles: some View {
        HStack(spacing: 0) {
            Color.clear
                .contentShape(Rectangle())
                .frame(width: 18)
                .highPriorityGesture(cycleEdgeDrag(leading: true))
            Color.clear
                .contentShape(Rectangle())
                .frame(maxWidth: .infinity)
                .highPriorityGesture(cycleMoveDrag())
            Color.clear
                .contentShape(Rectangle())
                .frame(width: 18)
                .highPriorityGesture(cycleEdgeDrag(leading: false))
        }
    }

    private func cycleMoveDrag() -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("cycleLane"))
            .onChanged { value in
                if cycleCapture == nil { cycleCapture = (store.loopStart, store.loopBars) }
                guard let base = cycleCapture else { return }
                let delta = Double((value.location.x - value.startLocation.x) / max(barWidth, 1))
                store.setLoop(start: base.0 + delta, bars: base.1)
            }
            .onEnded { _ in cycleCapture = nil }
    }

    private func cycleEdgeDrag(leading: Bool) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("cycleLane"))
            .onChanged { value in
                if cycleCapture == nil { cycleCapture = (store.loopStart, store.loopBars) }
                guard let base = cycleCapture else { return }
                let bar = 1 + Double(value.location.x / max(barWidth, 1))
                if leading {
                    let end = base.0 + base.1
                    store.setLoop(start: bar, bars: end - bar)
                } else {
                    store.setLoop(start: base.0, bars: bar - base.0)
                }
            }
            .onEnded { _ in cycleCapture = nil }
    }

    private var playheadDrag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                store.releaseControl()
                // Update playhead only — resumeArrangement on every tick stalls the drag.
                let target = bar(at: value.location.x)
                scrubBar = target
                store.playhead = target
            }
            .onEnded { value in
                let target = bar(at: value.location.x)
                scrubBar = nil
                store.seekArrangement(to: target)
            }
    }

    private func bar(at x: CGFloat) -> Double {
        let raw = 1 + Double(x / barWidth)
        return min(Double(max(1, store.songBars)) + 0.99, max(1, raw))
    }

    private func showsBarNumber(_ bar: Int) -> Bool {
        if bar == 0 || barWidth >= 32 { return true }
        if barWidth >= 16 { return bar % 4 == 0 }
        return bar % 8 == 0
    }

    /// Pinch scales the bars. Clips and the playhead stay on the same musical position.
    private var arrangementZoom: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if !pinching {
                    pinching = true
                    pinchBase = barZoom
                }
                barZoom = min(maxBarZoom, max(minBarZoom, pinchBase * value.magnification))
            }
            .onEnded { value in
                barZoom = min(maxBarZoom, max(minBarZoom, pinchBase * value.magnification))
                pinchBase = barZoom
                pinching = false
            }
    }

    /// Track and bar size stay inside the arrangement. The page around it does not move.
    private var arrangementZoomControls: some View {
        HStack(spacing: 4) {
            zoomButton("minus") { trackZoom = max(0.7, trackZoom - 0.15) }
            Text("Tracks")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
            zoomButton("plus") { trackZoom = min(2.6, trackZoom + 0.15) }
            zoomButton("minus.magnifyingglass") { barZoom = max(minBarZoom, barZoom / 1.25) }
            Text("Bars")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
            zoomButton("plus.magnifyingglass") { barZoom = min(maxBarZoom, barZoom * 1.25) }
        }
    }

    private func zoomButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        PressClick(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    private var rowHeight: CGFloat { 64 * trackZoom }
    private var automationLaneHeight: CGFloat { 58 }
    private var laneLabelWidth: CGFloat { 318 }

    private func trackStackHeight(_ track: DawTrack) -> CGFloat {
        rowHeight + (track.showAutomation ? automationLaneHeight : 0)
    }

    private func laneCard(_ track: DawTrack) -> some View {
        ArrangementTrackCardView(
            track: track,
            selected: store.selectedTrackId == track.id,
            isRenaming: renamingID == track.id,
            renameDraft: $renameDraft,
            nameFocused: $laneNameFocused,
            onCommitName: { finishRename(track.id) },
            onStartRename: { beginLaneRename(track) }
        )
        .padding(.leading, track.parentId == nil ? 4 : 18)
        .padding(.trailing, 4)
        .frame(width: laneLabelWidth - 8, height: rowHeight, alignment: .leading)
        .padding(.horizontal, 4)
        .clipped()
    }

    private func beginLaneRename(_ track: DawTrack) {
        if let id = renamingID, id != track.id { finishRename(id) }
        store.pickTrack(track.id)
        renameDraft = track.name
        renamingID = track.id
        laneNameFocused = true
    }

    private func laneLabel(_ track: DawTrack) -> some View {
        VStack(spacing: 0) {
            laneCard(track)
            if track.showAutomation {
                HStack(spacing: 6) {
                    Image(systemName: store.automationKind.symbol)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.coachSky)
                    Text(store.automationKind == .effect ? "\(store.automationKind.rawValue) · \(track.automationFX.rawValue)" : store.automationKind.rawValue)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                    Spacer(minLength: 0)
                    TimelineView(.periodic(from: .now, by: 1.0 / 15.0)) { _ in
                        Text(automationReadout(track))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.coachSky)
                    }
                }
                .padding(.horizontal, 10)
                .frame(width: laneLabelWidth, height: automationLaneHeight, alignment: .leading)
                .background(Color.coachSky.opacity(0.08))
            }
        }
        .frame(width: laneLabelWidth, height: trackStackHeight(track), alignment: .top)
        .contentShape(Rectangle())
        .background(store.arrangeSelection.contains(track.id) ? Color.coachAmber.opacity(0.14) : (store.selectedTrackId == track.id ? Color.white.opacity(0.06) : Color.clear))
        .macLaneHit(
            onClick: {
                store.releaseControl()
                store.selectedClipId = nil
                store.pickTrack(track.id)
            },
            onDoubleClick: {
                store.releaseControl()
                openTrackEditor(track)
            }
        )
        .overlay(alignment: .trailing) {
            if store.arrangeTool == .move, track.id != "trk-master" {
                HStack(spacing: 2) {
                    Button { store.moveTrack(track.id, up: true) } label: {
                        Image(systemName: "arrow.up").font(.system(size: 11, weight: .bold)).frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                    Button { store.moveTrack(track.id, up: false) } label: {
                        Image(systemName: "arrow.down").font(.system(size: 11, weight: .bold)).frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(Color.coachAmber)
                .padding(.trailing, 4)
            }
        }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                store.releaseControl()
                openTrackEditor(track)
            }
        )
        .highPriorityGesture(
            TapGesture().onEnded {
                store.releaseControl()
                store.selectedClipId = nil
                store.pickTrack(track.id)
            }
        )
        .contextMenu {
            Button("Edit") { store.noteEditTrackID = track.id }
            Button("Open Mini Editor") { openTrackEditor(track) }
            Button("Duplicate") { store.duplicateLoop(trackID: track.id) }
            Button(track.mute ? "Unmute" : "Mute") { store.toggleArrangementMute(track.id) }
            Button(track.showAutomation ? "Close Automation" : "Open Automation") { store.toggleTrackAutomation(track.id) }
            Menu("Track Color") {
                ForEach(["38BDF8", "FF375F", "F59E0B", "A855F7", "10B981", "F472B6", "FFFFFF", "94A3B8"], id: \.self) { hex in
                    Button {
                        store.setTrackColor(track.id, hex: hex)
                    } label: {
                        Label(hex, systemImage: track.hex == hex ? "checkmark.circle.fill" : "circle.fill")
                    }
                }
            }
            if track.id != "trk-master" {
                Button("Delete Track", role: .destructive) { store.deleteTrack(track.id) }
            }
        }
    }

    private func automationReadout(_ track: DawTrack) -> String {
        let value = store.automationValue(trackID: track.id, kind: store.automationKind, at: store.playhead)
        switch store.automationKind {
        case .volume:
            let db = track.faderDb + 20 * log10(max(0.0001, value))
            return String(format: "%+.1f dB", db)
        case .speed:
            return String(format: "%.2fx", 0.5 + value)
        case .effect:
            return "\(Int(value * 100))%"
        }
    }

    private func clipMenuTarget(_ id: String) -> (DawTrack, DawClip)? {
        for track in store.tracks {
            if let clip = track.clips.first(where: { $0.id == id }) {
                return (track, clip)
            }
        }
        return nil
    }

    private func clipActionBar(track: DawTrack, clip: DawClip) -> some View {
        HStack(spacing: 6) {
            if clip.fileName != nil {
                clipAction("Duplicate", "plus.square.on.square") {
                    store.duplicateClip(trackID: track.id, clipID: clip.id)
                    clipMenuID = nil
                }
            }
            clipAction("Delete", "trash") {
                store.deleteClip(trackID: track.id, clipID: clip.id)
                clipMenuID = nil
            }
            clipAction(track.mute ? "Muted" : "Mute", "speaker.slash") {
                store.updateTrack(track.id) { $0.mute.toggle() }
            }
            if clip.fileName != nil || clip.notes.isEmpty == false {
                clipAction(clip.looped ? "Loop on" : "Loop", "repeat") {
                    store.loopClipToEnd(trackID: track.id, clipID: clip.id)
                }
                clipAction("Split", "scissors") {
                    store.splitClipAtPlayhead(trackID: track.id, clipID: clip.id)
                }
            }
            if let noteID = store.selectedNoteId, clip.notes.contains(where: { $0.id == noteID }) {
                clipAction("Delete hit", "trash") {
                    store.deleteNote(trackID: track.id, clipID: clip.id, noteID: noteID)
                    clipMenuID = nil
                }
            }
            if track.kind == .instrument || track.parentId != nil || clip.notes.isEmpty == false {
                Menu {
                    Button("1/4") { store.quantize(trackID: track.id, clipID: clip.id, division: 4) }
                    Button("1/8") { store.quantize(trackID: track.id, clipID: clip.id, division: 8) }
                    Button("1/16") { store.quantize(trackID: track.id, clipID: clip.id, division: 16) }
                    Button("1/32") { store.quantize(trackID: track.id, clipID: clip.id, division: 32) }
                } label: {
                    Label("Quantize", systemImage: "squareshape.split.3x3")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                }
            }
            Button { clipMenuID = nil } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .padding(6)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .buttonStyle(.plain)
        }
        .padding(4)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func clipAction(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }

    private func finishRename(_ id: String) {
        store.renameTrack(id, to: renameDraft)
        renamingID = nil
    }

    private func timelineLane(_ track: DawTrack) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .leading) {
                if showGrid {
                    HStack(spacing: 0) {
                        ForEach(0..<max(1, store.songBars), id: \.self) { bar in
                            Rectangle()
                                .fill(Color.white.opacity(bar % 4 == 0 ? 0.1 : 0.04))
                                .frame(width: 1)
                                .frame(width: barWidth, alignment: .leading)
                        }
                    }
                    .allowsHitTesting(false)
                }
                ForEach(track.clips) { clip in
                    TimelineClip(
                        clip: clip,
                        color: track.color,
                        barWidth: barWidth,
                        rowHeight: rowHeight,
                        fileURL: store.mediaURL(for: clip),
                        selected: store.selectedClipId == clip.id,
                        held: clipMenuID == clip.id,
                        laneSpace: "lane-\(track.id)"
                    ) {
                        store.selectedTrackId = track.id
                        store.selectedClipId = clip.id
                        clipMenuID = clip.id
                    } onMove: { start in
                        store.moveClip(trackID: track.id, clipID: clip.id, startBar: start)
                    } onHold: {
                        store.selectedTrackId = track.id
                        store.selectedClipId = clip.id
                        clipMenuID = clip.id
                    } onResize: { length in
                        store.resizeClip(trackID: track.id, clipID: clip.id, lenBars: length)
                    } onTrimStart: { bar in
                        store.trimClipEdge(trackID: track.id, clipID: clip.id, edgeStart: bar)
                    } onTrimEnd: { bar in
                        store.trimClipEdge(trackID: track.id, clipID: clip.id, edgeEnd: bar)
                    } onEditBegan: {
                        store.beginArrangementEdit()
                    } onEditEnded: {
                        store.endArrangementEdit()
                    } onSelectNote: { noteID in
                        store.selectedTrackId = track.id
                        store.selectedClipId = clip.id
                        store.selectedNoteId = noteID
                        clipMenuID = clip.id
                    } onMoveNote: { noteID, start in
                        store.moveNote(trackID: track.id, clipID: clip.id, noteID: noteID, startBar: start)
                    } onFinishNote: {
                        store.finishNoteEdit(trackID: track.id, clipID: clip.id)
                    }
                }
            }
            .frame(width: laneWidth, height: rowHeight, alignment: .leading)
            .clipped()
            .contentShape(Rectangle())
            .coordinateSpace(name: "lane-\(track.id)")
            .background(store.arrangeSelection.contains(track.id) ? Color.coachAmber.opacity(0.1) : (store.selectedTrackId == track.id ? Color.white.opacity(0.08) : Color.clear))
            .macLaneHit(
                onClick: {
                    store.releaseControl()
                    store.pickTrack(track.id)
                },
                onDoubleClick: {
                    store.releaseControl()
                    openTrackEditor(track)
                }
            )
            .onTapGesture(count: 2) {
                store.releaseControl()
                openTrackEditor(track)
            }
            .onTapGesture {
                store.releaseControl()
                store.pickTrack(track.id)
            }
            .contextMenu {
                Button("Edit") { store.noteEditTrackID = track.id }
                Button("Open Mini Editor") { openTrackEditor(track) }
                Menu("Track Color") {
                    ForEach(["38BDF8", "FF375F", "F59E0B", "A855F7", "10B981", "F472B6", "FFFFFF", "94A3B8"], id: \.self) { hex in
                        Button { store.setTrackColor(track.id, hex: hex) } label: {
                            Label(hex, systemImage: track.hex == hex ? "checkmark.circle.fill" : "circle.fill")
                        }
                    }
                }
                if track.id != "trk-master" {
                    Button("Delete Track", role: .destructive) { store.deleteTrack(track.id) }
                }
            }
            if track.showAutomation {
                ArrangeAutomationLane(
                    track: track,
                    kind: store.automationKind,
                    barWidth: barWidth,
                    songBars: store.songBars,
                    baseline: store.automationBaseline(for: store.automationKind),
                    height: automationLaneHeight
                )
            }
        }
        .frame(width: laneWidth, height: trackStackHeight(track), alignment: .top)
    }

    private var mixer: some View {
        RMCMixerConsoleView()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(red: 13/255, green: 17/255, blue: 26/255))
    }

    private var liveVocals: [DawTrack] {
        store.tracks.filter { $0.kind == .vocal && $0.id != "trk-master" && $0.id != "trk-rmpad" }
    }

    private var tuner: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 12.0)) { _ in
            tunerBody
        }
        .onAppear {
            if liveVocals.contains(where: { $0.id == store.selectedTrackId }) {
                store.applyTune(to: store.selectedTrackId)
            }
        }
    }

    private var tunerBody: some View {
        @Bindable var store = store
        let target = store.meter.hz > 55
            ? PitchMath.corrected(hz: store.meter.hz, root: store.tuneKey, scale: store.tuneScale, retuneMs: store.retuneMs, formant: store.formant)
            : 0
        return VStack(alignment: .leading, spacing: 10) {
            Text("TRACKS")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))
            if liveVocals.isEmpty {
                Text("No live vocal tracks")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(liveVocals) { track in
                            Button {
                                store.pickTrack(track.id)
                                store.applyTune(to: track.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.name)
                                        .font(.system(size: 12, weight: .semibold))
                                        .lineLimit(1)
                                    Text(track.tuned ? "Autotune" : "Vocal")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(track.tuned ? Color.coachRose : .white.opacity(0.45))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(store.selectedTrackId == track.id ? Color.coachRose.opacity(0.18) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(store.selectedTrackId == track.id ? Color.coachRose.opacity(0.8) : Color.white.opacity(0.08), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("KEY")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.45))
                        Picker("Key", selection: $store.tuneKey) {
                            ForEach(CoachCatalog.roots, id: \.self, content: Text.init)
                        }
                        .labelsHidden()
                    }
                    HStack {
                        Text("NOTE")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.45))
                        Text(store.meter.hz > 55 ? PitchMath.noteName(store.meter.hz) : store.tuneKey)
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.coachRose)
                        Text(store.tuneScale)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                StrengthKnob(value: store.tuneStrength) { store.tuneStrength = $0 }
                Spacer(minLength: 0)
            }
            HStack {
                Button("AUv3") { store.pitchMode = .auv3 }
                    .buttonStyle(ChipStyle(on: store.pitchMode == .auv3, tint: .coachRose))
                Button("Scale DSP") { store.pitchMode = .native }
                    .buttonStyle(ChipStyle(on: store.pitchMode == .native, tint: .coachSky))
                Spacer()
                Button("Swift") { store.showXcode = true }
                    .buttonStyle(ChipStyle(on: false, tint: .coachSky))
            }
            if liveVocals.isEmpty == false {
                HardwareCard(stroke: .coachSky.opacity(0.4)) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.meter.hz > 55 ? String(format: "IN  %.1f Hz", store.meter.hz) : "IN  —")
                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        Text(target > 55 ? String(format: "OUT %.1f Hz  %@ %@", target, store.tuneKey, store.tuneScale) : "Arm the mic to read pitch")
                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                            .foregroundStyle(Color.coachMint)
                        Waveform(seed: "pitch-\(Int(store.meter.hz))", color: .coachSky).frame(height: 28)
                    }
                }
                HStack {
                    Text("RETUNE \(store.retuneMs) ms")
                    SSLSlider(value: Binding(get: { Double(store.retuneMs) }, set: { store.retuneMs = Int($0) }), range: 0...100, tint: .coachRose)
                }
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                HStack {
                    Text("FORMANT \(store.formant) st")
                    SSLSlider(value: Binding(get: { Double(store.formant) }, set: { store.formant = Int($0) }), range: -6...6, step: 1, tint: .coachSky)
                }
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                HStack {
                    Picker("Key", selection: $store.tuneKey) {
                        ForEach(CoachCatalog.roots, id: \.self, content: Text.init)
                    }
                    Picker("Scale", selection: $store.tuneScale) {
                        ForEach(CoachCatalog.scales, id: \.self, content: Text.init)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("PLATE \(Int(store.reverb))%")
                        .foregroundStyle(.purple)
                    SSLSlider(value: $store.reverb, range: 0...100, tint: .purple)
                }
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                HStack {
                    Text(CoachCatalog.cypher[store.cypherIndex])
                        .font(.caption)
                        .lineLimit(2)
                    Button("Next") { store.cypherIndex = (store.cypherIndex + 1) % CoachCatalog.cypher.count }
                        .buttonStyle(ChipStyle(on: false, tint: .coachAmber))
                }
            }
            .padding(10)
            .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var lyrics: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 8) {
            TextField("Title", text: $store.songTitle)
                .font(.headline.weight(.heavy))
                .fieldBox()
            lyricBox("HOOK", $store.lyrics.hook)
            lyricBox("VERSE", $store.lyrics.verse1)
            lyricBox("BRIDGE", $store.lyrics.bridge)
        }
    }

    private func lyricBox(_ title: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color.coachSky)
            TextField(title, text: text, axis: .vertical)
                .lineLimit(3...6)
                .fieldBox()
        }
    }

    private var splits: some View {
        @Bindable var store = store
        let totals = store.splitTotals
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(store.takes.first.map { "Last take \($0.overall)/100" } ?? "No take yet")
                    .font(.caption.weight(.heavy))
                Spacer()
            }
            HStack {
                Text("SPLITS")
                Spacer()
                Text("M \(totals.master)% · P \(totals.pub)%")
                    .foregroundStyle(totals.valid ? Color.coachMint : Color.coachRose)
            }
            .font(.system(size: 11, weight: .heavy, design: .monospaced))
            ForEach($store.contributors) { $writer in
                HStack {
                    TextField("Name", text: $writer.name).fieldBox()
                    TextField("M", value: $writer.master, format: .number)
                        .fieldBox()
                        .frame(width: 64)
                    TextField("P", value: $writer.pub, format: .number)
                        .fieldBox()
                        .frame(width: 64)
                }
            }
            if let note = store.takes.first?.note {
                Text(note).font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(10)
        .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 14))
    }

    private var takes: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !store.takes.isEmpty {
                Text("STEMS \(store.takes.count)")
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
                ForEach(store.takes) { take in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(take.title).font(.subheadline.weight(.heavy))
                            Text("\(take.overall)/100 · \(take.durationSec)s")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(Color.coachMint)
                        }
                        Spacer()
                        if store.stemURL(take) != nil {
                            Button("Play") { store.audition(take) }
                                .buttonStyle(ChipStyle(on: false, tint: .coachSky))
                        }
                        Button("Delete") { store.deleteTake(take.id) }
                            .buttonStyle(ChipStyle(on: false, tint: .coachRose))
                    }
                    .padding(8)
                    .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private func readout(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.4))
            Text(value).font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundStyle(color)
        }
    }

    private func toggle(_ title: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 10, weight: .heavy, design: .monospaced))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(on ? Color.coachAmber : Color.black, in: RoundedRectangle(cornerRadius: 6))
            .foregroundStyle(on ? .black : .white.opacity(0.45))
            .buttonStyle(.plain)
    }

    private func mini(_ title: String, _ on: Bool, _ tint: Color, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 11, weight: .heavy, design: .monospaced))
            .frame(width: 24, height: 24)
            .background(on ? tint : .white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
            .foregroundStyle(on ? .black : .white.opacity(0.55))
            .buttonStyle(.plain)
    }
}

private func noteVelocityColor(_ velocity: Float, base: Color) -> Color {
    switch velocity {
    case 0.85...: return base
    case 0.55..<0.85: return base.opacity(0.78)
    default: return base.opacity(0.5)
    }
}

private struct NoteTick: View {
    var note: MidiNote
    var clipStart: Double
    var barWidth: CGFloat
    var rowHeight: CGFloat
    var color: Color
    var onSelect: () -> Void
    var onMove: (Double) -> Void
    var onFinish: () -> Void
    @State private var origin: Double?

    var body: some View {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(noteVelocityColor(note.velocity, base: color))
            .frame(width: max(10, CGFloat(note.lenBars) * barWidth), height: max(16, rowHeight - 30))
            .overlay(
                HStack(spacing: 2) {
                    Text(note.name)
                    if note.lenBars * barWidth > 42 {
                        Text("v\(Int(note.velocity * 127))")
                    }
                }
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .padding(.horizontal, 2)
            )
            .offset(x: max(0, CGFloat(note.startBar - clipStart) * barWidth))
            .highPriorityGesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        if origin == nil { origin = note.startBar }
                        let bars = Double(value.translation.width / max(barWidth, 1))
                        onMove((origin ?? note.startBar) + bars)
                    }
                    .onEnded { _ in
                        origin = nil
                        onFinish()
                    }
            )
            .onTapGesture(perform: onSelect)
    }
}

private struct TimelineClip: View {
    let clip: DawClip
    let color: Color
    let barWidth: CGFloat
    let rowHeight: CGFloat
    let fileURL: URL?
    let selected: Bool
    let held: Bool
    var laneSpace: String = "lane"
    let onSelect: () -> Void
    let onMove: (Double) -> Void
    let onHold: () -> Void
    let onResize: (Double) -> Void
    var onTrimStart: (Double) -> Void = { _ in }
    var onTrimEnd: (Double) -> Void = { _ in }
    var onEditBegan: () -> Void = {}
    var onEditEnded: () -> Void = {}
    var onSelectNote: (String) -> Void = { _ in }
    var onMoveNote: (String, Double) -> Void = { _, _ in }
    var onFinishNote: () -> Void = {}
    @State private var origin: Double?
    @State private var originLength: Double?
    @State private var editing = false

    private var originX: CGFloat { max(0, barWidth * (clip.startBar - 1)) }

    var body: some View {
        ZStack(alignment: .leading) {
            if fileURL != nil, clip.notes.isEmpty {
                FileWave(url: fileURL, color: color.opacity(0.95))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 6)
            }
            if clip.notes.isEmpty == false {
                ForEach(clip.notes) { note in
                    NoteTick(note: note, clipStart: clip.startBar, barWidth: barWidth, rowHeight: rowHeight, color: color) {
                        onSelectNote(note.id)
                    } onMove: { start in
                        onMoveNote(note.id, start)
                    } onFinish: {
                        onFinishNote()
                    }
                }
            }
            clipLabel
                .lineLimit(1)
                .padding(.horizontal, 6)
            if clip.looped {
                Image(systemName: "repeat")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
            .frame(width: max(36, barWidth * clip.lenBars), height: rowHeight - 12, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(held ? Color.coachSky : stroke, lineWidth: held || selected ? 1.5 : 1))
            .overlay(alignment: .leading) { edgeHandle(leading: true) }
            .overlay(alignment: .trailing) { edgeHandle(leading: false) }
            .clipped()
            // Offset only the drawn clip — do not pad the hit box across empty lane space.
            .offset(x: originX)
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.4)
                    .onEnded { _ in onHold() }
            )
            .gesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .named(laneSpace))
                    .onChanged { value in
                        if origin == nil {
                            origin = clip.startBar
                            onEditBegan()
                        }
                        let bars = Double((value.location.x - value.startLocation.x) / max(barWidth, 1))
                        onMove((origin ?? clip.startBar) + bars)
                    }
                    .onEnded { _ in
                        origin = nil
                        onEditEnded()
                    }
            )
            .onTapGesture(perform: onSelect)
    }

    private func edgeHandle(leading: Bool) -> some View {
        Color.clear
            .frame(width: 22)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(laneSpace))
                    .onChanged { value in
                        if editing == false {
                            editing = true
                            onEditBegan()
                        }
                        let bar = 1 + Double(value.location.x / max(barWidth, 1))
                        if leading { onTrimStart(bar) } else { onTrimEnd(bar) }
                    }
                    .onEnded { _ in
                        editing = false
                        onEditEnded()
                    }
            )
            .overlay {
                Image(systemName: leading ? "chevron.left" : "chevron.right")
                    .font(.system(size: 9, weight: .black))
                    .foregroundStyle(.white)
            }
    }

    private var clipLabel: Text {
        Text(clip.label).font(.system(size: 12, weight: .heavy, design: .monospaced))
    }

    private var fill: Color { color.opacity(selected ? 0.55 : 0.28) }
    private var stroke: Color { selected ? .white : color.opacity(0.85) }
}

struct ChipStyle: ButtonStyle {
    var on: Bool
    var tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(on ? tint : Color.white.opacity(0.86))
            .background(on ? tint.opacity(0.18) : Color.white.opacity(0.08), in: Capsule())
            .overlay(Capsule().stroke(on ? tint.opacity(0.85) : Color.white.opacity(0.06), lineWidth: 1))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

private func rmxDragProvider(for url: URL) -> NSItemProvider {
    let provider = NSItemProvider()
    provider.suggestedName = url.deletingPathExtension().lastPathComponent
    provider.registerObject(url as NSURL, visibility: .all)
    let type = UTType(filenameExtension: url.pathExtension)?.identifier ?? UTType.audio.identifier
    provider.registerFileRepresentation(forTypeIdentifier: type, fileOptions: [], visibility: .all) { completion in
        completion(url, true, nil)
        return nil
    }
    return provider
}

private struct RMXSoundPack: Identifiable {
    var id: String
    var name: String
    var detail: String
    var price: String
    var samples: [PadSample]
}

/// Right-side sound bank. RMPad one-shots, the user's uploads, and packs that land in the bank.
struct RMXSoundsPanel: View {
    @Environment(CoachStore.self) private var store
    var onClose: () -> Void
    @State private var tab = "RMPad"
    @State private var importLoops = false
    @State private var importPads = false
    private let tabs = ["RMPad", "Your Bank", "Packs"]
    private var previewSlot: Int { min(max(store.selectedPad, 0), max(store.padChannels.count - 1, 0)) }
    private let packs: [RMXSoundPack] = [
        RMXSoundPack(id: "drums", name: "RMX Drum Kit", detail: "Kicks, snares, claps, and hats.", price: "$12", samples: PadBank.kick.samples + PadBank.snare.samples + PadBank.clap.samples + PadBank.hat.samples),
        RMXSoundPack(id: "808", name: "808 & Bass Kit", detail: "808 basses and low drums for the arrangement.", price: "$15", samples: PadBank.bass.samples),
        RMXSoundPack(id: "perc", name: "Percussion & Metal", detail: "Rims, crashes, and open hats.", price: "$9", samples: PadBank.rim.samples + PadBank.crash.samples + PadBank.openHat.samples),
        RMXSoundPack(id: "library", name: "Open Library Loops", detail: "CC0 one-shots and percussion you can drop on a track.", price: "$0", samples: PadBank.openLibrary.samples)
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("RMXSounds")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                Spacer()
                HardwareClick(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 28, height: 28)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            HStack(spacing: 6) {
                ForEach(tabs, id: \.self) { name in
                    HardwareClick { tab = name } label: {
                        Text(name)
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundStyle(tab == name ? Color.black : Color.white.opacity(0.8))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(tab == name ? Color.coachAmber : Color.white.opacity(0.08), in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            Group {
                switch tab {
                case "Your Bank": userBank
                case "Packs": packList
                default: padList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.coachCard)
        .fileImporter(isPresented: $importLoops, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                store.importUserPadSounds(urls, kind: "loop")
            }
        }
        .fileImporter(isPresented: $importPads, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                store.importUserPadSounds(urls, kind: "pad")
            }
        }
    }

    private var padList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text("Built-in RMPad sounds. Drag one onto the arrangement, or tap to preview.")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                ForEach(PadBank.allCases.filter { $0 != .user && $0.samples.isEmpty == false }) { bank in
                    Text(bank.rawValue)
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Color.coachAmber)
                    ForEach(bank.samples) { sample in
                        soundRow(name: sample.name, fileName: sample.storedName, caption: "Drag to arrangement") {
                            store.previewPad(slot: previewSlot, fileName: sample.storedName)
                        }
                    }
                }
            }
            .padding(12)
        }
    }

    private var userBank: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HardwareClick {
                    #if os(macOS)
                    AudioFilePicker.open { store.importUserPadSounds($0, kind: "loop") }
                    #else
                    importLoops = true
                    #endif
                } label: {
                    uploadChip("Upload Loop")
                }
                .zIndex(20)
                HardwareClick {
                    #if os(macOS)
                    AudioFilePicker.open { store.importUserPadSounds($0, kind: "pad") }
                    #else
                    importPads = true
                    #endif
                } label: {
                    uploadChip("Upload RMPad")
                }
                .zIndex(20)
            }
            Text("Loops stay in this bank and drag onto the arrangement. RMPad uploads also show on the RMPad sound page.")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.55))
            if store.userPadSounds.isEmpty {
                Text("Your sound bank is empty.")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(store.userPadSounds) { sound in
                            soundRow(name: sound.name, fileName: sound.fileName, caption: sound.kind == "loop" ? "Loop · drag to arrangement" : "RMPad sound") {
                                store.previewPad(slot: previewSlot, fileName: sound.fileName)
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
    }

    private var packList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Text("Buy a pack to download its samples and loops into your sound bank. Then drag them onto the arrangement.")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                ForEach(packs) { pack in
                    let owned = pack.samples.allSatisfy { sample in
                        store.userPadSounds.contains { $0.fileName == sample.storedName }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(pack.name)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                            Spacer()
                            Text(pack.price)
                                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                                .foregroundStyle(Color.coachAmber)
                        }
                        Text(pack.detail)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.6))
                        Text("\(pack.samples.count) sounds")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.4))
                        HardwareClick {
                            store.installSoundPack(name: pack.name, samples: pack.samples)
                            tab = "Your Bank"
                        } label: {
                            Text(owned ? "In your bank" : "Buy & Download")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(owned ? Color.white.opacity(0.7) : Color.coachAmber, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(12)
        }
    }

    private func uploadChip(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .foregroundStyle(.black)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.coachAmber, in: Capsule())
    }

    private func soundRow(name: String, fileName: String, caption: String, preview: @escaping () -> Void) -> some View {
        let url = store.resolvedPadURL(fileName)
        return HStack(spacing: 8) {
            HardwareClick(action: preview) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                    Text(caption)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            if url != nil {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onDrag {
            guard let url else { return NSItemProvider() }
            return rmxDragProvider(for: url)
        }
    }
}

/// Same library as the RMPad user bank. Add copies the file in, then places it on a new arrangement track.
struct ArrangementSoundBank: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Tap a sound to put it on its own arrangement track.")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
                HardwareClick {
                    #if os(macOS)
                    AudioFilePicker.open { urls in
                        let copies = store.importUserPadSounds(urls)
                        store.importArrangementFiles(copies)
                        if copies.isEmpty == false { dismiss() }
                    }
                    #else
                    importing = true
                    #endif
                } label: {
                    Label("Add from Files", systemImage: "plus")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .padding(12)
                        .foregroundStyle(.black)
                        .background(Color.coachAmber, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                if store.userPadSounds.isEmpty {
                    Text("No sounds yet. Add wav, mp3, aiff, or m4a.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.55))
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(store.userPadSounds) { sound in
                                Button {
                                    store.placeBankSoundOnArrangement(sound)
                                    dismiss()
                                } label: {
                                    Text(sound.name)
                                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(12)
                                        .foregroundStyle(.white)
                                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Color.coachBG)
            .navigationTitle("Upload")
            .coachInlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                let copies = store.importUserPadSounds(urls)
                store.importArrangementFiles(copies)
                if copies.isEmpty == false { dismiss() }
            }
        }
    }
}

private struct StudioToggle: View {
    var system: String
    var title: String
    var on: Bool
    var tint: Color
    var action: () -> Void

    var body: some View {
        PressClick(action: action) {
            VStack(spacing: 2) {
                Image(systemName: system)
                    .font(.system(size: 15, weight: .semibold))
                Text(title)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
            }
            .frame(width: 54, height: 42)
            .foregroundStyle(on ? tint : Color.white.opacity(0.78))
            .background(tint.opacity(downTint), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var downTint: Double { on ? 0.18 : 0.06 }
}

/// Click runs primary; hold/long-press opens the menu (separate window options on Mac).
private struct StudioMenuToggle<MenuContent: View>: View {
    var system: String
    var title: String
    var on: Bool
    var tint: Color
    var primary: () -> Void
    @ViewBuilder var menu: () -> MenuContent

    var body: some View {
        Menu {
            menu()
        } label: {
            VStack(spacing: 2) {
                Image(systemName: system)
                    .font(.system(size: 15, weight: .semibold))
                Text(title)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
            }
            .frame(width: 54, height: 42)
            .foregroundStyle(on ? tint : Color.white.opacity(0.78))
            .background(on ? tint.opacity(0.18) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        } primaryAction: {
            primary()
        }
        .menuStyle(.borderlessButton)
        .buttonStyle(.plain)
    }
}

private struct MixerChannelStrip: View {
    var track: DawTrack
    var meter: MeterState
    var selected: Bool
    var height: CGFloat
    var onSelect: () -> Void
    var onFader: (Double) -> Void
    var onPan: (Double) -> Void
    var onMute: () -> Void
    var onSolo: () -> Void
    var onArm: () -> Void
    var onNotes: (String) -> Void
    var onAddInsert: (String) -> Void
    var onRemoveInsert: (String) -> Void
    var onEditInserts: () -> Void
    var onToggleAutotune: () -> Void
    var onEditAutotune: () -> Void
    var onDelete: () -> Void

    @State private var notesDraft = ""

    private var signalLive: Bool {
        max(meter.left, meter.right) > -42
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(signalLive ? Color.red : Color.red.opacity(0.18))
                    .frame(width: 10, height: 10)
                    .shadow(color: signalLive ? .red.opacity(0.9) : .clear, radius: signalLive ? 6 : 0)
                    .opacity(signalLive ? 1 : 0.55)
                Text(track.name)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(track.color)
                    .lineLimit(1)
            }
            Text(track.stereo ? "Stereo" : "Mono")
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.4))

            PanKnob(pan: track.pan, color: track.color, compact: true) { onPan($0) }

            HStack(spacing: 4) {
                stripBtn("M", track.mute, .coachAmber, onMute)
                if track.id != "trk-master" {
                    stripBtn("R", track.arm, .coachRose, onArm)
                }
                stripBtn("S", track.solo, .coachSky, onSolo)
            }

            // Mid FX insert rack
            VStack(spacing: 4) {
                HStack {
                    Text("FX")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    Button("Edit", action: onEditInserts)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color.coachSky)
                        .buttonStyle(.plain)
                }
                VStack(spacing: 3) {
                    ForEach(0..<4, id: \.self) { slot in
                        let name = track.insertFX.indices.contains(slot) ? track.insertFX[slot] : nil
                        Menu {
                            ForEach(AutomationEffect.allCases) { effect in
                                Button(effect.rawValue) { onAddInsert(effect.rawValue) }
                            }
                            if let name {
                                Divider()
                                Button("Remove \(name)", role: .destructive) { onRemoveInsert(name) }
                            }
                        } label: {
                            Text(name ?? "+ Add FX / VST")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(name == nil ? .white.opacity(0.35) : .white.opacity(0.9))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(Color.black, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                )
                        }
                    }
                }
            }
            .padding(6)
            .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            if track.kind == .vocal {
                HStack(spacing: 4) {
                    Button(action: onToggleAutotune) {
                        Text("Auto-Tune")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(track.tuned ? .black : .white.opacity(0.35))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(track.tuned ? Color.coachRose : Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .opacity(track.tuned ? 1 : 0.55)
                    Button("Edit", action: onEditAutotune)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(track.tuned ? Color.coachRose : .white.opacity(0.28))
                        .buttonStyle(.plain)
                        .disabled(track.tuned == false)
                }
            }

            StudioFader(db: track.faderDb, color: track.color, meter: meter) { onFader($0) }
                .frame(maxHeight: .infinity)

            // Notes at bottom of strip
            VStack(alignment: .leading, spacing: 2) {
                Text("NOTES")
                    .font(.system(size: 8, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
                TextField("Add note…", text: $notesDraft, axis: .vertical)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .lineLimit(2...3)
                    .textFieldStyle(.plain)
                    .padding(6)
                    .frame(minHeight: 44, maxHeight: 56, alignment: .topLeading)
                    .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .onChange(of: notesDraft) { _, value in onNotes(value) }
            }
        }
        .padding(8)
        .frame(width: 148, height: height, alignment: .top)
        .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .top) {
            Capsule()
                .fill(track.color)
                .frame(width: 40, height: 4)
                .padding(.top, 6)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(selected ? track.color.opacity(0.95) : Color.white.opacity(0.06), lineWidth: selected ? 1.5 : 1)
        )
        .onTapGesture(perform: onSelect)
        .onAppear { notesDraft = track.mixerNotes }
        .onChange(of: track.mixerNotes) { _, value in
            if notesDraft != value { notesDraft = value }
        }
        .contextMenu {
            if track.id != "trk-master" {
                Button("Delete track", role: .destructive, action: onDelete)
            }
        }
    }

    private func stripBtn(_ title: String, _ on: Bool, _ tint: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .frame(width: 26, height: 26)
                .foregroundStyle(on ? .black : .white.opacity(0.75))
                .background(on ? tint : Color.white.opacity(0.08), in: Circle())
        }
        .buttonStyle(.plain)
    }
}

private struct AutotuneEditSheet: View {
    @Environment(CoachStore.self) private var store
    var trackID: String
    var onDone: () -> Void

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section("Key / Scale") {
                    Picker("Key", selection: $store.tuneKey) {
                        ForEach(CoachCatalog.roots, id: \.self, content: Text.init)
                    }
                    Picker("Scale", selection: $store.tuneScale) {
                        ForEach(CoachCatalog.scales, id: \.self, content: Text.init)
                    }
                }
                Section("Parameters") {
                    HStack {
                        Text("Strength")
                        Slider(value: $store.tuneStrength, in: 0...100)
                        Text("\(Int(store.tuneStrength))")
                            .monospacedDigit()
                            .frame(width: 36)
                    }
                    HStack {
                        Text("Retune ms")
                        Slider(
                            value: Binding(
                                get: { Double(store.retuneMs) },
                                set: { store.retuneMs = Int($0.rounded()) }
                            ),
                            in: 0...200
                        )
                        Text("\(store.retuneMs)")
                            .monospacedDigit()
                            .frame(width: 36)
                    }
                    HStack {
                        Text("Formant")
                        Slider(
                            value: Binding(
                                get: { Double(store.formant) },
                                set: { store.formant = Int($0.rounded()) }
                            ),
                            in: -6...6,
                            step: 1
                        )
                        Text("\(store.formant)")
                            .monospacedDigit()
                            .frame(width: 28)
                    }
                    Toggle("Autotune Engine", isOn: $store.tuneOn)
                }
            }
            .navigationTitle("Auto-Tune")
            .coachInlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if store.tracks.first(where: { $0.id == trackID })?.tuned != true {
                            store.toggleVocalTune(trackID)
                        }
                        store.tuneOn = true
                        onDone()
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onDone)
                }
            }
        }
        .coachPresentationDetents([.medium, .large])
    }
}

private struct MixerInsertSheet: View {
    @Environment(CoachStore.self) private var store
    var trackID: String
    var onDone: () -> Void

    private var track: DawTrack? { store.tracks.first { $0.id == trackID } }

    var body: some View {
        NavigationStack {
            List {
                Section("Inserts on \(track?.name ?? "Track")") {
                    if let inserts = track?.insertFX, inserts.isEmpty == false {
                        ForEach(inserts, id: \.self) { name in
                            HStack {
                                Text(name)
                                Spacer()
                                Button("Remove", role: .destructive) {
                                    store.removeMixerInsert(trackID: trackID, name: name)
                                }
                            }
                        }
                    } else {
                        Text("No inserts yet — add EQ, Comp, Reverb, Delay…")
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Add FX / Plugin Slot") {
                    ForEach(AutomationEffect.allCases) { effect in
                        Button {
                            store.addMixerInsert(trackID: trackID, name: effect.rawValue)
                        } label: {
                            Label(effect.rawValue, systemImage: "waveform")
                        }
                    }
                }
            }
            .navigationTitle("Channel FX")
            .coachInlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
        .coachPresentationDetents([.medium, .large])
    }
}

struct MetroSheet: View {
    @Environment(CoachStore.self) private var store
    var onDone: () -> Void

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section("Tempo") {
                    Stepper("\(store.bpm) BPM", onIncrement: { store.nudgeTempo(1) }, onDecrement: { store.nudgeTempo(-1) })
                }
                Section("Metronome") {
                    Toggle("Click", isOn: Binding(get: { store.clickOn }, set: { _ in store.toggleClick() }))
                    HStack {
                        Text("Level")
                        Slider(value: $store.clickGain, in: 0...1)
                    }
                }
                Section("Count-in") {
                    Picker("Bars", selection: Binding(get: { store.countInBars }, set: { store.countInBars = $0 })) {
                        Text("1 Bar").tag(1)
                        Text("2 Bars").tag(2)
                        Text("4 Bars").tag(4)
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("Metronome")
            .coachInlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
        .coachPresentationDetents([.medium, .large])
    }
}

struct ArrangeAutomationLane: View {
    @Environment(CoachStore.self) private var store
    var track: DawTrack
    var kind: AutomationKind
    var barWidth: CGFloat
    var songBars: Int
    var baseline: Double
    var height: CGFloat
    @State private var activePointID: String?

    private var width: CGFloat { CGFloat(max(1, songBars)) * barWidth }
    private var points: [TrackAutomationPoint] { track.automationPoints(for: kind) }
    private var tint: Color {
        switch kind {
        case .volume: return .coachSky
        case .speed: return .coachAmber
        case .effect: return Color(hex: "A855F7")
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let laneHeight = max(1, proxy.size.height)
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.black.opacity(0.28))
                Path { path in
                    path.move(to: CGPoint(x: 0, y: laneHeight * 0.5))
                    path.addLine(to: CGPoint(x: width, y: laneHeight * 0.5))
                }
                .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                Canvas { context, size in
                    let ordered = points.sorted { $0.bar < $1.bar }
                    var line = Path()
                    if ordered.isEmpty {
                        let y = CGFloat(1 - baseline) * size.height
                        line.move(to: CGPoint(x: 0, y: y))
                        line.addLine(to: CGPoint(x: size.width, y: y))
                    } else {
                        let first = ordered[0]
                        line.move(to: CGPoint(x: 0, y: CGFloat(1 - first.value) * size.height))
                        line.addLine(to: CGPoint(x: x(for: first.bar), y: CGFloat(1 - first.value) * size.height))
                        for point in ordered.dropFirst() {
                            line.addLine(to: CGPoint(x: x(for: point.bar), y: CGFloat(1 - point.value) * size.height))
                        }
                        if let last = ordered.last {
                            line.addLine(to: CGPoint(x: size.width, y: CGFloat(1 - last.value) * size.height))
                        }
                    }
                    context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    for point in ordered {
                        let center = CGPoint(x: x(for: point.bar), y: CGFloat(1 - point.value) * size.height)
                        let dot = Path(ellipseIn: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10))
                        context.fill(dot, with: .color(Color.coachBG))
                        context.stroke(dot, with: .color(tint), lineWidth: 2)
                    }
                }
                .allowsHitTesting(false)
            }
            .frame(width: width, height: laneHeight)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let bar = 1 + Double(value.location.x / max(barWidth, 1))
                        let amount = min(1, max(0, 1 - Double(value.location.y / max(laneHeight, 1))))
                        if let activePointID {
                            store.moveAutomationPoint(trackID: track.id, kind: kind, pointID: activePointID, bar: bar, value: amount)
                        } else if let nearest = points.min(by: { abs($0.bar - bar) < abs($1.bar - bar) }),
                                  abs(nearest.bar - bar) < 0.35 {
                            activePointID = nearest.id
                            store.beginArrangementEdit()
                            store.moveAutomationPoint(trackID: track.id, kind: kind, pointID: nearest.id, bar: bar, value: amount)
                        } else {
                            let point = TrackAutomationPoint(bar: bar, value: amount)
                            activePointID = point.id
                            store.beginArrangementEdit()
                            store.upsertAutomationPoint(trackID: track.id, kind: kind, bar: bar, value: amount, pointID: point.id)
                        }
                    }
                    .onEnded { _ in
                        activePointID = nil
                        store.endArrangementEdit()
                    }
            )
            .onLongPressGesture {
                if let nearest = points.min(by: { abs($0.bar - store.playhead) < abs($1.bar - store.playhead) }) {
                    store.removeAutomationPoint(trackID: track.id, kind: kind, pointID: nearest.id)
                }
            }
        }
        .frame(width: width, height: height)
        .overlay(alignment: .topLeading) {
            Text(kind == .effect ? track.automationFX.rawValue.uppercased() : kind.rawValue.uppercased())
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .foregroundStyle(tint.opacity(0.85))
                .padding(.leading, 6)
                .padding(.top, 4)
                .allowsHitTesting(false)
        }
    }

    private func x(for bar: Double) -> CGFloat {
        CGFloat(max(0, bar - 1)) * barWidth
    }
}

/// One arrangement-settings symbol that opens Tools / Automation / Grid · Quantize / Edit / Audio.
struct ArrangeMenus: View {
    @Environment(CoachStore.self) private var store
    var gridOn: Bool
    var toggleGrid: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Menu {
                Section("Tools") {
                    toolButton(.arrow, "Arrow", "cursorarrow")
                    toolButton(.lasso, "Lasso", "lasso")
                    toolButton(.move, "Track Move", "arrow.up.arrow.down")
                }
                Section("Automation") {
                    ForEach(AutomationKind.allCases) { kind in
                        Button(mark(store.automationKind == kind, kind.rawValue)) {
                            store.setAutomationKind(kind)
                            let id = store.arrangeSelection.first ?? store.selectedTrackId
                            if store.tracks.first(where: { $0.id == id })?.showAutomation != true {
                                store.toggleTrackAutomation(id)
                            }
                        }
                    }
                    if store.automationKind == .effect {
                        ForEach(AutomationEffect.allCases) { effect in
                            Button(mark(store.tracks.first(where: { $0.id == store.selectedTrackId })?.automationFX == effect, "FX · \(effect.rawValue)")) {
                                store.setAutomationEffect(effect)
                            }
                        }
                    }
                }
                Section("Grid & Quantize") {
                    Button(gridOn ? "Hide Grid" : "Show Grid", action: toggleGrid)
                    ForEach([1, 2, 4, 8, 16, 32], id: \.self) { division in
                        Button(mark(store.quantizeDivision == division, "1/\(division)")) {
                            store.quantizeArrangement(division: division)
                        }
                    }
                    Button(mark(store.quantizeDivision == nil, "Quantize Off")) {
                        store.quantizeDivision = nil
                    }
                }
                Section("Edit") {
                    Button {
                        store.undo()
                    } label: {
                        Label(store.canUndo ? "Undo" : "Undo (empty)", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(store.canUndo == false)
                }
                Section("Audio Output") {
                    Button("Refresh Devices") { store.refreshPlaybackDevices() }
                    ForEach(store.playbackDevices) { device in
                        Button(mark(store.playbackDeviceID == device.id || (device.id == 0 && store.playbackDeviceID == 0), "\(device.kind) · \(device.name)")) {
                            store.setPlaybackOutput(device.id)
                        }
                    }
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 32, height: 26)
                    .background(Color.coachAmber, in: Capsule())
                    .accessibilityLabel("Arrangement Settings")
            }
            if store.arrangeTool == .move {
                Button { store.shiftSelectedTracks(up: true) } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 26, height: 26)
                        .foregroundStyle(.white)
                        .background(Color.white.opacity(0.1), in: Circle())
                }
                .buttonStyle(.plain)
                Button { store.shiftSelectedTracks(up: false) } label: {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 26, height: 26)
                        .foregroundStyle(.white)
                        .background(Color.white.opacity(0.1), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func mark(_ on: Bool, _ title: String) -> String {
        on ? "\(title)  ✓" : title
    }

    private func toolButton(_ tool: ArrangeTool, _ title: String, _ symbol: String) -> some View {
        Button {
            store.arrangeTool = tool
        } label: {
            Label(mark(store.arrangeTool == tool, title), systemImage: symbol)
        }
    }
}

/// Shared LED: bar · beat timing, BPM, clock, and song title.
struct TransportLEDStrip: View {
    @Environment(CoachStore.self) private var store
    var accent: Color = .coachAmber
    var showTitle: Bool = true
    var showsBars: Bool = false
    var onBars: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            // Clock paint only — keep BPM / bars buttons outside so they do not rebuild at 4 Hz.
            TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                HStack(spacing: 10) {
                    ledCell("BAR", CoachFormat.barClock(store.playhead, bars: store.songBars), accent)
                    ledCell("TIME", CoachFormat.timeClock(store.playhead, bpm: store.bpm), Color.coachMint)
                }
            }
            .allowsHitTesting(false)
            HStack(spacing: 4) {
                HardwareClick { store.nudgeTempo(-1) } label: {
                    Image(systemName: "minus").font(.system(size: 10, weight: .bold))
                        .frame(width: 22, height: 22)
                }
                VStack(spacing: 0) {
                    Text("\(store.bpm)")
                        .font(.system(size: 13, weight: .heavy, design: .monospaced))
                    Text("BPM")
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .frame(minWidth: 34)
                HardwareClick { store.nudgeTempo(1) } label: {
                    Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                        .frame(width: 22, height: 22)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            if showsBars {
                HardwareClick { onBars?() } label: {
                    VStack(spacing: 0) {
                        Text("\(store.songBars)")
                            .font(.system(size: 13, weight: .heavy, design: .monospaced))
                        Text("BARS")
                            .font(.system(size: 7, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(Color.coachAmber.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .foregroundStyle(Color.coachAmber)
                }
                .help("Change how many bars the arrangement uses, from 4 to 128.")
            }
            if showTitle {
                Spacer(minLength: 4)
                Text(store.displaySongTitle)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.35), in: Capsule())
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.55))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(accent.opacity(0.35), lineWidth: 1))
        )
        .transaction { $0.animation = nil }
    }

    private func ledCell(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .foregroundStyle(tint.opacity(0.55))
            Text(value)
                .font(.system(size: 13, weight: .heavy, design: .monospaced))
                .foregroundStyle(tint)
                .monospacedDigit()
        }
    }
}

/// Fixed-size transport strip — equatable so meter ticks do not rebuild glyphs.
private struct TransportCluster: View, Equatable {
    var playing: Bool
    var recording: Bool
    var monitoring: Bool
    var clickOn: Bool
    var onSkip: () -> Void
    var onPlayPause: () -> Void
    var onStop: () -> Void
    var onMonitor: () -> Void
    var onRecord: () -> Void
    var onClick: () -> Void
    var onAdd: () -> Void

    static func == (lhs: TransportCluster, rhs: TransportCluster) -> Bool {
        lhs.playing == rhs.playing
            && lhs.recording == rhs.recording
            && lhs.monitoring == rhs.monitoring
            && lhs.clickOn == rhs.clickOn
    }

    var body: some View {
        HStack(spacing: 8) {
            TransportGlyph(system: "backward.end.fill", action: onSkip)
            TransportGlyph(system: playing ? "pause.fill" : "play.fill", prominent: playing, action: onPlayPause)
            TransportGlyph(system: "stop.fill", action: onStop)
            TransportGlyph(system: monitoring ? "mic.fill" : "mic.slash", tint: monitoring ? .coachMint : .white, action: onMonitor)
            TransportGlyph(system: recording ? "stop.circle.fill" : "record.circle", tint: .coachRose, prominent: recording, action: onRecord)
            TransportGlyph(system: clickOn ? "metronome.fill" : "metronome", tint: clickOn ? .coachAmber : .white, action: onClick)
            TransportGlyph(system: "plus", action: onAdd)
        }
        .transaction { $0.animation = nil }
    }
}

struct TransportGlyph: View {
    var system: String
    var tint: Color = .white
    var prominent = false
    var action: () -> Void

    var body: some View {
        HardwareClick(action: action) {
            Image(systemName: system)
                // Fixed metrics — never grow/shrink on play/pause (that jittered the whole bar).
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 36, height: 36)
                .foregroundStyle(prominent ? Color.black : tint)
                .background(prominent ? Color.white : Color.white.opacity(0.1), in: Circle())
        }
    }
}
struct RollGeometry {
    var pad: Bool
    var low: Int
    var high: Int
    var row: CGFloat
    var gridHeight: CGFloat

    func y(for slot: Int) -> CGFloat {
        CGFloat(high - min(high, max(low, slot))) * row
    }

    func slot(at y: CGFloat) -> Int {
        let index = Int((y / max(row, 1)).rounded(.down))
        return min(high, max(low, high - index))
    }

    static func make(pad: Bool, slots: [Int], height: CGFloat) -> RollGeometry {
        let chrome: CGFloat = 16
        let grid = max(48, height - chrome)
        if pad {
            return RollGeometry(pad: true, low: 0, high: 7, row: grid / 8, gridHeight: grid)
        }
        let used = slots.filter { $0 >= 24 }
        let minSlot = used.min() ?? 60
        let maxSlot = used.max() ?? 72
        let low = max(24, minSlot - 3)
        let high = min(96, max(low + 11, maxSlot + 3))
        let count = CGFloat(high - low + 1)
        return RollGeometry(pad: false, low: low, high: high, row: grid / count, gridHeight: grid)
    }
}

struct ArrangeKeyColumn: View {
    var trackID: String
    var height: CGFloat = 220
    @Environment(CoachStore.self) private var store

    var body: some View {
        let track = store.tracks.first { $0.id == trackID }
        let notes = track?.clips.flatMap(\.notes) ?? []
        let live = liveSlots
        let pad = isPad
        let map = RollGeometry.make(pad: pad, slots: notes.map(\.slot) + live, height: height)
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(pad ? "PADS" : "KEYS")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer(minLength: 0)
                if let clipID = store.selectedClipId, let noteID = store.selectedNoteId,
                   track?.clips.contains(where: { $0.id == clipID && $0.notes.contains { $0.id == noteID } }) == true {
                    Button {
                        store.deleteNote(trackID: trackID, clipID: clipID, noteID: noteID)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.coachRose)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 16)
            VStack(spacing: 0) {
                ForEach(Array(stride(from: map.high, through: map.low, by: -1)), id: \.self) { slot in
                    keyRow(slot, map: map, notes: notes)
                        .frame(height: map.row)
                }
            }
            .frame(height: map.gridHeight, alignment: .top)
        }
        .frame(height: height, alignment: .top)
        .background(Color.black.opacity(0.35))
    }

    private var isPad: Bool {
        trackID == "trk-rmpad" || trackID.hasPrefix("trk-pad-")
    }

    private var liveSlots: [Int] {
        guard store.isRecording else { return [] }
        if isPad { return store.liveHits.map(\.slot) }
        if trackID == "trk-piano" { return store.liveHits.map(\.slot) }
        return []
    }

    private func keyRow(_ slot: Int, map: RollGeometry, notes: [MidiNote]) -> some View {
        let hit = notes.contains { $0.slot == slot } || liveSlots.contains(slot)
        let selected = notes.contains { note in
            note.id == store.selectedNoteId && note.slot == slot
        }
        let black = map.pad == false && [1, 3, 6, 8, 10].contains(slot % 12)
        return HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 1)
                .fill(selected ? Color.coachAmber : (hit ? Color.coachSky : Color.white.opacity(black ? 0.2 : 0.45)))
                .frame(width: 3)
            Text(label(slot, pad: map.pad))
                .font(.system(size: 9, weight: selected || hit ? .bold : .medium, design: .rounded))
                .foregroundStyle(selected ? Color.coachAmber : (hit ? .white : .white.opacity(black ? 0.4 : 0.7)))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.leading, 6)
        .background(selected ? Color.coachAmber.opacity(0.16) : (black ? Color.white.opacity(0.04) : Color.clear))
    }

    private func label(_ slot: Int, pad: Bool) -> String {
        if pad {
            if store.padChannels.indices.contains(slot) { return store.padChannels[slot].name }
            return "Pad \(slot + 1)"
        }
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        return "\(names[slot % 12])\(slot / 12 - 1)"
    }
}

struct ArrangeRollGrid: View {
    var trackID: String
    var barWidth: CGFloat
    var height: CGFloat = 220
    var scrolls: Bool = false
    var showsPlayhead: Bool = true
    var onSelect: (String, String) -> Void = { _, _ in }
    @Environment(CoachStore.self) private var store

    var body: some View {
        let width = CGFloat(max(1, store.songBars)) * barWidth
        let grid = canvas.frame(width: width, height: height, alignment: .topLeading)
        if scrolls {
            ScrollView(.horizontal, showsIndicators: false) {
                grid
            }
            .frame(height: height)
        } else {
            grid
        }
    }

    private var canvas: some View {
        let track = store.tracks.first { $0.id == trackID }
        let notes = track?.clips.flatMap(\.notes) ?? []
        let pad = trackID == "trk-rmpad" || trackID.hasPrefix("trk-pad-")
        let live = relevantLive
        let map = RollGeometry.make(pad: pad, slots: notes.map(\.slot) + live.map(\.slot), height: height)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<max(1, store.songBars), id: \.self) { bar in
                    Text("\(bar)")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(bar % 4 == 0 ? .white.opacity(0.7) : .white.opacity(0.28))
                        .padding(.leading, 2)
                        .frame(width: barWidth, height: 16, alignment: .leading)
                }
            }
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    let beats = max(1, store.songBars) * 4
                    for beat in 0...beats {
                        let x = CGFloat(beat) * barWidth / 4
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: 0))
                        line.addLine(to: CGPoint(x: x, y: size.height))
                        let barLine = beat % 4 == 0
                        context.stroke(line, with: .color(.white.opacity(barLine ? 0.2 : 0.06)), lineWidth: barLine ? 1 : 0.5)
                    }
                    var slot = map.high
                    while slot >= map.low {
                        let y = map.y(for: slot)
                        var row = Path()
                        row.move(to: CGPoint(x: 0, y: y))
                        row.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(row, with: .color(.white.opacity(0.05)), lineWidth: 0.5)
                        slot -= 1
                    }
                }
                .allowsHitTesting(false)
                if let track {
                    ForEach(track.clips) { clip in
                        ForEach(clip.notes) { note in
                            RollHit(trackID: trackID, clipID: clip.id, note: note, barWidth: barWidth, map: map, color: track.color, onSelect: onSelect)
                        }
                    }
                }
                ForEach(live) { hit in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Color.coachRose.opacity(0.85))
                        .frame(width: max(6, CGFloat(hit.lenBars) * barWidth), height: max(6, map.row - 3))
                        .offset(x: CGFloat(hit.startBar - 1) * barWidth, y: map.y(for: hit.slot) + 1)
                        .allowsHitTesting(false)
                }
                if showsPlayhead {
                    LivePlayheadLine(barWidth: barWidth, color: .coachAmber, height: map.gridHeight)
                }
            }
            .frame(height: map.gridHeight, alignment: .top)
        }
    }

    private var relevantLive: [LiveHit] {
        guard store.isRecording else { return [] }
        if trackID == "trk-rmpad" || trackID.hasPrefix("trk-pad-") { return store.liveHits }
        if trackID == "trk-piano" { return store.liveHits }
        return []
    }
}

private struct RollHit: View {
    var trackID: String
    var clipID: String
    var note: MidiNote
    var barWidth: CGFloat
    var map: RollGeometry
    var color: Color
    var onSelect: (String, String) -> Void
    @Environment(CoachStore.self) private var store
    @State private var originBar: Double?
    @State private var originSlot: Int?

    var body: some View {
        let selected = store.selectedNoteId == note.id
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(selected ? Color.white : color)
            .frame(width: max(8, CGFloat(note.lenBars) * barWidth), height: max(6, map.row - 3))
            .overlay(alignment: .leading) {
                Text(note.name)
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .foregroundStyle(.black.opacity(0.8))
                    .lineLimit(1)
                    .padding(.leading, 3)
            }
            .offset(x: CGFloat(note.startBar - 1) * barWidth, y: map.y(for: note.slot) + 1)
            .highPriorityGesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        if originBar == nil { originBar = note.startBar }
                        if originSlot == nil { originSlot = note.slot }
                        let bars = Double(value.translation.width / max(barWidth, 1))
                        let rows = Int((value.translation.height / max(map.row, 1)).rounded())
                        store.moveNote(
                            trackID: trackID,
                            clipID: clipID,
                            noteID: note.id,
                            startBar: (originBar ?? note.startBar) + bars,
                            slot: (originSlot ?? note.slot) - rows
                        )
                    }
                    .onEnded { _ in
                        originBar = nil
                        originSlot = nil
                        store.finishNoteEdit(trackID: trackID, clipID: clipID)
                    }
            )
            .onTapGesture {
                store.selectedTrackId = trackID
                store.selectedClipId = clipID
                store.selectedNoteId = note.id
                onSelect(clipID, note.id)
            }
            .contextMenu {
                Button("Expand") { store.resizeNote(trackID: trackID, clipID: clipID, noteID: note.id, delta: 0.25) }
                Button("Shrink") { store.resizeNote(trackID: trackID, clipID: clipID, noteID: note.id, delta: -0.25) }
                Button("Duplicate") { store.duplicateNote(trackID: trackID, clipID: clipID, noteID: note.id) }
                Button("Delete", role: .destructive) { store.deleteNote(trackID: trackID, clipID: clipID, noteID: note.id) }
            }
    }
}

struct PianoLaneHits: View {
    var origin: Double
    var span: Double
    @Environment(CoachStore.self) private var store

    var body: some View {
        GeometryReader { geo in
            let barW = geo.size.width / CGFloat(max(span, 1))
            let notes = laneNotes
            ZStack(alignment: .topLeading) {
                ForEach(notes, id: \.note.id) { item in
                    LaneHit(trackID: item.trackID, clipID: item.clipID, note: item.note, origin: origin, barW: barW, height: geo.size.height)
                }
                ForEach(store.isRecording ? store.liveHits : []) { hit in
                    let x = CGFloat(hit.startBar - origin) * barW
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.coachRose)
                        .frame(width: max(4, CGFloat(hit.lenBars) * barW), height: 8)
                        .offset(x: x, y: yPosition(hit.slot, height: geo.size.height))
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private var laneNotes: [(trackID: String, clipID: String, note: MidiNote)] {
        store.tracks.filter { $0.id == "trk-piano" || $0.id.hasPrefix("trk-inst-") }.flatMap { track in
            track.clips.flatMap { clip in
                clip.notes.filter { $0.startBar >= origin && $0.startBar < origin + span }.map { (track.id, clip.id, $0) }
            }
        }
    }

    private func yPosition(_ midi: Int, height: CGFloat) -> CGFloat {
        let usable = max(8, height - 16)
        let t = min(1, max(0, CGFloat(midi - 36) / 48))
        return 4 + (1 - t) * usable
    }
}

private struct LaneHit: View {
    var trackID: String
    var clipID: String
    var note: MidiNote
    var origin: Double
    var barW: CGFloat
    var height: CGFloat
    @Environment(CoachStore.self) private var store
    @State private var originBar: Double?
    @State private var originSlot: Int?

    var body: some View {
        let y = yPosition(note.slot)
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(store.selectedNoteId == note.id ? Color.white : Color(hex: "38BDF8"))
            .frame(width: max(6, CGFloat(note.lenBars) * barW), height: 10)
            .overlay(alignment: .leading) {
                Text(note.name)
                    .font(.system(size: 7, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .lineLimit(1)
                    .padding(.leading, 2)
            }
            .offset(x: CGFloat(note.startBar - origin) * barW, y: y)
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        if originBar == nil { originBar = note.startBar }
                        if originSlot == nil { originSlot = note.slot }
                        let bars = Double(value.translation.width / max(barW, 1))
                        let midi = midiAt(y: yPosition(originSlot ?? note.slot) + value.translation.height)
                        store.moveNote(
                            trackID: trackID,
                            clipID: clipID,
                            noteID: note.id,
                            startBar: (originBar ?? note.startBar) + bars,
                            slot: midi
                        )
                    }
                    .onEnded { _ in
                        originBar = nil
                        originSlot = nil
                        store.finishNoteEdit(trackID: trackID, clipID: clipID)
                    }
            )
            .contextMenu {
                Button("Expand") { store.resizeNote(trackID: trackID, clipID: clipID, noteID: note.id, delta: 0.25) }
                Button("Shrink") { store.resizeNote(trackID: trackID, clipID: clipID, noteID: note.id, delta: -0.25) }
                Button("Duplicate") { store.duplicateNote(trackID: trackID, clipID: clipID, noteID: note.id) }
                Button("Delete", role: .destructive) { store.deleteNote(trackID: trackID, clipID: clipID, noteID: note.id) }
            }
    }

    private func yPosition(_ midi: Int) -> CGFloat {
        let usable = max(8, height - 16)
        let t = min(1, max(0, CGFloat(midi - 36) / 48))
        return 4 + (1 - t) * usable
    }

    private func midiAt(y: CGFloat) -> Int {
        let usable = max(8, height - 16)
        let t = 1 - min(1, max(0, (y - 4) / usable))
        return min(96, max(24, Int((36 + t * 48).rounded())))
    }
}

/// Colored section labels sitting on the arrangement bar ruler.
struct SongSectionLane: View {
    var barWidth: CGFloat
    var bars: Int
    /// First visible bar number. Studio's ruler starts at 0; the pad ruler starts at 1.
    var originBar: Int = 1
    @Environment(CoachStore.self) private var store
    private let palette = ["F59E0B", "38BDF8", "FF375F", "A855F7", "10B981", "F472B6", "22D3EE", "FACC15"]
    private let names = ["Intro", "Verse", "Hook", "Bridge", "Drop", "Outro"]

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(store.songSections) { mark in
                Menu {
                    ForEach(names, id: \.self) { name in
                        Button(name) { store.updateSongSection(mark.id) { $0.name = name } }
                    }
                    Divider()
                    Button("4 bars") { store.updateSongSection(mark.id) { $0.lengthBars = 4 } }
                    Button("8 bars") { store.updateSongSection(mark.id) { $0.lengthBars = 8 } }
                    Button("16 bars") { store.updateSongSection(mark.id) { $0.lengthBars = 16 } }
                    Button("Next color") {
                        store.updateSongSection(mark.id) { section in
                            let index = palette.firstIndex(of: section.colorHex) ?? 0
                            section.colorHex = palette[(index + 1) % palette.count]
                        }
                    }
                    Button("Remove", role: .destructive) {
                        store.deleteSongSection(mark.id)
                    }
                } label: {
                    Text(mark.name)
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .foregroundStyle(.black)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                        .frame(width: max(36, CGFloat(mark.lengthBars) * barWidth - 2), height: 14, alignment: .leading)
                        .background(Color(hex: mark.colorHex), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .offset(x: CGFloat(mark.startBar - originBar) * barWidth)
            }
        }
        .frame(width: max(barWidth, CGFloat(max(bars, 1)) * barWidth), height: 16, alignment: .leading)
        .allowsHitTesting(store.songSections.isEmpty == false)
    }
}
