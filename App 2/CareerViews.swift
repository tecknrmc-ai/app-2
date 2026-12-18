import AVFoundation
import Accelerate
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct ProjectDrawer: View {
    @Environment(CoachStore.self) private var store
    @State private var query = ""
    @State private var renaming: ProjectBundle?
    @State private var renameDraft = ""

    private var results: [ProjectBundle] {
        var seen = Set<String>()
        let unique = store.projects.filter { seen.insert($0.id).inserted }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.isEmpty == false else { return unique }
        return unique.filter { $0.title.localizedCaseInsensitiveContains(text) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Button {
                        store.showProjects = false
                    } label: {
                        Label("Back", systemImage: "chevron.left")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.white.opacity(0.45))
                    TextField("Search projects", text: $query)
                        .coachNoAutocap()
                        .autocorrectionDisabled()
                }
                .padding(12)
                .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.top, 12)
                HStack(spacing: 8) {
                    Button { store.askSave() } label: {
                        Label("Save", systemImage: "square.and.arrow.down")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(12)
                            .foregroundStyle(.black)
                            .background(Color.coachMint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    Button { store.blankProject() } label: {
                    Label("New project", systemImage: "plus")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .padding(12)
                        .foregroundStyle(.black)
                        .background(Color.coachAmber, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                }
                .padding(16)
                .alert("Save project", isPresented: Binding(get: { store.savePrompt }, set: { store.savePrompt = $0 })) {
                    TextField("Project name", text: Bindable(store).saveDraft)
                    Button("Save") { store.commitNamedSave() }
                    Button("Cancel", role: .cancel) { store.savePrompt = false }
                } message: {
                    Text("Saves this session in Projects so you can open it again from this page.")
                }
                List {
                    ForEach(results) { project in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(project.title).font(.headline)
                            Text("\(project.bpm) BPM · \(project.key) \(project.scale)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.white.opacity(0.5))
                            HStack(spacing: 14) {
                                Button("Load") { store.loadProject(project) }
                                Button("Rename") {
                                    renameDraft = project.title
                                    renaming = project
                                }
                                Button("Duplicate") { store.duplicate(project) }
                                if store.projects.count > 1 {
                                    Button("Delete") { store.deleteProject(project) }
                                        .foregroundStyle(Color.coachRose)
                                }
                            }
                            .font(.caption.weight(.heavy))
                            .buttonStyle(.plain)
                        }
                        .listRowBackground(project.id == store.currentProjectId ? Color.coachAmber.opacity(0.12) : Color.coachCard)
                        .swipeActions(edge: .trailing) {
                            if store.projects.count > 1 {
                                Button("Delete", role: .destructive) { store.deleteProject(project) }
                            }
                            Button("Rename") {
                                renameDraft = project.title
                                renaming = project
                            }
                            .tint(Color.coachSky)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .alert("Rename project", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Project name", text: $renameDraft)
                Button("Save") {
                    if let renaming { store.renameProject(renaming.id, to: renameDraft) }
                    renaming = nil
                }
                Button("Cancel", role: .cancel) { renaming = nil }
            } message: {
                Text("The saved session keeps its audio and tracks.")
            }
            .background(Color.coachBG)
            .navigationTitle("Projects")
            .coachInlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back") { store.showProjects = false }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            store.sanitizeProjects()
            store.refreshStats()
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack {
            Text(value).font(.system(.caption, design: .monospaced).weight(.heavy))
            Text(title).font(.caption2).foregroundStyle(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity)
    }
}

struct PlanSheet: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Studio tiers").font(.headline.weight(.heavy))
                Spacer()
                Button("Close") { store.showPlan = false }.buttonStyle(.plain)
            }
            ForEach(CoachCatalog.plans, id: \.0) { plan in
                Button {
                    store.plan = plan.0
                    store.showPlan = false
                } label: {
                    HStack {
                        Text(plan.1).font(.subheadline.weight(.heavy))
                        Spacer()
                        Text(plan.2).font(.system(.subheadline, design: .monospaced)).foregroundStyle(Color.coachMint)
                    }
                    .padding(12)
                    .background(store.plan == plan.0 ? Color.coachAmber.opacity(0.16) : Color.coachInset, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(store.plan == plan.0 ? Color.coachAmber : .clear))
                }
                .buttonStyle(.plain)
            }
            Text("Tiers stay on this device. Nothing is billed from this screen.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(20)
        .coachPresentationDetents([.medium])
        .preferredColorScheme(.dark)
    }
}

struct XcodeSheet: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Booth source").font(.headline)
                Spacer()
                Button("Close") { store.showXcode = false }.buttonStyle(.plain)
            }
            HStack {
                ForEach(CoachCatalog.snippets, id: \.id) { snippet in
                    Button(snippet.title) { store.xcodeTab = snippet.id }
                        .buttonStyle(ChipStyle(on: store.xcodeTab == snippet.id, tint: .coachAmber))
                }
            }
            ScrollView {
                Text(CoachCatalog.snippets.first { $0.id == store.xcodeTab }?.code ?? "")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .padding(10)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 12))
            Button("Copy") {
                if let code = CoachCatalog.snippets.first(where: { $0.id == store.xcodeTab })?.code {
                    PlatformPasteboard.copy(code)
                }
                store.flash("Copied")
            }
            .buttonStyle(ChipStyle(on: true, tint: .coachSky))
        }
        .padding(16)
        .preferredColorScheme(.dark)
    }
}

struct TunerSheet: View {
    @Environment(CoachStore.self) private var store
    private let keys = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    private let scales = ["Major", "Minor", "Chromatic"]

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Autotune").font(.headline.weight(.heavy))
                    Spacer()
                    Button("Done") { store.showTuner = false }
                        .buttonStyle(ChipStyle(on: true, tint: .coachAmber))
                }
                Toggle("Tune vocal track", isOn: Binding(get: { store.tuneOn }, set: { store.setVocalTune($0) }))
                    .tint(.coachRose)
                Text("Key")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 6) {
                    ForEach(keys, id: \.self) { key in
                        Button(key) { store.tuneKey = key }
                            .buttonStyle(ChipStyle(on: store.tuneKey == key, tint: .coachAmber))
                    }
                }
                Text("Scale")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                HStack {
                    ForEach(scales, id: \.self) { scale in
                        Button(scale) { store.tuneScale = scale }
                            .buttonStyle(ChipStyle(on: store.tuneScale == scale, tint: .coachSky))
                    }
                }
                labeledSlider("Strength \(Int(store.tuneStrength))%", value: $store.tuneStrength, range: 0...100)
                labeledSlider("Retune \(store.retuneMs) ms", value: Binding(get: { Double(store.retuneMs) }, set: { store.retuneMs = Int($0) }), range: 4...80)
                labeledSlider("Formant \(store.formant)", value: Binding(get: { Double(store.formant) }, set: { store.formant = Int($0) }), range: -12...12)
                Text(store.loadedPlugin.name)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(store.loadedPlugin.presets.indices, id: \.self) { index in
                        Button(store.loadedPlugin.presets[index]) { store.tunerPreset = index }
                            .buttonStyle(ChipStyle(on: store.tunerPreset == index, tint: .coachAmber))
                    }
                }
            }
            .padding(18)
        }
        .preferredColorScheme(.dark)
    }

    private func labeledSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .heavy, design: .monospaced))
            Slider(value: value, in: range)
                .tint(.coachRose)
        }
    }
}

/// Clicks inside a macOS `ScrollView` often never reach `Button`. A tap gesture does.
/// Always sits on the chrome hit layer so meters, drops, and TimelineView paint cannot bury it.
struct HardwareClick<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        #if os(macOS)
        // AppKit host — SwiftUI Button drops mouse-ups when TimelineView meters
        // rebuild the command bar; NSMenu still worked. Match Menu with real mouseDown.
        // fixedSize keeps the NSView from stretching and stealing pad/piano/timeline hits.
        // No scale/opacity animation — those caused transport jitter under meter clocks.
        MacHardwareClick(action: fire) {
            label()
                .frame(minWidth: 12, minHeight: 12)
        }
        .fixedSize()
        .coachButtonLayer(10_000)
        .transaction { $0.animation = nil }
        #else
        Button(action: fire) {
            label()
                .frame(minWidth: 12, minHeight: 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .coachButtonLayer(10_000)
        .transaction { $0.animation = nil }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        #endif
    }

    private func fire() {
        PlatformHaptics.medium()
        action()
    }
}

#if os(macOS)
/// Claims the click in AppKit so sibling TimelineView / observation rebuilds cannot cancel it.
private struct MacHardwareClick<Label: View>: NSViewRepresentable {
    var action: () -> Void
    @ViewBuilder var label: () -> Label

    func makeNSView(context: Context) -> MacClickNSView<Label> {
        MacClickNSView(rootView: label(), action: action)
    }

    func updateNSView(_ nsView: MacClickNSView<Label>, context: Context) {
        nsView.action = action
        // Skip host refresh while pressed so play/stop never thrash mid-click.
        guard nsView.isPressed == false else { return }
        nsView.applyRootView(label())
    }
}

private final class MacClickNSView<Label: View>: NSView {
    var action: () -> Void
    private let host: NSHostingView<Label>
    private(set) var isPressed = false
    private var lastFit = NSSize.zero

    init(rootView: Label, action: @escaping () -> Void) {
        self.action = action
        self.host = NSHostingView(rootView: rootView)
        super.init(frame: .zero)
        wantsLayer = true
        host.translatesAutoresizingMaskIntoConstraints = false
        // Host draws only — this view owns mouse delivery.
        addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: leadingAnchor),
            host.trailingAnchor.constraint(equalTo: trailingAnchor),
            host.topAnchor.constraint(equalTo: topAnchor),
            host.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        lastFit = host.fittingSize
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func applyRootView(_ view: Label) {
        host.rootView = view
        let fit = host.fittingSize
        // Only invalidate layout when the control actually changed size.
        if abs(fit.width - lastFit.width) > 0.5 || abs(fit.height - lastFit.height) > 0.5 {
            lastFit = fit
            invalidateIntrinsicContentSize()
            needsLayout = true
        }
    }

    override var intrinsicContentSize: NSSize {
        let size = host.fittingSize
        return NSSize(width: max(12, size.width), height: max(12, size.height))
    }

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Prefer our laid-out bounds — fittingSize can flicker while SwiftUI updates the host.
        bounds.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        window?.makeFirstResponder(self)
    }

    override func mouseDragged(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        isPressed = bounds.contains(local)
    }

    override func mouseUp(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        if isPressed, bounds.contains(local) {
            action()
        }
        isPressed = false
    }
}
#endif

/// Raises controls above arrangement chrome, meters, and drop layers.
struct CoachHitPriority: ViewModifier {
    var rank: Double = 1000
    func body(content: Content) -> some View {
        content
            .allowsHitTesting(true)
            .zIndex(rank)
            .contentShape(Rectangle())
    }
}

extension View {
    /// Uniform button priority — above decorative / data layers.
    func coachButtonLayer(_ rank: Double = 1000) -> some View {
        modifier(CoachHitPriority(rank: rank))
    }

    /// Top chrome (command bar, page tabs).
    func coachChromeLayer() -> some View {
        modifier(CoachHitPriority(rank: 5000))
    }

    func coachFaderLayer() -> some View {
        modifier(CoachHitPriority(rank: 1000))
    }
}

struct PressClick<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        HardwareClick(action: action, label: label)
    }
}

struct RMPadMenuButton: View {
    @Binding var open: Bool

    var body: some View {
        HardwareClick {
            withAnimation(.easeInOut(duration: 0.18)) { open.toggle() }
        } label: {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(open ? .black : RMC136CTheme.amberGlow)
                .frame(width: 36, height: 36)
                .background(
                    Circle().fill(open ? RMC136CTheme.amberGlow : RMC136CTheme.wellDark)
                )
                .overlay(Circle().stroke(RMC136CTheme.amberGlow.opacity(open ? 1 : 0.55), lineWidth: 1.4))
        }
        .help("Menu")
    }
}

/// The RMPad three-line menu. Same actions on the pad, piano, arrangement, and mixer.
struct RMPadMenuPanel: View {
    @Environment(CoachStore.self) private var store
    var onClose: () -> Void
    @State private var showMetro = false

    private var onPad: Bool {
        (store.padSession || store.padFull || store.padPianoMode) && store.pianoFull == false
    }

    /// Pad or full piano page — Mixer/Arrangement stay on this surface, not the studio arrangement.
    private var onPadOrPiano: Bool {
        store.padSession || store.padFull || store.padPianoMode || store.pianoFull
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                DawLogoTitle(compact: true)
                Spacer()
                HardwareClick {
                    withAnimation(.easeInOut(duration: 0.18)) { onClose() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 28, height: 28)
                        .background(RMC136CTheme.amberGlow, in: Circle())
                }
            }
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 8) {
                    menuRows
                }
            }
            .frame(maxHeight: 360)
        }
        .padding(12)
        .frame(width: 260, alignment: .topLeading)
        .background(RMC136CTheme.chassisTop, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(RMC136CTheme.brushedAluminum, lineWidth: 1.2))
        .shadow(color: .black.opacity(0.55), radius: 12, y: 6)
        .sheet(isPresented: $showMetro) { MetroSheet { showMetro = false } }
    }

    private var menuRows: some View {
        VStack(alignment: .leading, spacing: 8) {
            row(onPadOrPiano && store.showPadArrangement && store.showPadGroupMixer == false ? "Close Arrangement" : "Arrangement", "timeline.selection") {
                openArrangement()
            }
            row(onPadOrPiano && store.showPadGroupMixer ? "Close Mixer" : "Mixer", "slider.vertical.3") {
                openMixer()
            }
            row(store.padPianoMode ? "Pad Mode" : "Piano", store.padPianoMode ? "square.grid.2x2.fill" : "pianokeys") {
                if store.padPianoMode { store.closePadPianoSurface() }
                else { store.openPianoScreen() }
            }
            row(store.padFull || store.padSession ? "RMPad" : "Open RMPad", "square.grid.2x2.fill") {
                store.openPadScreen()
            }
            row("Quick Keys", "keyboard") { store.togglePadQuickKeys() }
            row(store.showSequencer ? "Close Sequencer" : "Sequencer", "square.grid.3x3.fill") {
                withAnimation(.easeInOut(duration: 0.2)) { store.showSequencer.toggle() }
            }
            row(store.clickOn ? "Click Off" : "Click On", store.clickOn ? "metronome.fill" : "metronome") {
                store.toggleClick()
            }
            row("Metronome", "metronome") {
                showMetro = true
                store.showStudioMetro = true
            }
            row(store.loopOn ? "Loop Off" : "Loop On", "repeat") { store.loopOn.toggle() }
            row("Loop 4 Bars", "repeat") { store.setLoopLength(4) }
            row("Loop 8 Bars", "repeat") { store.setLoopLength(8) }
            row("Count-In \(store.countInLabel)", "timer") { store.cycleCountIn() }
            row("Skip 4 Bars", "forward.end.fill") { store.nudgePlayhead(by: 4) }
            row("Settings", "gearshape") { store.showStudioSettings = true }
            row("Projects", "folder") {
                store.sanitizeProjects()
                store.showProjects = true
            }
            row("New Project", "plus") {
                if store.padSession { store.startPadMenu() } else { store.blankProject() }
            }
            row("Save Project", "square.and.arrow.down") { store.saveNow() }
            row("Export Project", "square.and.arrow.up") { store.exportProject() }
            row("Main Menu", "house") { store.returnToMainMenu() }
        }
    }

    private func openArrangement() {
        onClose()
        if onPadOrPiano {
            if store.showPadArrangement && store.showPadGroupMixer == false {
                store.showPadArrangement = false
            } else {
                store.showPadGroupMixer = false
                store.showPadArrangement = true
                store.ensurePadTracks()
                Task { @MainActor in store.warmStudioAudio() }
            }
        } else {
            store.subview = .timeline
            store.openArrangementStudio()
        }
    }

    private func openMixer() {
        onClose()
        if onPadOrPiano {
            // Full channel-strip mixer page — never the arrangement strip.
            if store.showPadGroupMixer {
                store.showPadGroupMixer = false
                store.showPadArrangement = false
            } else {
                store.showPadArrangement = false
                store.showPadGroupMixer = true
                store.ensurePadTracks()
                Task { @MainActor in store.warmStudioAudio() }
            }
        } else {
            store.subview = .mixer
            // Stay on the studio shell; do not reset pad/piano via openArrangementStudio.
            store.arrangementFull = true
            store.tab = .studio
            store.sessionOpen = true
        }
    }

    private func row(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        HardwareClick {
            if title != "Metronome" { onClose() }
            action()
        } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .padding(.horizontal, 10)
                .background(RMC136CTheme.wellDark, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

struct BeatPadView: View {
    @Environment(CoachStore.self) private var store
    @State private var bankSlot: BankTarget?
    @State private var bank: PadBank = .kick
    @State private var openBanks: Set<PadBank> = [.kick]
    @State private var auditionID: String?
    @State private var auditionSample: PadSample?
    @State private var auditionUser: UserPadSound?
    @State private var auditionName: String?
    @State private var pressedPad: Int?
    @State private var showChannel = false
    @State private var showPadMenu = false
    @State private var showTempo = false
    @State private var showSampleEdit = false
    @State private var showMetro = false
    @State private var padHoldSlot: Int?
    private let colors = ["E68A3E", "D94343", "8E5CE6", "3B7DDD", "38A3D1", "3CC4A8", "44BD66", "E5B84B"]
    private let mixerSlots: [(label: String, colorHex: String, knobIndex: Int)] = [
        ("1", "E68A3E", 0), ("2", "D94343", 1), ("3", "8E5CE6", 2), ("4", "8E5CE6", 3), ("4", "3B7DDD", 3),
        ("5", "38A3D1", 4), ("5", "38A3D1", 4), ("6", "3CC4A8", 5), ("7", "44BD66", 6), ("8", "E5B84B", 7)
    ]

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            let slot = min(max(store.selectedPad, 0), max(store.padChannels.count - 1, 0))
            ZStack(alignment: .topLeading) {
                HStack(alignment: .top, spacing: 8) {
                    if showChannel, store.padChannels.indices.contains(slot) {
                        channelStrip(slot)
                            .frame(width: 132)
                            .frame(maxHeight: .infinity)
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    }
                    VStack(spacing: 8) {
                        hardwareBar
                        #if os(macOS)
                        if store.padKeyControl, store.padPianoMode == false {
                            PadKeyStrip()
                        }
                        #endif
                        if store.padPianoMode == false, store.padChannels.indices.contains(slot) {
                            HStack(alignment: .center, spacing: 10) {
                                padScreen(slot)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                mixerGrid
                                    .frame(width: wide ? 300 : 156)
                                    .frame(maxHeight: .infinity)
                            }
                            .frame(height: 134)
                        }
                        Group {
                            if store.padPianoMode {
                                PadInlinePiano()
                            } else {
                                padDeck
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .layoutPriority(1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, wide ? 14 : 8)
                .padding(.vertical, 8)
                if showPadMenu {
                    padMenuDrop
                        .padding(.leading, wide ? 14 : 8)
                        .padding(.top, 58)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(PadChassisBackground().ignoresSafeArea())
        .animation(.easeInOut(duration: 0.2), value: showChannel)
        .animation(.easeInOut(duration: 0.18), value: store.padPianoMode)
        .sheet(isPresented: $showMetro) { MetroSheet { showMetro = false } }
        .confirmationDialog("Pad", isPresented: Binding(get: { padHoldSlot != nil }, set: { if $0 == false { padHoldSlot = nil } }), titleVisibility: .visible) {
            if let slot = padHoldSlot {
                Button("Sound Bank") {
                    bank = .kick
                    bankSlot = BankTarget(id: slot)
                }
                Button("Piano Keys") {
                    store.pianoFull = false
                    store.openPadPiano(slot)
                }
                Button(store.padQuantizeSlots.contains(slot) ? "Quantize Off" : "Quantize This Pad") {
                    store.setPadQuantize(slot: slot, division: store.padInputDivision, enabled: store.padQuantizeSlots.contains(slot) == false)
                }
                Button("1/8") { store.setPadQuantize(slot: slot, division: 8, enabled: true) }
                Button("1/16") { store.setPadQuantize(slot: slot, division: 16, enabled: true) }
                Button("1/32") { store.setPadQuantize(slot: slot, division: 32, enabled: true) }
            }
        }
        .sheet(item: $bankSlot) { target in
            bankSheet(target.id)
                .coachPresentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showTempo) {
            PadTempoSheet()
                .coachPresentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSampleEdit) {
            PadSampleEditor(slot: min(max(store.selectedPad, 0), max(store.padChannels.count - 1, 0)))
                .environment(store)
                .coachPresentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private var hardwareBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
            RMPadMenuButton(open: $showPadMenu)
            #if os(macOS)
            PadKeyboardButton()
            #endif
            padBarTitle("Arrangement", on: store.showPadArrangement && store.showPadGroupMixer == false) {
                openPadArrangement(mixer: false)
            }
            padBarTitle("Mixer", on: store.showPadGroupMixer) {
                openPadArrangement(mixer: true)
            }
            if store.padFull || store.padSession {
                PadTransportButton(icon: "xmark", glow: .white.opacity(0.35), active: false) {
                    store.closePadScreen()
                }
            }
            PadTransportButton(icon: "backward.end.fill", glow: RMC136CTheme.amberGlow, active: true) {
                store.skipToStart()
            }
            PadTransportButton(icon: store.playingBeatId == nil ? "play.fill" : "pause.fill", glow: RMC136CTheme.amberGlow, active: store.playingBeatId != nil) {
                store.togglePadClock()
            }
            PadTransportButton(icon: "stop.fill", glow: RMC136CTheme.amberGlow, active: true) {
                store.stopTransport(rewind: true)
            }
            PadTransportButton(icon: "record.circle", glow: Color(hex: "EF4444"), active: store.isRecording) {
                store.toggleRecord()
            }
            PadTransportButton(icon: store.clickOn ? "metronome.fill" : "metronome", glow: store.clickOn ? Color(hex: "34D399") : .white.opacity(0.55), active: store.clickOn) {
                store.toggleClick()
            }
            TransportLEDStrip(accent: RMC136CTheme.amberGlow, showTitle: true)
                .frame(minWidth: 220)
                .onLongPressGesture(minimumDuration: 0.4) { showTempo = true }
            SessionPeakBar(full: true, onClear: { store.clearClips() })
        }
        .padding(.trailing, 8)
        }
        .padding(.leading, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [Color(hex: "14181F"), Color(hex: "0D0F13")], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(RMC136CTheme.brushedAluminum, lineWidth: 1))
        )
        .coachChromeLayer()
    }

    private var padMenuDrop: some View {
        RMPadMenuPanel {
            withAnimation(.easeInOut(duration: 0.18)) { showPadMenu = false }
        }
    }

    private func openPadArrangement(mixer: Bool) {
        let showingThis = mixer
            ? store.showPadGroupMixer
            : (store.showPadArrangement && store.showPadGroupMixer == false)
        if showingThis {
            store.showPadArrangement = false
            store.showPadGroupMixer = false
        } else if mixer {
            store.showPadArrangement = false
            store.showPadGroupMixer = true
            store.ensurePadTracks()
            Task { @MainActor in store.warmStudioAudio() }
        } else {
            store.showPadGroupMixer = false
            store.showPadArrangement = true
            store.ensurePadTracks()
            Task { @MainActor in store.warmStudioAudio() }
        }
    }

    private func padBarTitle(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        HardwareClick(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(on ? Color(hex: "1A1208") : .white)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(
                    LinearGradient(
                        colors: on ? [Color(hex: "F4B351"), Color(hex: "D49339")] : [Color(hex: "2A303A"), Color(hex: "15181E")],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: Capsule()
                )
                .overlay(Capsule().stroke(on ? Color.white.opacity(0.45) : Color.white.opacity(0.16), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 1, y: 1)
        }
    }

    private func padMenuRow(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .padding(.horizontal, 10)
                .background(RMC136CTheme.wellDark, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func padScreen(_ slot: Int) -> some View {
        let lane = store.padChannels[slot]
        return VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(RMC136CTheme.crtGlass)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(RMC136CTheme.amberGlow.opacity(0.35), lineWidth: 1))
                VStack(spacing: 3) {
                    HStack(alignment: .top, spacing: 8) {
                        DawLogoTitle(compact: true)
                        Spacer(minLength: 4)
                        Text("RMCTools")
                            .font(.system(size: 13, weight: .black, design: .serif))
                            .tracking(1.1)
                            .foregroundStyle(RMC136CTheme.amberGlow)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("CH \(slot + 1)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(RMC136CTheme.amberGlow)
                        Spacer()
                        Text(lane.name)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(RMC136CTheme.amberGlow)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { showChannel.toggle() }
                        } label: {
                            Text("CH")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .foregroundStyle(showChannel ? .black : RMC136CTheme.amberGlow)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(showChannel ? RMC136CTheme.amberGlow : Color.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Menu {
                            Button(store.padAutoQuantize ? "Auto Quantize Off" : "Auto Quantize On") {
                                store.padAutoQuantize.toggle()
                            }
                            Button("1/4") { store.padInputDivision = 4; store.padAutoQuantize = true }
                            Button("1/8") { store.padInputDivision = 8; store.padAutoQuantize = true }
                            Button("1/16") { store.padInputDivision = 16; store.padAutoQuantize = true }
                            Button("1/32") { store.padInputDivision = 32; store.padAutoQuantize = true }
                        } label: {
                            Text(store.padAutoQuantize ? "Q 1/\(store.padInputDivision)" : "Q")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .foregroundStyle(store.padAutoQuantize ? .black : RMC136CTheme.amberGlow)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(store.padAutoQuantize ? RMC136CTheme.amberGlow : Color.white.opacity(0.08), in: Capsule())
                        }
                        Button {
                            store.selectedPad = slot
                            showSampleEdit = true
                        } label: {
                            Text("EDIT")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(RMC136CTheme.amberGlow, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    HStack(alignment: .center, spacing: 8) {
                        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
                            if store.countIn > 0 {
                                Text("COUNT \(store.countInReadout)")
                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(RMC136CTheme.amberGlow.opacity(0.8))
                            }
                        }
                        PadWaveformBars(samples: BeatPadView.waveforms[min(slot, BeatPadView.waveforms.count - 1)], color: RMC136CTheme.amberWave)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .shadow(color: RMC136CTheme.amberGlow.opacity(0.85), radius: 4)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(String(format: "GAIN: %.1fdB", store.padDecibels(slot)))
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(RMC136CTheme.amberGlow.opacity(0.85))
                            Text("COMP: 6:1")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(RMC136CTheme.amberGlow.opacity(0.85))
                            Text("FILT: LP")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(RMC136CTheme.amberGlow.opacity(0.85))
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                VStack(spacing: 4) {
                    ForEach(0..<10, id: \.self) { _ in
                        Rectangle().fill(Color.black.opacity(0.10)).frame(height: 1)
                        Spacer(minLength: 0)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .allowsHitTesting(false)
            }
            .overlay {
                LinearGradient(colors: [RMC136CTheme.amberGlow.opacity(0.16), Color.clear], startPoint: .top, endPoint: .center)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(RMC136CTheme.brushedAluminum)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.35), lineWidth: 1))
                .shadow(color: .black.opacity(0.65), radius: 8, y: 4)
        )
        .clipped()
    }

    private var mixerGrid: some View {
        let top = Array(mixerSlots.prefix(5))
        let bottom = Array(mixerSlots.suffix(5))
        return VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(Array(top.enumerated()), id: \.offset) { _, slot in
                    padKnob(slot)
                }
            }
            HStack(spacing: 0) {
                ForEach(Array(bottom.enumerated()), id: \.offset) { _, slot in
                    padKnob(slot)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(RMC136CTheme.wellDark)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(RMC136CTheme.brushedAluminum, lineWidth: 1.2))
        )
    }

    private func padKnob(_ slot: (label: String, colorHex: String, knobIndex: Int)) -> some View {
        let index = slot.knobIndex
        return PadKnobUnit(
            numberLabel: slot.label,
            ringColor: Color(hex: slot.colorHex),
            decibels: store.padDecibels(index)
        ) { next in
            store.selectedPad = index
            store.setPadDecibels(index, next)
        }
    }

    private var headerSection: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color(hex: "2B2118"), Color(hex: "14110E")], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 38, height: 38)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "E9C46A").opacity(0.6), lineWidth: 1))
                Image(systemName: "mic.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color(hex: "F4D58D"))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("RM Music Coach")
                    .font(.system(size: 16, weight: .bold))
                Text("Ready \(store.scores.overall)  ·  \(store.streak) day streak")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            if store.padFull || store.padSession {
                Button { store.closePadScreen() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 28, height: 28)
                        .background(Color(hex: "1D2126"), in: Circle())
                }
                .buttonStyle(.plain)
            }
            Text(store.plan.uppercased())
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(Color(hex: "F4D58D"))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color(hex: "241E14")).overlay(Capsule().stroke(Color(hex: "E9C46A").opacity(0.75), lineWidth: 1)))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            LinearGradient(colors: [Color(hex: "1E2227"), Color(hex: "121417")], startPoint: .top, endPoint: .bottom)
        )
    }

    private var transportSection: some View {
        HStack(spacing: 8) {
            PadTransportButton(icon: "backward.end.fill", glow: Color(hex: "4CC9F0"), active: false) { store.skipToStart() }
            PadTransportButton(icon: store.playingBeatId == nil ? "play.fill" : "pause.fill", glow: Color(hex: "4CC9F0"), active: store.playingBeatId != nil) {
                store.toggleArrangement()
            }
            PadTransportButton(icon: "stop.fill", glow: Color(hex: "4CC9F0"), active: false) { store.stopTransport(rewind: true) }
            PadTransportButton(icon: "metronome.fill", glow: Color(hex: "4CC9F0"), active: store.clickOn) { store.toggleClick() }
            PadTransportButton(icon: store.isRecording ? "stop.circle.fill" : "record.circle", glow: Color(hex: "E63946"), active: store.isRecording) {
                store.toggleRecord()
            }
            Spacer()
            HStack(spacing: 8) {
                Text("\(store.bpm)")
                    .font(.system(size: 17, weight: .bold, design: .monospaced))
                Text("BPM")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))
                Button { store.nudgeTempo(-1) } label: {
                    Image(systemName: "minus").font(.system(size: 12, weight: .bold)).frame(width: 26, height: 26)
                        .background(Color(hex: "1D2126")).clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                Button { store.nudgeTempo(1) } label: {
                    Image(systemName: "plus").font(.system(size: 12, weight: .bold)).frame(width: 26, height: 26)
                        .background(Color(hex: "1D2126")).clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(hex: "0E1013"), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.08), lineWidth: 1))
        }
        .padding(.horizontal, 12)
    }

    private static let waveforms: [[CGFloat]] = [
        [0.12, 0.85, 0.55, 0.92, 0.45, 0.78, 0.35, 0.62, 0.28, 0.44, 0.22, 0.30, 0.16, 0.12],
        [0.18, 0.48, 0.95, 0.72, 0.88, 0.64, 0.76, 0.52, 0.60, 0.42, 0.36, 0.25, 0.18, 0.10],
        [0.08, 0.32, 0.98, 0.60, 0.82, 0.48, 0.65, 0.36, 0.42, 0.26, 0.20, 0.14, 0.10, 0.06],
        [0.06, 0.92, 0.28, 0.64, 0.22, 0.45, 0.18, 0.30, 0.14, 0.20, 0.10, 0.12, 0.08, 0.05],
        [0.06, 0.24, 0.72, 0.94, 0.54, 0.84, 0.44, 0.66, 0.34, 0.46, 0.26, 0.22, 0.14, 0.08],
        [0.12, 0.60, 0.96, 0.78, 0.90, 0.70, 0.82, 0.60, 0.64, 0.48, 0.38, 0.28, 0.18, 0.12],
        [0.08, 0.38, 0.96, 0.56, 0.76, 0.42, 0.58, 0.32, 0.38, 0.24, 0.18, 0.12, 0.08, 0.06],
        [0.16, 0.54, 0.86, 0.62, 0.90, 0.58, 0.82, 0.50, 0.72, 0.42, 0.58, 0.32, 0.22, 0.12]
    ]

    private func channelStrip(_ slot: Int) -> some View {
        let lane = store.padChannels[slot]
        let tint = Color(hex: colors[slot])
        let trackID = "trk-pad-\(slot)"
        let ssl = store.tracks.first { $0.id == trackID }?.ssl ?? SSLChannel()
        // 12 Hz is enough for pad meters and keeps macOS from thrashing the main thread.
        return TimelineView(.animation(minimumInterval: 1.0 / 12.0)) { context in
            let level = store.padHitLevel(slot: slot, at: context.date)
            let decibels = level <= 0.001 ? -60.0 : min(0, 20 * log10(level))
            let meter = MeterState(left: decibels, right: decibels, rms: decibels, holdL: decibels, holdR: decibels, clipL: decibels >= -1, clipR: decibels >= -1)
            CompactSideStrip(
                title: "CH \(slot + 1)",
                name: lane.name,
                tint: tint,
                db: store.padDecibels(slot),
                meter: meter,
                muted: lane.mute,
                pan: lane.pan * 64,
                eqPoints: [ssl.lf, ssl.lmf, ssl.hmf, ssl.hf, (ssl.lf + ssl.hf) * 0.5],
                threshold: ssl.threshold,
                onEQ: { points in
                    store.updateSSL(trackID) { next in
                        if points.count > 0 { next.lf = points[0] }
                        if points.count > 1 { next.lmf = points[1] }
                        if points.count > 2 { next.hmf = points[2] }
                        if points.count > 3 { next.hf = points[3] }
                        next.eqIn = true
                    }
                },
                onThreshold: { value in
                    store.updateSSL(trackID) { next in
                        next.threshold = value
                        next.dynIn = true
                    }
                },
                onClose: { showChannel = false },
                onMute: { store.togglePadMute(slot) },
                onDb: { store.setPadDecibels(slot, $0) },
                onPan: { store.setPadPan(slot, $0 / 64) }
            )
        }
    }

    private var knobRow: some View {
        HStack(spacing: 6) {
            ForEach(0..<8, id: \.self) { slot in
                PadArcKnob(index: slot + 1, decibels: Binding(get: { store.padDecibels(slot) }, set: { store.setPadDecibels(slot, $0); store.selectedPad = slot }), color: Color(hex: colors[slot]))
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: "0D0F12")).overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.07), lineWidth: 1)))
    }

    private var padTabBar: some View {
        HStack {
            ForEach(CoachTab.allCases) { tab in
                let selected = tab == .brands ? (store.tab == .brands || store.padFull) : store.tab == tab
                Button { store.open(tab) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 16, weight: .semibold))
                        Text(tab.label)
                            .font(.system(size: 10, weight: selected ? .bold : .medium))
                    }
                    .foregroundStyle(selected ? Color(hex: "F4D58D") : .white.opacity(0.45))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(Color(hex: "0B0D10"))
    }

    private var padDeck: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            let columns = landscape ? 4 : 2
            let rows = landscape ? 2 : 4
            let gap: CGFloat = 12
            let width = max(36, (max(geo.size.width, 1) - gap * CGFloat(columns - 1)) / CGFloat(columns))
            let height = max(36, (max(geo.size.height, 1) - gap * CGFloat(rows - 1)) / CGFloat(rows))
            VStack(spacing: gap) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<columns, id: \.self) { column in
                            let slot = row * columns + column
                            if store.padChannels.indices.contains(slot) {
                            StudioPad(
                                title: store.padChannels[slot].name,
                                number: slot + 1,
                                tint: Color(hex: colors[slot]),
                                selected: store.selectedPad == slot,
                                muted: store.padChannels[slot].mute,
                                pressed: pressedPad == slot
                            ) { velocity in
                                pressedPad = slot
                                store.playPad(slot: slot, velocity: velocity)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                    if pressedPad == slot { pressedPad = nil }
                                }
                            } onHold: {
                                padHoldSlot = slot
                            }
                            .frame(width: width, height: height)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    #if os(macOS)
    private func flashPadKey(_ slot: Int) {
        pressedPad = slot
        store.playPad(slot: slot, velocity: 0.9)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            if pressedPad == slot { pressedPad = nil }
        }
    }
    #endif

    private func bankSheet(_ slot: Int) -> some View {
        let lane = store.padChannels[slot]
        return NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                DawLogoTitle(compact: false)
                Text("Pad \(slot + 1)  ·  \(lane.name)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
                Text("Tap a sound to hear it. Use loads that sound onto the pad and closes the bank.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(PadBank.allCases) { item in
                            bankSection(item, slot: slot)
                        }
                    }
                }
            }
            .padding(16)
            .background(Color.coachBG)
            .coachInlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { bankSlot = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use") { useAudition(slot) }
                        .disabled(auditionSample == nil && auditionUser == nil && auditionName == nil)
                }
            }
        }
        .onAppear {
            openBanks.insert(bank)
            auditionID = lane.fileName ?? "name:\(lane.name)"
        }
        .foregroundStyle(.white)
        // Pad "Add" sets store.importingPadSound; ContentView owns the root fileImporter.
    }

    private func bankSection(_ item: PadBank, slot: Int) -> some View {
        let open = openBanks.contains(item)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                if open { openBanks.remove(item) } else { openBanks.insert(item) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: open ? "chevron.down" : "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 16)
                    Text(item.rawValue)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                    Spacer()
                    Text("\(sectionCount(item))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(Color.white.opacity(open ? 0.1 : 0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            if open {
                if item == .user {
                    Button { store.importingPadSound = true } label: {
                        Label("Add", systemImage: "plus")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(12)
                            .foregroundStyle(.black)
                            .background(Color.coachAmber, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                if sectionCount(item) == 0 {
                    Text(item == .user ? "Add sounds from your library." : "No sounds in this section yet.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.horizontal, 4)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                        if item == .user {
                            ForEach(store.userPadSounds.filter { $0.kind != "loop" }) { sound in
                                userSoundCell(sound, slot: slot)
                            }
                        }
                        ForEach(item.samples) { sample in
                            soundCell(sample.name, selected: auditionID == sample.storedName) {
                                hearSample(slot, sample)
                            }
                        }
                        ForEach(item.sounds, id: \.self) { sound in
                            soundCell(sound, selected: auditionID == "name:\(sound)") {
                                hearNamed(slot, sound)
                            }
                        }
                    }
                }
            }
        }
    }

    private func sectionCount(_ item: PadBank) -> Int {
        if item == .user { return store.userPadSounds.filter { $0.kind != "loop" }.count }
        return item.samples.count + item.sounds.count
    }

    private func hearSample(_ slot: Int, _ sample: PadSample) {
        auditionID = sample.storedName
        auditionSample = sample
        auditionUser = nil
        auditionName = nil
        store.previewPad(slot: slot, fileName: sample.storedName)
    }

    private func hearNamed(_ slot: Int, _ name: String) {
        auditionID = "name:\(name)"
        auditionSample = nil
        auditionUser = nil
        auditionName = name
        store.previewPad(slot: slot, fileName: nil)
    }

    private func hearUser(_ slot: Int, _ sound: UserPadSound) {
        auditionID = sound.fileName
        auditionSample = nil
        auditionUser = sound
        auditionName = nil
        store.previewPad(slot: slot, fileName: sound.fileName)
    }

    private func useAudition(_ slot: Int) {
        if let sample = auditionSample {
            store.assignSample(slot, sample)
        } else if let sound = auditionUser {
            store.assignUserPad(slot, sound)
        } else if let name = auditionName {
            store.assignPad(slot, name: name)
        } else {
            return
        }
        bankSlot = nil
    }

    private func userSoundCell(_ sound: UserPadSound, slot: Int) -> some View {
        let selected = auditionID == sound.fileName
        return HStack(spacing: 0) {
            Button {
                hearUser(slot, sound)
            } label: {
                Text(sound.name)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .foregroundStyle(selected ? Color.black : .white)
            }
            .buttonStyle(.plain)
            Button {
                store.deleteUserPadSound(sound)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(selected ? Color.black : Color.coachRose)
                    .padding(12)
            }
            .buttonStyle(.plain)
        }
        .background(selected ? Color.coachAmber : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func soundCell(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .foregroundStyle(selected ? Color.black : .white)
                .background(selected ? Color.coachAmber : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

}

enum PianoQuickKeys {
    static let labels: [Int: String] = [
        0: "A", 1: "W", 2: "S", 3: "E", 4: "D",
        5: "F", 6: "T", 7: "G", 8: "Y", 9: "H", 10: "U", 11: "J", 12: "K"
    ]
}

#if os(macOS)
struct ComputerKeyboardButton: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        HardwareClick { store.toggleComputerKeyboard() } label: {
            Label("Keyboard", systemImage: "keyboard")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(store.padQuickKeys ? .black : .white)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(store.padQuickKeys ? RMC136CTheme.amberGlow : RMC136CTheme.wellDark, in: Capsule())
        }
    }
}

struct PadKeyboardButton: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        HardwareClick { store.togglePadKeyControl() } label: {
            Label("Pad Keys", systemImage: "keyboard")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(store.padKeyControl ? .black : .white)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(store.padKeyControl ? RMC136CTheme.amberGlow : RMC136CTheme.wellDark, in: Capsule())
        }
    }
}

struct PadKeyStrip: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...8, id: \.self) { key in
                let slot = key - 1
                let held = store.heldPadKeys.contains(key)
                let name = store.padChannels.indices.contains(slot) ? store.padChannels[slot].name : "Pad \(key)"
                VStack(spacing: 2) {
                    Text("\(key)")
                        .font(.system(size: 14, weight: .heavy, design: .monospaced))
                    Text(name)
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundStyle(held ? .black : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(held ? RMC136CTheme.amberGlow : RMC136CTheme.wellDark, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))
            }
        }
        .padding(8)
        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Logic-style computer keys. White keys sit on the bottom row, black keys on the top.
struct ComputerKeyStrip: View {
    @Environment(CoachStore.self) private var store
    private let white: [(String, String)] = [("A", "C"), ("S", "D"), ("D", "E"), ("F", "F"), ("G", "G"), ("H", "A"), ("J", "B"), ("K", "C")]
    private let black: [(String, String)] = [("W", "C#"), ("E", "D#"), ("T", "F#"), ("Y", "G#"), ("U", "A#")]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                ForEach(black, id: \.0) { key in
                    keyCap(key.0, note: key.1, black: true)
                }
            }
            .padding(.leading, 22)
            HStack(spacing: 4) {
                ForEach(white, id: \.0) { key in
                    keyCap(key.0, note: key.1, black: false)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func keyCap(_ letter: String, note: String, black: Bool) -> some View {
        let held = store.heldComputerKeys.contains(Character(letter.lowercased()))
        return VStack(spacing: 1) {
            Text(letter)
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
            Text(note)
                .font(.system(size: 8, weight: .bold, design: .rounded))
        }
        .foregroundStyle(held ? .black : (black ? .white : .black))
        .frame(width: black ? 36 : 44, height: black ? 32 : 40)
        .background(held ? Color(hex: "F4B351") : (black ? Color(hex: "1C1F26") : Color(hex: "F4F1EA")), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(Color.white.opacity(0.2), lineWidth: 1))
    }
}
#endif

/// In-place RMPad piano: replaces the pad grid without leaving BeatPadView.
private struct PadInlinePiano: View {
    @Environment(CoachStore.self) private var store
    @FocusState private var keysFocused: Bool
    @State private var heldQuick = Set<Character>()
    @State private var bankCategory = "All"
    private var patch: PianoBank { pianoBanks(store).first { $0.name == store.pianoPatch } ?? PianoBank.catalog[0] }
    private var accent: Color { Color(hex: patch.accent) }
    private var shownBanks: [PianoBank] {
        let banks = pianoBanks(store)
        return bankCategory == "All" ? banks : banks.filter { $0.category == bankCategory }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HardwareClick { store.closePadPianoSurface() } label: {
                    Label("Close", systemImage: "xmark")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(RMC136CTheme.amberGlow, in: Capsule())
                }
                #if os(macOS)
                ComputerKeyboardButton()
                #endif
                HStack(spacing: 6) {
                    Button { store.nudgeOctave(-1) } label: {
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                    }
                    .buttonStyle(.plain)
                    Text("C\(store.pianoOctave)")
                        .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        .frame(minWidth: 28)
                    Button { store.nudgeOctave(1) } label: {
                        Image(systemName: "chevron.up").font(.system(size: 11, weight: .bold))
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(RMC136CTheme.wellDark, in: Capsule())
                PianoTransposeButtons()
                Spacer(minLength: 0)
                Text(store.pianoPatch)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
                    .lineLimit(1)
            }
            if store.padQuickKeys {
                Text("A…K notes · Z transpose − · X transpose + · Esc closes Quick Keys")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(RMC136CTheme.amberGlow.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            PianoModTuneBars(accent: accent)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(PianoBank.categories, id: \.self) { cat in
                        Button { bankCategory = cat } label: {
                            Text(cat)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(bankCategory == cat ? .black : .white.opacity(0.75))
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(bankCategory == cat ? accent : RMC136CTheme.wellDark, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(shownBanks) { item in
                        let on = store.pianoPatch == item.name
                        Button {
                            store.pianoPatch = item.name
                            store.pianoFilter = item.filter
                            store.pianoReverb = item.reverb
                            store.playPiano(midi: (store.pianoOctave + 1) * 12 + 12, velocity: 0.45)
                        } label: {
                            Text(item.shortName)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(on ? accent : .white.opacity(0.85))
                                .padding(.horizontal, 10)
                                .frame(height: 28)
                                .background(on ? accent.opacity(0.16) : RMC136CTheme.wellDark, in: Capsule())
                                .overlay(Capsule().stroke(on ? accent : Color.white.opacity(0.12), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack(spacing: 8) {
                VStack(spacing: 6) {
                    WideWheel(value: Binding(get: { store.pianoTune }, set: { store.pianoTune = $0 }), spring: true)
                    Text("TUNE").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.45))
                    WideWheel(value: Binding(get: { store.pianoMod }, set: { store.pianoMod = $0 }), spring: false)
                    Text("MOD").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.45))
                }
                .padding(6)
                .frame(width: 52)
                .frame(maxHeight: .infinity)
                .clipped()
                .background(RMC136CTheme.wellDark, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .frame(maxWidth: .infinity)
            #if os(macOS)
            if store.padQuickKeys {
                ComputerKeyStrip()
            }
            #endif
            PianoKeyboard(
                    octave: store.pianoOctave,
                    span: 17,
                    showLabels: store.pianoLabels,
                    quickLabels: store.padQuickKeys ? PianoQuickKeys.labels : [:]
                ) { midi, velocity in
                    store.playPiano(midi: midi, velocity: velocity, hold: true)
                } onRelease: { midi in
                    store.releasePiano(midi: midi)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 168)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(accent.opacity(0.45), lineWidth: 1))
        }
        .padding(8)
        .background(RMC136CTheme.chassisTop.opacity(0.92), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(RMC136CTheme.brushedAluminum, lineWidth: 1))
        .focusable(store.padQuickKeys)
        .focused($keysFocused)
        .onChange(of: store.padQuickKeys) { _, on in
            keysFocused = on
            if on == false {
                for ch in heldQuick {
                    if let midi = store.pianoMidi(forQuickKey: ch) { store.releasePiano(midi: midi) }
                }
                heldQuick.removeAll()
            }
        }
        .onAppear {
            if store.padQuickKeys { keysFocused = true }
        }
        .onKeyPress(phases: .down) { press in
            guard store.padQuickKeys else { return .ignored }
            if press.key == .escape {
                store.padQuickKeys = false
                return .handled
            }
            guard let ch = press.characters.lowercased().first else { return .ignored }
            if ch == "z" {
                store.nudgeTranspose(-1)
                return .handled
            }
            if ch == "x" {
                store.nudgeTranspose(1)
                return .handled
            }
            guard let midi = store.pianoMidi(forQuickKey: ch) else { return .ignored }
            if heldQuick.insert(ch).inserted {
                store.playPiano(midi: midi, velocity: 0.85)
            }
            return .handled
        }
        .onKeyPress(phases: .up) { press in
            guard store.padQuickKeys, let ch = press.characters.lowercased().first else { return .ignored }
            guard heldQuick.remove(ch) != nil, let midi = store.pianoMidi(forQuickKey: ch) else { return .ignored }
            store.releasePiano(midi: midi)
            return .handled
        }
    }

}

private struct PianoTransposeButtons: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        HStack(spacing: 4) {
            Button { store.nudgeTranspose(-1) } label: {
                Text("Z −")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 30)
                    .background(RMC136CTheme.wellDark, in: Capsule())
            }
            .buttonStyle(.plain)
            Text(store.pianoTranspose == 0 ? "0" : String(format: "%+d", store.pianoTranspose))
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(RMC136CTheme.amberGlow)
                .frame(minWidth: 28)
            Button { store.nudgeTranspose(1) } label: {
                Text("X +")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 30)
                    .background(RMC136CTheme.wellDark, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

private struct PianoModTuneBars: View {
    @Environment(CoachStore.self) private var store
    var accent: Color

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Text("TUNE")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(width: 40, alignment: .leading)
                Slider(value: Binding(get: { store.pianoTune }, set: { store.pianoTune = $0 }), in: 0...1)
                    .tint(accent)
                Button("CTR") { store.pianoTune = 0.5 }
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
            }
            HStack(spacing: 8) {
                Text("MOD")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(width: 40, alignment: .leading)
                Slider(value: Binding(get: { store.pianoMod }, set: { store.pianoMod = $0 }), in: 0...1)
                    .tint(accent)
                Text("\(Int(store.pianoMod * 100))")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .frame(width: 28, alignment: .trailing)
            }
        }
        .padding(.horizontal, 4)
    }
}

private struct PadProjectMenu: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            DawLogoTitle(compact: false)
                .padding(.bottom, 6)
            option("New Project", "plus") {
                dismiss()
                if store.padSession { store.startPadMenu() } else { store.startNewFile() }
            }
            option("Save Project", "square.and.arrow.down") {
                store.saveNow()
                dismiss()
            }
            option("Export Project", "square.and.arrow.up") {
                dismiss()
                DispatchQueue.main.async { store.exportProject() }
            }
            option("Main Menu", "house") {
                dismiss()
                store.returnToMainMenu()
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RMC136CTheme.chassisBottom.ignoresSafeArea())
    }

    private func option(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 14)
                .padding(.horizontal, 16)
                .background(RMC136CTheme.wellDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(RMC136CTheme.amberGlow.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct PadTempoSheet: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var taps: [Date] = []

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text("\(store.bpm)")
                    .font(.system(size: 64, weight: .heavy, design: .monospaced))
                    .foregroundStyle(RMC136CTheme.amberGlow)
                Text("BPM")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
                TextField("BPM", text: $draft)
                    .coachNumberPad()
                    .multilineTextAlignment(.center)
                    .font(.system(size: 28, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(12)
                    .background(RMC136CTheme.wellDark, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Button("Set BPM") {
                    let digits = draft.filter(\.isNumber)
                    if let value = Int(digits) { store.setBPM(value) }
                    draft = "\(store.bpm)"
                }
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .buttonStyle(.plain)
                Button("Tap Tempo") { tap() }
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(RMC136CTheme.amberGlow, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .buttonStyle(.plain)
                Text("Hold the BPM readout on the pad to open this. Tap a steady pulse, or type a number from 40 to 300.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                Spacer(minLength: 0)
            }
            .padding(22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(RMC136CTheme.chassisBottom.ignoresSafeArea())
            .navigationTitle("BPM")
            .coachInlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { draft = "\(store.bpm)" }
        }
        .preferredColorScheme(.dark)
    }

    private func tap() {
        let now = Date()
        taps.append(now)
        taps = taps.filter { now.timeIntervalSince($0) < 2.5 }
        guard taps.count >= 2 else { return }
        let intervals = zip(taps, taps.dropFirst()).map { $1.timeIntervalSince($0) }
        let average = intervals.reduce(0, +) / Double(intervals.count)
        guard average > 0.05 else { return }
        store.setBPM(Int((60 / average).rounded()))
        draft = "\(store.bpm)"
    }
}

private enum PianoLook {
    static let chassis = Color(hex: "05070C")
    static let panel = Color(hex: "0C1019")
    static let elevated = Color(hex: "121826")
    static let oled = Color(hex: "03060B")
    static let control = Color(hex: "161D2C")
    static let line = Color.white.opacity(0.09)
    static let text = Color(hex: "F1F5F9")
    static let muted = Color(hex: "7E8CA4")
    static let rec = Color(hex: "FF3B5C")
}

private struct PianoBank: Identifiable {
    var id: Int
    var code: String
    var name: String
    var shortName: String
    var category: String
    var accent: String
    var filter: Double
    var reverb: Double
    var attack: Double
    var license: String = ""
    var credit: String = ""
    var bankFile: String? = nil
    static let catalog: [PianoBank] = [
        .init(id: 1, code: "01", name: "Real Grand Piano", shortName: "Real Grand", category: "Piano", accent: "38F2FF", filter: 1, reverb: 0.24, attack: 0.90, license: "CC-BY 3.0", credit: "Uses the YDP Grand Piano soundfont (FreePats / Zenph Disklavier samples). CC-BY 3.0.", bankFile: "YDPGrandPiano.sf2"),
        .init(id: 2, code: "02", name: "Trap Horns", shortName: "Trap Horns", category: "Brass", accent: "FF7A2F", filter: 0.88, reverb: 0.32, attack: 0.78),
        .init(id: 3, code: "03", name: "Orchestral Violins", shortName: "Violins", category: "Strings", accent: "C084FC", filter: 0.82, reverb: 0.48, attack: 0.42),
        .init(id: 4, code: "04", name: "Studio Trumpets", shortName: "Trumpets", category: "Brass", accent: "FACC15", filter: 0.92, reverb: 0.28, attack: 0.85),
        .init(id: 5, code: "05", name: "Dark Trap Keys", shortName: "Trap Keys", category: "Keys", accent: "818CF8", filter: 0.55, reverb: 0.52, attack: 0.70),
        .init(id: 6, code: "06", name: "Trap Synth Lead", shortName: "Synth Lead", category: "Synth", accent: "F43F5E", filter: 0.90, reverb: 0.30, attack: 0.95),
        .init(id: 7, code: "07", name: "Crystal DX7", shortName: "Crystal DX7", category: "Keys", accent: "2DD4BF", filter: 0.96, reverb: 0.42, attack: 0.92),
        .init(id: 8, code: "08", name: "Moog Sub 808", shortName: "Sub 808", category: "Bass", accent: "FB7185", filter: 0.45, reverb: 0.08, attack: 0.98),
        .init(id: 9, code: "09", name: "Upright Piano KW", shortName: "Upright KW", category: "Sound Bank", accent: "E8D5A3", filter: 1, reverb: 0.22, attack: 0.9, license: "CC0", credit: "Upright Piano KW by FreePats. CC0 1.0.", bankFile: "UprightPianoKW.sf2"),
        .init(id: 10, code: "10", name: "YDP Grand Piano", shortName: "YDP Grand", category: "Sound Bank", accent: "F5E6C8", filter: 1, reverb: 0.3, attack: 0.9, license: "CC-BY 3.0", credit: "YDP Grand Piano soundfont by FreePats (roberto@zenvoid.org), built from Zenph Studios Yamaha Disklavier Pro samples for the OLPC sound library (Dr. Mikhail Krishtal and team). CC-BY 3.0. https://creativecommons.org/licenses/by/3.0/", bankFile: "YDPGrandPiano.sf2"),
        .init(id: 11, code: "11", name: "Tine Electric Piano", shortName: "Tine EP", category: "Electric Piano", accent: "F6C177", filter: 0.78, reverb: 0.34, attack: 0.86, license: "Built-in", credit: "Built-in tine electric piano. No download. Expression and reverb follow the piano mod and reverb bars. Drop in an open-license Rhodes or Wurlitzer .sf2 to play it through the sampler instead."),
        .init(id: 12, code: "12", name: "Reed Electric Piano", shortName: "Reed EP", category: "Electric Piano", accent: "E7B089", filter: 0.7, reverb: 0.22, attack: 0.9, license: "Built-in", credit: "Built-in reed electric piano. No download. An imported .sf2 with this name plays through AVAudioUnitSampler.")
    ]
    static let categories = ["All", "Electric Piano", "Sound Bank", "Piano", "Brass", "Strings", "Keys", "Synth", "Bass"]
}

@MainActor
private func pianoBanks(_ store: CoachStore) -> [PianoBank] {
    let imported = AUHostManager.shared.importedSoundFonts().enumerated().map { index, font in
        PianoBank(
            id: 200 + index,
            code: "SF",
            name: font.name,
            shortName: font.name,
            category: "Electric Piano",
            accent: "F6C177",
            filter: 0.8,
            reverb: 0.3,
            attack: 0.9,
            license: "SF2",
            credit: "SoundFont you loaded. It plays through the built-in sampler.",
            bankFile: font.fileName
        )
    }
    let installed = AUHostManager.shared.featuredElectricPianos.enumerated().map { index, plugin in
        PianoBank(
            id: 300 + index,
            code: "AU",
            name: plugin.name,
            shortName: plugin.name,
            category: "Electric Piano",
            accent: "7DD3FC",
            filter: 0.9,
            reverb: 0.28,
            attack: 0.9,
            license: "AU",
            credit: "Installed Audio Unit. It is not bundled in this app."
        )
    }
    return PianoBank.catalog + imported + installed
}

private struct SoundLicenseCredits: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    private var credits: [PianoBank] { PianoBank.catalog.filter { $0.credit.isEmpty == false } }

    var body: some View {
        NavigationStack {
            List {
                Section("Piano sound bank") {
                    ForEach(credits) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name).font(.headline)
                            Text(item.license).font(.caption.bold())
                            Text(item.credit).font(.footnote)
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section("RMPad sound bank") {
                    Text("Synthesizer percussion one-shots by FreePats (roberto@zenvoid.org), made with Yoshimi and Geonkick. CC0 1.0.")
                        .font(.footnote)
                }
                Section("Not included in this app") {
                    Text("Spitfire LABS, Keyzone Classic, Dexed, TDR Kotelnikov, RoughRider 3, MJUCjr, OTT, and Dirty LA stay on your Mac or phone as Audio Units. They are not bundled. Load the Audio Unit, or a VST if that is what you downloaded. Apple’s Dynamics Processor and Peak Limiter are already on every channel strip.")
                        .font(.footnote)
                    Text("Tine EP and Reed EP play with no download. An open-license .sf2 or .sf3 electric piano can be loaded into the built-in sampler.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Sound & License Credits")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Load SF2 or Plugin") {
                        dismiss()
                        store.importingPlugin = true
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct SidewaysPiano: View {
    var body: some View {
        GeometryReader { geo in
            if geo.size.height > geo.size.width {
                PortraitPianoPage()
            } else {
                PianoPage()
            }
        }
        .background(PianoLook.chassis.ignoresSafeArea())
        .onAppear { AUHostManager.shared.scan() }
    }
}

struct PortraitPianoPage: View {
    @Environment(CoachStore.self) private var store
    @State private var syncPulse = false
    @State private var showCredits = false
    @State private var showMetro = false
    @State private var showChannel = false
    @State private var showBanks = true
    @State private var showPageMenu = false
    private var patch: PianoBank { pianoBanks(store).first { $0.name == store.pianoPatch } ?? PianoBank.catalog[0] }
    private var accent: Color { Color(hex: patch.accent) }
    private var midiCount: Int {
        store.tracks.filter { $0.id == "trk-piano" || $0.id.hasPrefix("trk-inst-") }.reduce(0) { $0 + $1.clips.reduce(0) { $0 + $1.notes.count } }
    }
    private var beatLED: Int {
        let musical = max(0, store.playhead - 1)
        return Int(musical * 4) % 4
    }
    private var playing: Bool { store.playingBeatId != nil || store.isRecording || store.countingIn }

    var body: some View {
        ZStack(alignment: .topLeading) {
        GeometryReader { geo in
            let keyHeight = min(200, max(150, geo.size.height * 0.26))
            HStack(alignment: .top, spacing: 8) {
                if showChannel {
                    pianoStrip
                        .frame(width: 132)
                        .frame(maxHeight: .infinity)
                }
                VStack(spacing: 8) {
                    topBar
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 9) {
                            transportCard
                            oled.frame(height: 88)
                            soundbank
                            macros
                        }
                    }
                    .layoutPriority(1)
                    #if os(macOS)
                    if store.padQuickKeys {
                        ComputerKeyStrip()
                    }
                    #endif
                    keyboard
                        .frame(maxWidth: .infinity)
                        .frame(height: keyHeight)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PianoLook.chassis)
        .onAppear {
            store.ensurePianoTrack()
            store.warmStudioAudio()
        }
        .sheet(isPresented: $showCredits) { SoundLicenseCredits() }
        .sheet(isPresented: $showMetro) { MetroSheet { showMetro = false } }
        if showPageMenu {
            RMPadMenuPanel { showPageMenu = false }
                .padding(.top, 48)
                .padding(.leading, 8)
        }
        }
    }

    private var pianoBackButton: some View {
        HardwareClick { store.closePianoScreen() } label: {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                Text(store.padSession || store.pianoFromPad ? "RMPad" : "Back")
            }
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .foregroundStyle(.black)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.coachAmber, in: Capsule())
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            RMPadMenuButton(open: $showPageMenu)
            pianoBackButton
            #if os(macOS)
            ComputerKeyboardButton()
            #endif
            HardwareClick { showMetro = true } label: {
                Image(systemName: store.clickOn ? "metronome.fill" : "metronome")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(store.clickOn ? .black : PianoLook.text)
                    .frame(width: 32, height: 30)
                    .background(store.clickOn ? Color.coachAmber : PianoLook.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            SessionPeakBar(full: true, onClear: { store.clearClips() })
            PageTransport()
            ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
            HardwareClick {
                withAnimation(.easeInOut(duration: 0.2)) {
                    let showing = store.showPadArrangement && store.showPadGroupMixer == false
                    if showing {
                        store.showPadArrangement = false
                    } else {
                        store.showPadGroupMixer = false
                        store.showPadArrangement = true
                        store.ensurePadTracks()
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: store.showPadArrangement && store.showPadGroupMixer == false ? "chevron.down" : "chevron.right")
                    Text("Arrangement")
                }
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(store.showPadArrangement && store.showPadGroupMixer == false ? .black : PianoLook.text)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(store.showPadArrangement && store.showPadGroupMixer == false ? Color.coachAmber : PianoLook.elevated, in: Capsule())
                .overlay(Capsule().stroke(PianoLook.line, lineWidth: 1))
            }
            HardwareClick {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if store.showPadGroupMixer {
                        store.showPadGroupMixer = false
                        store.showPadArrangement = false
                    } else {
                        store.showPadArrangement = false
                        store.showPadGroupMixer = true
                        store.ensurePadTracks()
                    }
                }
            } label: {
                Text("Mixer")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(store.showPadGroupMixer ? .black : PianoLook.text)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(store.showPadGroupMixer ? Color.coachAmber : PianoLook.elevated, in: Capsule())
                    .overlay(Capsule().stroke(PianoLook.line, lineWidth: 1))
            }
            HStack(spacing: 5) {
                Circle().fill(accent).frame(width: 6, height: 6).shadow(color: accent, radius: 4)
                Text("AUDIO • PIANO")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(PianoLook.panel, in: Capsule())
            .overlay(Capsule().stroke(PianoLook.line, lineWidth: 1))
            .allowsHitTesting(false)
            Text("\(midiCount) MIDI")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(accent.opacity(0.14), in: Capsule())
                .allowsHitTesting(false)
            TransportLEDStrip(accent: accent, showTitle: true)
                .frame(minWidth: 180)
            HardwareClick { store.closePianoToArrangement() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PianoLook.text)
                    .frame(width: 28, height: 28)
                    .background(PianoLook.elevated, in: Circle())
                    .overlay(Circle().stroke(PianoLook.line, lineWidth: 1))
            }
            }
            }
        }
        .coachChromeLayer()
    }

    private var transportCard: some View {
        VStack(spacing: 9) {
            HStack {
                HStack(spacing: 5) {
                    Circle()
                        .fill(store.isRecording || store.countingIn ? PianoLook.rec : (playing ? accent : PianoLook.muted))
                        .frame(width: 6, height: 6)
                    Text(store.isRecording || store.countingIn ? "REC" : (playing ? "PLAY" : "IDLE"))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(store.isRecording || store.countingIn ? PianoLook.rec : PianoLook.muted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PianoLook.control, in: Capsule())
                .overlay(Capsule().stroke(PianoLook.line, lineWidth: 1))
            }
            HStack(spacing: 7) {
                box("backward.end.fill", on: false) { store.stopTransport(rewind: true) }
                box(store.playingBeatId == nil ? "play.fill" : "pause.fill", on: store.playingBeatId != nil && store.isRecording == false, tint: accent) {
                    store.toggleArrangement()
                }
                box("circle.fill", on: store.isRecording, tint: PianoLook.rec) { store.toggleRecord() }
                box("repeat", on: store.loopOn, tint: accent) { store.loopOn.toggle() }
                    .contextMenu {
                        Button("4 Bar Loop") { store.setLoopLength(4) }
                        Button("8 Bar Loop") { store.setLoopLength(8) }
                        Button(store.loopOn ? "Loop Off" : "Loop On") { store.loopOn.toggle() }
                    }
                box("metronome.fill", on: store.clickOn, tint: accent) { showMetro = true }
                octaveTransport
                Button { store.previewPianoPhrase() } label: {
                    Text("DEMO")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(PianoLook.muted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(PianoLook.control, in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(PianoLook.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(PianoLook.line, lineWidth: 1))
    }

    private var oled: some View {
        VStack(spacing: 6) {
            HStack(spacing: 7) {
                Text(patch.category.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(accent.opacity(0.14), in: Capsule())
                    .overlay(Capsule().stroke(accent.opacity(0.45), lineWidth: 0.9))
                Text("#\(patch.code)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(PianoLook.muted)
                Text(patch.name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PianoLook.text)
                    .lineLimit(1)
                Spacer()
                HStack(spacing: 4) {
                    Circle().fill(accent).frame(width: 5, height: 5)
                    Text("SYNCED").font(.system(size: 9, weight: .bold, design: .monospaced))
                }
                .foregroundStyle(accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(accent.opacity(syncPulse ? 0.35 : 0.14), in: Capsule())
                .overlay(Capsule().stroke(accent.opacity(0.45), lineWidth: 0.9))
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showChannel.toggle() }
                } label: {
                    Text("CH")
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .foregroundStyle(showChannel ? .black : accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(showChannel ? accent : accent.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            ZStack(alignment: .topTrailing) {
                PianoOLEDTrace(accent: accent, attack: patch.attack, live: store.pianoHeld > 0)
                Text(store.pianoHeld == 0 ? "IDLE • ADSR" : "LIVE • ADSR")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent.opacity(0.75))
                    .padding(7)
            }
            .background(PianoLook.oled)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(syncPulse ? 0.85 : 0.25), lineWidth: 1))
            HStack(spacing: 8) {
                Text(noteReadout)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                Text("V:\(store.pianoHeld)")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PianoLook.muted)
                Text("OCT C\(store.pianoOctave)–F\(store.pianoOctave + 1)")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PianoLook.muted)
                Spacer()
                meter("ATK", patch.attack)
                meter("FLT", store.pianoFilter)
                meter("SPC", store.pianoReverb)
            }
        }
        .padding(10)
        .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(PianoLook.line, lineWidth: 1))
    }

    private var noteReadout: String {
        guard let midi = store.pianoLastMidi, store.pianoHeld > 0 else { return "READY • — Hz" }
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let hz = 440 * pow(2, (Double(midi) - 69) / 12)
        return String(format: "%@%d • %.0f Hz", names[((midi % 12) + 12) % 12], midi / 12 - 1, hz)
    }

    private var pianoStrip: some View {
        let track = store.tracks.first { $0.id == "trk-piano" }
        let ssl = track?.ssl ?? SSLChannel()
        return CompactSideStrip(
            title: "PIANO",
            name: track?.name ?? store.pianoPatch,
            tint: accent,
            db: track?.faderDb ?? 0,
            meter: store.stripMeters["trk-piano"] ?? MeterState(),
            muted: track?.mute == true,
            pan: track?.pan ?? 0,
            eqPoints: [ssl.lf, ssl.lmf, ssl.hmf, ssl.hf, (ssl.lf + ssl.hf) * 0.5],
            threshold: ssl.threshold,
            onEQ: { points in
                store.updateSSL("trk-piano") { next in
                    if points.count > 0 { next.lf = points[0] }
                    if points.count > 1 { next.lmf = points[1] }
                    if points.count > 2 { next.hmf = points[2] }
                    if points.count > 3 { next.hf = points[3] }
                    next.eqIn = true
                }
            },
            onThreshold: { value in
                store.updateSSL("trk-piano") { next in
                    next.threshold = value
                    next.dynIn = true
                }
            },
            onClose: { showChannel = false },
            onMute: { store.toggleArrangementMute("trk-piano") },
            onDb: { store.setTrackDecibels("trk-piano", $0) },
            onPan: { value in store.updateTrack("trk-piano") { $0.pan = value } }
        )
    }

    private var soundbank: some View {
        let shown = pianoBanks(store).filter { store.pianoCategory == "All" || $0.category == store.pianoCategory }
        return VStack(spacing: 8) {
            if showBanks == false {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showBanks = true }
                } label: {
                    Label("Sound Bank", systemImage: "music.note.list")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            if showBanks {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showBanks = false }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(PianoLook.text)
                        .frame(width: 26, height: 26)
                        .background(PianoLook.control, in: Circle())
                }
                .buttonStyle(.plain)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(PianoBank.categories, id: \.self) { name in
                            let on = store.pianoCategory == name
                            Button { store.pianoCategory = name } label: {
                                Text(name)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(on ? accent : PianoLook.muted)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(on ? accent.opacity(0.14) : PianoLook.control, in: Capsule())
                                    .overlay(Capsule().stroke(on ? accent : PianoLook.line, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Button { showCredits = true } label: {
                    Text("Credits")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(accent.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
                Button {
                    store.playPiano(midi: (store.pianoOctave + 1) * 12 + 12, velocity: 0.55)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 30, height: 26)
                        .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(accent.opacity(0.6), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(shown) { item in
                    let on = store.pianoPatch == item.name
                    Button {
                        store.pianoPatch = item.name
                        store.pianoFilter = item.filter
                        store.pianoReverb = item.reverb
                        syncPulse = true
                        store.playPiano(midi: (store.pianoOctave + 1) * 12 + 12, velocity: 0.5)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { syncPulse = false }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(item.license.isEmpty ? "#\(item.code)" : item.license)
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(on ? accent : PianoLook.muted)
                                    .lineLimit(1)
                                Spacer()
                                Circle().fill(Color(hex: item.accent)).frame(width: 6, height: 6)
                            }
                            Text(item.shortName)
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(PianoLook.text)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(8)
                        .frame(height: 54)
                        .background(on ? accent.opacity(0.12) : PianoLook.elevated, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? accent : PianoLook.line, lineWidth: on ? 1.3 : 0.8))
                    }
                    .buttonStyle(.plain)
                }
            }
            }
        }
        .padding(10)
        .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(PianoLook.line, lineWidth: 1))
    }

    private var macros: some View {
        VStack(spacing: 8) {
            HStack {
                HStack(spacing: 10) {
                    Button { store.nudgeOctave(-1) } label: {
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                    }
                    HStack(spacing: 4) {
                        Text("OCT").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(PianoLook.muted)
                        Text("C\(store.pianoOctave)").font(.system(size: 11, weight: .bold, design: .monospaced))
                    }
                    Button { store.nudgeOctave(1) } label: {
                        Image(systemName: "chevron.up").font(.system(size: 11, weight: .bold))
                    }
                }
                .foregroundStyle(PianoLook.text)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(PianoLook.control, in: Capsule())
                .overlay(Capsule().stroke(PianoLook.line, lineWidth: 1))
                Spacer()
                pill("SUS", store.pianoSustain) { store.pianoSustain.toggle() }
                pill("LBL", store.pianoLabels) { store.pianoLabels.toggle() }
            }
            HStack(spacing: 12) {
                slider("FILTER CUTOFF", value: store.pianoFilter) { store.pianoFilter = $0 }
                slider("REVERB SPACE", value: store.pianoReverb) { store.pianoReverb = $0 }
            }
            PianoModTuneBars(accent: accent)
            HStack {
                PianoTransposeButtons()
                Spacer()
            }
        }
        .padding(10)
        .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(PianoLook.line, lineWidth: 1))
    }

    private var keyboard: some View {
        PianoKeyboard(
            octave: store.pianoOctave,
            span: 17,
            showLabels: store.pianoLabels,
            quickLabels: store.padQuickKeys ? PianoQuickKeys.labels : [:]
        ) { midi, velocity in
            store.playPiano(midi: midi, velocity: velocity, hold: true)
        } onRelease: { midi in
            store.releasePiano(midi: midi)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent.opacity(0.35), lineWidth: 1))
    }

    private var octaveTransport: some View {
        HStack(spacing: 0) {
            Button { store.nudgeOctave(-1) } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 30, height: 32)
            }
            .buttonStyle(.plain)
            Text("C\(store.pianoOctave)")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .frame(minWidth: 26)
            Button { store.nudgeOctave(1) } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 30, height: 32)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(PianoLook.text)
        .background(PianoLook.control, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(PianoLook.line, lineWidth: 1))
    }

    private func box(_ icon: String, on: Bool, tint: Color = PianoLook.text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(on ? tint : PianoLook.muted)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(on ? tint.opacity(0.14) : PianoLook.control, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(on ? tint : PianoLook.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func pill(_ title: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(on ? accent : PianoLook.muted)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(on ? accent.opacity(0.14) : PianoLook.control, in: Capsule())
                .overlay(Capsule().stroke(on ? accent : PianoLook.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func meter(_ label: String, _ value: Double) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                .foregroundStyle(PianoLook.muted)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12)).frame(width: 24, height: 3.5)
                Capsule().fill(accent).frame(width: max(2, 24 * value), height: 3.5)
            }
        }
    }

    private func slider(_ title: String, value: Double, set: @escaping (Double) -> Void) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(PianoLook.muted)
                Spacer()
                Text("\(Int(value * 100))%")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
            }
            Slider(value: Binding(get: { value }, set: set), in: 0...1)
                .tint(accent)
                .controlSize(.mini)
        }
    }
}

struct HardwareBackButton: View {
    var title: String
    var action: () -> Void

    var body: some View {
        HardwareClick(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .black))
                Text(title)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(Color(hex: "1A1208"))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(LinearGradient(colors: [Color(hex: "F4B351"), Color(hex: "D49339")], startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.7), Color(hex: "8A5A1E")], startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
            )
            .shadow(color: .black.opacity(0.5), radius: 2, y: 2)
        }
    }
}

struct HardwareMilledButton: View {
    var title: String
    var system: String?
    var lit: Bool = false
    var action: () -> Void

    var body: some View {
        HardwareClick(action: action) {
            HStack(spacing: 4) {
                if let system {
                    Image(systemName: system).font(.system(size: 11, weight: .bold))
                }
                if title.isEmpty == false {
                    Text(title).font(.system(size: 11, weight: .heavy, design: .rounded))
                }
            }
            .foregroundStyle(lit ? Color(hex: "1A1208") : Color(hex: "E8EDF4"))
            .padding(.horizontal, title.isEmpty ? 0 : 10)
            .frame(minWidth: title.isEmpty ? 28 : 0, minHeight: 30)
            .background(
                LinearGradient(
                    colors: lit ? [Color(hex: "F4B351"), Color(hex: "D49339")] : [Color(hex: "3A414C"), Color(hex: "1A1E26")],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.35), Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 1, y: 1)
        }
    }
}

struct HardwareChassis: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "14181F"), Color(hex: "0D0F13")], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 3) {
                ForEach(0..<80, id: \.self) { index in
                    Rectangle().fill(Color.white.opacity(index % 2 == 0 ? 0.025 : 0.008)).frame(height: 1)
                }
            }
            VStack {
                HStack { HardwareScrew(); Spacer(); HardwareScrew() }
                Spacer()
                HStack { HardwareScrew(); Spacer(); HardwareScrew() }
            }
            .padding(8)
        }
        .ignoresSafeArea()
    }
}

struct HardwareScrew: View {
    var body: some View {
        Circle()
            .fill(LinearGradient(colors: [Color(hex: "D5DCE6"), Color(hex: "6E7580")], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 9, height: 9)
            .overlay(Rectangle().fill(Color.black.opacity(0.75)).frame(width: 6, height: 1))
            .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
    }
}

private struct SynthDisplayScreen: View {
    var patch: PianoBank
    var accent: Color
    var live: Bool
    var filter: Double
    var reverb: Double
    var held: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("PIANO")
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundStyle(accent)
                Spacer()
                Text(live ? "LIVE" : "READY")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
            }
            PianoOLEDTrace(accent: accent, attack: patch.attack, live: live)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(hex: "03060B"))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            HStack {
                Text(patch.name).font(.system(size: 11, weight: .bold)).lineLimit(1)
                Spacer()
                Text("V:\(held)").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(accent)
                Text("FLT \(Int(filter * 100))%").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: "38F2FF"))
                Text("SPC \(Int(reverb * 100))%").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: "38F2FF"))
            }
            .foregroundStyle(.white)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "C5CCD6"), Color(hex: "8A909A"), Color(hex: "B7BEC8")], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.black.opacity(0.55), lineWidth: 3))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.35), lineWidth: 1).padding(5))
    }
}

struct MetallicFader: View {
    var title: String
    @Binding var value: Double
    var readout: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.55))
                Spacer()
                Text(readout)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: "38F2FF"))
            }
            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                let x = min(width - 18, max(0, width * value - 9))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(hex: "07090C"))
                        .frame(height: 8)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: "F2F5F8"), Color(hex: "9AA1AB"), Color(hex: "D5DCE4")], startPoint: .top, endPoint: .bottom))
                        .frame(width: 18, height: 26)
                        .overlay {
                            VStack(spacing: 2) {
                                ForEach(0..<4, id: \.self) { _ in
                                    Rectangle().fill(Color.black.opacity(0.35)).frame(width: 10, height: 1)
                                }
                            }
                        }
                        .shadow(color: .black.opacity(0.45), radius: 1, y: 1)
                        .offset(x: x)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            value = min(1, max(0, drag.location.x / width))
                        }
                )
            }
            .frame(height: 28)
        }
    }
}

struct ModWheelSection: View {
    @Binding var tune: Double
    @Binding var mod: Double

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                HardwareScrew()
                Spacer()
                HardwareScrew()
            }
            HStack(spacing: 8) {
                wheel("TUNE", value: $tune, spring: true)
                wheel("MOD", value: $mod, spring: false)
            }
            .frame(maxHeight: .infinity)
            PianoTransposeButtons()
        }
        .padding(8)
        .frame(width: 148)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "232830"), Color(hex: "12151A")], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func wheel(_ title: String, value: Binding<Double>, spring: Bool) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.system(size: 8, weight: .heavy, design: .monospaced)).foregroundStyle(Color.white.opacity(0.5))
            WideWheel(value: value, spring: spring)
        }
    }
}

struct HardwarePianoKeyboard: View {
    var octave: Int
    var showLabels: Bool
    var accent: Color
    var quickLabels: [Int: String] = [:]
    var onPress: (Int, Float) -> Void
    var onRelease: (Int) -> Void

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                HardwareScrew()
                Spacer()
                HardwareScrew()
            }
            PianoKeyboard(octave: octave, span: 24, showLabels: showLabels, quickLabels: quickLabels, onPress: onPress, onRelease: onRelease)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minHeight: 168)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            HStack {
                HardwareScrew()
                Spacer()
                HardwareScrew()
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "B7BEC8"), Color(hex: "6E7580"), Color(hex: "9AA1AB")], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(accent.opacity(0.55), lineWidth: 1.2))
    }
}

struct BankPopupView: View {
    @Environment(CoachStore.self) private var store
    var accent: Color
    var onClose: () -> Void
    var onCredits: () -> Void

    private var shown: [PianoBank] {
        pianoBanks(store).filter { store.pianoCategory == "All" || $0.category == store.pianoCategory }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("BANK")
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color(hex: "F4B351"))
                Spacer()
                HardwareMilledButton(title: "", system: "xmark", action: onClose)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(PianoBank.categories, id: \.self) { name in
                        let on = store.pianoCategory == name
                        HardwareClick { store.pianoCategory = name } label: {
                            Text(name)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(on ? .black : .white.opacity(0.8))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(on ? Color(hex: "F4B351") : Color(hex: "1A1E26"), in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                        }
                    }
                    HardwareClick(action: onCredits) {
                        Text("Credits")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(hex: "38F2FF"), in: Capsule())
                    }
                }
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(shown) { item in
                        let on = store.pianoPatch == item.name
                        HardwareClick {
                            store.pianoPatch = item.name
                            store.pianoFilter = item.filter
                            store.pianoReverb = item.reverb
                            store.playPiano(midi: (store.pianoOctave + 1) * 12 + 12, velocity: 0.5)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(item.license.isEmpty ? "#\(item.code)" : item.license)
                                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                    Circle().fill(Color(hex: item.accent)).frame(width: 6, height: 6).shadow(color: Color(hex: item.accent), radius: on ? 4 : 0)
                                }
                                Text(item.shortName).font(.system(size: 10, weight: .bold)).lineLimit(2)
                            }
                            .foregroundStyle(.white)
                            .padding(8)
                            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                            .background(
                                LinearGradient(colors: [Color(hex: "242A34"), Color(hex: "12161C")], startPoint: .top, endPoint: .bottom),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(on ? accent : Color.white.opacity(0.1), lineWidth: on ? 1.6 : 1)
                            )
                            .shadow(color: on ? accent.opacity(0.45) : .clear, radius: 6)
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 460, height: 320)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "1C2129"), Color(hex: "0D0F13")], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(hex: "8A909A"), lineWidth: 1.4))
        .shadow(color: .black.opacity(0.6), radius: 16, y: 8)
    }
}

struct PianoPage: View {
    @Environment(CoachStore.self) private var store
    @State private var showCredits = false
    @State private var showMetro = false
    @State private var showChannel = false
    @State private var showBanks = false
    @State private var showPageMenu = false
    private var patch: PianoBank { pianoBanks(store).first { $0.name == store.pianoPatch } ?? PianoBank.catalog[0] }
    private var accent: Color { Color(hex: patch.accent) }
    private var playing: Bool { store.playingBeatId != nil }
    private var midiCount: Int {
        store.tracks.filter { $0.id == "trk-piano" || $0.id.hasPrefix("trk-inst-") }.reduce(0) { $0 + $1.clips.reduce(0) { $0 + $1.notes.count } }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            HardwareChassis()
            HStack(alignment: .top, spacing: 10) {
                if showChannel {
                    widePianoStrip
                        .frame(width: 132)
                        .frame(maxHeight: .infinity)
                }
                GeometryReader { geo in
                    let half = geo.size.height / 2
                    VStack(spacing: 8) {
                        VStack(spacing: 8) {
                            hardwareHeader
                            HStack(alignment: .top, spacing: 10) {
                                SynthDisplayScreen(patch: patch, accent: accent, live: store.pianoHeld > 0, filter: store.pianoFilter, reverb: store.pianoReverb, held: store.pianoHeld)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                controlBay
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .frame(height: half)
                        VStack(spacing: 6) {
                            #if os(macOS)
                            if store.padQuickKeys {
                                ComputerKeyStrip()
                            }
                            #endif
                            HardwarePianoKeyboard(
                                octave: store.pianoOctave,
                                showLabels: true,
                                accent: accent,
                                quickLabels: store.padQuickKeys ? PianoQuickKeys.labels : [:]
                            ) { midi, velocity in
                                store.playPiano(midi: midi, velocity: velocity, hold: true)
                            } onRelease: { midi in
                                store.releasePiano(midi: midi)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(12)
            if showBanks {
                BankPopupView(accent: accent, onClose: { showBanks = false }, onCredits: { showCredits = true })
                    .padding(.top, 56)
                    .padding(.trailing, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            if showPageMenu {
                RMPadMenuPanel { showPageMenu = false }
                    .padding(.top, 52)
                    .padding(.leading, 14)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            store.ensurePianoTrack()
            store.warmStudioAudio()
        }
        .sheet(isPresented: $showCredits) { SoundLicenseCredits() }
        .sheet(isPresented: $showMetro) { MetroSheet { showMetro = false } }
    }

    private var hardwareHeader: some View {
        HStack(spacing: 10) {
            RMPadMenuButton(open: $showPageMenu)
            HardwareBackButton(title: store.padSession || store.pianoFromPad ? "RMPad" : "Back") {
                store.closePianoScreen()
            }
            #if os(macOS)
            ComputerKeyboardButton()
            #endif
            HardwareMilledButton(title: "Metro", system: "metronome", lit: store.clickOn) {
                showMetro = true
            }
            SessionPeakBar(full: true, onClear: { store.clearClips() })
            ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
            HardwareMilledButton(title: "Arr", system: "chevron.right", lit: store.showPadArrangement && store.showPadGroupMixer == false) {
                openPadTools(mixer: false)
            }
            HardwareMilledButton(title: "Mix", system: nil, lit: store.showPadGroupMixer) {
                openPadTools(mixer: true)
            }
            HardwareMilledButton(title: "", system: "xmark") { store.closePianoToArrangement() }
            HStack(spacing: 6) {
                Circle().fill(accent).frame(width: 7, height: 7).shadow(color: accent, radius: 4)
                Text(patch.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(hex: "10141A"), in: Capsule())
            .overlay(Capsule().strokeBorder(Color(hex: "F4B351").opacity(0.7), lineWidth: 1))
            HardwareMilledButton(title: "BANK", system: nil, lit: showBanks) { showBanks.toggle() }
            HardwareMilledButton(title: playing ? "" : "", system: playing ? "pause.fill" : "play.fill", lit: playing) {
                store.toggleArrangement()
            }
            HardwareMilledButton(title: "Q:\(store.quantizeLabel)", system: nil, lit: store.quantizeDivision != nil) {
                store.cycleQuantize()
            }
            TransportLEDStrip(accent: Color(hex: "F4B351"), showTitle: false)
                .frame(minWidth: 210)
            }
            }
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .coachChromeLayer()
    }

    private var controlBay: some View {
        VStack(alignment: .leading, spacing: 8) {
            MetallicFader(title: "FILTER CUTOFF", value: Binding(get: { store.pianoFilter }, set: { store.pianoFilter = $0 }), readout: "\(Int(store.pianoFilter * 100))%")
            MetallicFader(title: "REVERB MIX", value: Binding(get: { store.pianoReverb }, set: { store.pianoReverb = $0 }), readout: "\(Int(store.pianoReverb * 100))%")
            HStack {
                Text("4-BAR MIDI")
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.55))
                Text(store.quantizeLabel)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: "38F2FF"))
                Text("\(store.bpm) BPM")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: "F4B351"))
                Spacer()
                HardwareMilledButton(title: "Clear", system: nil) { store.clearPianoLane() }
            }
            GeometryReader { geo in
                let barW = geo.size.width / 4
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 8).fill(Color(hex: "07090C"))
                    TimelineView(.periodic(from: .now, by: 1.0 / 20.0)) { _ in
                        let origin = floor(max(0, store.playhead - 1) / 4) * 4 + 1
                        PianoLaneHits(origin: origin, span: 4)
                            .padding(.top, 8)
                        Rectangle()
                            .fill(Color(hex: "38F2FF"))
                            .frame(width: 1.5, height: geo.size.height)
                            .offset(x: CGFloat(store.playhead - origin) * barW)
                    }
                }
            }
            .frame(minHeight: 54)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "1A1F27"), Color(hex: "10141A")], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
    }

    private func openPadTools(mixer: Bool) {
        withAnimation(.easeInOut(duration: 0.2)) {
            let showing = mixer
                ? store.showPadGroupMixer
                : (store.showPadArrangement && store.showPadGroupMixer == false)
            if showing {
                store.showPadArrangement = false
                store.showPadGroupMixer = false
            } else if mixer {
                store.showPadArrangement = false
                store.showPadGroupMixer = true
                store.ensurePadTracks()
                Task { @MainActor in store.warmStudioAudio() }
            } else {
                store.showPadGroupMixer = false
                store.showPadArrangement = true
                store.ensurePadTracks()
                Task { @MainActor in store.warmStudioAudio() }
            }
        }
    }

    private var widePianoStrip: some View {
        let track = store.tracks.first { $0.id == "trk-piano" }
        let ssl = track?.ssl ?? SSLChannel()
        return CompactSideStrip(
            title: "PIANO",
            name: track?.name ?? store.pianoPatch,
            tint: accent,
            db: track?.faderDb ?? 0,
            meter: store.stripMeters["trk-piano"] ?? MeterState(),
            muted: track?.mute == true,
            pan: track?.pan ?? 0,
            eqPoints: [ssl.lf, ssl.lmf, ssl.hmf, ssl.hf, (ssl.lf + ssl.hf) * 0.5],
            threshold: ssl.threshold,
            onEQ: { points in
                store.updateSSL("trk-piano") { next in
                    if points.count > 0 { next.lf = points[0] }
                    if points.count > 1 { next.lmf = points[1] }
                    if points.count > 2 { next.hmf = points[2] }
                    if points.count > 3 { next.hf = points[3] }
                    next.eqIn = true
                }
            },
            onThreshold: { value in
                store.updateSSL("trk-piano") { next in
                    next.threshold = value
                    next.dynIn = true
                }
            },
            onClose: { showChannel = false },
            onMute: { store.toggleArrangementMute("trk-piano") },
            onDb: { store.setTrackDecibels("trk-piano", $0) },
            onPan: { value in store.updateTrack("trk-piano") { $0.pan = value } }
        )
    }

}

private struct WideWheel: View {
    @Binding var value: Double
    var spring: Bool

    var body: some View {
        #if os(macOS)
        // Buttons + slider stay responsive on Mac; DragGesture on tall wheels often ate clicks.
        VStack(spacing: 4) {
            Button { value = min(1, value + 0.05) } label: {
                Image(systemName: "chevron.up").font(.system(size: 9, weight: .bold))
            }
            .buttonStyle(.plain)
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 6).fill(PianoLook.oled).overlay(RoundedRectangle(cornerRadius: 6).stroke(PianoLook.line, lineWidth: 1))
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(hex: "38F2FF").opacity(0.85))
                        .frame(width: geo.size.width - 6, height: max(8, geo.size.height * value))
                        .padding(.horizontal, 3)
                        .padding(.bottom, 3)
                }
                .contentShape(Rectangle())
                .onTapGesture { location in
                    value = 1 - min(1, max(0, location.y / max(1, geo.size.height)))
                    if spring { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { value = 0.5 } }
                }
            }
            Button {
                if spring { value = 0.5 } else { value = max(0, value - 0.05) }
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(PianoLook.text)
        .frame(width: 28)
        .frame(maxHeight: .infinity)
        #else
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(PianoLook.oled).overlay(RoundedRectangle(cornerRadius: 6).stroke(PianoLook.line, lineWidth: 1))
                RoundedRectangle(cornerRadius: 3)
                    .fill(PianoLook.control)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(hex: "38F2FF"), lineWidth: 1.2))
                    .frame(width: geo.size.width - 6, height: 11)
                    .position(x: geo.size.width / 2, y: max(8, min(geo.size.height - 8, (1 - value) * geo.size.height)))
            }
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                value = 1 - min(1, max(0, drag.location.y / max(1, geo.size.height)))
            }.onEnded { _ in
                if spring { value = 0.5 }
            })
        }
        .frame(width: 24)
        #endif
    }
}

private struct PianoOLEDTrace: View {
    var accent: Color
    var attack: Double
    var live: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: live ? 1.0 / 12.0 : 1.0 / 4.0)) { timeline in
            Canvas { ctx, size in
                draw(ctx, size, time: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize, time: Double) {
        for row in 1..<4 {
            let y = size.height * CGFloat(row) / 4
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            ctx.stroke(path, with: .color(accent.opacity(0.08)), lineWidth: 0.7)
        }
        let base = size.height - 6
        let top = size.height * 0.45
        let atkX = size.width * (0.62 + (1 - attack) * 0.08)
        let susY = base - (base - top) * 0.58
        var adsr = Path()
        adsr.move(to: CGPoint(x: size.width * 0.60, y: base))
        adsr.addLine(to: CGPoint(x: atkX, y: top))
        adsr.addLine(to: CGPoint(x: atkX + 18, y: susY))
        adsr.addLine(to: CGPoint(x: size.width * 0.86, y: susY))
        adsr.addLine(to: CGPoint(x: size.width * 0.96, y: base))
        ctx.stroke(adsr, with: .color(accent.opacity(0.45)), lineWidth: 1.3)
        var wave = Path()
        let mid = size.height * 0.52
        let count = 64
        for index in 0..<count {
            let x = size.width * CGFloat(index) / CGFloat(count - 1)
            let norm = Double(index) / Double(count - 1)
            let amp = live ? sin(norm * .pi * 8 - time * 10) * 18 : sin(norm * .pi * 3.2 - time * 2.2) * sin(norm * .pi) * 15
            let y = mid + CGFloat(amp)
            if index == 0 { wave.move(to: CGPoint(x: x, y: y)) } else { wave.addLine(to: CGPoint(x: x, y: y)) }
        }
        ctx.stroke(wave, with: .color(accent.opacity(0.30)), lineWidth: 5.5)
        ctx.stroke(wave, with: .color(accent), lineWidth: 2)
    }
}

#if os(iOS)
private struct PianoKeyboard: UIViewRepresentable {
    var octave: Int
    var span: Int
    var showLabels: Bool
    var quickLabels: [Int: String] = [:]
    var onPress: (Int, Float) -> Void
    var onRelease: (Int) -> Void

    func makeUIView(context: Context) -> PianoKeybed {
        let view = PianoKeybed()
        view.onPress = onPress
        view.onRelease = onRelease
        return view
    }

    func updateUIView(_ uiView: PianoKeybed, context: Context) {
        uiView.octave = octave
        uiView.span = span
        uiView.showLabels = showLabels
        uiView.onPress = onPress
        uiView.onRelease = onRelease
        uiView.setNeedsDisplay()
    }
}

private final class PianoKeybed: UIView {
    var octave = 4
    var span = 17
    var showLabels = true
    var onPress: ((Int, Float) -> Void)?
    var onRelease: ((Int) -> Void)?
    private var touchNotes: [ObjectIdentifier: Int] = [:]
    private var heldNotes = Set<Int>()
    private var whites: [Int] { [0, 2, 4, 5, 7, 9, 11, 12, 14, 16, 17, 19, 21, 23, 24].filter { $0 <= span } }
    private var blacks: [(semi: Int, after: Int)] {
        [(1, 0), (3, 1), (6, 3), (8, 4), (10, 5), (13, 7), (15, 8), (18, 10), (20, 11), (22, 12)].filter { $0.semi <= span }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = UIColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 1)
        layer.cornerRadius = 16
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ rect: CGRect) {
        let width = rect.width / CGFloat(max(whites.count, 1))
        let base = (octave + 1) * 12
        for index in whites.indices {
            let midi = base + whites[index]
            let down = heldNotes.contains(midi)
            let drop: CGFloat = down ? 8 : 0
            let frame = CGRect(x: CGFloat(index) * width + 1, y: 8 + drop, width: width - 2, height: rect.height - 16 - drop)
            let path = UIBezierPath(roundedRect: frame, cornerRadius: 6)
            (down ? UIColor(white: 0.76, alpha: 1) : UIColor.white).setFill()
            path.fill()
            if down {
                UIColor(white: 0.58, alpha: 1).setStroke()
                path.lineWidth = 1
                path.stroke()
            }
            let note = ["C", "D", "E", "F", "G", "A", "B"][index % 7]
            let label = NSString(string: showLabels ? (note == "C" ? "C\(midi / 12 - 1)" : note) : (note == "C" ? "C\(midi / 12 - 1)" : ""))
            label.draw(at: CGPoint(x: frame.midX - 10, y: frame.maxY - 22), withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 10, weight: .bold), .foregroundColor: down ? UIColor.black : UIColor.darkGray])
        }
        let blackWidth = width * 0.62
        for key in blacks {
            let midi = base + key.semi
            let down = heldNotes.contains(midi)
            let drop: CGFloat = down ? 5 : 0
            let x = CGFloat(key.after + 1) * width - blackWidth / 2
            let frame = CGRect(x: x, y: 8 + drop, width: blackWidth, height: max(12, rect.height * 0.58 - drop))
            (down ? UIColor(white: 0.34, alpha: 1) : UIColor(white: 0.08, alpha: 1)).setFill()
            let path = UIBezierPath(roundedRect: frame, cornerRadius: 4)
            path.fill()
            if down {
                UIColor(white: 0.55, alpha: 1).setStroke()
                path.lineWidth = 1
                path.stroke()
            }
        }
    }

    private func midi(at point: CGPoint) -> Int? {
        let width = bounds.width / CGFloat(whites.count)
        let base = (octave + 1) * 12
        if point.y < bounds.height * 0.62 {
            let blackWidth = width * 0.62
            for key in blacks {
                let x = CGFloat(key.after + 1) * width - blackWidth / 2
                let frame = CGRect(x: x, y: 8, width: blackWidth, height: bounds.height * 0.58)
                if frame.contains(point) { return base + key.semi }
            }
        }
        let index = min(whites.count - 1, max(0, Int(point.x / width)))
        return base + whites[index]
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let midi = midi(at: touch.location(in: self)) else { continue }
            let y = touch.location(in: self).y / max(1, bounds.height)
            touchNotes[ObjectIdentifier(touch)] = midi
            heldNotes.insert(midi)
            onPress?(midi, max(0.35, min(1, Float(y))))
        }
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            let next = midi(at: touch.location(in: self))
            let previous = touchNotes[id]
            guard next != previous else { continue }
            if let previous {
                touchNotes[id] = nil
                if touchNotes.values.contains(previous) == false { heldNotes.remove(previous) }
                onRelease?(previous)
            }
            touchNotes[id] = next
            if let next {
                heldNotes.insert(next)
                let y = touch.location(in: self).y / max(1, bounds.height)
                onPress?(next, max(0.35, min(1, Float(y))))
            }
        }
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        end(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        end(touches)
    }

    private func end(_ touches: Set<UITouch>) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            if let midi = touchNotes[id] {
                touchNotes[id] = nil
                if touchNotes.values.contains(midi) == false { heldNotes.remove(midi) }
                onRelease?(midi)
            }
        }
        setNeedsDisplay()
    }
}

#elseif os(macOS)
private struct PianoKeyboard: View {
    var octave: Int
    var span: Int
    var showLabels: Bool
    /// Optional computer-key labels (Quick Keys map) shown on white keys.
    var quickLabels: [Int: String] = [:]
    var onPress: (Int, Float) -> Void
    var onRelease: (Int) -> Void
    @State private var heldNotes = Set<Int>()

    private var whites: [Int] { [0, 2, 4, 5, 7, 9, 11, 12, 14, 16, 17, 19, 21, 23, 24].filter { $0 <= span } }
    private var blacks: [(semi: Int, after: Int)] {
        [(1, 0), (3, 1), (6, 3), (8, 4), (10, 5), (13, 7), (15, 8), (18, 10), (20, 11), (22, 12)].filter { $0.semi <= span }
    }

    var body: some View {
        GeometryReader { geo in
            let count = CGFloat(max(whites.count, 1))
            let width = max(18, (geo.size.width - 8) / count)
            let bedWidth = width * count
            let keyHeight = geo.size.height
            let originX = max(6, (geo.size.width - bedWidth) / 2)
            let originY = max(0, geo.size.height - keyHeight)
            let base = (octave + 1) * 12
            ZStack(alignment: .topLeading) {
                Color(red: 0.04, green: 0.05, blue: 0.07)
                    .frame(width: bedWidth + 8, height: keyHeight)
                    .offset(x: originX - 4, y: originY)
                HStack(spacing: 0) {
                    ForEach(Array(whites.enumerated()), id: \.offset) { index, semi in
                        let midi = base + semi
                        let down = heldNotes.contains(midi)
                        let note = ["C", "D", "E", "F", "G", "A", "B"][index % 7]
                        let label: String = {
                            if let quick = quickLabels[semi] { return quick.uppercased() }
                            if note == "C" { return "C\(midi / 12 - 1)" }
                            return showLabels ? note : ""
                        }()
                        keySurface(midi: midi, down: down, velocity: 0.85) {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(down ? Color.white.opacity(0.76) : Color.white)
                                .overlay(alignment: .bottom) {
                                    Text(label)
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(down ? Color.black : Color.gray)
                                        .padding(.bottom, 6)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 1)
                                .padding(.top, 4)
                                .padding(.bottom, 4)
                                .offset(y: down ? 4 : 0)
                                .contentShape(Rectangle())
                        }
                        .frame(width: width, height: keyHeight)
                    }
                }
                .frame(width: bedWidth, height: keyHeight, alignment: .top)
                .offset(x: originX, y: originY)
                ForEach(Array(blacks.enumerated()), id: \.offset) { _, key in
                    let midi = base + key.semi
                    let down = heldNotes.contains(midi)
                    let blackWidth = width * 0.58
                    let blackHeight = keyHeight * 0.58
                    let x = originX + CGFloat(key.after + 1) * width - blackWidth / 2
                    keySurface(midi: midi, down: down, velocity: 0.9) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(down ? Color.white.opacity(0.34) : Color(white: 0.08))
                            .frame(width: blackWidth, height: blackHeight)
                            .contentShape(Rectangle())
                    }
                    .offset(x: x, y: originY + (down ? 6 : 4))
                }
            }
        }
    }

    /// Tap = short note; hold = sustain until mouse up.
    private func keySurface<Content: View>(midi: Int, down: Bool, velocity: Float, @ViewBuilder content: () -> Content) -> some View {
        content()
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if heldNotes.insert(midi).inserted {
                            onPress(midi, velocity)
                        }
                    }
                    .onEnded { _ in
                        if heldNotes.remove(midi) != nil {
                            onRelease(midi)
                        }
                    }
            )
    }
}
#endif

/// Full RMPad step page. The grid is one canvas, so the playhead does not rebuild a cell for every step.
struct PadStepSequencer: View {
    @Environment(CoachStore.self) private var store
    @State private var barDraft = "8"
    @State private var showPageMenu = false
    private let colors = ["E68A3E", "D94343", "8E5CE6", "3B7DDD", "38A3D1", "3CC4A8", "44BD66", "E5B84B"]

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            timingBar
            SeqGridBoard(colors: colors)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(alignment: .topLeading) {
            if showPageMenu {
                RMPadMenuPanel { showPageMenu = false }
                    .padding(.top, 52)
                    .padding(.leading, 10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: "07080A").ignoresSafeArea())
        .onAppear {
            store.ensureSeqGrid()
            barDraft = "\(store.seqBars)"
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            RMPadMenuButton(open: $showPageMenu)
                .padding(.leading, 8)
            ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    store.showSequencer = false
                } label: {
                    Label("Pads", systemImage: "square.grid.2x2.fill")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color(hex: "FACC15"), in: Capsule())
                }
                .buttonStyle(.plain)
                SeqPlayButton()
                Button { store.stopTransport(rewind: true) } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 32)
                        .background(Color(hex: "1C1F26"), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                SeqBarReadout()
                HStack(spacing: 4) {
                    Button { store.nudgeTempo(-1) } label: {
                        Image(systemName: "minus").font(.system(size: 11, weight: .bold)).frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    VStack(spacing: 0) {
                        Text("\(store.bpm)")
                            .font(.system(size: 14, weight: .heavy, design: .monospaced))
                        Text("BPM")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .frame(minWidth: 36)
                    Button { store.nudgeTempo(1) } label: {
                        Image(systemName: "plus").font(.system(size: 11, weight: .bold)).frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(Color(hex: "1C1F26"), in: Capsule())
                Text("\(store.seqBars) BAR LOOP")
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color(hex: "FACC15"))
                SessionPeakBar(full: true, onClear: { store.clearClips() })
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            }
        }
        .background(Color(hex: "14161A"))
    }

    private var timingBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Text("STEP")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                ForEach([1, 2, 4, 8], id: \.self) { division in
                    let title = division == 1 ? "1/4" : division == 2 ? "1/8" : division == 4 ? "1/16" : "1/32"
                    Button(title) { store.setSeqDivision(division) }
                        .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        .foregroundStyle(store.seqStepsPerBeat == division ? .black : .white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(store.seqStepsPerBeat == division ? Color(hex: "22C55E") : Color(hex: "1C1F26"), in: Capsule())
                        .buttonStyle(.plain)
                }
                Text("BARS")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                Button("-") {
                    store.setSeqBars(store.seqBars - 1)
                    barDraft = "\(store.seqBars)"
                }
                .font(.system(size: 14, weight: .heavy, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color(hex: "14161A"), in: Circle())
                .buttonStyle(.plain)
                TextField("8", text: $barDraft)
                    .coachNumberPad()
                    .multilineTextAlignment(.center)
                    .font(.system(size: 14, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color(hex: "FACC15"))
                    .frame(width: 48, height: 28)
                    .background(Color(hex: "14161A"), in: RoundedRectangle(cornerRadius: 8))
                    .onSubmit { commitBars() }
                Button("+") {
                    store.setSeqBars(store.seqBars + 1)
                    barDraft = "\(store.seqBars)"
                }
                .font(.system(size: 14, weight: .heavy, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color(hex: "14161A"), in: Circle())
                .buttonStyle(.plain)
                Button("Set") { commitBars() }
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color(hex: "22C55E"), in: Capsule())
                    .buttonStyle(.plain)
                ForEach([4, 8, 16, 32], id: \.self) { count in
                    Button("\(count)") { store.setSeqBars(count); barDraft = "\(count)" }
                        .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        .foregroundStyle(store.seqBars == count ? .black : .white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(store.seqBars == count ? Color(hex: "FACC15") : Color(hex: "14161A"), in: Capsule())
                        .buttonStyle(.plain)
                }
                Button(store.isRecording ? "Recording" : "Record") { store.toggleRecord() }
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(store.isRecording ? .black : Color(hex: "EF4444"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(store.isRecording ? Color(hex: "EF4444") : Color(hex: "1C1F26"), in: Capsule())
                    .buttonStyle(.plain)
                Button("Send to timeline") { store.sendSequenceToTimeline() }
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(hex: "FACC15"), in: Capsule())
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color(hex: "1C1F26"))
    }

    private func commitBars() {
        let digits = barDraft.filter(\.isNumber)
        store.setSeqBars(Int(digits) ?? store.seqBars)
        barDraft = "\(store.seqBars)"
    }
}

/// Draws every pad row in one pass. The playhead is a separate view so transport ticks do not rebuild the cells.
private struct SeqGridBoard: View {
    @Environment(CoachStore.self) private var store
    var colors: [String]

    var body: some View {
        let grid = store.seqGrid
        let steps = max(1, store.seqStepCount)
        let perBeat = max(1, store.seqStepsPerBeat)
        let names = (0..<8).map { slot in
            store.padChannels.indices.contains(slot) ? store.padChannels[slot].name : "Pad \(slot + 1)"
        }
        GeometryReader { geo in
            let header: CGFloat = 22
            let rowH = max(1, (geo.size.height - header) / 8)
            let cell = max(22, min(36, rowH - 4))
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: header)
                    ForEach(0..<8, id: \.self) { slot in
                        Text(names[slot])
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(hex: colors[slot]))
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .frame(height: rowH, alignment: .leading)
                            .background(Color(hex: colors[slot]).opacity(0.16))
                    }
                }
                .frame(width: 112, height: geo.size.height)
                ScrollView(.horizontal, showsIndicators: true) {
                    ZStack(alignment: .topLeading) {
                        Canvas { context, _ in
                            let perBar = 4 * perBeat
                            for slot in 0..<8 {
                                let tint = Color(hex: colors[slot])
                                let row = grid.indices.contains(slot) ? grid[slot] : []
                                for step in 0..<steps {
                                    let on = row.indices.contains(step) && row[step].on
                                    let rect = CGRect(
                                        x: CGFloat(step) * cell + 2,
                                        y: header + CGFloat(slot) * rowH + 2,
                                        width: cell - 4,
                                        height: max(4, rowH - 4)
                                    )
                                    context.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(on ? tint : Color.white.opacity(0.07)))
                                }
                            }
                            for step in stride(from: 0, to: steps, by: perBar) {
                                let x = CGFloat(step) * cell
                                context.draw(
                                    Text("\(step / perBar + 1)").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: "FACC15")),
                                    at: CGPoint(x: x + 4, y: 11),
                                    anchor: .leading
                                )
                                var line = Path()
                                line.move(to: CGPoint(x: x, y: header))
                                line.addLine(to: CGPoint(x: x, y: header + rowH * 8))
                                context.stroke(line, with: .color(Color(hex: "FACC15").opacity(0.35)), lineWidth: 1)
                            }
                        }
                        .frame(width: CGFloat(steps) * cell, height: geo.size.height)
                        .contentShape(Rectangle())
                        .gesture(
                            SpatialTapGesture()
                                .onEnded { value in
                                    let step = Int(value.location.x / cell)
                                    let slot = Int((value.location.y - header) / rowH)
                                    guard slot >= 0, slot < 8, step >= 0, step < steps else { return }
                                    store.toggleSeq(slot: slot, step: step)
                                }
                        )
                        SeqPlayheadMark(header: header, cell: cell, height: rowH * 8)
                    }
                }
            }
        }
    }
}

private struct SeqPlayButton: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        Button { store.togglePadClock() } label: {
            Image(systemName: store.playingBeatId == nil ? "play.fill" : "pause.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 36, height: 32)
                .background(Color(hex: "22C55E"), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}

private struct SeqBarReadout: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("BAR")
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.45))
            Text(CoachFormat.barClock(store.playhead, bars: store.songBars))
                .font(.system(size: 13, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color(hex: "FACC15"))
        }
    }
}

private struct SeqPlayheadMark: View {
    var header: CGFloat
    var cell: CGFloat
    var height: CGFloat
    @Environment(CoachStore.self) private var store

    var body: some View {
        let moving = store.playingBeatId != nil || store.isRecording
        Rectangle()
            .fill(Color.white.opacity(moving ? 0.28 : 0.08))
            .frame(width: max(2, cell - 4), height: height)
            .offset(x: CGFloat(store.seqPlayheadStep) * cell + 2, y: header)
            .allowsHitTesting(false)
    }
}

struct SidewaysPad: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        if store.showSequencer {
            PadStepSequencer()
        } else {
        VStack(spacing: 0) {
            #if os(macOS)
            // Never rotate the pad deck on Mac — rotation + GeometryReader ate clicks and froze the page.
            BeatPadView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            #else
            GeometryReader { geo in
                let portrait = geo.size.height > geo.size.width
                BeatPadView()
                    .frame(
                        width: portrait ? geo.size.height : geo.size.width,
                        height: portrait ? geo.size.width : geo.size.height
                    )
                    .rotationEffect(.degrees(portrait ? 90 : 0))
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            #endif

            if store.showSequencer == false, store.showPadArrangement, store.showPadGroupMixer == false {
                PadArrangementStrip()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .background(Color(hex: "07080A").ignoresSafeArea())
        .animation(.easeInOut(duration: 0.2), value: store.showPadArrangement)
        .onAppear {
            store.ensurePadTracks()
            store.warmStudioAudio()
        }
        }
    }
}

private struct BankTarget: Identifiable {
    var id: Int
}

private enum RMC136CTheme {
    static let chassisTop = Color(hex: "121318")
    static let chassisBottom = Color(hex: "0D0D14")
    static let railSurface = Color(hex: "1E2026")
    static let wellDark = Color(hex: "14161B")
    static let brushedAluminum = LinearGradient(
        colors: [
            Color(hex: "B3B7C0"),
            Color(hex: "8A8F99"),
            Color(hex: "6E737D"),
            Color(hex: "959AA4"),
            Color(hex: "5E626B")
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let crtGlass = LinearGradient(
        colors: [
            Color(hex: "26190D"),
            Color(hex: "181008"),
            Color(hex: "0F0A05")
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    static let amberGlow = Color(hex: "FFB347")
    static let amberWave = Color(hex: "E67E22")
    static let blackPadSurface = LinearGradient(
        colors: [
            Color(hex: "22242A"),
            Color(hex: "15161B"),
            Color(hex: "0F1014"),
            Color(hex: "131419")
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    static let blackPadPressed = LinearGradient(
        colors: [
            Color(hex: "111216"),
            Color(hex: "181A20")
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

private struct PadChassisBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [RMC136CTheme.chassisTop, RMC136CTheme.chassisBottom], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 3) {
                ForEach(0..<90, id: \.self) { index in
                    Rectangle()
                        .fill(Color.white.opacity(index % 2 == 0 ? 0.018 : 0.006))
                        .frame(height: 1)
                }
            }
        }
    }
}

private struct DawLogoTitle: View {
    var compact: Bool

    var body: some View {
        HStack(spacing: compact ? 6 : 10) {
            TimelineView(.animation(minimumInterval: 0.45)) { context in
                let on = Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
                Circle()
                    .fill(Color.red.opacity(on ? 1 : 0.22))
                    .frame(width: compact ? 8 : 12, height: compact ? 8 : 12)
                    .shadow(color: Color.red.opacity(on ? 0.95 : 0), radius: on ? 6 : 0)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("RMC136C")
                    .font(.system(size: compact ? 14 : 28, weight: .black, design: .serif))
                    .tracking(compact ? 1.4 : 2.4)
                Text("PRO AUDIO DAW")
                    .font(.system(size: compact ? 7 : 12, weight: .heavy, design: .rounded))
                    .tracking(compact ? 1.2 : 2.2)
            }
            .foregroundStyle(RMC136CTheme.amberGlow)
        }
    }
}

private struct PadSampleEditor: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var slot: Int

    var body: some View {
        let lane = store.padChannels.indices.contains(slot) ? store.padChannels[slot] : nil
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text(lane?.name ?? "Pad")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text("The lines mark the slice that plays on the pad.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.62))
                SliceWave(url: lane?.fileName.flatMap { store.resolvedPadURL($0) }, start: lane?.trimStart ?? 0, end: lane?.trimEnd ?? 1)
                    .frame(height: 140)
                trimSlider("START", value: lane?.trimStart ?? 0, range: 0...0.98) { next in
                    store.setPadTrim(slot, start: next, end: lane?.trimEnd ?? 1)
                }
                trimSlider("END", value: lane?.trimEnd ?? 1, range: 0.02...1) { next in
                    store.setPadTrim(slot, start: lane?.trimStart ?? 0, end: next)
                }
                Button {
                    store.playPad(slot: slot, velocity: 0.9, capture: false)
                } label: {
                    Text("Preview")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.coachAmber, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(hex: "121318"))
            .navigationTitle("Edit Sound")
            .coachInlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func trimSlider(_ title: String, value: Double, range: ClosedRange<Double>, set: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color.coachAmber)
                Spacer()
                Text("\(Int((value * 100).rounded()))%")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
            }
            Slider(value: Binding(get: { value }, set: set), in: range)
                .tint(Color.coachAmber)
        }
    }
}

struct SliceWave: View {
    var url: URL?
    var start: Double
    var end: Double
    @State private var peaks: [CGFloat] = SliceWave.readPeaks(nil)

    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                let mid = size.height / 2
                let count = max(peaks.count, 1)
                let step = size.width / CGFloat(count)
                var path = Path()
                for index in peaks.indices {
                    let x = CGFloat(index) * step
                    let amp = peaks[index] * (size.height * 0.46)
                    path.move(to: CGPoint(x: x, y: mid - amp))
                    path.addLine(to: CGPoint(x: x, y: mid + amp))
                }
                context.stroke(path, with: .color(Color(hex: "F5C16C")), lineWidth: 1)
                let x1 = size.width * CGFloat(start)
                let x2 = size.width * CGFloat(end)
                var startLine = Path()
                startLine.move(to: CGPoint(x: x1, y: 0))
                startLine.addLine(to: CGPoint(x: x1, y: size.height))
                var endLine = Path()
                endLine.move(to: CGPoint(x: x2, y: 0))
                endLine.addLine(to: CGPoint(x: x2, y: size.height))
                context.stroke(startLine, with: .color(.white), lineWidth: 2)
                context.stroke(endLine, with: .color(Color.coachRose), lineWidth: 2)
            }
            .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
        }
        .onAppear { if peaks.isEmpty { peaks = Self.readPeaks(url) } }
        .task(id: url?.path) { peaks = Self.readPeaks(url) }
    }

    static func readPeaks(_ url: URL?) -> [CGFloat] {
        let fallback = (0..<96).map { index -> CGFloat in
            let t = CGFloat(index) / 96
            return 0.25 + 0.55 * abs(sin(t * .pi * 8)) * (1 - t * 0.35)
        }
        guard let url, let file = try? AVAudioFile(forReading: url) else { return fallback }
        let frames = Int(file.length)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(min(frames, 1_200_000))) else {
            return fallback
        }
        let count = min(frames, Int(buffer.frameCapacity))
        do { try file.read(into: buffer, frameCount: AVAudioFrameCount(count)) } catch { return fallback }
        let buckets = 96
        let chunk = max(1, count / buckets)
        var samples = [Float](repeating: 0, count: count)
        if let channel = buffer.floatChannelData?[0] {
            for index in 0..<count { samples[index] = channel[index] }
        } else if let channel = buffer.int16ChannelData?[0] {
            for index in 0..<count { samples[index] = Float(channel[index]) / 32768 }
        } else if let channel = buffer.int32ChannelData?[0] {
            for index in 0..<count { samples[index] = Float(channel[index]) / Float(Int32.max) }
        } else {
            return fallback
        }
        var result = [CGFloat]()
        result.reserveCapacity(buckets)
        var loudest: Float = 0.001
        for bucket in 0..<buckets {
            var peak: Float = 0
            let begin = bucket * chunk
            let stop = min(count, begin + chunk)
            if begin >= count { break }
            for index in begin..<stop { peak = max(peak, abs(samples[index])) }
            loudest = max(loudest, peak)
            result.append(CGFloat(peak))
        }
        if result.isEmpty { return fallback }
        return result.map { min(1, $0 / CGFloat(loudest)) }
    }
}

private struct PadKnobUnit: View {
    var numberLabel: String
    var ringColor: Color
    var decibels: Double
    var onChange: (Double) -> Void
    @State private var origin: Double?

    private var value: Double {
        let span = CoachFormat.gainCeilingDb - CoachFormat.gainFloorDb
        return min(1, max(0, (decibels - CoachFormat.gainFloorDb) / span))
    }

    private func pointerAngle(_ db: Double) -> Double {
        if db >= 0 { return min(126, db / CoachFormat.gainCeilingDb * 126) }
        return max(-126, db / abs(CoachFormat.gainFloorDb) * 126)
    }

    var body: some View {
        VStack(spacing: 2) {
            Text(numberLabel)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(ringColor)
            ZStack {
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(.white.opacity(0.14), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                    .rotationEffect(.degrees(90))
                Circle()
                    .trim(from: 0.15, to: 0.15 + (0.70 * value))
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .shadow(color: ringColor.opacity(0.75), radius: 3)
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "2A2F37"), Color(hex: "0D0F12")], center: .topLeading, startRadius: 1, endRadius: 14))
                    .padding(4.5)
                Rectangle()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: 1.5, height: 5)
                    .offset(y: -6)
                    .rotationEffect(.degrees(pointerAngle(decibels)))
            }
            .frame(width: 28, height: 28)
            Text(decibels > 0.05 ? String(format: "+%.1f", decibels) : String(format: "%.1f", decibels))
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.75))
        }
        .frame(maxWidth: .infinity)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    if origin == nil { origin = decibels }
                    let next = min(CoachFormat.gainCeilingDb, max(CoachFormat.gainFloorDb, (origin ?? decibels) - Double(drag.translation.height) * 0.45))
                    onChange(next)
                }
                .onEnded { _ in origin = nil }
        )
    }
}

private struct PadWaveformBars: View {
    var samples: [CGFloat]
    var color: Color

    var body: some View {
        GeometryReader { geo in
            let midY = geo.size.height / 2
            ZStack {
                Rectangle()
                    .fill(color.opacity(0.35))
                    .frame(height: 1)
                    .position(x: geo.size.width / 2, y: midY)
                HStack(spacing: 2) {
                    ForEach(samples.indices, id: \.self) { index in
                        let amp = max(0.08, samples[index])
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(LinearGradient(colors: [color.opacity(0.55), color], startPoint: .top, endPoint: .bottom))
                                .frame(width: 2.2, height: amp * geo.size.height * 0.46)
                            Rectangle()
                                .fill(LinearGradient(colors: [color, color.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                                .frame(width: 2.2, height: amp * geo.size.height * 0.42)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

#if os(iOS)
private struct StudioPad: UIViewRepresentable {
    var title: String
    var number: Int
    var tint: Color
    var selected: Bool
    var muted: Bool
    var pressed: Bool
    var onPress: (Float) -> Void
    var onHold: () -> Void

    func makeUIView(context: Context) -> StudioPadView {
        let view = StudioPadView()
        view.onPress = onPress
        view.onHold = onHold
        return view
    }

    func updateUIView(_ uiView: StudioPadView, context: Context) {
        uiView.onPress = onPress
        uiView.onHold = onHold
        uiView.tintColor = UIColor(tint)
        uiView.setTitle(title, number: number, selected: selected, muted: muted, pressed: pressed)
    }
}

private final class PadWaveformDraw: UIView {
    var samples: [CGFloat] = []
    var color: UIColor = .white

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), samples.isEmpty == false else { return }
        let mid = rect.midY
        context.setStrokeColor(color.withAlphaComponent(0.35).cgColor)
        context.setLineWidth(1)
        context.move(to: CGPoint(x: 0, y: mid))
        context.addLine(to: CGPoint(x: rect.maxX, y: mid))
        context.strokePath()
        let bar: CGFloat = 2
        let gap: CGFloat = 2
        let total = CGFloat(samples.count) * bar + CGFloat(samples.count - 1) * gap
        var x = max(0, (rect.width - total) / 2)
        for sample in samples {
            let height = max(3, sample * rect.height)
            let path = UIBezierPath(roundedRect: CGRect(x: x, y: mid - height / 2, width: bar, height: height), cornerRadius: 1)
            color.setFill()
            path.fill()
            x += bar + gap
        }
    }
}

private final class StudioPadView: UIView {
    var onPress: ((Float) -> Void)?
    var onHold: (() -> Void)?
    private let titleLabel = UILabel()
    private let numberLabel = UILabel()
    private let wave = PadWaveformDraw()
    private let haptic = UIImpactFeedbackGenerator(style: .heavy)
    private let surface = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        clipsToBounds = true
        layer.cornerRadius = 14
        layer.borderWidth = 1.4
        layer.borderColor = UIColor(red: 0.70, green: 0.72, blue: 0.75, alpha: 0.55).cgColor
        surface.colors = StudioPadView.idleColors
        surface.startPoint = CGPoint(x: 0.5, y: 0)
        surface.endPoint = CGPoint(x: 0.5, y: 1)
        surface.cornerRadius = 14
        layer.insertSublayer(surface, at: 0)
        backgroundColor = .clear
        titleLabel.font = .systemFont(ofSize: 13, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.lineBreakMode = .byTruncatingTail
        numberLabel.font = .monospacedSystemFont(ofSize: 11, weight: .semibold)
        numberLabel.textColor = UIColor.white.withAlphaComponent(0.55)
        wave.isUserInteractionEnabled = false
        wave.backgroundColor = .clear
        for item in [numberLabel, wave, titleLabel] {
            item.translatesAutoresizingMaskIntoConstraints = false
            addSubview(item)
        }
        NSLayoutConstraint.activate([
            numberLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            numberLabel.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            wave.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            wave.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            wave.centerYAnchor.constraint(equalTo: centerYAnchor),
            wave.heightAnchor.constraint(equalToConstant: 30),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        ])
        haptic.prepare()
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.minimumPressDuration = 0.45
        addGestureRecognizer(hold)
    }

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        onHold?()
        haptic.impactOccurred(intensity: 0.9)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setTitle(_ title: String, number: Int, selected: Bool, muted: Bool, pressed: Bool) {
        titleLabel.text = title
        numberLabel.text = muted ? "\(number) M" : "\(number)"
        let glow = tintColor ?? .white
        let shapes: [[CGFloat]] = [
            [0.12, 0.85, 0.55, 0.92, 0.45, 0.78, 0.35, 0.62, 0.28, 0.44, 0.22, 0.30, 0.16, 0.12],
            [0.18, 0.48, 0.95, 0.72, 0.88, 0.64, 0.76, 0.52, 0.60, 0.42, 0.36, 0.25, 0.18, 0.10],
            [0.08, 0.32, 0.98, 0.60, 0.82, 0.48, 0.65, 0.36, 0.42, 0.26, 0.20, 0.14, 0.10, 0.06],
            [0.06, 0.92, 0.28, 0.64, 0.22, 0.45, 0.18, 0.30, 0.14, 0.20, 0.10, 0.12, 0.08, 0.05],
            [0.06, 0.24, 0.72, 0.94, 0.54, 0.84, 0.44, 0.66, 0.34, 0.46, 0.26, 0.22, 0.14, 0.08],
            [0.12, 0.60, 0.96, 0.78, 0.90, 0.70, 0.82, 0.60, 0.64, 0.48, 0.38, 0.28, 0.18, 0.12],
            [0.08, 0.38, 0.96, 0.56, 0.76, 0.42, 0.58, 0.32, 0.38, 0.24, 0.18, 0.12, 0.08, 0.06],
            [0.16, 0.54, 0.86, 0.62, 0.90, 0.58, 0.82, 0.50, 0.72, 0.42, 0.58, 0.32, 0.22, 0.12]
        ]
        wave.samples = shapes[max(0, min(shapes.count - 1, number - 1))]
        wave.color = glow
        wave.setNeedsDisplay()
        surface.colors = pressed ? StudioPadView.pressedColors : StudioPadView.idleColors
        let metal = UIColor(red: 0.70, green: 0.72, blue: 0.75, alpha: 1)
        layer.borderColor = (pressed || selected ? glow : metal).withAlphaComponent(pressed || selected ? 0.95 : 0.45).cgColor
        layer.borderWidth = pressed || selected ? 2 : 1.2
        transform = pressed ? CGAffineTransform(scaleX: 0.985, y: 0.985) : .identity
        alpha = muted ? 0.45 : 1
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        surface.frame = bounds
    }

    private static let idleColors: [CGColor] = [
        UIColor(red: 0.133, green: 0.141, blue: 0.165, alpha: 1).cgColor,
        UIColor(red: 0.082, green: 0.086, blue: 0.106, alpha: 1).cgColor,
        UIColor(red: 0.059, green: 0.063, blue: 0.078, alpha: 1).cgColor,
        UIColor(red: 0.075, green: 0.078, blue: 0.098, alpha: 1).cgColor
    ]
    private static let pressedColors: [CGColor] = [
        UIColor(red: 0.067, green: 0.071, blue: 0.086, alpha: 1).cgColor,
        UIColor(red: 0.094, green: 0.102, blue: 0.125, alpha: 1).cgColor
    ]

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let y = 1 - Float(touch.location(in: self).y / max(1, bounds.height))
        onPress?(max(0.35, min(1, y)))
        haptic.impactOccurred()
    }
}

#elseif os(macOS)
/// Mac pads — DragGesture plays on press; long-press opens hold via duration.
private struct StudioPad: View {
    var title: String
    var number: Int
    var tint: Color
    var selected: Bool
    var muted: Bool
    var pressed: Bool
    var onPress: (Float) -> Void
    var onHold: () -> Void
    @State private var armed = false
    @State private var holdTask: Task<Void, Never>?

    private var samples: [CGFloat] {
        let shapes: [[CGFloat]] = [
            [0.12, 0.85, 0.55, 0.92, 0.45, 0.78, 0.35, 0.62, 0.28, 0.44, 0.22, 0.30, 0.16, 0.12],
            [0.18, 0.48, 0.95, 0.72, 0.88, 0.64, 0.76, 0.52, 0.60, 0.42, 0.36, 0.25, 0.18, 0.10],
            [0.08, 0.32, 0.98, 0.60, 0.82, 0.48, 0.65, 0.36, 0.42, 0.26, 0.20, 0.14, 0.10, 0.06],
            [0.06, 0.92, 0.28, 0.64, 0.22, 0.45, 0.18, 0.30, 0.14, 0.20, 0.10, 0.12, 0.08, 0.05],
            [0.06, 0.24, 0.72, 0.94, 0.54, 0.84, 0.44, 0.66, 0.34, 0.46, 0.26, 0.22, 0.14, 0.08],
            [0.12, 0.60, 0.96, 0.78, 0.90, 0.70, 0.82, 0.60, 0.64, 0.48, 0.38, 0.28, 0.18, 0.12],
            [0.08, 0.38, 0.96, 0.56, 0.76, 0.42, 0.58, 0.32, 0.38, 0.24, 0.18, 0.12, 0.08, 0.06],
            [0.16, 0.54, 0.86, 0.62, 0.90, 0.58, 0.82, 0.50, 0.72, 0.42, 0.58, 0.32, 0.22, 0.12]
        ]
        return shapes[max(0, min(shapes.count - 1, number - 1))]
    }

    var body: some View {
        let border = (pressed || selected || armed) ? tint.opacity(0.95) : Color(red: 0.70, green: 0.72, blue: 0.75).opacity(0.45)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(muted ? "\(number) M" : "\(number)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
                Spacer(minLength: 0)
                Text("KEY \(number)")
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .foregroundStyle(tint.opacity(0.85))
            }
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                ForEach(Array(samples.enumerated()), id: \.offset) { _, sample in
                    Capsule()
                        .fill(tint)
                        .frame(width: 2, height: max(3, 30 * sample))
                }
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: (pressed || armed)
                    ? [Color(red: 0.067, green: 0.071, blue: 0.086), Color(red: 0.094, green: 0.102, blue: 0.125)]
                    : [Color(red: 0.133, green: 0.141, blue: 0.165), Color(red: 0.082, green: 0.086, blue: 0.106), Color(red: 0.059, green: 0.063, blue: 0.078)],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(border, lineWidth: pressed || selected || armed ? 2 : 1.2)
        )
        .scaleEffect(pressed || armed ? 0.985 : 1)
        .opacity(muted ? 0.45 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if armed == false {
                        armed = true
                        let y = 1 - Float(value.startLocation.y / max(1, 120))
                        onPress(max(0.35, min(1, y.isFinite ? y : 0.9)))
                        holdTask?.cancel()
                        holdTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 450_000_000)
                            guard Task.isCancelled == false, armed else { return }
                            onHold()
                        }
                    }
                }
                .onEnded { _ in
                    holdTask?.cancel()
                    holdTask = nil
                    armed = false
                }
        )
    }
}
#endif

private struct PadTransportButton: View {
    var icon: String
    var glow: Color
    var active: Bool
    var action: () -> Void

    var body: some View {
        HardwareClick(action: action) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "2A2E36"), RMC136CTheme.wellDark], center: .center, startRadius: 2, endRadius: 20))
                    .frame(width: 36, height: 36)
                    .overlay(Circle().stroke(active ? glow : glow.opacity(0.45), lineWidth: 1.5))
                    // Fixed shadow radius — active glow used to resize the hit target every play toggle.
                    .shadow(color: glow.opacity(active ? 0.55 : 0.25), radius: 4)
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(active ? glow : .white.opacity(0.85))
            }
            .frame(width: 36, height: 36)
        }
        .transaction { $0.animation = nil }
    }
}

private struct PadSpectrum: View {
    var level: Double
    private let bars: [(CGFloat, String)] = [
        (0.3, "4CC9F0"), (0.6, "4CC9F0"), (0.85, "9B5DE5"), (0.5, "9B5DE5"), (0.95, "E63946"),
        (0.7, "E86A33"), (0.8, "E9C46A"), (0.6, "52B788"), (0.9, "2EC4B6"), (0.55, "3A86FF"),
        (0.75, "4CC9F0"), (0.4, "9B5DE5"), (0.65, "52B788"), (0.35, "E9C46A"), (0.25, "4CC9F0")
    ]

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(bars.indices, id: \.self) { index in
                Capsule()
                    .fill(Color(hex: bars[index].1))
                    .frame(width: 2.5, height: max(CGFloat(4), bars[index].0 * 66 * (0.35 + CGFloat(level))))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CompactSideStrip: View {
    var title: String
    var name: String
    var tint: Color
    var db: Double
    var meter: MeterState
    var muted: Bool
    var pan: Double = 0
    /// Mini channel: volume + EQ + compression only.
    var eqPoints: [Double] = [0.5, 0.5, 0.5, 0.5, 0.5]
    var threshold: Double = 0.45
    var onEQ: (([Double]) -> Void)? = nil
    var onThreshold: ((Double) -> Void)? = nil
    var onClose: () -> Void
    var onMute: () -> Void
    var onDb: (Double) -> Void
    var onPan: ((Double) -> Void)? = nil

    var body: some View {
        GeometryReader { geo in
            let topModules: CGFloat = 168
            let muteH: CGFloat = 28
            let panSpace: CGFloat = onPan == nil ? 0 : 56
            let travel = max(64, geo.size.height - topModules - muteH - panSpace - 28)
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(tint)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .coachButtonLayer(2_000)
                }
                Text(name)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                MiniEQGraph(
                    points: Binding(
                        get: { eqPoints },
                        set: { onEQ?($0) }
                    ),
                    accent: tint,
                    height: 44
                )
                .frame(height: 48)
                .coachFaderLayer()

                HStack(spacing: 6) {
                    DynamicsGraph(
                        threshold: Binding(
                            get: { threshold },
                            set: { onThreshold?($0) }
                        ),
                        accent: tint
                    )
                    .frame(height: 40)
                    Text("COMP")
                        .font(.system(size: 8, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .coachFaderLayer()

                StudioFader(db: db, color: tint, meter: meter, travelOverride: travel, onChange: onDb)
                    .frame(maxWidth: .infinity)
                    .coachFaderLayer()

                Button(muted ? "MUTED" : "MUTE", action: onMute)
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundStyle(muted ? .black : .white.opacity(0.7))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(muted ? tint : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                    .buttonStyle(.plain)
                    .coachButtonLayer(2_000)
                if let onPan {
                    PanKnob(pan: pan, color: tint, onChange: onPan)
                        .coachFaderLayer()
                }
            }
            .padding(10)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: "14161B"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(tint.opacity(0.45), lineWidth: 1))
    }
}

private struct PadPanSlider: View {
    @Binding var value: Double
    var accent: Color

    var body: some View {
        GeometryReader { geo in
            let thumb = CGFloat((value + 1) / 2) * (geo.size.width - 18) + 9
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: "07080A")).frame(height: 5)
                Capsule().fill(accent).frame(width: thumb, height: 5)
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(hex: "E2E6EC"), Color(hex: "8D95A0")], startPoint: .top, endPoint: .bottom))
                    .frame(width: 18, height: 14)
                    .overlay(Rectangle().fill(Color.black).frame(width: 1.5, height: 8))
                    .position(x: thumb, y: geo.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let next = min(1, max(0, drag.location.x / geo.size.width))
                value = next * 2 - 1
            })
        }
        .frame(height: 18)
    }
}

private struct PadMetalButton: View {
    var label: String
    var on: Bool
    var active: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(on ? active : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(LinearGradient(colors: [Color(hex: "343942"), Color(hex: "1C1F24")], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(on ? active : .white.opacity(0.15), lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
    }
}

private struct PadVerticalFader: View {
    @Binding var value: Double
    var accent: Color

    var body: some View {
        GeometryReader { geo in
            let thumbY = CGFloat(1 - value) * (geo.size.height - 26) + 13
            ZStack {
                Capsule().fill(Color(hex: "050607")).frame(width: 4, height: geo.size.height - 10)
                RoundedRectangle(cornerRadius: 4)
                    .fill(LinearGradient(colors: [Color(hex: "D8DEE6"), Color(hex: "6E7682"), Color(hex: "B8C0CC")], startPoint: .top, endPoint: .bottom))
                    .frame(width: 30, height: 22)
                    .overlay(Rectangle().fill(accent).frame(height: 2.5))
                    .position(x: geo.size.width / 2, y: thumbY)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                value = 1 - min(1, max(0, drag.location.y / geo.size.height))
            })
        }
    }
}

private struct PadArcKnob: View {
    var index: Int
    @Binding var decibels: Double
    var color: Color
    @State private var origin: Double?

    private var fill: Double {
        let span = CoachFormat.gainCeilingDb - CoachFormat.gainFloorDb
        return min(1, max(0, (decibels - CoachFormat.gainFloorDb) / span))
    }

    private var pointer: Double {
        if decibels >= 0 { return min(126, decibels / CoachFormat.gainCeilingDb * 126) }
        return max(-126, decibels / abs(CoachFormat.gainFloorDb) * 126)
    }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(.white.opacity(0.12), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(90))
                Circle()
                    .trim(from: 0.15, to: 0.15 + 0.70 * fill)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(90))
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "2D323A"), Color(hex: "121418")], center: .topLeading, startRadius: 2, endRadius: 16))
                    .padding(5)
                Rectangle()
                    .fill(.white)
                    .frame(width: 1.5, height: 6)
                    .offset(y: -7)
                    .rotationEffect(.degrees(pointer))
            }
            .frame(width: 34, height: 34)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if origin == nil { origin = decibels }
                        decibels = min(CoachFormat.gainCeilingDb, max(CoachFormat.gainFloorDb, (origin ?? decibels) - Double(drag.translation.height) * 0.35))
                    }
                    .onEnded { _ in origin = nil }
            )
            Text(decibels > 0.05 ? String(format: "+%.1f", decibels) : String(format: "%.1f", decibels))
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Pad \(index) \(String(format: "%.1f", decibels)) decibels")
    }
}
