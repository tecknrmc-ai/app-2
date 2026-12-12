import SwiftUI

struct WorkstationView: View {
    @ObservedObject var state: WorkstationState
    var showSettings: () -> Void
    var showMenu: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            WorkstationHeader(state: state, showSettings: showSettings, showMenu: showMenu)
            pagePicker
            ScrollView {
                VStack(spacing: 14) {
                    StoreBanner()
                    pageContent
                }
                .padding(12)
            }
            .background(WorkstationPalette.background)
        }
        .background(WorkstationPalette.background.ignoresSafeArea())
        .foregroundStyle(.white)
    }

    private var pagePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(WorkstationPage.allCases) { page in
                    Button {
                        state.page = page
                    } label: {
                        Text(page.rawValue.uppercased())
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .foregroundStyle(state.page == page ? WorkstationPalette.background : WorkstationPalette.muted)
                            .background(state.page == page ? WorkstationPalette.amber : WorkstationPalette.raised, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("page-\(page.rawValue)")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .background(WorkstationPalette.surface)
    }

    @ViewBuilder
    private var pageContent: some View {
        switch state.page {
        case .studio:
            StudioPage(state: state)
        case .arrangement:
            ArrangementPage(state: state)
        case .piano:
            WorkstationPianoPage(state: state)
        case .soundBanks:
            SoundBanksPage()
        }
    }
}

private struct WorkstationHeader: View {
    @ObservedObject var state: WorkstationState
    var showSettings: () -> Void
    var showMenu: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                Button(action: showMenu) {
                    Image(systemName: "line.3.horizontal")
                        .font(.title3.weight(.semibold))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("RMC136C")
                        .font(.system(size: 14, weight: .black, design: .monospaced))
                        .foregroundStyle(WorkstationPalette.amber)
                    Text("PRO AUDIO DAW")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(WorkstationPalette.muted)
                }
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Image(systemName: "cpu")
                    Text("CPU 24%")
                    Image(systemName: "internaldrive")
                    Text("DISK")
                }
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(WorkstationPalette.muted)
                Button(action: showSettings) {
                    Image(systemName: "gearshape")
                        .font(.title3)
                }
                .accessibilityLabel("Settings")
            }
            .buttonStyle(.plain)

            TransportBar(state: state)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(WorkstationPalette.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(WorkstationPalette.border).frame(height: 1)
        }
    }
}

private struct TransportBar: View {
    @ObservedObject var state: WorkstationState

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.04, paused: !state.isPlaying)) { timeline in
            let beat = state.beatPosition(at: timeline.date)
            HStack(spacing: 9) {
                Button(action: state.returnToStart) {
                    Image(systemName: "backward.end.fill")
                }
                Button {
                    state.togglePlayback(at: timeline.date)
                } label: {
                    Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                        .foregroundStyle(state.isPlaying ? WorkstationPalette.amber : .green)
                }
                Button {
                    state.stopPlayback()
                } label: {
                    Image(systemName: "stop.fill")
                        .foregroundStyle(WorkstationPalette.amber)
                }
                Button {
                    state.isRecording.toggle()
                } label: {
                    Image(systemName: "record.circle.fill")
                        .foregroundStyle(state.isRecording ? .red : WorkstationPalette.muted)
                }
                Button {
                    state.toggleLoop(at: timeline.date)
                } label: {
                    Image(systemName: "repeat")
                        .foregroundStyle(state.loopEnabled ? WorkstationPalette.cyan : WorkstationPalette.muted)
                }
                Button {
                    state.metronomeEnabled.toggle()
                } label: {
                    Image(systemName: "metronome")
                        .foregroundStyle(state.metronomeEnabled ? WorkstationPalette.cyan : WorkstationPalette.muted)
                }
                VStack(spacing: 1) {
                    Text(state.bpm.formatted(.number.precision(.fractionLength(2))) + " BPM")
                        .foregroundStyle(WorkstationPalette.amber)
                    Slider(value: Binding(
                        get: { state.bpm },
                        set: { state.setTempo($0, at: timeline.date) }
                    ), in: 40...240, step: 1)
                    .tint(WorkstationPalette.amber)
                    .frame(width: 92)
                    .accessibilityLabel("Tempo")
                }
                Text(String(format: "%03d.%d.%02d", Int(beat / 4) + 1, Int(beat.truncatingRemainder(dividingBy: 4)) + 1, 0))
                    .foregroundStyle(.white)
                Text("00:\(Int(beat * 60 / state.bpm).formatted(.number.precision(.integerLength(2)))):00")
                    .foregroundStyle(WorkstationPalette.muted)
                Spacer(minLength: 0)
            }
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .buttonStyle(.plain)
            .lineLimit(1)
        }
    }
}

private struct StoreBanner: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("PRO LICENSE & SOUND PACKS STORE")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(WorkstationPalette.amber)
                    Text("UPGRADE TO PRO • SOUND PACKS")
                        .font(.system(size: 8, weight: .semibold, design: .monospaced))
                        .foregroundStyle(WorkstationPalette.muted)
                }
                Spacer()
                Image(systemName: "sparkles")
                    .foregroundStyle(WorkstationPalette.amber)
            }
            HStack(spacing: 8) {
                storeOffer("PRO EXPANSION BUNDLE", price: "$49.99", action: "BUY NOW")
                storeOffer("ALL-ACCESS PASS", price: "$9.99/mo", action: "GET PASS")
            }
            HStack(spacing: 6) {
                ForEach(["Trap Essentials v2", "808 Platinum", "Lo-Fi Neo", "QUICK PACKS ›"], id: \.self) { pack in
                    Text(pack)
                        .font(.system(size: 8, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 6)
                        .background(WorkstationPalette.inset, in: RoundedRectangle(cornerRadius: 6))
                        .foregroundStyle(WorkstationPalette.muted)
                }
            }
        }
        .padding(12)
        .background(
            LinearGradient(colors: [WorkstationPalette.raised, WorkstationPalette.surface], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(WorkstationPalette.amber.opacity(0.25), lineWidth: 1))
    }

    private func storeOffer(_ title: String, price: String, action: String) -> some View {
        HStack(spacing: 5) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 8, weight: .bold, design: .monospaced))
                Text(price).font(.system(size: 8, design: .monospaced)).foregroundStyle(WorkstationPalette.muted)
            }
            Spacer(minLength: 0)
            Text(action)
                .font(.system(size: 7, weight: .black, design: .monospaced))
                .foregroundStyle(WorkstationPalette.background)
                .padding(5)
                .background(WorkstationPalette.amber, in: RoundedRectangle(cornerRadius: 4))
        }
        .padding(7)
        .frame(maxWidth: .infinity)
        .background(WorkstationPalette.inset, in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct StudioPage: View {
    @ObservedObject var state: WorkstationState
    private let pads: [(String, Color)] = [
        ("Trap Kick", WorkstationPalette.amber),
        ("Crushed 808 Bass", .red),
        ("808 Snare", .purple),
        ("Thin Rim", .blue),
        ("Hat", WorkstationPalette.cyan),
        ("Open", .teal),
        ("Perc", .green),
        ("Tone", WorkstationPalette.amber)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            InspectorCard()
            HStack(spacing: 8) {
                ForEach(0..<8, id: \.self) { index in
                    MacroKnob(number: index + 1, value: index == 0 ? 0.72 : 0.48, tint: pads[index].1)
                }
            }
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("RMPAD SAMPLER MATRIX")
                        .font(.system(size: 12, weight: .black, design: .monospaced))
                    Text("8-PAD PERFORMANCE GRID")
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundStyle(WorkstationPalette.muted)
                }
                Spacer()
                toolChip("SNAP")
                toolChip("Q 1/16")
                toolChip("EDIT")
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(Array(pads.enumerated()), id: \.offset) { index, pad in
                    PadCard(title: pad.0, color: pad.1, number: index + 1, isSelected: state.selectedPad == index) {
                        state.selectedPad = index
                    }
                }
            }
        }
    }

    private func toolChip(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 8, weight: .bold, design: .monospaced))
            .foregroundStyle(WorkstationPalette.muted)
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .background(WorkstationPalette.raised, in: RoundedRectangle(cornerRadius: 5))
    }
}

private struct InspectorCard: View {
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("RMC136C").font(.system(size: 13, weight: .black, design: .monospaced)).foregroundStyle(WorkstationPalette.amber)
                Text("CH 1 • Trap Kick").font(.system(size: 9, weight: .bold, design: .monospaced))
                Text("BAR 000.1.00  •  EDIT").font(.system(size: 8, design: .monospaced)).foregroundStyle(WorkstationPalette.muted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text("GAIN: -4.5dB   COMP: 6:1").foregroundStyle(WorkstationPalette.amber)
                Text("FILT: LP  •  44.1 kHz").foregroundStyle(WorkstationPalette.cyan)
            }
            .font(.system(size: 8, weight: .bold, design: .monospaced))
        }
        .padding(12)
        .background(WorkstationPalette.inset, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(WorkstationPalette.amber.opacity(0.35), lineWidth: 1))
    }
}

private struct MacroKnob: View {
    var number: Int
    var value: Double
    var tint: Color

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                Circle().stroke(WorkstationPalette.raised, lineWidth: 4)
                Circle().trim(from: 0, to: value).stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(number)").font(.system(size: 8, weight: .black, design: .monospaced))
            }
            .frame(width: 28, height: 28)
            Text(number == 1 ? "-4.5dB" : "-1.7dB")
                .font(.system(size: 7, weight: .medium, design: .monospaced))
                .foregroundStyle(WorkstationPalette.muted)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct PadCard: View {
    var title: String
    var color: Color
    var number: Int
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text(String(format: "%02d", number))
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(color)
                    Spacer()
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 9))
                        .foregroundStyle(WorkstationPalette.muted)
                }
                WaveformShape(seed: number)
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .frame(height: 42)
                    .shadow(color: color.opacity(0.55), radius: 5)
                HStack {
                    Text(title).font(.system(size: 10, weight: .bold))
                    Spacer(minLength: 0)
                    Text("S").foregroundStyle(color)
                    Text("M").foregroundStyle(WorkstationPalette.muted)
                }
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(WorkstationPalette.inset)
                        Capsule().fill(color).frame(width: proxy.size.width * 0.72)
                    }
                }
                .frame(height: 3)
            }
            .padding(11)
            .background(WorkstationPalette.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSelected ? color.opacity(0.8) : WorkstationPalette.border, lineWidth: 1))
            .shadow(color: isSelected ? color.opacity(0.15) : .clear, radius: 8)
        }
        .buttonStyle(.plain)
    }
}

private struct WaveformShape: Shape {
    var seed: Int

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let steps = 38
        for index in 0...steps {
            let x = rect.width * CGFloat(index) / CGFloat(steps)
            let envelope = 0.15 + 0.85 * abs(sin(Double(index + seed * 3) * 0.21))
            let pulse = sin(Double(index + seed) * 0.89) * envelope
            let y = rect.midY + CGFloat(pulse) * rect.height * 0.42
            if index == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }
}

private struct WorkstationPianoPage: View {
    @ObservedObject var state: WorkstationState
    @State private var filter = 1.0
    @State private var reverb = 0.24
    @State private var attack = 0.2
    @State private var release = 0.4
    @State private var pressedKey = 4

    private let patches = ["Real Grand", "Trap Horns", "Violins", "Trumpets", "Trap Keys", "Synth Lead", "Crystal DX7", "Sub 808"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            InspectorCard()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    synthPanel
                    bankPanel
                    effectsPanel
                }
                .frame(minWidth: 860, alignment: .leading)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                keyboard
                    .frame(minWidth: 760)
            }
        }
    }

    private var synthPanel: some View {
        VStack(alignment: .leading, spacing: 9) {
            PanelHeading(title: "SYNTH MODULE | PIANO", subtitle: "VOICES: 32 / POLY", tint: WorkstationPalette.cyan)
            Text("PIANO #01  Real Grand Piano").font(.system(size: 11, weight: .bold))
            Text("CH SYNCED   •   IDLE • ADSR").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(WorkstationPalette.cyan)
            EnvelopeGraph()
                .stroke(WorkstationPalette.cyan, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(height: 76)
                .background(WorkstationPalette.inset, in: RoundedRectangle(cornerRadius: 6))
            Text("READY • 44.1 kHz").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(WorkstationPalette.muted)
            HStack {
                Text("FLT 100%")
                Spacer()
                Text("SPC 24%")
            }
            .font(.system(size: 8, weight: .bold, design: .monospaced))
            HStack(spacing: 6) {
                KnobControl(title: "ATTACK", value: $attack, tint: WorkstationPalette.cyan)
                KnobControl(title: "DECAY", value: .constant(0.38), tint: WorkstationPalette.cyan)
                KnobControl(title: "SUSTAIN", value: .constant(0.72), tint: WorkstationPalette.cyan)
                KnobControl(title: "RELEASE", value: $release, tint: WorkstationPalette.cyan)
                KnobControl(title: "DRIVE", value: .constant(0.2), tint: WorkstationPalette.cyan)
            }
        }
        .panelStyle()
        .frame(width: 310)
    }

    private var bankPanel: some View {
        VStack(alignment: .leading, spacing: 9) {
            PanelHeading(title: "BANK", subtitle: "8 PATCHES", tint: WorkstationPalette.amber)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(["All", "Sound Bank", "Piano", "Brass", "Strings"], id: \.self) { bank in
                        Button(bank) { state.selectedBank = bank }
                            .font(.system(size: 8, weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 5)
                            .background(state.selectedBank == bank ? WorkstationPalette.amber.opacity(0.22) : WorkstationPalette.inset, in: Capsule())
                            .foregroundStyle(state.selectedBank == bank ? WorkstationPalette.amber : WorkstationPalette.muted)
                    }
                }
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                ForEach(Array(patches.enumerated()), id: \.offset) { index, patch in
                    Button {
                        state.activePatch = index
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Circle().fill(index == state.activePatch ? WorkstationPalette.cyan : WorkstationPalette.amber).frame(width: 6, height: 6)
                            Text(String(format: "#%02d", index + 1))
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundStyle(WorkstationPalette.muted)
                            Text(patch).font(.system(size: 9, weight: .semibold)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                        .padding(7)
                        .background(WorkstationPalette.inset, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(index == state.activePatch ? WorkstationPalette.cyan : WorkstationPalette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .panelStyle()
        .frame(width: 280)
    }

    private var effectsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelHeading(title: "FILTER & FX CONTROLS", subtitle: "CHANNEL 1", tint: WorkstationPalette.cyan)
            LabeledSlider(title: "FILTER CUTOFF", value: $filter, tint: WorkstationPalette.cyan)
            LabeledSlider(title: "REVERB MIX", value: $reverb, tint: WorkstationPalette.amber)
            HStack(spacing: 10) {
                KnobControl(title: "RESONANCE", value: .constant(0.42), tint: WorkstationPalette.cyan)
                KnobControl(title: "DELAY", value: .constant(0.24), tint: WorkstationPalette.amber)
            }
            HStack {
                Text("4-BAR MIDI • 1/16 • 120 BPM").font(.system(size: 8, weight: .bold, design: .monospaced))
                Spacer()
                Button("CLEAR") {}.font(.system(size: 8, weight: .bold, design: .monospaced))
            }
            MiniPianoRoll()
                .frame(height: 70)
        }
        .panelStyle()
        .frame(width: 250)
    }

    private var keyboard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PITCH  •  MOD").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(WorkstationPalette.muted)
            HStack(spacing: 2) {
                ForEach(0..<15, id: \.self) { index in
                    let labels = ["C", "D", "E", "F", "G", "A", "B"]
                    let key = labels[index % labels.count]
                    let octave = 4 + index / 7
                    Button {
                        pressedKey = index
                    } label: {
                        VStack {
                            Spacer()
                            if index % 7 == 0 { Text("C\(octave)").font(.system(size: 8, weight: .bold, design: .monospaced)) }
                            else if index == 14 { Text("C6").font(.system(size: 8, weight: .bold, design: .monospaced)) }
                            else { Text(key).font(.system(size: 8, design: .monospaced)) }
                        }
                        .foregroundStyle(pressedKey == index ? WorkstationPalette.background : WorkstationPalette.muted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 118)
                        .background(pressedKey == index ? WorkstationPalette.amber : Color(red: 0.77, green: 0.81, blue: 0.88), in: RoundedRectangle(cornerRadius: 0, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
            .background(WorkstationPalette.inset, in: RoundedRectangle(cornerRadius: 8))
        }
        .panelStyle()
    }
}

private struct EnvelopeGraph: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: rect.maxY * 0.9))
            path.addLine(to: CGPoint(x: rect.width * 0.16, y: rect.height * 0.15))
            path.addLine(to: CGPoint(x: rect.width * 0.38, y: rect.height * 0.42))
            path.addLine(to: CGPoint(x: rect.width * 0.7, y: rect.height * 0.42))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY * 0.9))
        }
    }
}

private struct MiniPianoRoll: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                ForEach(0..<5, id: \.self) { row in
                    Path { path in
                        let y = CGFloat(row) * proxy.size.height / 4
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                    }.stroke(WorkstationPalette.border, lineWidth: 1)
                }
                ForEach(0..<4, id: \.self) { bar in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(bar.isMultiple(of: 2) ? WorkstationPalette.cyan : WorkstationPalette.amber)
                        .frame(width: proxy.size.width * 0.16, height: 7)
                        .position(x: proxy.size.width * (0.12 + CGFloat(bar) * 0.22), y: proxy.size.height * CGFloat([0.3, 0.56, 0.45, 0.72][bar]))
                }
            }
        }
        .background(WorkstationPalette.inset, in: RoundedRectangle(cornerRadius: 6))
    }
}

private struct KnobControl: View {
    var title: String
    @Binding var value: Double
    var tint: Color

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle().stroke(WorkstationPalette.raised, lineWidth: 4)
                Circle().trim(from: 0, to: value).stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                Circle().fill(.white).frame(width: 4, height: 4).offset(y: -9).rotationEffect(.degrees(value * 270 - 135))
            }
            .frame(width: 28, height: 28)
            Text(title).font(.system(size: 6, weight: .bold, design: .monospaced)).lineLimit(1)
            Slider(value: $value).tint(tint).frame(height: 12)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct LabeledSlider: View {
    var title: String
    @Binding var value: Double
    var tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.system(size: 8, weight: .bold, design: .monospaced))
                Spacer()
                Text("\(Int(value * 100))%").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(tint)
            }
            Slider(value: $value).tint(tint)
        }
    }
}

private struct PanelHeading: View {
    var title: String
    var subtitle: String
    var tint: Color

    var body: some View {
        HStack(alignment: .top) {
            Text(title).font(.system(size: 9, weight: .black, design: .monospaced)).foregroundStyle(tint)
            Spacer(minLength: 4)
            Text(subtitle).font(.system(size: 7, weight: .bold, design: .monospaced)).foregroundStyle(WorkstationPalette.muted)
        }
    }
}

private struct ArrangementPage: View {
    @ObservedObject var state: WorkstationState

    private let barWidth: CGFloat = 40
    private let rowHeight: CGFloat = 48
    private var selectedTrack: ArrangementTrack {
        state.tracks.first(where: { $0.id == state.selectedTrackID }) ?? state.tracks[0]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("RMPAD ARRANGEMENT").font(.system(size: 12, weight: .black, design: .monospaced))
                    Text("TIMELINE VIEW  •  24 BARS").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(WorkstationPalette.muted)
                }
                Spacer()
                ForEach(0..<8, id: \.self) { index in
                    MacroKnob(number: index + 1, value: 0.42 + Double(index % 3) * 0.12, tint: state.tracks[index].color)
                        .frame(width: 37)
                }
            }
            HStack(spacing: 7) {
                toolButton("cursorarrow", active: true)
                toolButton("pencil.tip")
                toolButton("scissors")
                toolButton("speaker.wave.2")
                toolButton("plus.magnifyingglass")
                Text("1/16").font(.system(size: 8, weight: .bold, design: .monospaced)).padding(7).background(WorkstationPalette.raised, in: RoundedRectangle(cornerRadius: 5))
                Spacer()
                Menu {
                    ForEach(AutomationKind.allCases) { kind in
                        Button(kind.rawValue) { state.automationKind = kind }
                    }
                } label: {
                    Label("\(state.automationKind.rawValue) Automation", systemImage: "point.topleft.down.curve")
                        .font(.system(size: 9, weight: .bold))
                        .padding(8)
                        .background(WorkstationPalette.amber.opacity(0.2), in: RoundedRectangle(cornerRadius: 6))
                }
                .accessibilityIdentifier("automationTypeMenu")
            }
            if state.automationKind == .effect {
                Picker("FX Automation", selection: $state.automationEffect) {
                    ForEach(AutomationEffect.allCases) { effect in
                        Text(effect.rawValue).tag(effect)
                    }
                }
                .pickerStyle(.segmented)
                .tint(WorkstationPalette.cyan)
            }
            TimelineView(.animation(minimumInterval: 0.04, paused: !state.isPlaying)) { timeline in
                HStack(alignment: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        Text("TRACKS").font(.system(size: 8, weight: .bold, design: .monospaced))
                            .frame(height: 25)
                        ForEach($state.tracks) { $track in
                            TrackHeader(track: $track, isSelected: state.selectedTrackID == track.id) {
                                state.selectedTrackID = track.id
                            }
                            .frame(height: rowHeight)
                        }
                    }
                    .frame(width: 144)
                    ScrollView(.horizontal, showsIndicators: true) {
                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                ForEach(1...24, id: \.self) { bar in
                                    Text("\(bar)")
                                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                                        .foregroundStyle(bar.isMultiple(of: 4) ? WorkstationPalette.amber : WorkstationPalette.muted)
                                        .frame(width: barWidth, height: 25)
                                }
                            }
                            ForEach(state.tracks) { track in
                                ArrangementTrackLane(
                                    track: track,
                                    isSelected: state.selectedTrackID == track.id,
                                    automationKind: state.automationKind,
                                    automationPoints: track.automation,
                                    playhead: state.isPlaying ? state.beatPosition(at: timeline.date) / 16 : nil,
                                    barWidth: barWidth
                                )
                                .frame(width: barWidth * 24, height: rowHeight)
                                .contentShape(Rectangle())
                                .onTapGesture { state.selectedTrackID = track.id }
                            }
                        }
                    }
                }
                .background(WorkstationPalette.inset, in: RoundedRectangle(cornerRadius: 7))
            }
            HStack {
                Text("\(state.automationKind.rawValue.uppercased()) AUTOMATION")
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .foregroundStyle(WorkstationPalette.amber)
                Text("• \(selectedTrack.name)")
                    .font(.system(size: 9, weight: .bold))
                if state.automationKind == .effect {
                    Text("• \(state.automationEffect.rawValue)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(WorkstationPalette.cyan)
                }
                Spacer()
                Text("Tap to add • drag points to edit")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(WorkstationPalette.muted)
            }
            AutomationEditor(
                points: Binding(
                    get: { state.tracks.first(where: { $0.id == state.selectedTrackID })?.automation ?? [] },
                    set: { points in
                        guard let index = state.tracks.firstIndex(where: { $0.id == state.selectedTrackID }) else { return }
                        state.tracks[index].automation = points.sorted { $0.position < $1.position }
                    }
                ),
                tint: selectedTrack.color,
                kind: state.automationKind,
                effect: state.automationEffect
            )
            .frame(height: 148)
            Text("Automation points are editable. Playback uses a continuous clock for the loop display; audio scheduling requires an engine.")
                .font(.system(size: 8, design: .monospaced))
                .foregroundStyle(WorkstationPalette.muted)
        }
    }

    private func toolButton(_ symbol: String, active: Bool = false) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(active ? WorkstationPalette.amber : WorkstationPalette.muted)
            .frame(width: 28, height: 28)
            .background(WorkstationPalette.raised, in: RoundedRectangle(cornerRadius: 5))
    }
}

private struct TrackHeader: View {
    @Binding var track: ArrangementTrack
    var isSelected: Bool
    var select: () -> Void

    var body: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(track.color).frame(width: 3, height: 31)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(track.id) \(track.name)")
                    .font(.system(size: 8, weight: .bold))
                    .lineLimit(1)
                Slider(value: $track.volume, in: 0...1)
                    .tint(track.color)
                    .accessibilityLabel("Track volume")
                    .frame(height: 10)
            }
            Slider(value: $track.pan, in: -1...1)
                .tint(track.color)
                .accessibilityLabel("Track pan")
                .frame(width: 30, height: 12)
            Button("M") { track.muted.toggle() }
                .foregroundStyle(track.muted ? .red : WorkstationPalette.muted)
                .font(.system(size: 7, weight: .bold, design: .monospaced))
            Button("S") { track.soloed.toggle() }
                .foregroundStyle(track.soloed ? WorkstationPalette.amber : WorkstationPalette.muted)
                .font(.system(size: 7, weight: .bold, design: .monospaced))
        }
        .padding(.horizontal, 5)
        .background(isSelected ? WorkstationPalette.raised : .clear)
        .overlay(alignment: .bottom) { Rectangle().fill(WorkstationPalette.border).frame(height: 1) }
        .contentShape(Rectangle())
        .onTapGesture(perform: select)
    }
}

private struct ArrangementTrackLane: View {
    var track: ArrangementTrack
    var isSelected: Bool
    var automationKind: AutomationKind
    var automationPoints: [AutomationPoint]
    var playhead: Double?
    var barWidth: CGFloat

    var body: some View {
        Canvas { context, size in
            for bar in 0...24 {
                let x = CGFloat(bar) * barWidth
                var grid = Path()
                grid.move(to: CGPoint(x: x, y: 0))
                grid.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(grid, with: .color(bar.isMultiple(of: 4) ? WorkstationPalette.border : WorkstationPalette.border.opacity(0.45)), lineWidth: 1)
            }
            for bar in 0..<24 where bar % 4 == (track.id % 4) {
                let x = CGFloat(bar) * barWidth + 3
                let clipWidth = barWidth * (bar % 3 == 0 ? 2.4 : 1.4)
                let clip = Path(roundedRect: CGRect(x: x, y: 6, width: clipWidth, height: size.height - 12), cornerRadius: 4)
                context.fill(clip, with: .color(track.color.opacity(0.22)))
                context.stroke(clip, with: .color(track.color.opacity(0.75)), lineWidth: 1)
                for step in 0..<5 {
                    let noteX = x + CGFloat(step) * clipWidth / 6 + 4
                    var note = Path()
                    note.move(to: CGPoint(x: noteX, y: size.height * 0.36 + CGFloat(step % 2) * 7))
                    note.addLine(to: CGPoint(x: noteX + 4, y: size.height * 0.36 + CGFloat(step % 2) * 7))
                    context.stroke(note, with: .color(track.color), lineWidth: 2)
                }
            }
            if isSelected {
                let points = automationPoints.sorted { $0.position < $1.position }
                let automationTint = automationKind == .speed ? WorkstationPalette.amber : (automationKind == .volume ? WorkstationPalette.cyan : .purple)
                var automation = Path()
                if let first = points.first {
                    automation.move(to: CGPoint(x: CGFloat(first.position) * size.width, y: CGFloat(1 - first.value) * size.height))
                    for point in points.dropFirst() {
                        automation.addLine(to: CGPoint(x: CGFloat(point.position) * size.width, y: CGFloat(1 - point.value) * size.height))
                    }
                }
                context.stroke(automation, with: .color(automationTint), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            }
            if let playhead {
                let x = size.width * playhead / 6
                var line = Path()
                line.move(to: CGPoint(x: x, y: 0))
                line.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(line, with: .color(WorkstationPalette.amber), lineWidth: 2)
            }
        }
        .background(isSelected ? track.color.opacity(0.05) : WorkstationPalette.inset)
        .overlay(alignment: .bottom) { Rectangle().fill(WorkstationPalette.border).frame(height: 1) }
    }
}

private struct AutomationEditor: View {
    @Binding var points: [AutomationPoint]
    var tint: Color
    var kind: AutomationKind
    var effect: AutomationEffect
    @State private var activePointID: UUID?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Canvas { context, size in
                    for index in 0...8 {
                        let x = CGFloat(index) * size.width / 8
                        var grid = Path()
                        grid.move(to: CGPoint(x: x, y: 0))
                        grid.addLine(to: CGPoint(x: x, y: size.height))
                        context.stroke(grid, with: .color(WorkstationPalette.border), lineWidth: 1)
                    }
                    for index in 0...4 {
                        let y = CGFloat(index) * size.height / 4
                        var grid = Path()
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(grid, with: .color(WorkstationPalette.border), lineWidth: 1)
                    }
                    let ordered = points.sorted { $0.position < $1.position }
                    guard let first = ordered.first else { return }
                    var line = Path()
                    line.move(to: CGPoint(x: CGFloat(first.position) * size.width, y: CGFloat(1 - first.value) * size.height))
                    for point in ordered.dropFirst() {
                        line.addLine(to: CGPoint(x: CGFloat(point.position) * size.width, y: CGFloat(1 - point.value) * size.height))
                    }
                    context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    for point in ordered {
                        let circle = CGRect(x: CGFloat(point.position) * size.width - 5, y: CGFloat(1 - point.value) * size.height - 5, width: 10, height: 10)
                        context.fill(Path(ellipseIn: circle), with: .color(WorkstationPalette.background))
                        context.stroke(Path(ellipseIn: circle), with: .color(tint), lineWidth: 2)
                    }
                }
                .background(WorkstationPalette.inset)
                VStack {
                    HStack {
                        Text(kind == .effect ? "\(effect.rawValue.uppercased()) MIX" : kind.rawValue.uppercased())
                        Spacer()
                        Text("1        8        16        24")
                    }
                    Spacer()
                    HStack {
                        Text(kind == .speed ? "40 BPM" : "0%")
                        Spacer()
                        Text(kind == .speed ? "240 BPM" : "100%")
                    }
                }
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .foregroundStyle(WorkstationPalette.muted)
                .padding(7)
                .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(tint.opacity(0.3), lineWidth: 1))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let x = min(1, max(0, gesture.location.x / max(1, proxy.size.width)))
                        let y = min(1, max(0, 1 - gesture.location.y / max(1, proxy.size.height)))
                        if let activePointID {
                            if let index = points.firstIndex(where: { $0.id == activePointID }) {
                                points[index].position = x
                                points[index].value = y
                                points.sort { $0.position < $1.position }
                            }
                        } else if let nearest = points.min(by: { abs($0.position - x) < abs($1.position - x) }),
                                  abs(nearest.position - x) < 0.07 {
                            activePointID = nearest.id
                        } else {
                            let pointID = UUID()
                            activePointID = pointID
                            points.append(AutomationPoint(id: pointID, position: x, value: y))
                        }
                    }
                    .onEnded { _ in activePointID = nil }
            )
        }
    }
}

private struct SoundBanksPage: View {
    private let packs: [(String, String, Color)] = [
        ("Trap Essentials v2", "128 presets • Drums & bass", WorkstationPalette.amber),
        ("808 Platinum", "64 presets • Bass & 808", .red),
        ("Lo-Fi Neo", "42 presets • Keys & texture", WorkstationPalette.cyan),
        ("Studio Strings", "36 presets • Orchestral", .purple)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("SOUND BANKS & STORE").font(.system(size: 14, weight: .black, design: .monospaced))
            ForEach(packs, id: \.0) { pack in
                HStack(spacing: 12) {
                    Image(systemName: "waveform")
                        .font(.title2)
                        .foregroundStyle(pack.2)
                        .frame(width: 48, height: 48)
                        .background(pack.2.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(pack.0).font(.headline)
                        Text(pack.1).font(.caption).foregroundStyle(WorkstationPalette.muted)
                    }
                    Spacer()
                    Button("BUY") {}
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                        .padding(9)
                        .background(WorkstationPalette.amber, in: RoundedRectangle(cornerRadius: 6))
                        .foregroundStyle(WorkstationPalette.background)
                }
                .padding(12)
                .background(WorkstationPalette.surface, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .panelStyle()
    }
}

private extension View {
    func panelStyle() -> some View {
        padding(12)
            .background(WorkstationPalette.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(WorkstationPalette.border, lineWidth: 1))
    }
}
