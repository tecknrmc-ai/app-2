import SwiftUI

// MARK: - Theme Palette
private enum RMCATTheme {
    static let obsidianBg    = Color(red: 0.051, green: 0.051, blue: 0.078)
    static let chassisDark   = Color(red: 0.095, green: 0.105, blue: 0.125)
    static let panelSurface  = Color(red: 0.125, green: 0.135, blue: 0.158)
    static let panelBorder   = Color(red: 0.20,  green: 0.22,  blue: 0.25)
    static let innerRecess   = Color(red: 0.065, green: 0.072, blue: 0.088)
    static let laserRed      = Color(red: 1.0,   green: 0.0,   blue: 0.20)
    static let electricBlue  = Color(red: 0.18,  green: 0.65,  blue: 1.0)
    static let metallicGold  = Color(red: 0.94,  green: 0.74,  blue: 0.22)
    static let neonPurple    = Color(red: 0.68,  green: 0.42,  blue: 0.98)
    static let emeraldGreen  = Color(red: 0.18,  green: 0.85,  blue: 0.52)
    static let textMuted     = Color(white: 0.56)
}

/// Full RMC136C AutoTune page — matches hardware photo; live pitch trails; vocal-wired.
struct RMC136CAutoTuneView: View {
    @Environment(CoachStore.self) private var store
    @State private var showPageMenu = false

    private var engineMode: String {
        store.pitchMode == .auv3 ? "AUv3" : "Scale DSP"
    }

    private var pitchReadout: String {
        guard store.meter.hz > 55 else {
            return "440.2 Hz  |  \(store.tuneKey)3  |  DIFF: +3 cents"
        }
        let note = PitchMath.noteName(store.meter.hz)
        let target = PitchMath.snap(
            store.meter.hz,
            root: store.tuneKey,
            scale: store.tuneScale,
            flexTune: store.flexTune,
            lockedKeys: store.tuneLockedKeys.isEmpty ? nil : store.tuneLockedKeys
        )
        let cents: Int
        if target > 55 {
            cents = Int((1200.0 * log2(store.meter.hz / target)).rounded())
        } else {
            cents = 0
        }
        return String(format: "%.1f Hz  |  %@  |  DIFF: %+d cents", store.meter.hz, note, cents)
    }

    private var activeVocal: DawTrack? {
        store.tracks.first(where: { $0.id == store.selectedTrackId && $0.kind == .vocal })
            ?? store.tracks.first(where: { $0.kind == .vocal && $0.tuned })
            ?? store.tracks.first(where: { $0.kind == .vocal && $0.id != "trk-master" })
    }

    var body: some View {
        @Bindable var store = store
        ZStack(alignment: .topLeading) {
            RMCATTheme.obsidianBg.ignoresSafeArea()

            GeometryReader { geo in
                let phone = geo.size.width < 700
                VStack(spacing: 0) {
                    RMCATTopTransportBar(showPageMenu: $showPageMenu, compact: phone)
                        .frame(height: phone ? 48 : 56)
                        .coachChromeLayer()

                    Rectangle()
                        .fill(RMCATTheme.panelBorder.opacity(0.8))
                        .frame(height: 1)

                    if phone {
                        phoneBody(width: geo.size.width)
                    } else {
                        desktopBody(width: geo.size.width, height: max(0, geo.size.height - (phone ? 48 : 56) - 118))
                    }

                    Rectangle()
                        .fill(RMCATTheme.panelBorder.opacity(0.8))
                        .frame(height: 1)

                    bottomRackSection(compact: phone)
                        .frame(height: phone ? 128 : 112)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }

            if showPageMenu {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { showPageMenu = false }
                    .zIndex(9_000)
                RMPadMenuPanel { showPageMenu = false }
                    .padding(.top, 60)
                    .padding(.leading, 12)
                    .coachButtonLayer(9_500)
                    .zIndex(9_500)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { armVocalTune() }
    }

    private func armVocalTune() {
        store.tuneOn = true
        if let vocal = activeVocal {
            store.applyTune(to: vocal.id)
            if store.selectedTrackId != vocal.id {
                store.selectedTrackId = vocal.id
            }
        } else if let anyVocal = store.tracks.first(where: { $0.kind == .vocal && $0.id != "trk-master" }) {
            store.applyTune(to: anyVocal.id)
            store.selectedTrackId = anyVocal.id
        }
    }

    private func desktopBody(width: CGFloat, height: CGFloat) -> some View {
        let leftW = width < 900 ? max(170, width * 0.27) : 245
        let rightW = width < 900 ? max(160, width * 0.25) : 225
        return HStack(spacing: 0) {
            leftKeyStrengthModule(compact: false)
                .frame(width: leftW)
            verticalSeam
            centerPitchGraphModule(compact: false)
                .frame(maxWidth: .infinity)
            verticalSeam
            rightEngineModule(compact: false)
                .frame(width: rightW)
        }
        .frame(width: width, height: max(220, height))
    }

    private func phoneBody(width: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(spacing: 10) {
                leftKeyStrengthModule(compact: true)
                    .frame(maxWidth: .infinity)
                centerPitchGraphModule(compact: true)
                    .frame(maxWidth: .infinity)
                    .frame(height: 280)
                rightEngineModule(compact: true)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .frame(width: width)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RMCATTheme.obsidianBg)
    }

    private var verticalSeam: some View {
        Rectangle()
            .fill(RMCATTheme.panelBorder.opacity(0.75))
            .frame(width: 1)
    }

    private func leftKeyStrengthModule(compact: Bool) -> some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: compact ? 10 : 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("KEY:")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(RMCATTheme.textMuted)
                    Menu {
                        ForEach(CoachCatalog.roots, id: \.self) { k in
                            Button(k) { store.tuneKey = k }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(store.tuneKey)
                                .font(.system(size: compact ? 24 : 28, weight: .heavy, design: .rounded))
                                .foregroundColor(RMCATTheme.electricBlue)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(RMCATTheme.electricBlue.opacity(0.8))
                        }
                    }
                    .coachButtonLayer(2_000)

                    Text("SCALE:")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(RMCATTheme.textMuted)
                    Menu {
                        ForEach(CoachCatalog.scales, id: \.self) { s in
                            Button(s) { store.tuneScale = s }
                        }
                    } label: {
                        Text(store.tuneScale.uppercased())
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(RMCATTheme.electricBlue)
                    }
                    .coachButtonLayer(2_000)

                    Text("NOTE:")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(RMCATTheme.textMuted)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(store.meter.hz > 55 ? PitchMath.noteName(store.meter.hz) : "\(store.tuneKey) Minor")
                            .font(.system(size: compact ? 20 : 22, weight: .heavy, design: .rounded))
                            .foregroundColor(RMCATTheme.laserRed)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(spacing: 4) {
                    Text("STRENGTH")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(RMCATTheme.textMuted)
                    RMCATStrengthHeroKnob(value: $store.tuneStrength)
                        .frame(width: compact ? 96 : 108, height: compact ? 96 : 108)
                        .coachFaderLayer()
                }
            }

            if !compact { Spacer(minLength: 4) }

            HStack(spacing: 8) {
                RMCATHardwareKnob(
                    title: "RETUNE SPEED",
                    value: Binding(get: { Double(store.retuneMs) }, set: { store.retuneMs = Int($0.rounded()) }),
                    range: 0...400,
                    ringColor: RMCATTheme.laserRed,
                    valueText: "\(store.retuneMs) ms",
                    size: compact ? 48 : 52
                )
                RMCATHardwareKnob(
                    title: "FLEX-TUNE",
                    value: $store.flexTune,
                    range: 0...100,
                    ringColor: RMCATTheme.metallicGold,
                    valueText: "\(Int(store.flexTune))%",
                    size: compact ? 48 : 52
                )
                RMCATHardwareKnob(
                    title: "HUMANIZE",
                    value: $store.humanize,
                    range: 0...100,
                    ringColor: RMCATTheme.electricBlue,
                    valueText: "\(Int(store.humanize))%",
                    size: compact ? 48 : 52
                )
            }
            .coachFaderLayer()

            HStack(spacing: 8) {
                ForEach(["AUv3", "Scale DSP", "Swift"], id: \.self) { pill in
                    Button {
                        if pill == "Swift" {
                            store.showXcode = true
                        } else if pill == "AUv3" {
                            store.pitchMode = .auv3
                        } else {
                            store.pitchMode = .native
                        }
                    } label: {
                        Text(pill)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(engineMode == pill ? .white : .white.opacity(0.8))
                            .padding(.horizontal, compact ? 10 : 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(engineMode == pill ? RMCATTheme.laserRed.opacity(0.22) : RMCATTheme.innerRecess)
                            )
                            .overlay(
                                Capsule()
                                    .stroke(engineMode == pill ? RMCATTheme.laserRed : RMCATTheme.panelBorder, lineWidth: 1.2)
                            )
                    }
                    .buttonStyle(.plain)
                    .coachButtonLayer(2_000)
                }
            }
        }
        .padding(compact ? 12 : 14)
        .background(
            LinearGradient(
                colors: [RMCATTheme.panelSurface, RMCATTheme.chassisDark],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: compact ? 10 : 0))
    }

    private func centerPitchGraphModule(compact: Bool) -> some View {
        VStack(spacing: 8) {
            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 6) {
                        Text("IN")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                        Text(store.meter.hz > 55
                             ? String(format: "–  %.1f Hz", store.meter.hz)
                             : "–  Arm the mic to read pitch")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundColor(RMCATTheme.emeraldGreen)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 4)
                    Text(pitchReadout)
                        .font(.system(size: compact ? 10 : 10.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(RMCATTheme.emeraldGreen)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.35))

                RMCATPitchOscilloscopeCanvas(
                    root: store.tuneKey,
                    isLive: store.monitorOn || store.isRecording || store.playingBeatId != nil,
                    samples: store.pitchTrailSamples()
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(RMCATTheme.innerRecess)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(RMCATTheme.panelBorder, lineWidth: 1.2)
            )

            RMCATPianoScaleLockStrip(lockedKeys: Binding(
                get: { store.tuneLockedKeys },
                set: { store.tuneLockedKeys = $0 }
            ))
            .frame(height: compact ? 48 : 54)
            .coachButtonLayer(2_000)
        }
        .padding(compact ? 10 : 12)
        .background(RMCATTheme.chassisDark)
        .clipShape(RoundedRectangle(cornerRadius: compact ? 10 : 0))
    }

    private func rightEngineModule(compact: Bool) -> some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ENGINE:")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(RMCATTheme.textMuted)
                Text("RMC136C AutoTune")
                    .font(.system(size: compact ? 13 : 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            Divider().background(RMCATTheme.panelBorder)

            VStack(spacing: 8) {
                RMCATHardwareToggleRow(label: "MODE:", leftText: "Classic", rightText: "Modern", isOn: $store.tuneModern)
                RMCATHardwareToggleRow(label: "TRACKING:", leftText: "Vocal", rightText: "Lead", isOn: $store.tuneLeadTracking)
                RMCATHardwareToggleRow(label: "RANGE:", leftText: "Alto", rightText: "Tenor", isOn: $store.tuneTenorRange)

                HStack(spacing: 6) {
                    Text("DETECTION:")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(RMCATTheme.textMuted)
                    Circle()
                        .fill(RMCATTheme.metallicGold)
                        .frame(width: 6, height: 6)
                        .shadow(color: RMCATTheme.metallicGold.opacity(0.8), radius: 3)
                    Text("Ultra-Low Latency")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
            }
            .coachButtonLayer(2_000)

            Divider().background(RMCATTheme.panelBorder)

            HStack(spacing: 6) {
                RMCATHardwareKnob(
                    title: "FORMANT",
                    value: Binding(get: { Double(store.formant) }, set: { store.formant = Int($0.rounded()) }),
                    range: -12...12,
                    ringColor: RMCATTheme.electricBlue,
                    valueText: "\(store.formant) st",
                    size: compact ? 44 : 40
                )
                RMCATHardwareKnob(
                    title: "VIBRATO",
                    value: $store.vibrato,
                    range: 0...100,
                    ringColor: RMCATTheme.electricBlue,
                    valueText: "\(Int(store.vibrato))%",
                    size: compact ? 44 : 40
                )
                RMCATHardwareKnob(
                    title: "PITCH DRIFT",
                    value: $store.pitchDrift,
                    range: 0...100,
                    ringColor: RMCATTheme.electricBlue,
                    valueText: "\(Int(store.pitchDrift))%",
                    size: compact ? 44 : 40
                )
            }
            .coachFaderLayer()

            RMCATMiniSpectrumView(samples: store.pitchTrailSamples().corr)
                .frame(height: 36)
                .background(RMCATTheme.innerRecess)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(RMCATTheme.panelBorder, lineWidth: 1))
            if !compact { Spacer(minLength: 0) }
        }
        .padding(compact ? 10 : 12)
        .background(
            LinearGradient(
                colors: [RMCATTheme.panelSurface, RMCATTheme.chassisDark],
                startPoint: .topTrailing,
                endPoint: .bottomLeading
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: compact ? 10 : 0))
    }

    private func bottomRackSection(compact: Bool) -> some View {
        @Bindable var store = store
        let vocal = activeVocal
        return Group {
            if compact {
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        voiceChip(vocal)
                        keyScaleMenus
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            bottomKnobs
                        }
                        .padding(.horizontal, 10)
                    }

                    cypherBar
                        .padding(.horizontal, 10)
                }
                .padding(.vertical, 6)
            } else {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("VOICE:")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(RMCATTheme.textMuted)
                        voiceChip(vocal)
                        keyScaleMenus
                    }
                    .padding(.horizontal, 14)
                    .frame(width: 245, alignment: .leading)

                    verticalSeam

                    VStack(spacing: 6) {
                        HStack(spacing: 18) {
                            bottomKnobs
                        }
                        .padding(.top, 4)
                        .coachFaderLayer()

                        cypherBar
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .background(RMCATTheme.chassisDark)
    }

    private func voiceChip(_ vocal: DawTrack?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(vocal?.name.uppercased() ?? "LEAD")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)
            Text("Vocal")
                .font(.system(size: 10))
                .foregroundColor(RMCATTheme.textMuted)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).stroke(RMCATTheme.panelBorder, lineWidth: 1))
    }

    private var keyScaleMenus: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(CoachCatalog.roots, id: \.self) { k in
                    Button(k) { store.tuneKey = k }
                }
            } label: {
                Text("\(store.tuneKey) ⌄")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(RMCATTheme.electricBlue)
            }
            .coachButtonLayer(2_000)

            Menu {
                ForEach(CoachCatalog.scales, id: \.self) { s in
                    Button(s) { store.tuneScale = s }
                }
            } label: {
                Text("\(store.tuneScale) ⌄")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(RMCATTheme.electricBlue)
            }
            .coachButtonLayer(2_000)
        }
    }

    @ViewBuilder
    private var bottomKnobs: some View {
        @Bindable var store = store
        RMCATCompactBottomKnob(
            title: "RETUNE",
            value: Binding(get: { Double(store.retuneMs) }, set: { store.retuneMs = Int($0.rounded()) }),
            range: 0...400,
            ringColor: RMCATTheme.laserRed,
            valueText: "\(store.retuneMs) ms"
        )
        RMCATCompactBottomKnob(
            title: "FORMANT",
            value: Binding(get: { Double(store.formant) }, set: { store.formant = Int($0.rounded()) }),
            range: -12...12,
            ringColor: RMCATTheme.electricBlue,
            valueText: "\(store.formant) st"
        )
        RMCATCompactBottomKnob(
            title: "HUMANIZE",
            value: $store.humanize,
            range: 0...100,
            ringColor: RMCATTheme.electricBlue,
            valueText: "\(Int(store.humanize))%"
        )
        RMCATCompactBottomKnob(
            title: "PLATE REVERB",
            value: $store.reverb,
            range: 0...100,
            ringColor: RMCATTheme.neonPurple,
            valueText: "\(Int(store.reverb))%"
        )
        RMCATCompactBottomKnob(
            title: "SPEED/RESPONSE",
            value: $store.speedResponse,
            range: 0...100,
            ringColor: RMCATTheme.metallicGold,
            valueText: store.speedResponse > 60 ? "Fast" : "Smooth"
        )
    }

    private var cypherBar: some View {
        HStack {
            Text(CoachCatalog.cypher[store.cypherIndex % CoachCatalog.cypher.count])
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.white.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer()
            Button {
                store.cypherIndex = (store.cypherIndex + 1) % CoachCatalog.cypher.count
            } label: {
                Text("Next")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 6).fill(RMCATTheme.panelSurface))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(RMCATTheme.panelBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .coachButtonLayer(2_000)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 7).fill(RMCATTheme.innerRecess))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(RMCATTheme.panelBorder, lineWidth: 1))
    }
}

// MARK: - Top Transport Bar
private struct RMCATTopTransportBar: View {
    @Environment(CoachStore.self) private var store
    @Binding var showPageMenu: Bool
    var compact: Bool = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: compact ? 6 : 8) {
                RMCATCircleButton(icon: "line.3.horizontal", strokeColor: RMCATTheme.metallicGold, bgColor: RMCATTheme.panelSurface) {
                    showPageMenu.toggle()
                }

                RMCATCircleButton(icon: "backward.end.fill") { store.skipToStart() }
                RMCATCircleButton(
                    icon: store.playingBeatId != nil ? "pause.fill" : "play.fill",
                    iconColor: store.playingBeatId != nil ? RMCATTheme.metallicGold : .white
                ) { store.toggleArrangement() }
                RMCATCircleButton(icon: "stop.fill") { store.stopTransport(rewind: true) }
                RMCATCircleButton(
                    icon: store.monitorOn ? "mic.fill" : "mic.slash.fill",
                    iconColor: store.monitorOn ? .white : RMCATTheme.laserRed
                ) { store.toggleMonitor() }
                RMCATCircleButton(
                    icon: "record.circle",
                    strokeColor: RMCATTheme.laserRed,
                    iconColor: RMCATTheme.laserRed,
                    isActiveGlow: store.isRecording
                ) { store.toggleRecord() }
                RMCATCircleButton(icon: "metronome.fill") { store.toggleClick() }
                RMCATCircleButton(icon: "plus") { store.simulateTake() }
                RMCATCircleButton(icon: "waveform.and.mic") { store.subview = .auv3 }

                if !compact {
                    Divider().frame(height: 24).background(RMCATTheme.panelBorder).padding(.horizontal, 2)
                }

                HStack(spacing: 4) {
                    Image(systemName: "music.note")
                        .font(.system(size: 11, weight: .bold))
                    Text(store.tuneKey)
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundColor(RMCATTheme.electricBlue)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(RMCATTheme.electricBlue.opacity(0.15)))
                .overlay(Capsule().stroke(RMCATTheme.electricBlue.opacity(0.7), lineWidth: 1))

                RMCATCircleButton(icon: "waveform") { store.subview = .timeline }
                RMCATCircleButton(icon: "slider.vertical.3") { store.subview = .mixer }
                RMCATCircleButton(icon: "wand.and.stars", bgColor: RMCATTheme.metallicGold, iconColor: .black) {
                    store.subview = .auv3
                }
                RMCATCircleButton(icon: "quote.opening") { store.subview = .lyrics }
                RMCATCircleButton(icon: "square.and.arrow.up", bgColor: RMCATTheme.emeraldGreen, iconColor: .black) {
                    store.exportProject()
                }
                RMCATCircleButton(icon: "square.split.2x1.fill", bgColor: RMCATTheme.metallicGold, iconColor: .black) {
                    store.studioMixerSplit.toggle()
                    store.subview = .timeline
                }

                RMCATStereoPKMeter(
                    isActive: store.playingBeatId != nil || store.isRecording || store.monitorOn,
                    left: store.meter.left,
                    right: store.meter.right
                )
            }
            .padding(.horizontal, 12)
        }
        .background(
            LinearGradient(
                colors: [Color(red: 0.14, green: 0.15, blue: 0.18), RMCATTheme.chassisDark],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

private struct RMCATCircleButton: View {
    let icon: String
    var strokeColor: Color = RMCATTheme.panelBorder
    var bgColor: Color = RMCATTheme.panelSurface
    var iconColor: Color = .white
    var isActiveGlow: Bool = false
    var action: () -> Void = {}

    var body: some View {
        HardwareClick(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(iconColor)
                .frame(width: 34, height: 34)
                .background(Circle().fill(bgColor))
                .overlay(Circle().stroke(strokeColor, lineWidth: 1.4))
                .shadow(color: isActiveGlow ? strokeColor.opacity(0.7) : .clear, radius: 6)
        }
    }
}

private struct RMCATStereoPKMeter: View {
    let isActive: Bool
    var left: Double = 0
    var right: Double = 0
    private let segments = 20

    var body: some View {
        // meter left/right are dBFS (~ -60...0)
        let levelL = dbToSegments(isActive ? left : -55)
        let levelR = dbToSegments(isActive ? right : -56)

        VStack(spacing: 2) {
            ledRow(activeCount: levelL)
            HStack(spacing: 6) {
                Text("PK -60 -40 -30 -20 -5  0 CLIP")
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .foregroundColor(RMCATTheme.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            ledRow(activeCount: levelR)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).fill(RMCATTheme.innerRecess))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(RMCATTheme.panelBorder, lineWidth: 1))
        .allowsHitTesting(false)
    }

    private func dbToSegments(_ db: Double) -> Int {
        let norm = min(1, max(0, (db + 60) / 60))
        return max(1, Int((norm * Double(segments)).rounded()))
    }

    private func ledRow(activeCount: Int) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<segments, id: \.self) { i in
                let color: Color = i < 12 ? RMCATTheme.emeraldGreen : (i < 17 ? RMCATTheme.metallicGold : RMCATTheme.laserRed)
                RoundedRectangle(cornerRadius: 1)
                    .fill(i < activeCount ? color : color.opacity(0.18))
                    .frame(width: 4, height: 6)
            }
        }
    }
}

private struct RMCATStrengthHeroKnob: View {
    @Binding var value: Double

    var body: some View {
        let fraction = min(1, max(0, value / 100.0))
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                Circle()
                    .trim(from: 0.125, to: 0.875)
                    .stroke(Color.white.opacity(0.1), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(90))

                Circle()
                    .trim(from: 0.125, to: 0.125 + 0.75 * fraction)
                    .stroke(
                        AngularGradient(colors: [RMCATTheme.laserRed, RMCATTheme.metallicGold], center: .center),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))
                    .shadow(color: RMCATTheme.laserRed.opacity(0.65), radius: 6)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(white: 0.35), Color(white: 0.10)],
                            center: .topLeading,
                            startRadius: 5,
                            endRadius: size * 0.45
                        )
                    )
                    .padding(14)
                    .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1.2).padding(14))

                Text("\(Int(value))")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let delta = -Double(gesture.translation.height) * 0.35
                        value = min(100, max(0, value + delta))
                    }
            )
        }
    }
}

private struct RMCATHardwareKnob: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let ringColor: Color
    let valueText: String
    var size: CGFloat = 48

    private var normalized: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return (value - range.lowerBound) / span
    }

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundColor(RMCATTheme.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            ZStack {
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(90))

                Circle()
                    .trim(from: 0.15, to: 0.15 + 0.70 * normalized)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .shadow(color: ringColor.opacity(0.65), radius: 4)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.62), Color(white: 0.22)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .padding(6)

                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2, height: size * 0.22)
                    .offset(y: -size * 0.18)
                    .rotationEffect(.degrees(-126 + normalized * 252))
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        let step = (range.upperBound - range.lowerBound) / 140.0
                        value = min(range.upperBound, max(range.lowerBound, value - Double(g.translation.height) * step * 0.15))
                    }
            )

            Text(valueText)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct RMCATCompactBottomKnob: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let ringColor: Color
    let valueText: String

    var body: some View {
        HStack(spacing: 6) {
            RMCATHardwareKnob(title: "", value: $value, range: range, ringColor: ringColor, valueText: "", size: 42)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundColor(RMCATTheme.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(valueText)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
        }
    }
}

private struct RMCATHardwareToggleRow: View {
    let label: String
    let leftText: String
    let rightText: String
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundColor(RMCATTheme.textMuted)
                .frame(width: 62, alignment: .leading)

            Text(leftText)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(isOn ? RMCATTheme.textMuted : .white)

            Capsule()
                .fill(RMCATTheme.innerRecess)
                .frame(width: 34, height: 18)
                .overlay(Capsule().stroke(RMCATTheme.panelBorder, lineWidth: 1))
                .overlay(
                    Circle()
                        .fill(Color(white: 0.72))
                        .frame(width: 12, height: 12)
                        .offset(x: isOn ? 7 : -7)
                        .animation(.easeInOut(duration: 0.15), value: isOn)
                )
                .contentShape(Capsule())
                .onTapGesture { isOn.toggle() }

            Text(rightText)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(isOn ? .white : RMCATTheme.textMuted)

            Spacer()
        }
    }
}

/// Live pitch contour from CoachStore pitch trails (raw blue + corrected gold).
private struct RMCATPitchOscilloscopeCanvas: View {
    let root: String
    let isLive: Bool
    let samples: (raw: [Double], corr: [Double])

    private var pitchLabels: [String] {
        let roots = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let start = roots.firstIndex(of: root) ?? 1
        return (0..<12).map { roots[(start + (11 - $0)) % 12] }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.033)) { _ in
            Canvas { ctx, size in
                let leftMargin: CGFloat = 28
                let w = size.width - leftMargin
                let h = size.height
                let labels = pitchLabels
                let rows = labels.count

                for i in 0..<rows {
                    let y = CGFloat(i) / CGFloat(max(rows - 1, 1)) * (h - 24) + 12
                    var gridPath = Path()
                    gridPath.move(to: CGPoint(x: leftMargin, y: y))
                    gridPath.addLine(to: CGPoint(x: size.width, y: y))
                    ctx.stroke(gridPath, with: .color(.white.opacity(0.06)), lineWidth: 0.6)

                    let label = Text(labels[i])
                        .font(.system(size: 8.5, weight: i == 7 ? .bold : .medium, design: .monospaced))
                        .foregroundColor(i == 7 ? RMCATTheme.electricBlue : .white.opacity(0.45))
                    ctx.draw(label, at: CGPoint(x: 14, y: y))
                }

                let raw = samples.raw
                let corr = samples.corr
                let count = max(raw.count, 1)
                let minHz = 90.0
                let maxHz = 900.0

                func yFor(_ hz: Double) -> CGFloat {
                    let clamped = min(maxHz, max(minHz, hz > 55 ? hz : minHz))
                    let t = log(clamped / minHz) / log(maxHz / minHz)
                    return 12 + (1 - CGFloat(t)) * (h - 24)
                }

                var rawPath = Path()
                var goldPath = Path()
                var started = false
                for i in 0..<count {
                    let t = CGFloat(i) / CGFloat(max(count - 1, 1))
                    let x = leftMargin + t * w
                    let rh = raw[i]
                    let ch = corr.indices.contains(i) ? corr[i] : rh
                    if rh <= 55 && ch <= 55 {
                        started = false
                        continue
                    }
                    let ry = yFor(rh > 55 ? rh : ch)
                    let cy = yFor(ch > 55 ? ch : rh)
                    if !started {
                        rawPath.move(to: CGPoint(x: x, y: ry))
                        goldPath.move(to: CGPoint(x: x, y: cy))
                        started = true
                    } else {
                        rawPath.addLine(to: CGPoint(x: x, y: ry))
                        goldPath.addLine(to: CGPoint(x: x, y: cy))
                    }
                }

                if started {
                    ctx.stroke(rawPath, with: .color(RMCATTheme.electricBlue), lineWidth: 2)
                    ctx.stroke(goldPath, with: .color(RMCATTheme.metallicGold), lineWidth: 2.2)
                } else if !isLive {
                    // Idle placeholder matching photo silhouette when no pitch yet.
                    var idle = Path()
                    let midY = h * 0.55
                    for s in 0...120 {
                        let t = CGFloat(s) / 120
                        let x = leftMargin + t * w
                        let y = midY + sin(t * 14) * 10 * sin(t * .pi)
                        if s == 0 { idle.move(to: CGPoint(x: x, y: y)) }
                        else { idle.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    ctx.stroke(idle, with: .color(RMCATTheme.electricBlue.opacity(0.35)), lineWidth: 1.5)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct RMCATPianoScaleLockStrip: View {
    @Binding var lockedKeys: Set<Int>
    private let whiteKeys = [0, 2, 4, 5, 7, 9, 11, 12, 14, 16, 17, 19]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(whiteKeys, id: \.self) { note in
                let pitchClass = note % 12
                let isLocked = lockedKeys.contains(pitchClass)
                Button {
                    if isLocked { lockedKeys.remove(pitchClass) }
                    else { lockedKeys.insert(pitchClass) }
                } label: {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(
                            isLocked
                                ? LinearGradient(colors: [Color.white, RMCATTheme.electricBlue.opacity(0.65)], startPoint: .top, endPoint: .bottom)
                                : LinearGradient(colors: [Color(white: 0.92), Color(white: 0.78)], startPoint: .top, endPoint: .bottom)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(isLocked ? RMCATTheme.electricBlue : Color.black.opacity(0.45), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 6).fill(RMCATTheme.innerRecess))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(RMCATTheme.panelBorder, lineWidth: 1))
    }
}

private struct RMCATMiniSpectrumView: View {
    let samples: [Double]

    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            let midY = size.height * 0.6
            let count = max(samples.count, 2)
            path.move(to: CGPoint(x: 0, y: midY))
            for i in 0..<count {
                let x = CGFloat(i) / CGFloat(count - 1) * size.width
                let hz = samples[i]
                let amp: CGFloat
                if hz > 55 {
                    amp = CGFloat(min(1, log(hz / 80) / 3.2)) * (size.height * 0.45)
                } else {
                    amp = 2
                }
                path.addLine(to: CGPoint(x: x, y: midY - amp))
            }
            ctx.stroke(path, with: .color(RMCATTheme.electricBlue), lineWidth: 1.5)
        }
        .allowsHitTesting(false)
    }
}
