import SwiftUI

// MARK: - RMC AutoTune theme (Antares-inspired layout, own visual identity)
private enum ATTheme {
    static let bg = Color(red: 0.07, green: 0.08, blue: 0.11)
    static let panel = Color(red: 0.11, green: 0.125, blue: 0.155)
    static let recess = Color(red: 0.05, green: 0.055, blue: 0.07)
    static let border = Color(white: 0.22)
    static let cyan = Color(red: 0.20, green: 0.78, blue: 0.95)
    static let cyanDim = Color(red: 0.15, green: 0.45, blue: 0.58)
    static let amber = Color(red: 0.95, green: 0.62, blue: 0.18)
    static let muted = Color(white: 0.58)
    static let text = Color.white
}

/// Antares-style AutoTune page with RMC look — parameters wired to vocal pitch chase.
struct RMC136CAutoTuneView: View {
    @Environment(CoachStore.self) private var store
    @State private var showPageMenu = false

    private let inputTypes = ["Soprano", "Alto", "Tenor", "Bass", "Instrumental"]
    private let presets = ["Transparent", "Natural Lead", "Hard Tune", "Wide Formant", "Live Low Latency"]

    private var detectedNote: String {
        store.meter.hz > 55 ? PitchMath.noteName(store.meter.hz) : "—"
    }

    private var centsOff: Double {
        guard store.meter.hz > 55 else { return 0 }
        let target = PitchMath.snap(
            store.meter.hz,
            root: store.tuneKey,
            scale: store.tuneScale,
            flexTune: store.flexTune,
            lockedKeys: store.tuneLockedKeys.isEmpty ? nil : store.tuneLockedKeys
        )
        guard target > 55 else { return 0 }
        return 1200 * log2(store.meter.hz / target)
    }

    var body: some View {
        @Bindable var store = store
        GeometryReader { geo in
            let narrow = geo.size.width < 820
            ZStack(alignment: .topLeading) {
                ATTheme.bg.ignoresSafeArea()

                VStack(spacing: 0) {
                    transportBar(compact: narrow)
                        .zIndex(20)

                    ScrollView(.vertical, showsIndicators: narrow) {
                        VStack(spacing: narrow ? 12 : 14) {
                            headerRow(compact: narrow)
                            mainKnobsRow(compact: narrow)
                            if store.tuneShowAdvanced {
                                advancedRow(compact: narrow)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                            advancedToggle
                            if !store.tuneAutoMode {
                                graphPanel
                                    .frame(height: narrow ? 160 : 200)
                            }
                            keyboardSection(compact: narrow)
                                .frame(height: narrow ? 88 : 110)
                        }
                        .padding(.horizontal, narrow ? 10 : 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: geo.size.width, height: geo.size.height)

                if showPageMenu {
                    Color.black.opacity(0.25)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { showPageMenu = false }
                        .zIndex(900)
                    RMPadMenuPanel { showPageMenu = false }
                        .padding(.top, 54)
                        .padding(.leading, 10)
                        .frame(maxWidth: min(320, geo.size.width - 20), alignment: .leading)
                        .coachButtonLayer(9_500)
                        .zIndex(950)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { armVocal() }
    }

    private func armVocal() {
        store.tuneOn = true
        store.tuneBypass = false
        if let vocal = store.tracks.first(where: { $0.kind == .vocal && ($0.id == store.selectedTrackId || $0.tuned) })
            ?? store.tracks.first(where: { $0.kind == .vocal && $0.id != "trk-master" }) {
            store.applyTune(to: vocal.id)
            store.selectedTrackId = vocal.id
        }
    }

    // MARK: Transport

    private func transportBar(compact: Bool) -> some View {
        HStack(spacing: compact ? 6 : 8) {
            ATIconButton(system: "line.3.horizontal", tint: ATTheme.amber) { showPageMenu.toggle() }
            ATIconButton(system: "backward.end.fill") { store.skipToStart() }
            ATIconButton(
                system: store.playingBeatId != nil ? "pause.fill" : "play.fill",
                tint: store.playingBeatId != nil ? ATTheme.amber : .white
            ) { store.toggleArrangement() }
            ATIconButton(system: "stop.fill") { store.stopTransport(rewind: true) }
            ATIconButton(
                system: store.monitorOn ? "mic.fill" : "mic.slash.fill",
                tint: store.monitorOn ? ATTheme.cyan : Color.red.opacity(0.85)
            ) { store.toggleMonitor() }
            ATIconButton(
                system: "record.circle",
                tint: .red,
                glow: store.isRecording
            ) { store.toggleRecord() }
            ATIconButton(system: "metronome.fill") { store.toggleClick() }

            Spacer(minLength: 8)

            Text("RMC136C AutoTune")
                .font(.system(size: compact ? 13 : 15, weight: .heavy, design: .rounded))
                .foregroundStyle(ATTheme.cyan)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Spacer(minLength: 8)

            Toggle(isOn: Binding(
                get: { store.tuneOn && !store.tuneBypass },
                set: { on in
                    store.tuneOn = on
                    store.tuneBypass = !on
                    if on { armVocal() }
                }
            )) {
                Text(store.tuneBypass || !store.tuneOn ? "BYPASS" : "ACTIVE")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
            }
            .toggleStyle(.switch)
            .labelsHidden()
            Text(store.tuneBypass || !store.tuneOn ? "BYPASS" : "ACTIVE")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(store.tuneBypass || !store.tuneOn ? ATTheme.muted : ATTheme.cyan)
                .frame(width: 52, alignment: .leading)

            ATIconButton(system: "slider.vertical.3") { store.subview = .mixer }
            ATIconButton(system: "waveform") { store.subview = .timeline }
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(ATTheme.panel)
        .overlay(Rectangle().fill(ATTheme.border).frame(height: 1), alignment: .bottom)
        .coachChromeLayer()
    }

    // MARK: Header (Antares top strip)

    private func headerRow(compact: Bool) -> some View {
        @Bindable var store = store
        let content = Group {
            // Tracking
            ATSmallKnob(title: "Tracking", value: $store.tuneTracking, range: 0...100, text: "\(Int(store.tuneTracking))")
                .frame(width: 72)

            VStack(alignment: .leading, spacing: 4) {
                Text("Input Type")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(ATTheme.muted)
                Menu {
                    ForEach(inputTypes, id: \.self) { t in
                        Button(t) {
                            store.tuneInputType = t
                            store.tuneTenorRange = (t == "Tenor" || t == "Bass")
                            store.tuneLeadTracking = (t == "Soprano")
                        }
                    }
                } label: {
                    ATMenuChip(store.tuneInputType)
                }
                .coachButtonLayer(2_000)
                Button("Learn") { learnFromPitch() }
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(ATTheme.bg)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(ATTheme.cyan, in: Capsule())
                    .buttonStyle(.plain)
                    .coachButtonLayer(2_000)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Key")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(ATTheme.muted)
                Menu {
                    ForEach(CoachCatalog.roots, id: \.self) { k in
                        Button(k) { store.tuneKey = k; store.tuneAutoKey = false }
                    }
                } label: { ATMenuChip(store.tuneKey) }
                .coachButtonLayer(2_000)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Scale")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(ATTheme.muted)
                Menu {
                    ForEach(CoachCatalog.scales, id: \.self) { s in
                        Button(s) { store.tuneScale = s }
                    }
                } label: { ATMenuChip(store.tuneScale) }
                .coachButtonLayer(2_000)
            }

            ATToggleChip(title: "Auto-Key", isOn: $store.tuneAutoKey)

            HStack(spacing: 6) {
                ATModeButton(title: "Auto Mode", active: store.tuneAutoMode) { store.tuneAutoMode = true }
                ATModeButton(title: "Graph Mode", active: !store.tuneAutoMode) { store.tuneAutoMode = false }
            }
            .coachButtonLayer(2_000)

            // Preset
            HStack(spacing: 6) {
                Button { cyclePreset(-1) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.plain)
                Text(presets[store.tunePresetIndex % presets.count])
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(minWidth: 90)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(ATTheme.recess, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(ATTheme.border, lineWidth: 1))
                Button { cyclePreset(1) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(ATTheme.cyan)
            .coachButtonLayer(2_000)

            VStack(alignment: .leading, spacing: 4) {
                Text("Algorithm")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(ATTheme.muted)
                HStack(spacing: 4) {
                    ATModeButton(title: "Modern", active: store.tuneModern) { store.tuneModern = true }
                    ATModeButton(title: "Classic", active: !store.tuneModern) { store.tuneModern = false }
                }
            }
            .coachButtonLayer(2_000)

            ATToggleChip(title: "Harmony", isOn: $store.tuneHarmony)

            ATSmallKnob(title: "Formant", value: Binding(
                get: { Double(store.formant) },
                set: { store.formant = Int($0.rounded()) }
            ), range: -12...12, text: "\(store.formant)")
            .frame(width: 64)

            ATSmallKnob(title: "Transpose", value: Binding(
                get: { Double(store.tuneTranspose) },
                set: { store.tuneTranspose = Int($0.rounded()) }
            ), range: -12...12, text: "\(store.tuneTranspose > 0 ? "+" : "")\(store.tuneTranspose)")
            .frame(width: 64)

            ATSmallKnob(title: "Detune", value: $store.tuneDetune, range: -50...50, text: String(format: "%.0f¢", store.tuneDetune))
                .frame(width: 64)

            ATSmallKnob(title: "Mix", value: $store.tuneMix, range: 0...100, text: "\(Int(store.tuneMix))%")
                .frame(width: 64)
        }

        return Group {
            if compact {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) { content }
                        .padding(.vertical, 4)
                }
            } else {
                HStack(alignment: .top, spacing: 14) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .background(ATTheme.panel, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(ATTheme.border, lineWidth: 1))
    }

    // MARK: Main knobs + pitch meter

    private func mainKnobsRow(compact: Bool) -> some View {
        @Bindable var store = store
        let knobs = Group {
            ATHeroKnob(
                title: "Retune Speed",
                value: Binding(get: { Double(store.retuneMs) }, set: { store.retuneMs = Int($0.rounded()) }),
                range: 0...400,
                display: "\(store.retuneMs)",
                size: compact ? 96 : 120
            )
            ATHeroKnob(
                title: "Flex-Tune",
                value: $store.flexTune,
                range: 0...100,
                display: "\(Int(store.flexTune))",
                size: compact ? 78 : 92
            )
            ATPitchMeter(
                note: detectedNote,
                cents: centsOff,
                held: store.tuneHold,
                onHold: { store.tuneHold.toggle() }
            )
            .frame(width: compact ? 130 : 160, height: compact ? 130 : 160)

            ATHeroKnob(
                title: "Natural Vibrato",
                value: $store.vibrato,
                range: 0...100,
                display: String(format: "%.1f", store.vibrato / 10),
                size: compact ? 78 : 92
            )
            ATHeroKnob(
                title: "Humanize",
                value: $store.humanize,
                range: 0...100,
                display: "\(Int(store.humanize))",
                size: compact ? 96 : 120
            )
        }

        return Group {
            if compact {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .center, spacing: 18) { knobs }
                        .padding(.vertical, 8)
                }
            } else {
                HStack(alignment: .center, spacing: 28) {
                    Spacer(minLength: 0)
                    knobs
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .background(ATTheme.panel, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(ATTheme.border, lineWidth: 1))
        .coachFaderLayer()
    }

    private func advancedRow(compact: Bool) -> some View {
        @Bindable var store = store
        return HStack(spacing: 16) {
            ATSmallKnob(title: "Strength", value: $store.tuneStrength, range: 0...100, text: "\(Int(store.tuneStrength))")
            ATSmallKnob(title: "Pitch Drift", value: $store.pitchDrift, range: 0...100, text: "\(Int(store.pitchDrift))%")
            ATSmallKnob(title: "Speed/Resp", value: $store.speedResponse, range: 0...100, text: store.speedResponse > 60 ? "Fast" : "Smooth")
            ATSmallKnob(title: "Plate", value: $store.reverb, range: 0...100, text: "\(Int(store.reverb))%")
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 6) {
                Text("Engine")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(ATTheme.muted)
                HStack(spacing: 6) {
                    ATModeButton(title: "AUv3", active: store.pitchMode == .auv3) { store.pitchMode = .auv3 }
                    ATModeButton(title: "Scale DSP", active: store.pitchMode == .native) { store.pitchMode = .native }
                }
            }
            .coachButtonLayer(2_000)
        }
        .padding(12)
        .background(ATTheme.recess, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(ATTheme.border, lineWidth: 1))
        .coachFaderLayer()
    }

    private var advancedToggle: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) { store.tuneShowAdvanced.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text("Advanced")
                    .font(.system(size: 11, weight: .semibold))
                Image(systemName: store.tuneShowAdvanced ? "chevron.up" : "chevron.down")
                    .font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(ATTheme.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .coachButtonLayer(2_000)
    }

    private var graphPanel: some View {
        VStack(spacing: 0) {
            HStack {
                Text("IN — \(store.meter.hz > 55 ? String(format: "%.1f Hz", store.meter.hz) : "Arm the mic to read pitch")")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(ATTheme.cyan)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer()
                Text(String(format: "%@  |  %+.0f cents", detectedNote, centsOff))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(ATTheme.cyan)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.35))

            ATPitchGraphCanvas(samples: store.pitchTrailSamples(), root: store.tuneKey)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(ATTheme.recess, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(ATTheme.border, lineWidth: 1))
        .clipped()
    }

    private func keyboardSection(compact: Bool) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    store.tuneBypass.toggle()
                } label: {
                    Text("Bypass")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(store.tuneBypass ? ATTheme.bg : .white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(store.tuneBypass ? ATTheme.amber : ATTheme.recess, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    store.tuneLockedKeys = Set(PitchMath.degrees(for: store.tuneScale).map { pc in
                        let root = CoachCatalog.roots.firstIndex(of: store.tuneKey) ?? 0
                        return (root + pc) % 12
                    })
                } label: {
                    Text("Scale Lock")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(ATTheme.recess, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    store.tuneLockedKeys.removeAll()
                } label: {
                    Text("Remove")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(ATTheme.recess, in: Capsule())
                }
                .buttonStyle(.plain)

                Spacer()
                Text("\(store.tuneKey) \(store.tuneScale)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(ATTheme.cyan)
            }
            .coachButtonLayer(2_000)

            ATPianoKeyboard(
                locked: Binding(get: { store.tuneLockedKeys }, set: { store.tuneLockedKeys = $0 }),
                activeNote: store.meter.hz > 55 ? PitchMath.pitchClass(store.meter.hz) : nil
            )
        }
        .padding(10)
        .background(ATTheme.panel, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(ATTheme.border, lineWidth: 1))
    }

    // MARK: Actions

    private func learnFromPitch() {
        guard store.meter.hz > 55 else { return }
        let name = PitchMath.noteName(store.meter.hz)
        let root = name.replacingOccurrences(of: "[0-9]", with: "", options: .regularExpression)
        if CoachCatalog.roots.contains(root) {
            store.tuneKey = root
            store.tuneAutoKey = false
        }
    }

    private func cyclePreset(_ delta: Int) {
        let n = presets.count
        store.tunePresetIndex = (store.tunePresetIndex + delta + n) % n
        switch store.tunePresetIndex % n {
        case 0: // Transparent
            store.retuneMs = 40; store.flexTune = 55; store.humanize = 45; store.vibrato = 8; store.tuneMix = 85; store.tuneModern = true
        case 1: // Natural Lead
            store.retuneMs = 28; store.flexTune = 35; store.humanize = 30; store.vibrato = 12; store.tuneMix = 100; store.tuneModern = true
        case 2: // Hard Tune
            store.retuneMs = 4; store.flexTune = 0; store.humanize = 0; store.vibrato = 0; store.tuneMix = 100; store.tuneModern = false
        case 3: // Wide Formant
            store.retuneMs = 18; store.flexTune = 25; store.formant = 4; store.humanize = 20; store.tuneMix = 100
        default: // Live Low Latency
            store.retuneMs = 8; store.flexTune = 15; store.humanize = 10; store.speedResponse = 90; store.tuneTracking = 70
        }
        armVocal()
    }
}

// MARK: - Controls

private struct ATIconButton: View {
    let system: String
    var tint: Color = .white
    var glow: Bool = false
    var action: () -> Void

    var body: some View {
        HardwareClick(action: action) {
            Image(systemName: system)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(Circle().fill(ATTheme.recess))
                .overlay(Circle().stroke(ATTheme.border, lineWidth: 1))
                .shadow(color: glow ? tint.opacity(0.7) : .clear, radius: 6)
        }
    }
}

private struct ATMenuChip: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .lineLimit(1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 8, weight: .bold))
        }
        .foregroundStyle(ATTheme.cyan)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(ATTheme.recess, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(ATTheme.cyanDim, lineWidth: 1))
    }
}

private struct ATModeButton: View {
    let title: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(active ? ATTheme.bg : .white.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(active ? ATTheme.cyan : ATTheme.recess, in: Capsule())
                .overlay(Capsule().stroke(active ? ATTheme.cyan : ATTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct ATToggleChip: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(isOn ? ATTheme.cyan : ATTheme.muted.opacity(0.4))
                    .frame(width: 8, height: 8)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isOn ? ATTheme.cyan : ATTheme.muted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(ATTheme.recess, in: Capsule())
            .overlay(Capsule().stroke(isOn ? ATTheme.cyanDim : ATTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .coachButtonLayer(2_000)
    }
}

private struct ATSmallKnob: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let text: String

    private var norm: Double {
        let s = range.upperBound - range.lowerBound
        guard s > 0 else { return 0 }
        return (value - range.lowerBound) / s
    }

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(ATTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            ZStack {
                Circle()
                    .stroke(ATTheme.border, lineWidth: 3)
                Circle()
                    .trim(from: 0.15, to: 0.15 + 0.7 * norm)
                    .stroke(ATTheme.cyan, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(90))
                Circle()
                    .fill(
                        RadialGradient(colors: [Color(white: 0.35), Color(white: 0.12)], center: .topLeading, startRadius: 2, endRadius: 22)
                    )
                    .padding(5)
                Capsule()
                    .fill(Color.white)
                    .frame(width: 2, height: 10)
                    .offset(y: -9)
                    .rotationEffect(.degrees(-126 + norm * 252))
            }
            .frame(width: 44, height: 44)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { g in
                    let step = (range.upperBound - range.lowerBound) / 120
                    value = min(range.upperBound, max(range.lowerBound, value - Double(g.translation.height) * step * 0.12))
                }
            )
            Text(text)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

private struct ATHeroKnob: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let display: String
    var size: CGFloat = 110

    private var norm: Double {
        let s = range.upperBound - range.lowerBound
        guard s > 0 else { return 0 }
        return (value - range.lowerBound) / s
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ATTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            ZStack {
                Circle()
                    .stroke(ATTheme.border.opacity(0.9), lineWidth: 5)
                Circle()
                    .trim(from: 0.12, to: 0.12 + 0.76 * norm)
                    .stroke(
                        AngularGradient(colors: [ATTheme.cyanDim, ATTheme.cyan], center: .center),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))
                    .shadow(color: ATTheme.cyan.opacity(0.35), radius: 5)
                Circle()
                    .fill(
                        RadialGradient(colors: [Color(white: 0.32), Color(white: 0.1)], center: .topLeading, startRadius: 4, endRadius: size * 0.45)
                    )
                    .padding(10)
                Text(display)
                    .font(.system(size: size * 0.22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { g in
                    let step = (range.upperBound - range.lowerBound) / 160
                    value = min(range.upperBound, max(range.lowerBound, value - Double(g.translation.height) * step * 0.18))
                }
            )
        }
    }
}

private struct ATPitchMeter: View {
    let note: String
    let cents: Double
    let held: Bool
    let onHold: () -> Void

    var body: some View {
        let frac = min(1, max(0, (cents + 100) / 200))
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(ATTheme.border, lineWidth: 8)
                Circle()
                    .trim(from: 0, to: frac)
                    .stroke(ATTheme.cyan, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: ATTheme.cyan.opacity(0.4), radius: 6)
                VStack(spacing: 2) {
                    Text(note)
                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(String(format: "%+.0f¢", cents))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(ATTheme.cyan)
                }
            }
            Button(action: onHold) {
                Image(systemName: "snowflake")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(held ? ATTheme.bg : ATTheme.cyan)
                    .frame(width: 28, height: 28)
                    .background(held ? ATTheme.cyan : ATTheme.recess, in: Circle())
            }
            .buttonStyle(.plain)
            .coachButtonLayer(2_000)
        }
    }
}

private struct ATPitchGraphCanvas: View {
    let samples: (raw: [Double], corr: [Double])
    let root: String

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.04)) { _ in
            Canvas { ctx, size in
                let raw = samples.raw
                let corr = samples.corr
                let n = max(raw.count, 1)
                let minHz = 90.0
                let maxHz = 900.0
                func y(_ hz: Double) -> CGFloat {
                    let c = min(maxHz, max(minHz, hz > 55 ? hz : minHz))
                    let t = log(c / minHz) / log(maxHz / minHz)
                    return 8 + (1 - CGFloat(t)) * (size.height - 16)
                }
                var rp = Path()
                var cp = Path()
                var started = false
                for i in 0..<n {
                    let x = CGFloat(i) / CGFloat(max(n - 1, 1)) * size.width
                    let rh = raw[i]
                    let ch = corr.indices.contains(i) ? corr[i] : rh
                    if rh <= 55 && ch <= 55 { started = false; continue }
                    let ry = y(rh > 55 ? rh : ch)
                    let cy = y(ch > 55 ? ch : rh)
                    if !started {
                        rp.move(to: CGPoint(x: x, y: ry))
                        cp.move(to: CGPoint(x: x, y: cy))
                        started = true
                    } else {
                        rp.addLine(to: CGPoint(x: x, y: ry))
                        cp.addLine(to: CGPoint(x: x, y: cy))
                    }
                }
                if started {
                    ctx.stroke(rp, with: .color(ATTheme.cyan.opacity(0.85)), lineWidth: 1.8)
                    ctx.stroke(cp, with: .color(ATTheme.amber), lineWidth: 2)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct ATPianoKeyboard: View {
    @Binding var locked: Set<Int>
    var activeNote: Int?

    private let whites = [0, 2, 4, 5, 7, 9, 11]
    private let labels = ["C", "D", "E", "F", "G", "A", "B"]

    var body: some View {
        GeometryReader { geo in
            let octaves = 2
            let whiteCount = whites.count * octaves
            let w = geo.size.width / CGFloat(whiteCount)
            ZStack(alignment: .topLeading) {
                HStack(spacing: 1) {
                    ForEach(0..<whiteCount, id: \.self) { i in
                        let pc = whites[i % whites.count]
                        let on = locked.contains(pc) || activeNote == pc
                        Button {
                            if locked.contains(pc) { locked.remove(pc) } else { locked.insert(pc) }
                        } label: {
                            VStack {
                                Spacer()
                                Text(i % 7 == 0 ? "C\(2 + i / 7)" : "")
                                    .font(.system(size: 8, weight: .semibold))
                                    .foregroundStyle(.black.opacity(0.45))
                                    .padding(.bottom, 4)
                            }
                            .frame(width: w - 1, height: geo.size.height)
                            .background(
                                LinearGradient(
                                    colors: on
                                        ? [ATTheme.cyan.opacity(0.95), ATTheme.cyan.opacity(0.55)]
                                        : [Color.white, Color(white: 0.82)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(ATTheme.border, lineWidth: 1))
        .coachButtonLayer(2_000)
    }
}

// PitchMath helpers used by AutoTune keyboard
extension PitchMath {
    static func pitchClass(_ hz: Double) -> Int? {
        guard hz > 55, hz < 2000 else { return nil }
        let midi = Int((69.0 + 12.0 * log2(hz / 440.0)).rounded())
        return ((midi % 12) + 12) % 12
    }
}
