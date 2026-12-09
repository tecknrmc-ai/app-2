import SwiftUI

struct StudioDeck: View {
    var wide: Bool
    var fullArrangement: Bool = false
    @Environment(CoachStore.self) private var store
    @State private var showChannel = false
    @State private var showDesk = false
    @State private var showFX = false
    @State private var scrubBar: Double?
    @State private var barZoom: CGFloat = 64
    @State private var pinchBase: CGFloat = 48
    @State private var pinching = false
    @State private var renamingID: String?
    @State private var renameDraft = ""
    @State private var showAddTrack = false
    @State private var showBars = false
    @State private var showGrid = true
    @State private var clipMenuID: String?
    @State private var showKey = false
    @State private var showClick = false
    @State private var showTakes = false
    @State private var showInspector = false
    @State private var showTrackRail = true
    @State private var showSettings = false
    @State private var showMetro = false
    @State private var cycleCapture: (Double, Double)?
    @State private var lassoBox: CGRect?

    var body: some View {
        @Bindable var store = store
        Group {
            if fullArrangement {
                arrangementScreen
            } else if wide {
                wideStudio
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        portraitHeader
                        PeakMeter(meter: store.meter, live: store.monitorOn || store.isRecording, playback: store.playingBeatId != nil, onClear: store.clearClips)
                        channelMenu
                        subtabs
                        lane
                    }
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .foregroundStyle(.white)
        .confirmationDialog("Add a track", isPresented: $showAddTrack, titleVisibility: .visible) {
            Button("Instrument · Mono") { store.addTrack(kind: .instrument, stereo: false) }
            Button("Instrument · Stereo") { store.addTrack(kind: .instrument, stereo: true) }
            Button("Vocal · Mono") { store.addTrack(kind: .vocal, stereo: false) }
            Button("Vocal · Stereo") { store.addTrack(kind: .vocal, stereo: true) }
            Button("Import loop") {
                store.pendingKind = .instrument
                store.pendingStereo = true
                store.importingStems = true
            }
            Button("Import vocal audio") {
                store.pendingKind = .vocal
                store.pendingStereo = false
                store.importingStems = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Instrument tracks take MIDI and loops. Vocal tracks take wavs and mic recording.")
        }
        .sheet(isPresented: $showSettings) { settingsSheet }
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
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { showTakes = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private var takesButton: some View {
        Button { showTakes = true } label: {
            Label("Takes \(store.takes.count)", systemImage: "trash")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .foregroundStyle(store.takes.isEmpty ? .white.opacity(0.35) : Color.coachRose)
                .background(Color.white.opacity(0.06), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(store.takes.isEmpty)
    }

    private var portraitHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("RMCTools-RC136C")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                    Text("\(store.diskStatus) · \(store.bpm) BPM")
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Color.coachMint)
                    Text("\(store.songTitle) · \(store.currentBeat.key)")
                        .font(.subheadline.weight(.heavy))
                        .lineLimit(1)
                }
                Spacer()
                Button { store.saveNow() } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                .buttonStyle(.plain)
                .padding(8)
                .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 10))
                Button {
                    store.arrangementFull = true
                } label: {
                    Text("Full")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.white, in: Capsule())
                }
                .buttonStyle(.plain)
                takesButton
            }
            studioActions
            clocks
            sessionTools
            if store.countIn > 0 {
                Text("COUNT \(store.countInReadout)")
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(6)
                    .background(Color.coachAmber, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(12)
        .background(Color.coachCard, in: RoundedRectangle(cornerRadius: 18))
    }

    private var wideStudio: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                studioTitle
                commandBar
                HStack(spacing: 0) {
                    if showChannel {
                        panel("Channel", close: { showChannel = false }) { inspector }
                            .frame(width: min(geo.size.width * 0.46, max(160, geo.size.width - 240)))
                    }
                    VStack(spacing: 0) {
                        if showDesk {
                            subtabs
                                .padding(.horizontal, 8)
                                .padding(.top, 8)
                            ScrollView { lane.padding(12) }
                        } else {
                            timeline
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    if showFX {
                        panel("Playback", close: { showFX = false }) { effectsRail }
                            .frame(width: min(250, geo.size.width * 0.32))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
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

    private var studioTitle: some View {
        HStack(spacing: 8) {
            Text("RMCTools-RC136C")
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 2)
        .background(Color.coachCard)
    }

    private var commandBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 10) {
            StudioToggle(system: "arrow.uturn.backward", title: "Back", on: store.canUndo, tint: .white) {
                store.undo()
            }
            transportButtons
            tempoStepper
            studioToggles
            readout("BAR", CoachFormat.barClock(shownPlayhead, bars: store.songBars), .coachAmber)
            Spacer(minLength: 4)
            StudioToggle(system: "slider.vertical.3", title: "Channel", on: showChannel, tint: .white) { showChannel.toggle() }
            StudioToggle(system: "square.grid.2x2", title: "Desk", on: showDesk, tint: .white) { showDesk.toggle() }
            StudioToggle(system: "waveform", title: "FX", on: showFX, tint: .white) { showFX.toggle() }
            StudioToggle(system: "square.grid.2x2.fill", title: "RMPAD", on: store.padFull, tint: .coachAmber) {
                store.openPadScreen()
            }
            StudioToggle(system: "pianokeys", title: "Piano", on: store.pianoFull, tint: .coachSky) {
                store.openPianoScreen()
            }
            StudioToggle(system: "trash", title: "Takes", on: showTakes, tint: .coachRose) { showTakes = true }
            StudioToggle(system: "gearshape", title: "Settings", on: showSettings, tint: .white) { showSettings = true }
            StudioToggle(system: "folder", title: "Projects", on: store.showProjects, tint: .coachSky) {
                store.sanitizeProjects()
                store.showProjects = true
            }
            StudioToggle(system: "plus.square", title: "New", on: false, tint: .coachMint) { store.blankProject() }
            StudioToggle(system: "metronome", title: "Metro", on: showMetro, tint: .coachAmber) { showMetro = true }
            StudioToggle(system: "square.and.arrow.down", title: "Save", on: true, tint: .coachMint) { store.saveNow() }
            StudioToggle(system: fullArrangement ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", title: fullArrangement ? "Close" : "Full", on: fullArrangement, tint: .white) {
                store.arrangementFull.toggle()
            }
            if !fullArrangement {
                StudioToggle(system: "iphone", title: "Mini", on: false, tint: .coachAmber) { store.dawLandscape = false }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        }
        .frame(height: 62)
        .background(.ultraThinMaterial)
    }

    private var studioToggles: some View {
        HStack(spacing: 6) {
            StudioToggle(system: store.clickOn ? "metronome.fill" : "metronome", title: "Click", on: store.clickOn, tint: .coachAmber) {
                store.toggleClick()
            }
            StudioToggle(system: "repeat", title: "Loop", on: store.loopOn, tint: .coachSky) {
                store.loopOn.toggle()
            }
            StudioToggle(system: "number", title: store.countInLabel, on: true, tint: .coachRose) {
                store.cycleCountIn()
            }
        }
    }

    private var tempoStepper: some View {
        HStack(spacing: 0) {
            Button { store.nudgeTempo(-1) } label: {
                Image(systemName: "minus")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 28, height: 32)
            }
            .buttonStyle(.plain)
            VStack(spacing: 0) {
                Text("\(store.bpm)")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Text("BPM")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .frame(minWidth: 40)
            Button { store.nudgeTempo(1) } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 28, height: 32)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .background(Color.white.opacity(0.08), in: Capsule())
    }

    private var clocks: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                readout("BAR", CoachFormat.barClock(shownPlayhead, bars: store.songBars), .coachAmber)
                readout("TIME", CoachFormat.timeClock(shownPlayhead, bpm: store.bpm), .coachMint)
            if !wide {
                StudioToggle(system: "arrow.uturn.backward", title: "Back", on: store.canUndo, tint: .white) {
                    store.undo()
                }
                transportButtons
                studioToggles
            }
                tempoStepper
                Text("\(store.tuneKey) \(store.tuneScale)")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.coachSky)
            }
            .padding(8)
        }
        .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 12))
    }

    private var transportButtons: some View {
        HStack(spacing: 8) {
            TransportGlyph(system: "backward.end.fill") { store.skipToStart() }
            TransportGlyph(system: store.playingBeatId == nil ? "play.fill" : "pause.fill", prominent: store.playingBeatId != nil) {
                store.toggleArrangement()
            }
            TransportGlyph(system: "stop.fill") { store.stopTransport(rewind: true) }
            TransportGlyph(system: store.monitorOn ? "mic.fill" : "mic.slash", tint: store.monitorOn ? .coachMint : .white) {
                store.toggleMonitor()
            }
            TransportGlyph(system: store.isRecording ? "stop.circle.fill" : "record.circle", tint: .coachRose, prominent: store.isRecording) {
                store.toggleRecord()
            }
            TransportGlyph(system: "plus") { store.simulateTake() }
        }
    }

    private var studioActions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                actionChip("Settings", "gearshape") { showSettings = true }
                actionChip("Projects", "folder") {
                    store.sanitizeProjects()
                    store.showProjects = true
                }
                actionChip("New", "plus.square") { store.blankProject() }
                actionChip("Save", "square.and.arrow.down") { store.saveNow() }
                actionChip("RMPAD", "square.grid.2x2.fill") { store.openPadScreen() }
                actionChip("Piano", "pianokeys") { store.openPianoScreen() }
                actionChip("Metro", "metronome") { showMetro = true }
            }
        }
    }

    private func actionChip(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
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
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showSettings = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private let maxBarZoom: CGFloat = 480

    private var inspector: some View {
        @Bindable var store = store
        let track = store.selectedTrack
        return VStack(spacing: 8) {
            Text(track.name)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .lineLimit(1)
            Text(track.num)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.45))
            PanKnob(pan: track.pan, color: track.color, compact: true) { value in
                store.updateTrack(track.id) { $0.pan = value }
            }
            StudioFader(db: track.faderDb, color: track.color, meter: store.stripMeters[track.id] ?? MeterState(), compact: false, horizontal: false) { value in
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

    private var sessionTools: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 6) {
            Button { showKey.toggle() } label: {
                HStack {
                    Text("Key")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    Spacer()
                    Text("\(store.tuneKey) \(store.tuneScale)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.coachSky)
                    Image(systemName: showKey ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .buttonStyle(.plain)
            if showKey {
                HStack {
                    Picker("Key", selection: $store.tuneKey) {
                        ForEach(CoachCatalog.roots, id: \.self, content: Text.init)
                    }
                    .labelsHidden()
                    Picker("Scale", selection: $store.tuneScale) {
                        ForEach(CoachCatalog.scales, id: \.self, content: Text.init)
                    }
                    .labelsHidden()
                }
            }
            Button { showClick.toggle() } label: {
                HStack {
                    Text("Metronome")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    Spacer()
                    Text(store.clickOn ? "On" : "Off")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(store.clickOn ? Color.coachAmber : .white.opacity(0.45))
                    Image(systemName: showClick ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .buttonStyle(.plain)
            if showClick {
                HStack {
                    StudioToggle(system: store.clickOn ? "metronome.fill" : "metronome", title: store.clickOn ? "On" : "Off", on: store.clickOn, tint: .coachAmber) {
                        store.toggleClick()
                    }
                    SSLSlider(value: $store.clickGain, range: 0...1, tint: .coachAmber)
                }
            }
        }
    }

    private var studioMenu: some View {
        let pages: [DawSub] = [.timeline, .mixer, .auv3, .lyrics]
        return HStack(spacing: 6) {
            ForEach(pages) { item in
                Button { store.subview = item } label: {
                    Text(item.label)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(store.subview == item ? Color.black : .white.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(store.subview == item ? Color.coachAmber : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var effectsRail: some View {
        @Bindable var store = store
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("PLAYBACK")
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color.coachMint)
                PeakMeter(meter: store.meter, live: store.monitorOn || store.isRecording, playback: store.playingBeatId != nil, onClear: store.clearClips)
                if store.isRecording {
                    Text(store.meter.hz > 55 ? String(format: "LIVE  %.0f Hz", store.meter.hz) : "LIVE  waiting for input")
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Color.coachRose)
                }
                sessionTools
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
                Text(store.tuneOn ? "Tune, formant, and plate are on the vocal path while you record and play." : "Autotune is bypassed. The plate still sits on the vocal path.")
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

    private var arrangementScreen: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                studioTitle
                commandBar
                studioMenu
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                if store.countIn > 0 {
                    Text("COUNT \(store.countInReadout)")
                        .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(6)
                        .background(Color.coachAmber)
                }
                HStack(spacing: 0) {
                    if showChannel {
                        panel("Channel", close: { showChannel = false }) { inspector }
                            .frame(width: min(geo.size.width * 0.46, max(160, geo.size.width - 240)))
                    }
                    if showDesk {
                        panel("Desk", close: { showDesk = false }) {
                            VStack(spacing: 0) {
                                subtabs
                                    .padding(.horizontal, 8)
                                    .padding(.top, 8)
                                ScrollView { lane.padding(12) }
                            }
                        }
                        .frame(width: min(360, geo.size.width * 0.42))
                    }
                    Group {
                        if store.subview == .timeline || store.subview == .splits {
                            timeline
                        } else {
                            ScrollView { lane.padding(12) }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .clipped()
                    if showFX {
                        panel("FX", close: { showFX = false }) { effectsRail }
                            .frame(width: min(250, geo.size.width * 0.32))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var songGrid: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.songTitle.isEmpty ? "Untitled" : store.songTitle)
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
            HStack(spacing: 6) {
                Button {
                    showAddTrack = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.coachMint)
                Button {
                    showBars = true
                } label: {
                    Label("\(store.songBars) bars", systemImage: "music.note.list")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.coachAmber.opacity(0.16), in: Capsule())
                        .foregroundStyle(Color.coachAmber)
                }
                .buttonStyle(.plain)
                Button {
                    showTrackRail.toggle()
                } label: {
                    Label(showTrackRail ? "Tracks" : "Tracks", systemImage: showTrackRail ? "sidebar.left" : "sidebar.right")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background((showTrackRail ? Color.coachAmber : Color.white).opacity(showTrackRail ? 0.16 : 0.08), in: Capsule())
                        .foregroundStyle(showTrackRail ? Color.coachAmber : .white.opacity(0.8))
                }
                .buttonStyle(.plain)
                Button { store.setLoopLength(4) } label: {
                    Text("4")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .frame(width: 28, height: 28)
                        .background(store.loopOn && Int(store.loopBars) == 4 ? Color.coachSky.opacity(0.22) : Color.white.opacity(0.08), in: Capsule())
                        .foregroundStyle(store.loopOn && Int(store.loopBars) == 4 ? Color.coachSky : .white.opacity(0.8))
                }
                .buttonStyle(.plain)
                Button { store.setLoopLength(8) } label: {
                    Text("8")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .frame(width: 28, height: 28)
                        .background(store.loopOn && Int(store.loopBars) == 8 ? Color.coachSky.opacity(0.22) : Color.white.opacity(0.08), in: Capsule())
                        .foregroundStyle(store.loopOn && Int(store.loopBars) == 8 ? Color.coachSky : .white.opacity(0.8))
                }
                .buttonStyle(.plain)
                ArrangeMenus(gridOn: showGrid) { showGrid.toggle() }
                Spacer(minLength: 4)
                if store.selectedClipId != nil {
                    Button { deleteSelection() } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.coachRose)
                    .frame(width: 28)
                }
            }
            .frame(height: 44)
            .padding(.horizontal, 8)
            if let clipMenuID, let hit = clipMenuTarget(clipMenuID) {
                clipActionBar(track: hit.0, clip: hit.1)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            ScrollView(.vertical, showsIndicators: true) {
            HStack(alignment: .top, spacing: 0) {
                if showTrackRail || rollTrackID != nil {
                    VStack(spacing: 0) {
                        if showTrackRail {
                            Color.clear.frame(height: rowHeight)
                            ForEach(store.arrangementTracks) { track in
                                laneLabel(track)
                                Rectangle().fill(.white.opacity(0.06)).frame(height: 1)
                            }
                        } else {
                            Color.clear.frame(height: tracksBlockHeight)
                        }
                        if let rollTrackID {
                            ArrangeKeyColumn(trackID: rollTrackID, height: 220)
                                .frame(height: 220)
                        }
                    }
                    .frame(width: showTrackRail ? laneLabelWidth : 92)
                    .clipped()
                }
                ScrollView(.horizontal, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        ruler
                        ForEach(store.arrangementTracks) { track in
                            timelineLane(track)
                            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                        }
                        if let rollTrackID {
                            ArrangeRollGrid(trackID: rollTrackID, barWidth: barWidth, height: 220, showsPlayhead: false) { clipID, _ in
                                clipMenuID = clipID
                            }
                            .frame(height: 220)
                        }
                    }
                    .frame(width: laneWidth, alignment: .leading)
                    .overlay { arrangementOverlay }
                    .clipped()
                }
                .contentMargins(.horizontal, 0, for: .scrollContent)
                .defaultScrollAnchor(.leading)
                .simultaneousGesture(arrangementZoom)
            }
            .coordinateSpace(name: "studioArrange")
            .overlay {
                if store.arrangeTool == .lasso || lassoBox != nil {
                    studioLassoLayer
                }
            }
            }
            .scrollDisabled(store.arrangeTool == .lasso)
            .contentMargins(0, for: .scrollContent)
        }
        .background(Color.coachCard)
        .sheet(isPresented: $showBars) { barSheet }
    }

    private var laneWidth: CGFloat { CGFloat(max(1, store.songBars)) * barWidth }

    private var tracksBlockHeight: CGFloat {
        let rows = CGFloat(store.arrangementTracks.count)
        return rowHeight + rows * rowHeight + rows
    }

    /// Piano roll follows the selected track. Pad lanes edit the RMPad clip and stay on that track.
    private var rollTrackID: String? {
        let id = store.selectedTrackId
        guard id != "trk-master" else { return nil }
        if id == "trk-rmpad" || id.hasPrefix("trk-pad-") {
            return store.tracks.contains { $0.id == "trk-rmpad" } ? "trk-rmpad" : nil
        }
        return store.tracks.contains { $0.id == id } ? id : nil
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
                .allowsHitTesting(false)
            }
            cycleShade
            Rectangle()
                .fill(Color.coachAmber)
                .frame(width: 2)
                .frame(maxHeight: .infinity, alignment: .top)
                .offset(x: min(max(0, laneWidth - 2), max(0, playheadX)))
                .allowsHitTesting(false)
        }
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
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showBars = false }
                }
            }
        }
        .presentationDetents([.medium])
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
            cycleRuler
            HStack(spacing: 0) {
                ForEach(0..<max(1, store.songBars), id: \.self) { bar in
                    Text(showsBarNumber(bar) ? "\(bar)" : "")
                        .font(.system(size: 12, weight: bar % 4 == 0 ? .semibold : .regular, design: .rounded))
                        .lineLimit(1)
                        .foregroundStyle(bar % 4 == 0 ? .white : .white.opacity(0.4))
                        .padding(.leading, 2)
                        .frame(width: barWidth, height: rowHeight - 16, alignment: .topLeading)
                }
            }
            .frame(width: laneWidth, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(playheadDrag)
        }
        .frame(width: laneWidth, height: rowHeight, alignment: .topLeading)
        .coordinateSpace(name: "cycleLane")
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
                let tracks = store.arrangementTracks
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
                .fill((store.loopOn ? Color.coachSky : Color.white).opacity(store.loopOn ? 0.14 : 0.04))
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

    private var playheadX: CGFloat {
        CGFloat(max(0, shownPlayhead - 1)) * barWidth
    }

    private var playheadDrag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                scrubBar = bar(at: value.location.x)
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

    private var rowHeight: CGFloat { 52 }
    private var laneLabelWidth: CGFloat { 318 }

    private func laneLabel(_ track: DawTrack) -> some View {
        HStack(spacing: 6) {
            if track.id == "trk-rmpad" {
                Button { store.padLanesOpen.toggle() } label: {
                    Image(systemName: store.padLanesOpen ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 16, height: 22)
                }
                .buttonStyle(.plain)
            }
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(track.color)
                .frame(width: 3, height: 22)
            VStack(alignment: .leading, spacing: 0) {
                if renamingID == track.id {
                    TextField("Name", text: $renameDraft)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .textFieldStyle(.plain)
                        .submitLabel(.done)
                        .lineLimit(1)
                        .onSubmit { finishRename(track.id) }
                } else {
                    Text(track.name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            store.pickTrack(track.id)
                            renameDraft = track.name
                            renamingID = track.id
                        }
                }
                Text("\(track.num)  ·  \(store.tuneKey) \(store.tuneScale)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.42))
                    .lineLimit(1)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            StudioFader(db: track.faderDb, color: track.color, meter: store.stripMeters[track.id] ?? MeterState(), compact: true, horizontal: true) { value in
                store.updateTrack(track.id) { $0.faderDb = value }
            }
            PanKnob(pan: track.pan, color: track.color, compact: true) { value in
                store.updateTrack(track.id) { $0.pan = value }
            }
            mini("M", track.mute, .coachAmber) { store.updateTrack(track.id) { $0.mute.toggle() } }
            mini("S", track.solo, .coachSky) { store.updateTrack(track.id) { $0.solo.toggle() } }
            if track.id != "trk-master" {
                mini("R", track.arm, .coachRose) { store.arm(track.id) }
                Button { store.deleteTrack(track.id) } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: 24)
                        .foregroundStyle(Color.coachRose)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, track.parentId == nil ? 8 : 22)
        .padding(.trailing, 4)
        .frame(width: laneLabelWidth, height: rowHeight, alignment: .leading)
        .clipped()
        .background(store.arrangeSelection.contains(track.id) ? Color.coachAmber.opacity(0.14) : Color.clear)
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
        .onTapGesture { store.pickTrack(track.id) }
        .contextMenu {
            Button("Edit") { store.noteEditTrackID = track.id }
            Button("Duplicate") { store.duplicateLoop(trackID: track.id) }
            Button(track.mute ? "Unmute" : "Mute") { store.toggleArrangementMute(track.id) }
            if track.id != "trk-master" {
                Button("Delete", role: .destructive) { store.deleteTrack(track.id) }
            }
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
        let name = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty {
            store.updateTrack(id) { $0.name = name }
        }
        renamingID = nil
    }

    private func timelineLane(_ track: DawTrack) -> some View {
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
        .onTapGesture { store.pickTrack(track.id) }
    }

    private var mixer: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(store.tracks) { track in
                    VStack(spacing: 10) {
                        Text(track.name)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(track.color)
                            .lineLimit(1)
                        Text(track.stereo ? "Stereo" : "Mono")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.4))
                        PanKnob(pan: track.pan, color: track.color) { value in
                            store.updateTrack(track.id) { $0.pan = value }
                        }
                        HStack(spacing: 6) {
                            mini("M", track.mute, .coachAmber) { store.updateTrack(track.id) { $0.mute.toggle() } }
                            if track.id != "trk-master" {
                                mini("R", track.arm, .coachRose) { store.arm(track.id) }
                            }
                            mini("S", track.solo, .coachSky) { store.updateTrack(track.id) { $0.solo.toggle() } }
                        }
                        StudioFader(db: track.faderDb, color: track.color, meter: store.stripMeters[track.id] ?? MeterState()) { value in
                            store.updateTrack(track.id) { $0.faderDb = value }
                        }
                    }
                    .padding(12)
                    .frame(width: 156)
                    .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(alignment: .top) {
                        Capsule()
                            .fill(track.color)
                            .frame(width: 36, height: 4)
                            .padding(.top, 8)
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(store.selectedTrackId == track.id ? track.color.opacity(0.9) : Color.white.opacity(0.06), lineWidth: store.selectedTrackId == track.id ? 1.5 : 1)
                    )
                    .onTapGesture { store.selectedTrackId = track.id }
                    .contextMenu {
                        if track.id != "trk-master" {
                            Button("Delete track", role: .destructive) { store.deleteTrack(track.id) }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color.coachCard)
    }

    private var tuner: some View {
        @Bindable var store = store
        let target = store.meter.hz > 55
            ? PitchMath.corrected(hz: store.meter.hz, root: store.tuneKey, scale: store.tuneScale, retuneMs: store.retuneMs, formant: store.formant)
            : 0
        return VStack(alignment: .leading, spacing: 10) {
            Text("TRACKS")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.tracks.filter { $0.id != "trk-master" }) { track in
                        Button {
                            store.applyTune(to: track.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .lineLimit(1)
                                Text(track.kind == .vocal ? (track.tuned ? "Autotune" : "Vocal") : "Instrument")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(track.tuned ? Color.coachRose : .white.opacity(0.45))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(track.tuned ? Color.coachRose.opacity(0.18) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(track.tuned ? Color.coachRose.opacity(0.8) : Color.white.opacity(0.08), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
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
            if store.pitchMode == .auv3 {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(CoachCatalog.auv3) { plug in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(plug.name).font(.caption.weight(.heavy)).lineLimit(1)
                                Spacer()
                                Text(plug.code).font(.system(size: 8, design: .monospaced)).foregroundStyle(.white.opacity(0.4))
                            }
                            Text(plug.dev).font(.system(size: 9, design: .monospaced)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                            if store.installed.contains(plug.id) {
                                HStack {
                                    Button(store.loadedPlug == plug.id ? "ACTIVE" : "LOAD") {
                                        store.loadedPlug = plug.id
                                        store.tuneOn = true
                                        store.retuneMs = plug.name.contains("Melodic") ? 40 : 0
                                    }
                                        .buttonStyle(ChipStyle(on: store.loadedPlug == plug.id, tint: .coachMint))
                                    if store.loadedPlug == plug.id {
                                        Button("UI") { store.showTuner = true }
                                            .buttonStyle(ChipStyle(on: true, tint: .coachRose))
                                    }
                                }
                            } else {
                                Button("Install") { store.install(plug) }
                                    .buttonStyle(ChipStyle(on: false, tint: .coachSky))
                            }
                        }
                        .padding(8)
                        .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            } else {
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
                Button("Sync 90-day") {
                    if let page = CoachCatalog.pages.first(where: { $0.subKey == "audio1" }) {
                        store.syncSeasonTake(page)
                        store.open(.season)
                    }
                }
                .buttonStyle(ChipStyle(on: true, tint: .coachAmber))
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

private struct StudioToggle: View {
    var system: String
    var title: String
    var on: Bool
    var tint: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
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
        }
        .buttonStyle(.plain)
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
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct ArrangeMenus: View {
    @Environment(CoachStore.self) private var store
    var gridOn: Bool
    var toggleGrid: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Menu {
                toolButton(.arrow, "Arrow", "cursorarrow")
                toolButton(.lasso, "Lasso", "lasso")
                toolButton(.move, "Track Move", "arrow.up.arrow.down")
            } label: {
                Label("Tools", systemImage: store.arrangeTool.symbol)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.coachAmber)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.coachAmber.opacity(0.16), in: Capsule())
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
            Menu {
                Button(gridOn ? "Hide Grid" : "Show Grid", action: toggleGrid)
                Divider()
                ForEach([1, 2, 4, 8, 16, 32], id: \.self) { division in
                    Button(mark(store.quantizeDivision == division, "1/\(division)")) {
                        store.quantizeArrangement(division: division)
                    }
                }
                Button(mark(store.quantizeDivision == nil, "Off")) {
                    store.quantizeDivision = nil
                }
            } label: {
                Text(gridOn ? "Grid \(quantizeLabel)" : quantizeLabel)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.1), in: Capsule())
            }
        }
    }

    private var quantizeLabel: String {
        guard let division = store.quantizeDivision else { return "OFF" }
        return "1/\(division)"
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

struct TransportGlyph: View {
    var system: String
    var tint: Color = .white
    var prominent = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: prominent ? 18 : 14, weight: .semibold))
                .frame(width: 36, height: 36)
                .foregroundStyle(prominent ? Color.black : tint)
                .background(prominent ? Color.white : Color.white.opacity(0.1), in: Circle())
        }
        .buttonStyle(.plain)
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
                    Rectangle()
                        .fill(Color.coachAmber)
                        .frame(width: 2, height: map.gridHeight)
                        .offset(x: CGFloat(max(0, store.playhead - 1)) * barWidth)
                        .allowsHitTesting(false)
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
