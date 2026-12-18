import SwiftUI
import UniformTypeIdentifiers

struct RMCChannelStripView: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        let sync = store.sync
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 8) {
                ChannelStripColumnView(
                    state: sync.strip(for: sync.selectedTrackID) ?? ChannelStripState.make(
                        trackID: sync.selectedTrackID,
                        number: 1,
                        name: store.selectedTrack.name,
                        hex: store.selectedTrack.hex,
                        type: .audio,
                        stereo: store.selectedTrack.stereo,
                        instrument: store.selectedTrack.kind == .instrument
                    ),
                    compact: true
                )
                ChannelStripColumnView(state: sync.destinationStrip, compact: true, isDestination: true)
            }
            .padding(6)
        }
        .background(RMCTheme.obsidian)
        .onAppear {
            sync.attach(store)
        }
    }
}

struct ChannelStripColumnView: View, Equatable {
    static func == (lhs: ChannelStripColumnView, rhs: ChannelStripColumnView) -> Bool {
        lhs.state == rhs.state
            && lhs.compact == rhs.compact
            && lhs.isDestination == rhs.isDestination
            && lhs.mixerPage == rhs.mixerPage
            && lhs.stripWidth == rhs.stripWidth
            && lhs.stripHeight == rhs.stripHeight
            && lhs.faderHeight == rhs.faderHeight
            && lhs.selectionID == rhs.selectionID
            && lhs.tone == rhs.tone
            && lhs.ssl == rhs.ssl
    }

    @Environment(CoachStore.self) private var store
    var state: ChannelStripState
    var compact: Bool = false
    var isDestination: Bool = false
    var mixerPage: Bool = false
    var stripWidth: CGFloat? = nil
    var stripHeight: CGFloat? = nil
    /// Fader travel on the mixer. Grows so the strip fills the window, shrinks so opened sections still fit.
    var faderHeight: CGFloat = 210
    var selectionID: String = ""
    var tone: StripTone = StripTone(track: nil)
    var ssl: SSLChannel = SSLChannel()

    @State private var showPresets = false
    @State private var showPlugins = false
    @State private var pluginSlot: InsertSlot?
    @State private var dragPan: Float?
    @State private var titleDraft = ""
    @FocusState private var titleFocused: Bool
    @State private var openHeader = false
    @State private var openInput = false
    @State private var openInserts = false
    @State private var openRoute = false

    private var sync: DAWSyncCoordinator { store.sync }
    private var width: CGFloat { stripWidth ?? 168 }
    private var usesFixedWidth: Bool { compact == false || stripWidth != nil }
    private var live: ChannelStripState { sync.strip(for: state.trackID) ?? state }

    /// Mixer column. Upper bays take the taller share. The meter and fader stay a little under half the page.
    @ViewBuilder private var fittedChassis: some View {
        if let stripHeight {
            let bottom = stripHeight * 0.42
            let travel = max(110, bottom - 84)
            channelChassis(fader: travel, columnHeight: stripHeight)
                .frame(width: width, height: stripHeight, alignment: .top)
        } else {
            channelChassis(fader: faderHeight, columnHeight: nil)
        }
    }

    private func channelChassis(fader: CGFloat, columnHeight: CGFloat?) -> some View {
        SSLChannelChassis(
            state: live,
            tone: toneNow,
            ssl: sslNow,
            titleDraft: $titleDraft,
            titleFocused: $titleFocused,
            onOpenPlugins: {
                pluginSlot = nil
                showPlugins = true
            },
            onOpenSlot: { slot in
                pluginSlot = slot
                showPlugins = true
            },
            faderHeight: fader,
            columnHeight: columnHeight
        )
    }

    var body: some View {
        fittedChassis
        .frame(
            minWidth: usesFixedWidth ? width : nil,
            idealWidth: usesFixedWidth ? width : nil,
            maxWidth: usesFixedWidth ? width : .infinity,
            alignment: .top
        )
        .clipped()
        .background(SSLMetal.frame)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        )
        .contextMenu {
            Button("Select") { sync.selectTrack(state.trackID) }
            if mixerPage, state.trackID != "trk-master", store.tracks.contains(where: { $0.id == state.trackID }) {
                Button("Delete track", role: .destructive) { store.deleteTrack(state.trackID) }
            }
        }
        .onAppear { titleDraft = live.name }
        .onChange(of: live.name) { _, name in
            if titleFocused == false, titleDraft != name { titleDraft = name }
        }
        .sheet(isPresented: $showPlugins) {
            AUPluginPicker(trackID: state.trackID, slot: pluginSlot) { showPlugins = false }
        }
        .sheet(isPresented: Binding(get: { sync.showEQEditor && sync.selectedTrackID == state.trackID }, set: { sync.showEQEditor = $0 })) {
            ChannelEQEditor(trackID: state.trackID)
        }
    }

    private var sslNow: SSLChannel {
        if mixerPage { return ssl }
        return store.tracks.first { $0.id == state.trackID }?.ssl ?? ssl
    }

    private var stripStack: some View {
        VStack(spacing: 10) {
            dropdownCard("Signal", system: "waveform", open: $openHeader) {
                header
                eqThumb
            }
            dropdownCard("MIDI & Input", system: "pianokeys", open: $openInput) {
                if live.type == .instrument || live.midiFX.isEmpty == false {
                    midiFX
                }
                if live.type == .audio || live.type == .master {
                    hardwareControls
                }
                inputRow
            }
            dropdownCard("Inserts & Sends", system: "slider.vertical.3", open: $openInserts) {
                insertStack
                sendStack
            }
            dropdownCard("Routing", system: "arrow.triangle.branch", open: $openRoute) {
                routingStack
            }
            glassCard { signatureRow }
            glassCard { sslConsole }
            glassCard { faderBay }
            glassCard {
                if mixerPage { mixerExtras }
                nameplate
            }
        }
        .padding(8)
    }

    private func glassCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(StripChrome.cardBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(StripChrome.cardBorder, lineWidth: 1))
    }

    private func dropdownCard<Content: View>(_ title: String, system: String, open: Binding<Bool>, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                open.wrappedValue.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: system)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(open.wrappedValue ? 0.85 : 0.4))
                    Text(title == "Signal" ? live.name : title)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(open.wrappedValue ? 1 : 0.72))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open.wrappedValue {
                content()
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StripChrome.cardBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(StripChrome.cardBorder, lineWidth: 1))
    }

    private var header: some View {
        VStack(spacing: 4) {
            Menu {
                Button("Save Channel Strip Setting") { sync.savePreset(state.trackID) }
                Button("Load Channel Strip Setting") { sync.loadPreset(state.trackID) }
                Button("Copy Channel Strip Setting") { sync.copyStrip(state.trackID) }
                Button("Paste Channel Strip Setting") { sync.pasteStrip(state.trackID) }
            } label: {
                Text(live.presetName)
                    .font(.system(size: 8, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.08), in: Capsule())
            }
            .menuStyle(.borderlessButton)
            HStack(spacing: 4) {
                Text("GR")
                    .font(.system(size: 7, weight: .heavy, design: .monospaced))
                    .foregroundStyle(RMCTheme.amber)
                GainReductionMeter(amount: live.gainReductionDB)
                Text(String(format: "-%.1f", live.gainReductionDB))
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(RMCTheme.amber)
            }
            HStack(spacing: 4) {
                Button(live.usingSnapshotB ? "B" : "A") { sync.toggleAB(state.trackID) }
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RMCTheme.amber, in: Capsule())
                    .buttonStyle(.plain)
                Spacer()
                Button {
                    sync.updateStrip(state.trackID) { $0.powered.toggle() }
                } label: {
                    Circle()
                        .fill(live.powered ? RMCTheme.emerald : Color.white.opacity(0.2))
                        .frame(width: 10, height: 10)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(live.powered ? "Power is on. Press to silence this strip." : "Power is off. Press to turn this strip back on.")
            }
        }
    }

    private var eqThumb: some View {
        Button {
            sync.openEQ(state.trackID)
        } label: {
            EQCurveThumb(accent: live.accent, inserts: live.audioFX)
                .frame(height: 28)
        }
        .buttonStyle(.plain)
    }

    private var midiFX: some View {
        VStack(spacing: 3) {
            ForEach(live.midiFX) { slot in
                Menu {
                    ForEach(["Arpeggiator", "Chord Trigger", "Note Repeater", "Velocity Processor", "Transposer"], id: \.self) { name in
                        Button(name) {
                            sync.updateStrip(state.trackID) { strip in
                                if let index = strip.midiFX.firstIndex(where: { $0.id == slot.id }) {
                                    strip.midiFX[index].pluginName = name
                                }
                            }
                        }
                    }
                    if slot.pluginName != nil {
                        Button("Clear MIDI FX") {
                            sync.updateStrip(state.trackID) { strip in
                                if let index = strip.midiFX.firstIndex(where: { $0.id == slot.id }) {
                                    strip.midiFX[index].pluginName = nil
                                }
                            }
                        }
                    }
                } label: {
                    slotPill(slot.pluginName ?? "MIDI FX", active: slot.pluginName != nil, bypassed: slot.isBypassed)
                }
                .menuStyle(.borderlessButton)
            }
        }
    }

    private var hardwareControls: some View {
        VStack(spacing: 3) {
            HStack {
                Text("GAIN")
                    .font(.system(size: 7, weight: .heavy))
                    .foregroundStyle(.white.opacity(0.45))
                Slider(
                    value: Binding(
                        get: { Double(live.inputGainDB) },
                        set: { value in sync.updateStrip(state.trackID) { $0.inputGainDB = Float(value) } }
                    ),
                    in: -12...12
                )
                .tint(RMCTheme.amber)
            }
            HStack(spacing: 3) {
                miniToggle("48V", live.phantomPower) { sync.updateStrip(state.trackID) { $0.phantomPower.toggle() } }
                miniToggle("HPF", live.highPassEnabled) { sync.updateStrip(state.trackID) { $0.highPassEnabled.toggle() } }
                miniToggle("Ø", live.phaseInverted) { sync.updateStrip(state.trackID) { $0.phaseInverted.toggle() } }
            }
        }
    }

    private var inputRow: some View {
        HStack(spacing: 4) {
            Button(live.format.rawValue) {
                sync.updateStrip(state.trackID) { strip in
                    strip.format = strip.format == .stereo ? .mono : .stereo
                }
            }
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(RMCTheme.cyan)
            .buttonStyle(.plain)
            Menu {
                Button("RMPad Synth") { sync.updateStrip(state.trackID) { $0.inputSource = "RMPad Synth" } }
                Button("In 1") { sync.updateStrip(state.trackID) { $0.inputSource = "In 1" } }
                Button("In 1-2") { sync.updateStrip(state.trackID) { $0.inputSource = "In 1-2" } }
                Button("Bus 1") { sync.updateStrip(state.trackID) { $0.inputSource = "Bus 1" } }
                Button("Stereo Mix") { sync.updateStrip(state.trackID) { $0.inputSource = "Stereo Mix" } }
                Button("Host AU Instrument") {
                    pluginSlot = nil
                    showPlugins = true
                }
            } label: {
                slotPill(live.inputSource, active: true, bypassed: false)
            }
            .menuStyle(.borderlessButton)
        }
    }

    private var insertStack: some View {
        VStack(spacing: 3) {
            ForEach(live.audioFX) { slot in
                HStack(spacing: 3) {
                    Button {
                        sync.updateStrip(state.trackID) { strip in
                            if let index = strip.audioFX.firstIndex(where: { $0.id == slot.id }) {
                                strip.audioFX[index].isBypassed.toggle()
                            }
                        }
                    } label: {
                        Circle()
                            .fill(slot.isBypassed || slot.pluginName == nil ? Color.white.opacity(0.2) : RMCTheme.cyan)
                            .frame(width: 6, height: 6)
                    }
                    .buttonStyle(.plain)
                    Button {
                        pluginSlot = slot
                        showPlugins = true
                    } label: {
                        Text(slot.pluginName ?? "+ Insert")
                            .font(.system(size: 8, weight: .semibold, design: .rounded))
                            .foregroundStyle(slot.pluginName == nil ? .white.opacity(0.35) : .white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 4)
                            .background((slot.pluginName == nil ? Color.black : RMCTheme.cyan.opacity(0.22)), in: RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                }
            }
            Button("+ Insert") {
                pluginSlot = nil
                showPlugins = true
            }
            .font(.system(size: 8, weight: .heavy))
            .foregroundStyle(RMCTheme.cyan)
            .buttonStyle(.plain)
        }
    }

    private var sendStack: some View {
        VStack(spacing: 3) {
            ForEach(live.sends) { send in
                HStack(spacing: 4) {
                    SendKnob(value: send.sendLevelDB) { value in
                        sync.updateStrip(state.trackID) { strip in
                            if let index = strip.sends.firstIndex(where: { $0.id == send.id }) {
                                strip.sends[index].sendLevelDB = value
                            }
                        }
                        sync.targetAutomation(send.busIndex == 1 ? .bus1Send : .bus2Send)
                    }
                    Button {
                        sync.destination = .aux(send.busIndex)
                    } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Bus \(send.busIndex) \(send.busName)")
                                .font(.system(size: 7, weight: .semibold))
                            Text(String(format: "%.1f dB", send.sendLevelDB))
                                .font(.system(size: 7, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        ForEach(SendTapPoint.allCases) { point in
                            Button(point.rawValue) {
                                sync.updateStrip(state.trackID) { strip in
                                    if let index = strip.sends.firstIndex(where: { $0.id == send.id }) {
                                        strip.sends[index].tapPoint = point
                                    }
                                }
                            }
                        }
                        Button(send.isBypassed ? "Enable Send" : "Bypass Send") {
                            sync.updateStrip(state.trackID) { strip in
                                if let index = strip.sends.firstIndex(where: { $0.id == send.id }) {
                                    strip.sends[index].isBypassed.toggle()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var routingStack: some View {
        VStack(spacing: 3) {
            Menu {
                ForEach(["Stereo Out", "Stereo Out 1-2", "Bus 1", "Bus 2", "No Output"], id: \.self) { dest in
                    Button(dest) { sync.updateStrip(state.trackID) { $0.outputDestination = dest } }
                }
            } label: {
                slotPill(live.outputDestination, active: true, bypassed: false)
            }
            .menuStyle(.borderlessButton)
            HStack(spacing: 3) {
                Menu {
                    ForEach(["Drums", "Bass", "Perc", "---"], id: \.self) { group in
                        Button(group) { sync.updateStrip(state.trackID) { $0.groupName = group == "---" ? nil : group } }
                    }
                } label: {
                    slotPill(live.groupName ?? "Group", active: live.groupName != nil, bypassed: false)
                }
                .menuStyle(.borderlessButton)
                Button {
                    sync.destination = .vca
                    sync.updateStrip(state.trackID) { $0.vcaName = "VCA 1" }
                } label: {
                    slotPill(live.vcaName ?? "VCA", active: live.vcaName != nil, bypassed: false)
                }
                .buttonStyle(.plain)
            }
            Menu {
                ForEach(AutomationMode.allCases) { mode in
                    Button(mode.rawValue) { sync.updateStrip(state.trackID) { $0.automationMode = mode } }
                }
            } label: {
                Text(live.automationMode.rawValue)
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(live.automationMode.tint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 3)
                    .background(live.automationMode.tint.opacity(0.15), in: Capsule())
            }
            .menuStyle(.borderlessButton)
        }
    }

    private var signatureRow: some View {
        VStack(spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        miniToggle("GLIDE", live.glide > 0.25, fillsWidth: true) { sync.updateStrip(state.trackID) { $0.glide = $0.glide > 0.25 ? 0.1 : 0.6 } }
                        miniToggle("LOCK", live.subLock, fillsWidth: true) { sync.updateStrip(state.trackID) { $0.subLock.toggle() } }
                    }
                    HStack(spacing: 4) {
                        miniToggle("PUNCH", live.punch > 0.55, fillsWidth: true) { sync.updateStrip(state.trackID) { $0.punch = $0.punch > 0.55 ? 0.4 : 0.8 } }
                        miniToggle("TAIL", live.tail > 0.55, fillsWidth: true) { sync.updateStrip(state.trackID) { $0.tail = $0.tail > 0.55 ? 0.4 : 0.8 } }
                    }
                    HStack(spacing: 4) {
                        miniToggle("DROP", live.dropArmed, fillsWidth: true) { sync.updateStrip(state.trackID) { $0.dropArmed.toggle() } }
                        miniToggle("FRZ", live.frozen, fillsWidth: true) { sync.updateStrip(state.trackID) { $0.frozen.toggle() } }
                    }
                }
                .frame(maxWidth: .infinity)
                VStack(spacing: 4) {
                    Text("VIBE")
                        .font(.system(size: 7, weight: .heavy))
                        .foregroundStyle(.white.opacity(0.45))
                    VibeFader(value: live.vibe) { value in
                        sync.updateStrip(state.trackID) { strip in
                            strip.vibe = value
                            if strip.autoGain {
                                strip.volumeDB = max(-60, min(6, strip.volumeDB - value * 1.5 + 0.5))
                            }
                        }
                    }
                    .frame(height: 78)
                }
                .frame(width: 28)
            }
            miniToggle("AUTO GAIN", live.autoGain, fillsWidth: true) {
                sync.updateStrip(state.trackID) { $0.autoGain.toggle() }
            }
        }
    }

    private var toneNow: StripTone {
        mixerPage ? tone : StripTone(track: store.tracks.first { $0.id == state.trackID })
    }

    private var sslConsole: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                sslBand("HI", toneNow.high, .high)
                sslBand("MID", toneNow.mid, .mid)
                sslBand("LO", toneNow.low, .low)
            }
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { slot in
                    sslFX(slot)
                }
            }
            busSendRow(1, "Bus 1 Verb")
            busSendRow(2, "Bus 2 Delay")
        }
    }

    private func busSendRow(_ bus: Int, _ title: String) -> some View {
        let send = live.sends.first { $0.busIndex == bus }
        let level = send?.sendLevelDB ?? (bus == 1 ? -12.4 : -18)
        return HStack(spacing: 8) {
            SendKnob(value: level) { value in
                sync.updateStrip(state.trackID) { strip in
                    if let index = strip.sends.firstIndex(where: { $0.busIndex == bus }) {
                        strip.sends[index].sendLevelDB = value
                        strip.sends[index].isBypassed = false
                    }
                }
                sync.targetAutomation(bus == 1 ? .bus1Send : .bus2Send)
            }
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(String(format: "%.1f dB", level))
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }

    private func sslBand(_ title: String, _ value: Double, _ band: CoachStore.EQBand) -> some View {
        VStack(spacing: 3) {
            SSLCapKnob(value: value, tint: RMCTheme.cyan) { next in
                store.setEQ(state.trackID, band: band, value: next)
            }
            Text(title)
                .font(.system(size: 7, weight: .heavy, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
    }

    private func sslFX(_ slot: Int) -> some View {
        let name = toneNow.fx.indices.contains(slot) ? toneNow.fx[slot] : ""
        let level = toneNow.levels.indices.contains(slot) ? toneNow.levels[slot] : 0.5
        return VStack(spacing: 3) {
            Menu {
                Button("None") { store.assignQuickFX(state.trackID, slot: slot, name: "") }
                ForEach(AutomationEffect.allCases) { effect in
                    Button(effect.rawValue) { store.assignQuickFX(state.trackID, slot: slot, name: effect.rawValue) }
                }
            } label: {
                Text(name.isEmpty ? "FX \(slot + 1)" : name)
                    .font(.system(size: 7, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .foregroundStyle(name.isEmpty ? .white.opacity(0.45) : .black)
                    .background(name.isEmpty ? Color.white.opacity(0.08) : RMCTheme.amber, in: Capsule())
            }
            .menuStyle(.borderlessButton)
            .frame(maxWidth: .infinity)
            SSLCapKnob(value: level, tint: RMCTheme.amber) { next in
                store.setQuickFXLevel(state.trackID, slot: slot, value: next)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var faderBay: some View {
        VStack(spacing: 6) {
            HStack {
                Text(String(format: "%.1f dB", live.volumeDB))
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                Spacer()
                Button {
                    sync.updateStrip(state.trackID) { $0.maxPeakHoldDB = $0.currentPeakDB }
                } label: {
                    Text(String(format: "%.1f", live.maxPeakHoldDB))
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(live.maxPeakHoldDB > 0 ? RMCTheme.crimson : .white.opacity(0.7))
                }
                .buttonStyle(.plain)
            }
            HStack(alignment: .bottom, spacing: 6) {
                StripFader(db: live.volumeDB) { value in
                    sync.updateStrip(state.trackID) { $0.volumeDB = value }
                    sync.targetAutomation(.volume)
                }
                TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { _ in
                    let meter = store.stripMeters[state.trackID] ?? MeterState()
                    LevelMeterCanvas(peakL: Float(meter.left), peakR: Float(meter.right), hold: Float(max(meter.holdL, meter.holdR)))
                }
                .frame(width: 16, height: mixerPage ? max(140, (stripHeight ?? 520) * 0.28) : 110)
            }
            .frame(height: mixerPage ? max(148, (stripHeight ?? 520) * 0.28) : 118)
            HStack(spacing: 6) {
                PanDial(pan: dragPan ?? live.pan) { value in
                    dragPan = value
                    sync.updateStrip(state.trackID) { $0.pan = value }
                    sync.targetAutomation(.pan)
                } onEnd: {
                    dragPan = nil
                }
                Text(panLabel(live.pan))
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity)
            }
            HStack(spacing: 4) {
                armButton("R", live.isRecordArmed, RMCTheme.crimson, expands: true) {
                    if state.trackID.hasPrefix("aux") == false, store.tracks.contains(where: { $0.id == state.trackID }) {
                        store.arm(state.trackID)
                        let armed = store.tracks.first(where: { $0.id == state.trackID })?.arm ?? false
                        sync.updateStrip(state.trackID) { $0.isRecordArmed = armed }
                    } else {
                        sync.updateStrip(state.trackID) { $0.isRecordArmed.toggle() }
                    }
                }
                armButton("I", live.isInputMonitoring, RMCTheme.amber, expands: true) {
                    let turningOn = live.isInputMonitoring == false
                    sync.updateStrip(state.trackID) { $0.isInputMonitoring.toggle() }
                    if turningOn { store.monitorOn = true }
                }
                armButton("Ø", live.phaseInverted, RMCTheme.cyan, expands: true) {
                    sync.updateStrip(state.trackID) { $0.phaseInverted.toggle() }
                }
            }
            if (isDestination && live.type == .master) || (mixerPage && live.type == .master) {
                Button("BOUNCE") { store.flash("Bounce queued for Stereo Out") }
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(RMCTheme.amber, in: Capsule())
                    .buttonStyle(.plain)
            }
            HStack(spacing: 4) {
                Button("M") {
                    let next = (store.tracks.first(where: { $0.id == state.trackID })?.mute ?? live.isMuted) == false
                    if store.tracks.contains(where: { $0.id == state.trackID }) {
                        store.updateTrack(state.trackID) { $0.mute = next }
                    }
                    sync.updateStrip(state.trackID) { $0.isMuted = next }
                }
                .buttonStyle(StripChipStyle(on: live.isMuted, tint: RMCTheme.amber))
                Button("S") {
                    let next = (store.tracks.first(where: { $0.id == state.trackID })?.solo ?? live.isSoloed) == false
                    if store.tracks.contains(where: { $0.id == state.trackID }) {
                        store.updateTrack(state.trackID) { $0.solo = next }
                    }
                    sync.updateStrip(state.trackID) { $0.isSoloed = next }
                }
                .buttonStyle(StripChipStyle(on: live.isSoloed, tint: RMCTheme.cyan))
                .contextMenu {
                    Button("Solo Safe") { sync.updateStrip(state.trackID) { $0.soloSafe.toggle() } }
                }
            }
        }
    }

    private var mixerExtras: some View {
        VStack(alignment: .leading, spacing: 4) {
            if store.tracks.first(where: { $0.id == state.trackID })?.kind == .vocal {
                let tuned = store.tracks.first(where: { $0.id == state.trackID })?.tuned == true
                HStack(spacing: 4) {
                    Button("Auto-Tune") { store.toggleVocalTune(state.trackID) }
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(tuned ? .black : .white.opacity(0.7))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(tuned ? RMCTheme.crimson : Color.white.opacity(0.08), in: Capsule())
                        .buttonStyle(.plain)
                    Button("Edit") { store.mixerAutotuneEditID = state.trackID }
                        .font(.system(size: 8, weight: .semibold))
                        .buttonStyle(.plain)
                        .disabled(tuned == false)
                }
            }
            TextField(
                "Notes",
                text: Binding(
                    get: { store.tracks.first(where: { $0.id == state.trackID })?.mixerNotes ?? "" },
                    set: { store.setMixerNotes(trackID: state.trackID, text: $0) }
                )
            )
            .font(.system(size: 8, weight: .medium, design: .rounded))
            .textFieldStyle(.plain)
            .padding(4)
            .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 4))
        }
    }

    private var nameplate: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Rectangle().fill(live.accent).frame(width: 4)
                if mixerPage {
                    Text(toneNow.number.isEmpty ? String(format: "%02d", live.trackNumber) : toneNow.number)
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                    if state.trackID != "trk-master" {
                        Button { store.deleteTrack(state.trackID) } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(RMCTheme.crimson)
                        }
                        .buttonStyle(.plain)
                        .help("Deletes this channel and its arrangement track.")
                    }
                    TextField("Title", text: $titleDraft)
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .textFieldStyle(.plain)
                        .focused($titleFocused)
                        .onSubmit { commitTitle() }
                        .onChange(of: titleFocused) { _, focused in
                            if focused == false { commitTitle() }
                        }
                } else {
                    Text(String(format: "%02d  %@", live.trackNumber, live.name.uppercased()))
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { sync.selectTrack(state.trackID) }
            if mixerPage, state.trackID != "trk-master", state.trackID.hasPrefix("trk-group-") == false {
                groupMenu
            }
            Text(trackTypeLabel)
                .font(.system(size: 8, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.leading, 8)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 4)
        .background(live.accent.opacity(0.22))
    }

    private var groupMenu: some View {
        let current = store.tracks.first(where: { $0.id == state.trackID })?.groupIndex
        return Menu {
            Button("No Group") { store.assignGroup(state.trackID, group: nil) }
            ForEach(1...10, id: \.self) { group in
                Button("Group \(group)") { store.assignGroup(state.trackID, group: group) }
            }
        } label: {
            Text(current == nil ? "Group" : "Group \(current ?? 0)")
                .font(.system(size: 8, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(current == nil ? Color.white.opacity(0.7) : Color.coachAmber, in: Capsule())
        }
        .menuStyle(.borderlessButton)
        .frame(maxWidth: .infinity)
    }

    private var trackTypeLabel: String {
        let id = state.trackID
        if id.hasPrefix("trk-group-") { return "Group" }
        if id == "trk-rmpad" || id.hasPrefix("trk-pad-") { return "RMPad" }
        if id == "trk-piano" { return "Piano" }
        if id.hasPrefix("aux") { return "Aux" }
        if id.hasPrefix("vca") { return "VCA" }
        if id == "trk-master" || live.type == .master { return "Master" }
        guard let track = store.tracks.first(where: { $0.id == id }) else {
            return live.type.rawValue.capitalized
        }
        switch track.kind {
        case .vocal: return "Vocal"
        case .instrument: return "Instrument"
        case .bus: return "Bus"
        }
    }

    private func commitTitle() {
        let trimmed = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else {
            titleDraft = live.name
            return
        }
        sync.renameStrip(state.trackID, to: trimmed)
    }

    private func slotPill(_ title: String, active: Bool, bypassed: Bool) -> some View {
        Text(title)
            .font(.system(size: 8, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .foregroundStyle(bypassed ? .white.opacity(0.35) : .white.opacity(active ? 0.92 : 0.45))
            .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 4))
    }

    private func miniToggle(_ title: String, _ on: Bool, fillsWidth: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 7, weight: .heavy))
                .foregroundStyle(on ? .black : .white.opacity(0.7))
                .padding(.horizontal, 4)
                .padding(.vertical, 3)
                .frame(maxWidth: fillsWidth ? .infinity : nil)
                .background(on ? RMCTheme.amber : Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: fillsWidth ? .infinity : nil)
    }

    private func armButton(_ title: String, _ on: Bool, _ tint: Color, expands: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9, weight: .heavy))
                .frame(maxWidth: expands ? .infinity : 22, minHeight: 18)
                .foregroundStyle(on ? .black : .white.opacity(0.75))
                .background(on ? tint : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }

    private func panLabel(_ pan: Float) -> String {
        let value = Int((pan * 64).rounded())
        if value == 0 { return "C" }
        return value < 0 ? "L\(abs(value))" : "R\(value)"
    }
}

private enum StripChrome {
    static let darkBg = Color(red: 13/255, green: 17/255, blue: 26/255)
    static let cardBg = Color(red: 22/255, green: 28/255, blue: 38/255).opacity(0.7)
    static let cardBorder = Color.white.opacity(0.12)
}

private struct StripChipStyle: ButtonStyle {
    var on: Bool
    var tint: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 9, weight: .heavy))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .foregroundStyle(on ? .black : .white.opacity(0.8))
            .background(on ? tint : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct GainReductionMeter: View {
    var amount: Float
    var body: some View {
        Canvas { context, size in
            let steps = 8
            let lit = Int(min(1, max(0, amount / 12)) * Float(steps))
            let w = size.width / CGFloat(steps)
            for index in 0..<steps {
                let rect = CGRect(x: CGFloat(index) * w + 0.5, y: 1, width: w - 1, height: size.height - 2)
                context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(index < lit ? RMCTheme.amber : Color.white.opacity(0.08)))
            }
        }
        .frame(height: 6)
    }
}

struct EQCurveThumb: View {
    var accent: Color
    var inserts: [InsertSlot]
    var body: some View {
        Canvas { context, size in
            var path = Path()
            let eqOn = inserts.contains { $0.pluginName == "Channel EQ" && $0.isBypassed == false }
            path.move(to: CGPoint(x: 0, y: size.height * 0.62))
            for x in stride(from: 0, through: size.width, by: 2) {
                let t = x / max(1, size.width)
                let bump = eqOn ? sin(t * .pi * 2) * 0.18 + exp(-pow((t - 0.35) * 6, 2)) * 0.22 : 0.04
                let y = size.height * (0.62 - bump)
                path.addLine(to: CGPoint(x: x, y: y))
            }
            context.stroke(path, with: .color(accent), lineWidth: 1.2)
        }
        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 4))
    }
}

struct LevelMeterCanvas: View {
    var peakL: Float
    var peakR: Float
    var hold: Float
    var body: some View {
        Canvas { context, size in
            func fill(_ peak: Float, x: CGFloat, w: CGFloat) {
                let norm = CGFloat(min(1, max(0, (peak + 60) / 66)))
                let steps = 18
                let h = size.height / CGFloat(steps)
                let lit = Int(norm * CGFloat(steps))
                for index in 0..<steps {
                    let level = steps - index
                    let color: Color = level > 15 ? RMCTheme.crimson : (level > 11 ? RMCTheme.amber : RMCTheme.emerald)
                    let rect = CGRect(x: x, y: CGFloat(index) * h + 0.4, width: w, height: h - 0.8)
                    context.fill(Path(rect), with: .color(index >= steps - lit ? color : Color.white.opacity(0.08)))
                }
            }
            fill(peakL, x: 0, w: size.width * 0.45)
            fill(peakR, x: size.width * 0.55, w: size.width * 0.45)
            let holdY = size.height * (1 - CGFloat(min(1, max(0, (hold + 60) / 66))))
            context.fill(Path(CGRect(x: 0, y: holdY, width: size.width, height: 1)), with: .color(.white.opacity(0.8)))
        }
    }
}

private struct VibeFader: View {
    var value: Float
    var onChange: (Float) -> Void

    var body: some View {
        GeometryReader { geo in
            let norm = CGFloat(min(1, max(0, value)))
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.white.opacity(0.08)).frame(width: 4)
                Capsule().fill(RMCTheme.violet.opacity(0.85)).frame(width: 4, height: max(4, geo.size.height * norm))
                RoundedRectangle(cornerRadius: 2)
                    .fill(LinearGradient(colors: [.white, Color.gray], startPoint: .top, endPoint: .bottom))
                    .frame(width: 16, height: 8)
                    .offset(y: -(geo.size.height * norm) + 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .contentShape(Rectangle())
            
            .allowsHitTesting(true)
            .zIndex(1000).controlGrab { drag in
                let y = 1 - min(1, max(0, drag.location.y / max(1, geo.size.height)))
                onChange(Float(y))
            } onDoubleTap: {
                onChange(0.5)
            }
        }
        .frame(width: 22)
    }
}

struct StripTone: Equatable {
    var number: String
    var high: Double
    var mid: Double
    var low: Double
    var fx: [String]
    var levels: [Double]

    init(track: DawTrack?) {
        number = track?.num ?? ""
        high = track?.eqHigh ?? 0.5
        mid = track?.eqMid ?? 0.5
        low = track?.eqLow ?? 0.5
        fx = track.map { Array($0.quickFX.prefix(3)) } ?? ["", "", ""]
        levels = track.map { Array($0.quickFXLevel.prefix(3)) } ?? [0.5, 0.5, 0.5]
    }
}

struct SSLCapKnob: View {
    var value: Double
    var tint: Color
    var onChange: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let norm = CGFloat(min(1, max(0, value)))
            ZStack {
                Capsule().fill(Color.white.opacity(0.08)).frame(width: 3)
                Circle()
                    .fill(LinearGradient(colors: [.white, Color(white: 0.55)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(tint, lineWidth: 1.5))
                    .offset(y: (0.5 - norm) * (geo.size.height - 16))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            
            .allowsHitTesting(true)
            .zIndex(1000).controlGrab { drag in
                let y = 1 - min(1, max(0, drag.location.y / max(1, geo.size.height)))
                onChange(Double(y))
            } onDoubleTap: {
                onChange(0.5)
            }
        }
        .frame(width: 22, height: 52)
    }
}

struct StripFader: View {
    var db: Float
    var onChange: (Float) -> Void
    var body: some View {
        GeometryReader { geo in
            let minDb: Float = -60
            let maxDb: Float = 12
            // Same span as SSLScaledFader so 0 dB matches the meter zero.
            let norm = CGFloat((db - minDb) / (maxDb - minDb))
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 8)
                RoundedRectangle(cornerRadius: 2)
                    .fill(RMCTheme.amber.opacity(0.35))
                    .frame(width: 8, height: max(6, geo.size.height * norm))
                RoundedRectangle(cornerRadius: 2)
                    .fill(LinearGradient(colors: [.white, Color(white: 0.62)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 22, height: 16)
                    .overlay(alignment: .center) {
                        Rectangle().fill(Color.black.opacity(0.55)).frame(width: 14, height: 1)
                    }
                    .offset(y: -(geo.size.height * norm) + 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .contentShape(Rectangle())
            
            .allowsHitTesting(true)
            .zIndex(1000).controlGrab { value in
                let y = 1 - min(1, max(0, value.location.y / max(1, geo.size.height)))
                onChange(minDb + Float(y) * (maxDb - minDb))
            } onDoubleTap: {
                onChange(0)
            }
        }
        .frame(width: 26)
    }
}

struct PanDial: View {
    var pan: Float
    var onChange: (Float) -> Void
    var onEnd: () -> Void
    @State private var origin: Float?

    var body: some View {
        Circle()
            .stroke(Color.white.opacity(0.15), lineWidth: 3)
            .overlay(
                Capsule()
                    .fill(RMCTheme.cyan)
                    .frame(width: 2, height: 8)
                    .offset(y: -6)
                    .rotationEffect(.degrees(Double(pan) * 135))
            )
            .frame(width: 28, height: 28)
            .contentShape(Circle())
            
            .allowsHitTesting(true)
            .zIndex(1000).controlGrab { value in
                if origin == nil { origin = pan }
                let next = (origin ?? pan) + Float(value.translation.width - value.translation.height) * 0.012
                onChange(min(0.984, max(-1, next)))
            } onEnded: {
                origin = nil
                onEnd()
            } onDoubleTap: {
                onChange(0)
            }
    }
}

struct SendKnob: View {
    var value: Float
    var onChange: (Float) -> Void
    @State private var dragStart: Float?

    var body: some View {
        Circle()
            .trim(from: 0.12, to: 0.12 + CGFloat(min(1, max(0, (value + 60) / 66))) * 0.76)
            .stroke(RMCTheme.amber, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .rotationEffect(.degrees(90))
            .frame(width: 22, height: 22)
            .contentShape(Rectangle())
            
            .allowsHitTesting(true)
            .zIndex(1000).controlGrab { drag in
                if dragStart == nil { dragStart = value }
                let travel = Float(-drag.translation.height + drag.translation.width) * 0.35
                onChange(min(6, max(-60, (dragStart ?? value) + travel)))
            } onEnded: {
                dragStart = nil
            } onDoubleTap: {
                onChange(-60)
            }
    }
}

struct ChannelEQEditor: View {
    @Environment(CoachStore.self) private var store
    var trackID: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Channel EQ")
                    .font(.headline)
                Spacer()
                Button("Close") { dismiss() }
            }
            EQCurveThumb(accent: RMCTheme.cyan, inserts: store.sync.strip(for: trackID)?.audioFX ?? [])
                .frame(height: 120)
            Text("Parametric curve follows the Channel EQ insert on this strip.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
            Spacer()
        }
        .padding(16)
        .background(RMCTheme.obsidian)
        .preferredColorScheme(.dark)
    }
}

struct AUPluginPicker: View {
    @Environment(CoachStore.self) private var store
    var trackID: String
    var slot: InsertSlot?
    var onDone: () -> Void
    @State private var importing = false

    private var pluginTypes: [UTType] {
        var types: [UTType] = [.audio, .data, .package]
        for ext in ["sf2", "sf3", "component", "vst3", "vst", "appex"] {
            if let type = UTType(filenameExtension: ext) { types.append(type) }
        }
        return types
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Dynamics Processor and Peak Limiter are Apple’s built-in units. They compress each channel and limit the master with no download. Spitfire LABS, Keyzone Classic, Dexed, Kotelnikov, RoughRider 3, MJUCjr, OTT, and Dirty LA are not bundled. Install the Audio Unit, or load the file you downloaded.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Load AU, VST, or SoundFont") { importing = true }
                }
                Section("Built-in FX") {
                    ForEach(["Dynamics Processor", "Peak Limiter", "Channel EQ", "RMC Comp", "Tape Sat", "808 Sat", "Delay", "Chorus", "Reverb"], id: \.self) { name in
                        Button(name) {
                            store.sync.addInsert(trackID, name: name, slotID: slot?.id)
                            onDone()
                        }
                    }
                }
                if AUHostManager.shared.featuredElectricPianos.isEmpty == false {
                    Section("Electric Pianos on this device") {
                        ForEach(AUHostManager.shared.featuredElectricPianos) { plugin in
                            Button("\(plugin.name) · \(plugin.manufacturer)") {
                                store.sync.addInsert(trackID, name: plugin.name, auID: plugin.id, slotID: slot?.id)
                                onDone()
                            }
                        }
                    }
                }
                if AUHostManager.shared.featuredCompressors.isEmpty == false {
                    Section("Compressors on this device") {
                        ForEach(AUHostManager.shared.featuredCompressors) { plugin in
                            Button("\(plugin.name) · \(plugin.manufacturer)") {
                                store.sync.addInsert(trackID, name: plugin.name, auID: plugin.id, slotID: slot?.id)
                                onDone()
                            }
                        }
                    }
                }
                Section("Other Audio Units") {
                    let featured = Set((AUHostManager.shared.featuredElectricPianos + AUHostManager.shared.featuredCompressors).map(\.id))
                    let rest = (AUHostManager.shared.effects + AUHostManager.shared.instruments).filter { featured.contains($0.id) == false }
                    if rest.isEmpty {
                        Text("No other Audio Units installed.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(rest) { plugin in
                        Button("\(plugin.name) · \(plugin.manufacturer)") {
                            store.sync.addInsert(trackID, name: plugin.name, auID: plugin.id, slotID: slot?.id)
                            onDone()
                        }
                    }
                }
            }
            .navigationTitle("Insert / Instrument")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onDone)
                }
            }
        }
        .onAppear { AUHostManager.shared.scan() }
        .fileImporter(isPresented: $importing, allowedContentTypes: pluginTypes, allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                store.importPlugins(urls)
                AUHostManager.shared.scan()
            }
        }
    }
}

import SwiftUI

enum SSLMetal {
    static let frame = Color(red: 13/255, green: 13/255, blue: 20/255)
    static let bay = Color(red: 23/255, green: 25/255, blue: 34/255)
    static let ink = Color(red: 230/255, green: 232/255, blue: 240/255)
    static let slate = Color(red: 138/255, green: 144/255, blue: 166/255)
    static let amber = Color(red: 1, green: 176/255, blue: 32/255)
    static let gold = Color(red: 212/255, green: 175/255, blue: 55/255)
    static let blue = Color(red: 28/255, green: 126/255, blue: 214/255)
    static let red = Color(red: 1, green: 0, blue: 51/255)
    static let hf = Color(red: 217/255, green: 38/255, blue: 56/255)
    static let hmf = Color(red: 30/255, green: 158/255, blue: 106/255)
    static let grey = Color(white: 0.62)
}

struct SSLChannelChassis: View {
    @Environment(CoachStore.self) private var store
    var state: ChannelStripState
    var tone: StripTone
    var ssl: SSLChannel
    @Binding var titleDraft: String
    var titleFocused: FocusState<Bool>.Binding
    var onOpenPlugins: () -> Void
    var onOpenSlot: (InsertSlot) -> Void
    var faderHeight: CGFloat = 210
    /// When set, the upper bays fill the space above a fader block that stays under half the column.
    var columnHeight: CGFloat? = nil
    @State private var dynOpen = false
    @State private var eqOpen = false
    @State private var auxOpen = false
    @State private var insertOpen = false
    @State private var routeMenu: String?
    @State private var openIO = false

    private var sync: DAWSyncCoordinator { store.sync }
    private var number: String { tone.number.isEmpty ? String(format: "CH %02d", state.trackNumber) : tone.number }
    private var isVocalTrack: Bool {
        store.tracks.first(where: { $0.id == state.trackID })?.kind == .vocal
    }

    /// Natural-height stack — sections never stretch or jump out of bounds when opened/closed.
    private var stripStack: some View {
        VStack(spacing: 3) {
            headerBay
            if showsLiveRoute { ioBay }
            inputBay
            flowRibbon
            filtersBay
            insertBay
            collapsibleStack
            masterBay
            scribble
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .top)
    }

    var body: some View {
        Group {
            if let columnHeight {
                let bottom = min(columnHeight * 0.38, 220)
                let top = max(96, columnHeight - bottom)
                VStack(spacing: 0) {
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(spacing: 3) {
                            headerBay
                            if showsLiveRoute { ioBay }
                            inputBay
                            flowRibbon
                            filtersBay
                            insertBay
                            collapsibleStack
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                    .frame(height: top)
                    .scrollDisabled(store.controlHeld)
                    VStack(spacing: 0) {
                        masterBay
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        scribble
                    }
                    .frame(height: bottom)
                }
                .frame(height: columnHeight)
            } else {
                stripStack
            }
        }
        .background(SSLMetal.frame)
        .overlay { grain.allowsHitTesting(false) }
        .overlay(alignment: .topLeading) { screw.padding(4).allowsHitTesting(false) }
        .overlay(alignment: .topTrailing) { screw.padding(4).allowsHitTesting(false) }
        .overlay(alignment: .bottomLeading) { screw.padding(4).allowsHitTesting(false) }
        .overlay(alignment: .bottomTrailing) { screw.padding(4).allowsHitTesting(false) }
        .clipped()
        .contentShape(Rectangle())
    }

    /// DYN → EQ → AUX. Closed headers stack with zero gap; open bays expand in place.
    private var collapsibleStack: some View {
        VStack(spacing: 0) {
            dynamicsBay
            eqBay
            auxBay
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private var showsLiveRoute: Bool {
        guard let track = store.tracks.first(where: { $0.id == state.trackID }) else { return false }
        if track.id == "trk-master" || track.id == "trk-piano" || track.id == "trk-rmpad" { return false }
        if track.id.hasPrefix("trk-pad-") || track.id.hasPrefix("trk-group-") { return false }
        return track.kind == .vocal || track.kind == .instrument
    }

    /// Vocal and external-instrument strips. Compact closed header; opens only the route list.
    private var ioBay: some View {
        VStack(alignment: .leading, spacing: openIO ? 4 : 0) {
            HardwareClick { openIO.toggle() } label: {
                HStack(spacing: 4) {
                    Text("I/O")
                        .font(.system(size: 8, weight: .heavy, design: .monospaced))
                        .foregroundStyle(SSLMetal.amber)
                    Spacer(minLength: 0)
                    Image(systemName: openIO ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(SSLMetal.slate)
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
            }
            if openIO {
                routeBay
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var routeBay: some View {
        let input = store.captureKind == "None" ? "No mic" : "\(store.captureKind) · \(store.captureName)"
        let outputDevice = store.playbackDevices.first { $0.id == store.playbackDeviceID }
        let output = "\(outputDevice?.kind ?? "Speakers") · \(outputDevice?.name ?? "Default")"
        return VStack(alignment: .leading, spacing: 3) {
            HardwareClick {
                routeMenu = routeMenu == "in" ? nil : "in"
                if routeMenu == "in" { store.refreshCaptureInputs() }
            } label: {
                routeLabel("IN", input, open: routeMenu == "in")
            }
            if routeMenu == "in" {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if store.captureInputs.isEmpty {
                            Text("No mic")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundStyle(SSLMetal.slate)
                        }
                        ForEach(store.captureInputs) { item in
                            HardwareClick {
                                store.useCaptureInput(item.id)
                                routeMenu = nil
                            } label: {
                                routeChoice("\(item.kind) · \(item.name)", on: item.id == store.selectedCaptureID)
                            }
                        }
                    }
                }
                .frame(maxHeight: 52)
                .clipped()
            }
            HardwareClick {
                routeMenu = routeMenu == "out" ? nil : "out"
                if routeMenu == "out" { store.refreshPlaybackDevices() }
            } label: {
                routeLabel("OUT", output, open: routeMenu == "out")
            }
            if routeMenu == "out" {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(store.playbackDevices) { device in
                            HardwareClick {
                                store.setPlaybackOutput(device.id)
                                routeMenu = nil
                            } label: {
                                routeChoice("\(device.kind) · \(device.name)", on: device.id == store.playbackDeviceID)
                            }
                        }
                    }
                }
                .frame(maxHeight: 52)
                .clipped()
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(3)
        .clipped()
    }

    private func routeLabel(_ title: String, _ value: String, open: Bool) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .foregroundStyle(SSLMetal.amber)
            Text(value)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(SSLMetal.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Image(systemName: open ? "chevron.up" : "chevron.down")
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(SSLMetal.slate)
        }
        .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(open ? SSLMetal.amber.opacity(0.18) : Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 3))
    }

    private func routeChoice(_ title: String, on: Bool) -> some View {
        Text(on ? "\(title)  ✓" : title)
            .font(.system(size: 8, weight: .bold, design: .monospaced))
            .foregroundStyle(on ? .black : SSLMetal.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .background(on ? SSLMetal.amber : Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 2))
    }

    private var grain: some View {
        Canvas { context, size in
            var x: CGFloat = 0
            while x < size.width {
                context.fill(Path(CGRect(x: x, y: 0, width: 1, height: size.height)), with: .color(.white.opacity(0.018)))
                x += 3
            }
        }
        .allowsHitTesting(false)
    }

    private var screw: some View {
        Circle()
            .fill(Color.white.opacity(0.18))
            .frame(width: 7, height: 7)
            .overlay(Circle().stroke(Color.black.opacity(0.6), lineWidth: 1))
    }

    private func bay<Content: View>(tight: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: tight ? 2 : 3) {
            content()
        }
        .padding(tight ? 4 : 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SSLMetal.bay)
        .overlay(Rectangle().stroke(Color.black.opacity(0.65), lineWidth: 1))
    }

    private var headerBay: some View {
        HStack(spacing: 4) {
            Text(number)
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(SSLMetal.amber)
            TextField("Track", text: $titleDraft)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .textFieldStyle(.plain)
                .foregroundStyle(SSLMetal.ink)
                .focused(titleFocused)
                .onSubmit { sync.renameStrip(state.trackID, to: titleDraft) }
                .onChange(of: titleFocused.wrappedValue) { _, focused in
                    if focused == false { sync.renameStrip(state.trackID, to: titleDraft) }
                }
            Text("48 kHz")
                .font(.system(size: 6, weight: .bold, design: .monospaced))
                .foregroundStyle(SSLMetal.ink)
                .padding(.horizontal, 3)
                .padding(.vertical, 1)
                .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 2))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        // Grey title plate so track name / CH number are easy to read.
        .background(
            LinearGradient(
                colors: [Color(white: 0.28), Color(white: 0.18), Color(white: 0.14)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .overlay(Rectangle().stroke(Color.white.opacity(0.18), lineWidth: 1))
    }

    private var inputBay: some View {
        bay(tight: true) {
            HStack(alignment: .center, spacing: 4) {
                // TRIM only on vocal tracks (Logic-style mic pre).
                if isVocalTrack {
                    greyKnobRow("TRIM", value: trimNorm, readout: String(format: "%+.0f", state.inputGainDB)) { next in
                        sync.updateStrip(state.trackID) { $0.inputGainDB = Float(-20 + next * 40) }
                    }
                }
                SSLInputMeter(trackID: state.trackID)
                    .frame(width: 10, height: 36)
                VStack(spacing: 2) {
                    SSLPush(title: "Ø", on: state.phaseInverted, tint: SSLMetal.amber, compact: true) {
                        sync.updateStrip(state.trackID) { $0.phaseInverted.toggle() }
                    }
                    if isVocalTrack {
                        SSLPush(title: "+48V", on: state.phantomPower, tint: SSLMetal.amber, compact: true) {
                            sync.updateStrip(state.trackID) { strip in
                                strip.phantomPower.toggle()
                            }
                            store.phantomOn = sync.strip(for: state.trackID)?.phantomPower ?? store.phantomOn
                        }
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private var trimNorm: Double { Double((state.inputGainDB + 20) / 40) }

    private var signalLive: Bool {
        let meter = store.stripMeters[state.trackID] ?? MeterState()
        return meter.left > -48 || meter.right > -48 || store.playingBeatId != nil || store.isRecording || store.monitorOn
    }

    private var flowRibbon: some View {
        let live = signalLive
        return VStack(alignment: .leading, spacing: 3) {
            ribbon
            HStack(spacing: 3) {
                routePill("F>D", ssl.filtToDyn) { store.updateSSL(state.trackID) { $0.filtToDyn.toggle() } }
                routePill("D PRE", ssl.dynPreEQ) { store.updateSSL(state.trackID) { $0.dynPreEQ.toggle() } }
                routePill("EQ>", ssl.eqPostIns) { store.updateSSL(state.trackID) { $0.eqPostIns.toggle() } }
            }
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SSLMetal.bay)
        .overlay(Rectangle().stroke(live ? SSLMetal.amber.opacity(0.7) : Color.black.opacity(0.55), lineWidth: 1))
    }

    private var ribbonNodes: [String] {
        var chain = ["INS", "DYN", "EQ"]
        if ssl.eqPostIns == false {
            chain = ["EQ", "INS", "DYN"]
        }
        if ssl.dynPreEQ == false, let dyn = chain.firstIndex(of: "DYN"), let eq = chain.firstIndex(of: "EQ"), dyn < eq {
            chain.remove(at: dyn)
            let destination = (chain.firstIndex(of: "EQ") ?? chain.count - 1) + 1
            chain.insert("DYN", at: min(destination, chain.count))
        }
        var nodes = ["IN"]
        if ssl.filterIn { nodes.append("FILT") }
        for node in chain {
            if node == "INS", ssl.insertIn { nodes.append(node) }
            if node == "DYN", ssl.dynIn { nodes.append(node) }
            if node == "EQ", ssl.eqIn { nodes.append(node) }
        }
        nodes.append(contentsOf: ["AUX", "FADER", "OUT"])
        return nodes
    }

    private var ribbon: some View {
        let live = signalLive
        return HStack(spacing: 2) {
            ForEach(Array(ribbonNodes.enumerated()), id: \.offset) { index, node in
                Text(node)
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .foregroundStyle(live ? SSLMetal.amber : SSLMetal.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                if index < ribbonNodes.count - 1 {
                    Text("·")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(live ? SSLMetal.amber.opacity(0.7) : SSLMetal.slate)
                }
            }
        }
    }

    private var filtersBay: some View {
        bay(tight: true) {
            VStack(spacing: 4) {
                greyKnobRow("HPF", value: (ssl.hpfHz - 20) / 330, readout: "\(Int(ssl.hpfHz))") { next in
                    guard ssl.filterIn else { return }
                    store.updateSSL(state.trackID) { $0.hpfHz = 20 + next * 330 }
                } extra: {
                    SSLPush(title: "IN", on: ssl.filterIn, tint: SSLMetal.amber, compact: true) {
                        store.updateSSL(state.trackID) { $0.filterIn.toggle() }
                    }
                    .frame(width: 26)
                }
                greyKnobRow("LPF", value: (ssl.lpfHz - 3000) / 19000, readout: lpfReadout) { next in
                    guard ssl.filterIn else { return }
                    store.updateSSL(state.trackID) { $0.lpfHz = 3000 + next * 19000 }
                }
            }
            .opacity(ssl.filterIn ? 1 : 0.45)
        }
    }

    private var lpfReadout: String {
        ssl.lpfHz >= 1000 ? String(format: "%.1fk", ssl.lpfHz / 1000) : "\(Int(ssl.lpfHz))"
    }

    private var insertBay: some View {
        VStack(alignment: .leading, spacing: insertOpen ? 2 : 0) {
            sectionHead("INSERT", open: $insertOpen, engaged: ssl.insertIn) {
                store.updateSSL(state.trackID) { $0.insertIn.toggle() }
                sync.updateStrip(state.trackID) { _ in }
            }
            if insertOpen {
                VStack(spacing: 1) {
                    ForEach(0..<4, id: \.self) { index in
                        insertRow(index)
                    }
                }
                .opacity(ssl.insertIn ? 1 : 0.35)
                .allowsHitTesting(ssl.insertIn)
                HStack(spacing: 2) {
                    Capsule().fill(Color.black).frame(width: 2, height: 10)
                    SSLPush(title: ssl.insertPost ? "POST" : "PRE", on: ssl.insertPost, tint: SSLMetal.blue, compact: true) {
                        guard ssl.insertIn else { return }
                        store.updateSSL(state.trackID) { $0.insertPost.toggle() }
                    }
                    .frame(width: 36)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(insertOpen ? 3 : 2)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(SSLMetal.bay)
        .overlay(Rectangle().stroke(Color.black.opacity(0.65), lineWidth: 1))
    }

    private func insertRow(_ index: Int) -> some View {
        let slot = state.audioFX.indices.contains(index) ? state.audioFX[index] : nil
        let label = insertAbbrev(slot?.pluginName)
        return HStack(spacing: 2) {
            Circle()
                .fill(label == nil || slot?.isBypassed == true ? Color.white.opacity(0.12) : SSLMetal.blue)
                .frame(width: 4, height: 4)
            Button {
                openInsert(index)
            } label: {
                Text(label ?? "INS \(index + 1)")
                    .font(.system(size: 6, weight: .medium, design: .monospaced))
                    .foregroundStyle(label == nil ? SSLMetal.slate : SSLMetal.ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 10, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { moveInsert(index, up: true) } label: {
                Text("▲").font(.system(size: 7, weight: .bold)).foregroundStyle(SSLMetal.slate).frame(width: 12, height: 12)
            }
            .buttonStyle(.plain)
            Button { moveInsert(index, up: false) } label: {
                Text("▼").font(.system(size: 7, weight: .bold)).foregroundStyle(SSLMetal.slate).frame(width: 12, height: 12)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 0)
        .background(Color.black)
    }

    private func insertAbbrev(_ name: String?) -> String? {
        guard let name, name.isEmpty == false else { return nil }
        switch name {
        case "Channel EQ": return "EQ"
        case "Dynamics Processor": return "DYN"
        case "Peak Limiter": return "LIM"
        case "Reverb": return "REV"
        case "Delay": return "DLY"
        case "Chorus": return "CHO"
        case "Tape Sat": return "TAPE"
        case "808 Sat": return "808"
        case "RMC Comp": return "COMP"
        default:
            let words = name.split(separator: " ").prefix(3)
            if words.count > 1 {
                return words.map { String($0.prefix(1)) }.joined().uppercased()
            }
            return String(name.prefix(4)).uppercased()
        }
    }

    private func sectionHead(_ title: String, open: Binding<Bool>?, engaged: Bool, showsSwitch: Bool = true, toggle: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            if let open {
                // Whole title row toggles — AppKit HardwareClick so macOS ScrollView cannot eat it.
                HardwareClick {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        open.wrappedValue.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: open.wrappedValue ? "chevron.down" : "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(SSLMetal.slate)
                            .frame(width: 14, height: 16)
                        Text(title)
                            .font(.system(size: 7, weight: .heavy, design: .monospaced))
                            .foregroundStyle(SSLMetal.slate)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
                    .contentShape(Rectangle())
                }
            } else {
                Text(title)
                    .font(.system(size: 7, weight: .heavy, design: .monospaced))
                    .foregroundStyle(SSLMetal.slate)
                Spacer(minLength: 0)
            }
            if showsSwitch {
                SSLPush(title: "ON", on: engaged, tint: SSLMetal.amber, compact: true, action: toggle)
                    .frame(width: 28)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
        .coachButtonLayer(2_000)
    }

    private func openInsert(_ index: Int) {
        sync.updateStrip(state.trackID) { strip in
            while strip.audioFX.count <= index {
                strip.audioFX.append(InsertSlot(pluginName: nil))
            }
        }
        guard let slot = sync.strip(for: state.trackID)?.audioFX.dropFirst(index).first else {
            onOpenPlugins()
            return
        }
        onOpenSlot(slot)
    }

    private func moveInsert(_ index: Int, up: Bool) {
        sync.updateStrip(state.trackID) { strip in
            while strip.audioFX.count < 4 {
                strip.audioFX.append(InsertSlot(pluginName: nil))
            }
            let dest = up ? index - 1 : index + 1
            guard strip.audioFX.indices.contains(index), strip.audioFX.indices.contains(dest) else { return }
            strip.audioFX.swapAt(index, dest)
        }
    }

    private var dynamicsBay: some View {
        VStack(alignment: .leading, spacing: 2) {
            sectionHead("DYN", open: $dynOpen, engaged: ssl.dynIn) {
                store.updateSSL(state.trackID) { $0.dynIn.toggle() }
                sync.updateStrip(state.trackID) { _ in }
            }
            if dynOpen {
                VStack(alignment: .leading, spacing: 4) {
                    greyKnobRow("RAT", value: ssl.ratio, readout: ratioReadout) { value in
                        guard ssl.dynIn else { return }
                        store.updateSSL(state.trackID) { $0.ratio = value }
                    }
                    greyKnobRow("THR", value: ssl.threshold, readout: threshReadout) { value in
                        guard ssl.dynIn else { return }
                        store.updateSSL(state.trackID) { $0.threshold = value }
                    }
                    greyKnobRow("REL", value: ssl.release, readout: releaseReadout) { value in
                        guard ssl.dynIn else { return }
                        store.updateSSL(state.trackID) { $0.release = value }
                    }
                    greyKnobRow("RNG", value: ssl.range, readout: rangeReadout) { value in
                        guard ssl.dynIn else { return }
                        store.updateSSL(state.trackID) { $0.range = value }
                    }
                    HStack(spacing: 4) {
                        SSLGRMeter(amount: ssl.dynIn ? state.gainReductionDB : 0)
                        SSLPush(title: "FST", on: ssl.fastAttack, tint: SSLMetal.amber, compact: true) {
                            guard ssl.dynIn else { return }
                            store.updateSSL(state.trackID) { $0.fastAttack.toggle() }
                        }
                        .frame(width: 36)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(ssl.dynIn ? 1 : 0.4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, dynOpen ? 3 : 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(SSLMetal.bay)
        .overlay(Rectangle().stroke(Color.black.opacity(0.65), lineWidth: 1))
    }

    private var ratioReadout: String { ssl.ratio > 0.92 ? "∞:1" : String(format: "%.1f:1", 1 + ssl.ratio * 19) }
    private var threshReadout: String { String(format: "%+.0f", -20 + ssl.threshold * 30) }
    private var releaseReadout: String { String(format: "%.1fs", 0.1 + ssl.release * 3.9) }
    private var rangeReadout: String { String(format: "%.0f dB", ssl.range * 50) }

    private var eqBay: some View {
        VStack(alignment: .leading, spacing: 2) {
            sectionHead("EQ", open: $eqOpen, engaged: ssl.eqIn) {
                store.updateSSL(state.trackID) { $0.eqIn.toggle() }
            }
            if eqOpen {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 2) {
                        SSLKnob(title: "HF", value: ssl.hf, cap: SSLMetal.hf, readout: ssl.hfShelf ? "SH" : "BL", diameter: 34, expands: false) { value in
                            guard ssl.eqIn else { return }
                            store.updateSSL(state.trackID) { $0.hf = value }
                        }
                        SSLKnob(title: "HMF", value: ssl.hmf, cap: SSLMetal.hmf, readout: "BL", diameter: 34, expands: false) { value in
                            guard ssl.eqIn else { return }
                            store.updateSSL(state.trackID) { $0.hmf = value }
                        }
                        SSLKnob(title: "Q", value: ssl.q, cap: SSLMetal.hmf, readout: String(format: "%.1f", 0.3 + ssl.q * 8), diameter: 34, expands: false) { value in
                            guard ssl.eqIn else { return }
                            store.updateSSL(state.trackID) { $0.q = value }
                        }
                    }
                    HStack(spacing: 2) {
                        SSLKnob(title: "LMF", value: ssl.lmf, cap: SSLMetal.blue, readout: "BL", diameter: 34, expands: false) { value in
                            guard ssl.eqIn else { return }
                            store.updateSSL(state.trackID) { $0.lmf = value }
                        }
                        SSLKnob(title: "LF", value: ssl.lf, cap: SSLMetal.gold, readout: ssl.lfShelf ? "SH" : "BL", diameter: 34, expands: false) { value in
                            guard ssl.eqIn else { return }
                            store.updateSSL(state.trackID) { $0.lf = value }
                        }
                        SSLPush(title: ssl.eqCurve ? "G" : "E", on: ssl.eqCurve, tint: SSLMetal.gold, compact: true) {
                            guard ssl.eqIn else { return }
                            store.updateSSL(state.trackID) { $0.eqCurve.toggle() }
                        }
                        .frame(width: 22)
                        Spacer(minLength: 0)
                    }
                }
                .opacity(ssl.eqIn ? 1 : 0.4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, eqOpen ? 3 : 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(SSLMetal.bay)
        .overlay(Rectangle().stroke(Color.black.opacity(0.65), lineWidth: 1))
    }

    private var auxBay: some View {
        VStack(alignment: .leading, spacing: 2) {
            sectionHead("AUX", open: $auxOpen, engaged: true, showsSwitch: false) {}
            if auxOpen {
                VStack(spacing: 1) {
                    auxRow(1, "VERB", sendLevel(1, fallback: -12.4))
                    auxRow(2, "DLY", sendLevel(2, fallback: -18))
                    auxRow(3, "PAR", sendLevel(3, fallback: Float(ssl.bus3DB)))
                    auxRow(4, "FX", sendLevel(4, fallback: Float(ssl.bus4DB)))
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, auxOpen ? 3 : 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(SSLMetal.bay)
        .overlay(Rectangle().stroke(Color.black.opacity(0.65), lineWidth: 1))
    }

    private func sendLevel(_ bus: Int, fallback: Float) -> Float {
        state.sends.first { $0.busIndex == bus }?.sendLevelDB ?? fallback
    }

    private func greyKnobRow(_ title: String, value: Double, readout: String, onChange: @escaping (Double) -> Void) -> some View {
        greyKnobRow(title, value: value, readout: readout, onChange: onChange) { EmptyView() }
    }

    private func greyKnobRow<Extra: View>(_ title: String, value: Double, readout: String, onChange: @escaping (Double) -> Void, @ViewBuilder extra: () -> Extra) -> some View {
        HStack(alignment: .center, spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .foregroundStyle(SSLMetal.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(readout)
                    .font(.system(size: 7, weight: .medium, design: .monospaced))
                    .foregroundStyle(SSLMetal.slate)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(minWidth: 40, alignment: .leading)
            .layoutPriority(1)
            SSLKnob(title: "", value: value, cap: SSLMetal.grey, readout: "", diameter: 30, expands: false, onChange: onChange)
                .fixedSize()
                .layoutPriority(1)
                .zIndex(1)
            extra()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func auxRow(_ bus: Int, _ title: String, _ level: Float) -> some View {
        let pre = ssl.busPre.indices.contains(bus - 1) ? ssl.busPre[bus - 1] : false
        return HStack(spacing: 3) {
            Text(title)
                .font(.system(size: 6, weight: .bold, design: .monospaced))
                .foregroundStyle(SSLMetal.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 3)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.45), in: Capsule())
            SSLKnob(title: "", value: Double((level + 60) / 66), cap: SSLMetal.blue, readout: "", diameter: 36, expands: false) { next in
                let db = Float(-60 + next * 66)
                setSend(bus, db)
            }
            .frame(width: 36)
            Text(String(format: "%.1f", level))
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .foregroundStyle(SSLMetal.ink)
                .frame(width: 32, alignment: .trailing)
            SSLPush(title: pre ? "PRE" : "POST", on: pre, tint: SSLMetal.blue, compact: true) {
                store.updateSSL(state.trackID) { channel in
                    if channel.busPre.indices.contains(bus - 1) { channel.busPre[bus - 1].toggle() }
                }
            }
            .frame(width: 36)
        }
    }

    private func setSend(_ bus: Int, _ db: Float) {
        sync.updateStrip(state.trackID) { strip in
            if let index = strip.sends.firstIndex(where: { $0.busIndex == bus }) {
                strip.sends[index].sendLevelDB = db
                strip.sends[index].isBypassed = false
            } else {
                strip.sends.append(BusSendSlot(busIndex: bus, busName: bus == 3 ? "Par" : "FX", sendLevelDB: db))
            }
        }
        if bus == 3 { store.updateSSL(state.trackID) { $0.bus3DB = Double(db) } }
        if bus == 4 { store.updateSSL(state.trackID) { $0.bus4DB = Double(db) } }
        sync.targetAutomation(bus == 1 ? .bus1Send : .bus2Send)
    }

    private var masterBay: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top, spacing: 2) {
                VStack(spacing: 2) {
                    SSLPush(title: "S", on: state.isSoloed, tint: SSLMetal.gold, compact: true) { setSolo() }
                    SSLPush(title: "M", on: state.isMuted, tint: SSLMetal.red, compact: true) { setMute() }
                    SSLPush(title: "R", on: state.isRecordArmed, tint: Color(red: 0.75, green: 0.1, blue: 0.15), compact: true) { setArm() }
                }
                .frame(width: 26)
                VStack(spacing: 2) {
                    HStack(spacing: 2) {
                        SSLKnob(title: "PAN", value: Double((state.pan + 1) / 2), cap: Color(white: 0.78), readout: panReadout, diameter: 36, expands: false) { next in
                            sync.updateStrip(state.trackID) { $0.pan = Float(next * 2 - 1) }
                            sync.targetAutomation(.pan)
                        }
                        panBar
                            .frame(width: 28)
                    }
                    HStack(alignment: .bottom, spacing: 2) {
                        SSLScaledFader(db: state.volumeDB) { value in
                            sync.updateStrip(state.trackID) { $0.volumeDB = value }
                            sync.targetAutomation(.volume)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: faderHeight)
                        SSLStereoMeter(trackID: state.trackID)
                            .frame(width: 52, height: faderHeight)
                    }
                    Text(String(format: "%.1f", state.volumeDB))
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .foregroundStyle(SSLMetal.ink)
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(Color.black.opacity(0.5), in: Capsule())
                }
            }
        }
        .padding(3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SSLMetal.bay)
        .overlay(Rectangle().stroke(Color.black.opacity(0.65), lineWidth: 1))
        .contentShape(Rectangle())
        .allowsHitTesting(true)
        .zIndex(1000)
    }

    private var panReadout: String {
        let value = Int((state.pan * 64).rounded())
        if value == 0 { return "C" }
        return value < 0 ? "L\(abs(value))" : "R\(value)"
    }

    private var panBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Circle()
                    .fill(SSLMetal.amber)
                    .frame(width: 6, height: 6)
                    .offset(x: geo.size.width * CGFloat((state.pan + 1) / 2) - 3)
            }
        }
        .frame(height: 6)
    }

    private var scribble: some View {
        Group {
            if store.tracks.first(where: { $0.id == state.trackID })?.kind == .vocal {
                Button(store.tracks.first(where: { $0.id == state.trackID })?.tuned == true ? "TUNE ON" : "TUNE") {
                    store.toggleVocalTune(state.trackID)
                }
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .buttonStyle(.plain)
                .foregroundStyle(SSLMetal.amber)
                .padding(.horizontal, 4)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.55))
            }
        }
    }

    private func routePill(_ title: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        HardwareClick(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(on ? .black : SSLMetal.slate)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 26)
                .background(on ? SSLMetal.amber : Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
        }
    }

    private func setMute() {
        let next = state.isMuted == false
        if store.tracks.contains(where: { $0.id == state.trackID }) {
            store.updateTrack(state.trackID) { $0.mute = next }
        }
        sync.updateStrip(state.trackID) { $0.isMuted = next }
    }

    private func setSolo() {
        let next = state.isSoloed == false
        if store.tracks.contains(where: { $0.id == state.trackID }) {
            store.updateTrack(state.trackID) { $0.solo = next }
        }
        sync.updateStrip(state.trackID) { $0.isSoloed = next }
    }

    private func setArm() {
        if state.trackID.hasPrefix("aux") == false, store.tracks.contains(where: { $0.id == state.trackID }) {
            store.arm(state.trackID)
            let armed = store.tracks.first(where: { $0.id == state.trackID })?.arm ?? false
            sync.updateStrip(state.trackID) { $0.isRecordArmed = armed }
        } else {
            sync.updateStrip(state.trackID) { $0.isRecordArmed.toggle() }
        }
    }
}

struct SSLKnob: View {
    var title: String
    var value: Double
    var cap: Color
    var readout: String
    var diameter: CGFloat = 26
    var expands: Bool = true
    var onChange: (Double) -> Void
    @State private var origin: Double?

    var body: some View {
        VStack(spacing: 1) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.45), lineWidth: 2)
                tickRing
                Circle()
                    .fill(LinearGradient(colors: [cap, Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                    .padding(6)
                    .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 1).padding(6))
                Capsule()
                    .fill(Color.white)
                    .frame(width: 3, height: max(8, diameter * 0.34))
                    .offset(y: -diameter * 0.18)
                    .rotationEffect(.degrees(-140 + min(1, max(0, value)) * 280))
            }
            .frame(width: diameter, height: diameter)
            .contentShape(Circle())
            
            .allowsHitTesting(true)
            .zIndex(1000).controlGrab { drag in
                if origin == nil { origin = value }
                let next = (origin ?? value) + Double(-drag.translation.height) / 80
                onChange(min(1, max(0, next)))
            } onEnded: {
                origin = nil
            } onDoubleTap: {
                onChange(0.5)
            }
            if title.isEmpty == false {
                Text(title)
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(SSLMetal.slate)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            if readout.isEmpty == false {
                Text(readout)
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundStyle(SSLMetal.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(width: diameter)
        .frame(maxWidth: expands ? .infinity : diameter)
        .fixedSize(horizontal: true, vertical: true)
    }

    private var tickRing: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for step in 0..<11 {
                let angle = (-140 + Double(step) * 28) * .pi / 180
                let inner = min(size.width, size.height) * 0.38
                let outer = inner + 3
                var path = Path()
                path.move(to: CGPoint(x: center.x + CGFloat(cos(angle)) * inner, y: center.y + CGFloat(sin(angle)) * inner))
                path.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * outer, y: center.y + CGFloat(sin(angle)) * outer))
                context.stroke(path, with: .color(Color.white.opacity(0.7)), lineWidth: 1.5)
            }
        }
    }
}

struct SSLPush: View {
    var title: String
    var on: Bool
    var tint: Color
    var compact: Bool = false
    var action: () -> Void

    var body: some View {
        HardwareClick(action: action) {
            Text(title)
                .font(.system(size: compact ? 7 : 8, weight: .heavy, design: .monospaced))
                .foregroundStyle(on ? .black : SSLMetal.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: compact ? 15 : 17)
                .padding(.horizontal, 2)
                .background(
                    LinearGradient(
                        colors: on
                            ? [tint.opacity(0.95), tint.opacity(0.7)]
                            : [Color.white.opacity(0.12), Color.black.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: RoundedRectangle(cornerRadius: 3, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(Color.white.opacity(on ? 0.45 : 0.16), lineWidth: 1)
                )
                .shadow(color: on ? tint.opacity(0.35) : .clear, radius: on ? 2 : 0, y: 1)
                .contentShape(Rectangle())
        }
    }
}

struct SSLScaledFader: View {
    var db: Float
    var onChange: (Float) -> Void
    private let marks: [(String, Float)] = [("+12", 12), ("+6", 6), ("0", 0), ("-6", -6), ("-16", -16), ("-24", -24), ("-36", -36), ("-48", -48), ("-∞", -60)]

    var body: some View {
        GeometryReader { geo in
            let norm = position(db)
            HStack(spacing: 3) {
                VStack {
                    ForEach(marks, id: \.0) { mark in
                        Text(mark.0)
                            .font(.system(size: 6, weight: .medium, design: .monospaced))
                            .foregroundStyle(SSLMetal.slate)
                        if mark.0 != "-∞" { Spacer(minLength: 0) }
                    }
                }
                .frame(width: 18)
                .allowsHitTesting(false)
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.black.opacity(0.82))
                        .frame(width: 8)
                        .padding(.vertical, 2)
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(LinearGradient(colors: [Color(white: 0.96), Color(white: 0.72), Color(white: 0.42)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 26, height: 36)
                        .overlay(Rectangle().fill(Color.black.opacity(0.7)).frame(width: 16, height: 1.5))
                        .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.black.opacity(0.45), lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
                        .offset(y: -((geo.size.height - 36) * norm))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .allowsHitTesting(true)
            .zIndex(1000)
            .controlGrab { drag in
                let y = 1 - min(1, max(0, drag.location.y / max(1, geo.size.height)))
                onChange(-60 + Float(y) * 72)
            } onDoubleTap: {
                onChange(0)
            }
        }
    }

    /// Maps dB onto the same scale as the mark list so 0 sits on the 0 tick.
    private func position(_ db: Float) -> CGFloat {
        let marks: [Float] = [12, 6, 0, -6, -16, -24, -36, -48, -60]
        let clamped = min(12, max(-60, db))
        for i in 0..<(marks.count - 1) {
            let hi = marks[i]
            let lo = marks[i + 1]
            if clamped <= hi && clamped >= lo {
                let t = (hi - clamped) / max(0.0001, hi - lo)
                let topFrac = CGFloat(i) / CGFloat(marks.count - 1)
                let botFrac = CGFloat(i + 1) / CGFloat(marks.count - 1)
                return 1 - (topFrac + (botFrac - topFrac) * CGFloat(t))
            }
        }
        return clamped >= 12 ? 1 : 0
    }
}

struct SSLInputMeter: View {
    var trackID: String
    @Environment(CoachStore.self) private var store

    var body: some View {
        let live = store.playingBeatId != nil || store.monitorOn || store.isRecording
        return TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !live)) { _ in
            let level = store.audio.stripLevels()[trackID]
            let db = Float(max(level?.left ?? -60, level?.right ?? -60))
            VStack(spacing: 1) {
                Circle().fill(db > -0.5 ? SSLMetal.red : Color.white.opacity(0.15)).frame(width: 6, height: 6)
                meterColumn(db)
            }
        }
    }

    private func meterColumn(_ db: Float) -> some View {
        GeometryReader { geo in
            let lit = CGFloat(min(1, max(0, (db + 60) / 60)))
            VStack(spacing: 1) {
                Spacer(minLength: 0)
                Rectangle().fill(SSLMetal.amber).frame(height: max(0, geo.size.height * lit))
            }
            .background(Color.black.opacity(0.5))
        }
    }
}

struct SSLStereoMeter: View {
    var trackID: String
    @Environment(CoachStore.self) private var store

    var body: some View {
        let live = store.playingBeatId != nil || store.monitorOn || store.isRecording
        return TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !live)) { _ in
            let level = store.audio.stripLevels()[trackID]
            HStack(spacing: 3) {
                column(Float(level?.left ?? -60), "L", marks: true)
                column(Float(level?.right ?? -60), "R", marks: false)
            }
        }
    }

    private func column(_ db: Float, _ title: String, marks showMarks: Bool) -> some View {
        let steps = 28
        let span = min(Float(1), max(Float(0), (db + 60) / 72))
        let lit = Int((span * Float(steps)).rounded(.up))
        let marks = ["+12", "+6", "0", "-6", "-16", "-24", "-36", "-48", "-∞"]
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 1) {
                ForEach(0..<steps, id: \.self) { index in
                    Rectangle()
                        .fill(segmentColor(index: index, lit: lit, steps: steps))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            if showMarks {
                VStack(spacing: 0) {
                    ForEach(marks, id: \.self) { mark in
                        Text(mark)
                            .font(.system(size: 5, weight: .bold, design: .monospaced))
                            .foregroundStyle(SSLMetal.ink)
                        if mark != "-∞" { Spacer(minLength: 0) }
                    }
                }
                .padding(.horizontal, 1)
            }
            Text(title)
                .font(.system(size: 6, weight: .heavy, design: .monospaced))
                .foregroundStyle(SSLMetal.slate)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(1)
        }
    }

    private func segmentColor(index: Int, lit: Int, steps: Int) -> Color {
        let active = index >= steps - lit
        guard active else { return Color.white.opacity(0.08) }
        let fromTop = Float(index) / Float(max(steps, 1))
        let db = 12 - fromTop * 72
        if db > 0 { return SSLMetal.red }
        if db > -12 { return SSLMetal.amber }
        return Color(red: 40 / 255, green: 180 / 255, blue: 70 / 255)
    }
}

struct SSLGRMeter: View {
    var amount: Float
    private let marks = ["0", "-4", "-8", "-12", "-18", "-24", "-36", "-40"]

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("GR")
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .foregroundStyle(SSLMetal.amber)
            ForEach(Array(marks.enumerated()), id: \.offset) { index, mark in
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Float(index) * 5 < amount ? SSLMetal.amber : Color.white.opacity(0.12))
                        .frame(width: 8, height: 3)
                    Text(mark)
                        .font(.system(size: 6, weight: .medium, design: .monospaced))
                        .foregroundStyle(SSLMetal.slate)
                }
            }
        }
    }
}
