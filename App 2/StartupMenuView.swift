import SwiftUI

/// RMPAD start-menu hub — hardware-glass look wired to CoachStore session actions.
struct StartupMenuView: View {
    @Environment(CoachStore.self) private var store
    @State private var selectedTab: StartupWorkspaceTab = .newProject
    @State private var projectName: String = "Untitled Project"
    @State private var tempo: Double = 142
    @State private var selectedKey: String = "F Min"
    @State private var timeSignature: String = "4/4"
    @State private var sampleRate: String = "48 kHz"
    @State private var bitFormat: String = "24-Bit Stereo"
    @State private var tapTimes: [Date] = []
    @State private var tapFlash = false
    @State private var statusMessage: String?

    private let keys = [
        "C Min", "C# Min", "D Min", "Eb Min", "E Min", "F Min", "F# Min", "G Min", "A Min",
        "C Maj", "F Maj", "G Maj", "A Maj", "D Maj"
    ]

    private let tutorials: [StartupTutorialItem] = [
        .init(title: "Getting Started\nwith RMPAD", icon: "square.grid.3x3.fill", accent: RMPADTheme.amber),
        .init(title: "Arrangement &\nBeats Walkthrough", icon: "waveform.path.ecg", accent: RMPADTheme.cyan),
        .init(title: "Using Pad Hub &\nVIBE", icon: "slider.vertical.3", accent: Color.purple),
        .init(title: "Audio Routing\nBasics", icon: "arrow.triangle.branch", accent: RMPADTheme.green)
    ]

    private let tips: [StartupTipItem] = [
        .init(icon: "doc.badge.plus", text: "Create or open projects to start arranging beats."),
        .init(icon: "slider.vertical.3", text: "VIBE is vertical and sits beside the master fader."),
        .init(icon: "folder", text: "Load Sound Bank kits directly from the browser."),
        .init(icon: "sidebar.right", text: "Close the RMPad console anytime to reveal full arrangement.")
    ]

    private let soundPacks: [StartupSoundPack] = [
        .init(
            assetName: "SOund",
            title: "SOUND BANK",
            subtitle: "RMC",
            tagline: "BREACH THE FREQUENCY",
            primaryColor: Color(red: 0.25, green: 0.56, blue: 1.0),
            secondaryColor: Color(red: 0.55, green: 0.25, blue: 0.98),
            waveformColors: [.cyan, .blue, .purple, .pink]
        ),
        .init(
            assetName: "loops",
            title: "LOOPS",
            subtitle: "RMC",
            tagline: "BREACH THE FREQUENCY",
            primaryColor: Color(red: 0.22, green: 0.92, blue: 0.56),
            secondaryColor: Color(red: 0.95, green: 0.55, blue: 0.12),
            waveformColors: [.green, .yellow, .orange, .red]
        ),
        .init(
            assetName: "hh",
            title: "HIP HOP",
            subtitle: "RMC",
            tagline: "PREMIUM HIP HOP",
            primaryColor: Color(red: 0.98, green: 0.34, blue: 0.22),
            secondaryColor: Color(red: 0.95, green: 0.65, blue: 0.18),
            waveformColors: [.red, .orange, .yellow, .orange]
        )
    ]

    var body: some View {
        GeometryReader { geo in
            let narrow = geo.size.width < 900
            let titleSize: CGFloat = narrow ? 26 : 34
            VStack(spacing: 0) {
                StartupTopNavBar(
                    bpm: tempo,
                    timeSignature: timeSignature,
                    musicalKey: selectedKey,
                    onTutorials: { showToast("Tutorials panel is on the left") },
                    onNews: { showToast("Guide tips are on the right") }
                )

                Group {
                    if narrow {
                        // Phone / compact: one scroll column — no fixed side rails that overflow.
                        ScrollView(.vertical, showsIndicators: true) {
                            VStack(alignment: .leading, spacing: 14) {
                                workspaceTabs
                                brandTitle(size: titleSize)
                                tabContent
                                StartupLeftSidebar(tutorials: tutorials)
                                    .frame(maxWidth: .infinity)
                                StartupRightSidebar(tips: tips)
                                    .frame(maxWidth: .infinity)
                                statusChip
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(RMPADTheme.bgDeep)
                    } else {
                        HStack(spacing: 0) {
                            StartupLeftSidebar(tutorials: tutorials)
                                .frame(width: min(210, geo.size.width * 0.2))

                            Rectangle().fill(RMPADTheme.borderSubtle).frame(width: 1)

                            ScrollView(.vertical, showsIndicators: false) {
                                VStack(alignment: .leading, spacing: 18) {
                                    workspaceTabs
                                    brandTitle(size: titleSize)
                                    tabContent
                                    statusChip
                                }
                                .padding(20)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(RMPADTheme.bgDeep)

                            Rectangle().fill(RMPADTheme.borderSubtle).frame(width: 1)

                            StartupRightSidebar(tips: tips)
                                .frame(width: min(215, geo.size.width * 0.2))
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

                Rectangle().fill(RMPADTheme.borderSubtle).frame(height: 1)
                StartupBottomStatusBar()
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RMPADTheme.bgDeep)
        .clipped()
        .onAppear {
            if projectName.isEmpty || projectName == "Untitled Project" {
                projectName = store.songTitle.isEmpty ? "Untitled Project" : store.songTitle
            }
            tempo = Double(min(240, max(40, store.bpm)))
            selectedKey = "\(store.tuneKey) \(store.tuneScale == "Minor" ? "Min" : "Maj")"
        }
    }

    private var workspaceTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(StartupWorkspaceTab.allCases) { tab in
                    StartupTabPill(
                        title: tab.rawValue,
                        isSelected: selectedTab == tab
                    ) {
                        withAnimation(.easeInOut(duration: 0.18)) { selectedTab = tab }
                    }
                }
            }
        }
    }

    private func brandTitle(size: CGFloat) -> some View {
        HStack(spacing: 8) {
            Text("RMC136C")
                .font(.system(size: size, weight: .black, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.white, Color(white: 0.78)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            Text("Audio")
                .font(.system(size: size, weight: .black, design: .rounded))
                .foregroundStyle(RMPADTheme.titleAmberGradient)
                .shadow(color: RMPADTheme.amber.opacity(0.45), radius: 10)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .newProject:
            newProjectCard
            soundBankSection
        case .openProject:
            projectListCard(title: "OPEN PROJECT", empty: "Saved projects show up here.") {
                ForEach(store.projects) { project in
                    projectRow(project) { store.loadProject(project) }
                }
            }
        case .templates:
            projectListCard(title: "TEMPLATES", empty: "Templates you save will start new sessions from here.") {
                Button {
                    store.saveCurrentAsTemplate()
                    showToast("Saved current session as template")
                } label: {
                    Text("Save Current Session as Template")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.black.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(RMPADTheme.amberGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                ForEach(store.sessionTemplates) { template in
                    projectRow(template) { store.startFromTemplate(template) }
                }
            }
        case .recentProjects:
            projectListCard(title: "RECENT PROJECTS", empty: "Projects you open will be listed here, newest first.") {
                ForEach(store.projects.sorted { $0.updatedAt > $1.updatedAt }) { project in
                    projectRow(project) { store.loadProject(project) }
                }
            }
        }
    }

    @ViewBuilder
    private var statusChip: some View {
        if let statusMessage {
            Text(statusMessage)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(RMPADTheme.cyan)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(RMPADTheme.cyan.opacity(0.12))
                .clipShape(Capsule())
                .transition(.opacity)
        }
    }

    private var newProjectCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("NEW PROJECT")
                .font(.system(size: 11.5, weight: .heavy))
                .tracking(0.8)
                .foregroundStyle(RMPADTheme.cyan)

            VStack(alignment: .leading, spacing: 6) {
                Text("Project name")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
                HStack {
                    TextField("Untitled Project", text: $projectName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white)
                    Spacer(minLength: 0)
                    Button { selectedTab = .recentProjects } label: {
                        Image(systemName: "clock").foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    Button { selectedTab = .openProject } label: {
                        Image(systemName: "folder").foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RMPADTheme.bgInput)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(RMPADTheme.borderHighlight, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("TEMPO")
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.55))
                HStack(spacing: 12) {
                    StartupTempoRulerSlider(value: $tempo, range: 40...240)
                        .frame(height: 52)
                    Button(action: handleTapTempo) {
                        VStack(spacing: 3) {
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 15, weight: .bold))
                            Text("TAP\nTEMPO")
                                .font(.system(size: 9.5, weight: .black))
                                .multilineTextAlignment(.center)
                        }
                        .foregroundStyle(.black.opacity(0.88))
                        .frame(width: 58, height: 52)
                        .background(RMPADTheme.amberGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .shadow(color: RMPADTheme.amber.opacity(tapFlash ? 0.85 : 0.35), radius: tapFlash ? 14 : 6)
                        .scaleEffect(tapFlash ? 0.96 : 1.0)
                    }
                    .buttonStyle(.plain)
                }
                Text("Drag left or right")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.42))
            }

            HStack(spacing: 10) {
                Menu {
                    ForEach(keys, id: \.self) { key in
                        Button(key) { selectedKey = key }
                    }
                } label: {
                    StartupBadgePill(label: "Key:", value: selectedKey, showChevron: true)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button { timeSignature = timeSignature == "4/4" ? "3/4" : "4/4" } label: {
                    StartupBadgePill(label: "Time Signature:", value: timeSignature, showChevron: false)
                }
                .buttonStyle(.plain)

                StartupBadgePill(label: "Sample Rate:", value: sampleRate, showChevron: false)
                StartupBadgePill(label: "Format:", value: bitFormat, showChevron: false)
                Spacer(minLength: 0)
            }

            HStack(spacing: 12) {
                Button(action: launchBlank) {
                    HStack(spacing: 7) {
                        Image(systemName: "plus.circle").font(.system(size: 14, weight: .semibold))
                        Text("Create Blank Project").font(.system(size: 13.5, weight: .bold))
                    }
                    .foregroundStyle(.black.opacity(0.9))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(RMPADTheme.amberGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .shadow(color: RMPADTheme.amber.opacity(0.45), radius: 10, y: 2)
                }
                .buttonStyle(.plain)

                Button { selectedTab = .openProject } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "folder").font(.system(size: 13, weight: .semibold))
                        Text("Open Project...").font(.system(size: 13.5, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.08))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.18), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            .padding(.top, 2)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(RMPADTheme.bgPanel)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(
                    LinearGradient(
                        colors: [RMPADTheme.cyan.opacity(0.28), RMPADTheme.borderSubtle],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }

    private var soundBankSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("RMC136c Sound Bank and Kits")
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(RMPADTheme.amber)
            HStack(spacing: 14) {
                ForEach(soundPacks) { pack in
                    StartupSoundPackCard(pack: pack) { action in
                        showToast("\(action): \(pack.subtitle) \(pack.title)")
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    private func projectListCard<Content: View>(
        title: String,
        empty: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 11.5, weight: .heavy))
                .tracking(0.8)
                .foregroundStyle(RMPADTheme.cyan)
            let built = content()
            built
            if title == "OPEN PROJECT", store.projects.isEmpty {
                Text(empty).font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
            }
            if title == "TEMPLATES", store.sessionTemplates.isEmpty {
                Text(empty).font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
            }
            if title == "RECENT PROJECTS", store.projects.isEmpty {
                Text(empty).font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RMPADTheme.bgPanel)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(RMPADTheme.borderSubtle, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func projectRow(_ project: ProjectBundle, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(project.title)
                        .font(.system(size: 13, weight: .bold))
                        .lineLimit(1)
                    Text("\(project.bpm) BPM  •  \(project.key) \(project.scale == "Minor" ? "Min" : project.scale)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer(minLength: 0)
                Text(project.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .foregroundStyle(.white)
            .padding(10)
            .background(Color.white.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func launchBlank() {
        let root = selectedKey.split(separator: " ").first.map(String.init) ?? "F"
        let scale = selectedKey.localizedCaseInsensitiveContains("maj") ? "Major" : "Minor"
        store.pendingSessionTitle = projectName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Untitled"
            : projectName
        store.pendingSessionBPM = Int(tempo)
        store.pendingSessionKey = root
        store.pendingSessionScale = scale
        store.startNewFile()
        showToast("Created blank project '\(store.pendingSessionTitle ?? projectName)' at \(Int(tempo)) BPM")
    }

    private func handleTapTempo() {
        let now = Date()
        tapTimes = tapTimes.filter { now.timeIntervalSince($0) < 2.5 }
        tapTimes.append(now)
        if tapTimes.count >= 2 {
            var intervals: [TimeInterval] = []
            for i in 1..<tapTimes.count {
                intervals.append(tapTimes[i].timeIntervalSince(tapTimes[i - 1]))
            }
            let avg = intervals.reduce(0, +) / Double(intervals.count)
            if avg > 0 {
                tempo = min(240, max(40, (60.0 / avg).rounded()))
            }
        }
        withAnimation(.easeOut(duration: 0.12)) { tapFlash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeIn(duration: 0.18)) { tapFlash = false }
        }
    }

    private func showToast(_ text: String) {
        withAnimation { statusMessage = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            withAnimation {
                if statusMessage == text { statusMessage = nil }
            }
        }
    }
}

// MARK: - Chrome pieces

struct StartupTopNavBar: View {
    let bpm: Double
    let timeSignature: String
    let musicalKey: String
    var onTutorials: () -> Void = {}
    var onNews: () -> Void = {}

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                Circle()
                    .fill(RMPADTheme.amber)
                    .frame(width: 9, height: 9)
                    .shadow(color: RMPADTheme.amber, radius: 6)
                Text("RMPAD")
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Ramped Studio • Next-Gen Pad Hub")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Text("\(String(format: "%.1f", bpm)) BPM • 48 kHz / 24-Bit • \(timeSignature) • \(musicalKey)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
            }
            HStack(spacing: 2) {
                ForEach(0..<14, id: \.self) { idx in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(idx < 6 ? RMPADTheme.green : (idx < 10 ? RMPADTheme.amber : RMPADTheme.redAccent.opacity(0.45)))
                        .frame(width: 2.5, height: 9)
                }
            }
            .padding(.leading, 8)
            Text("CPU 12%")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
            HStack(spacing: 4) {
                Image(systemName: "speaker.wave.2.fill").font(.system(size: 10))
                Text("Audio Driver: CoreAudio").font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(.white.opacity(0.55))
            Spacer(minLength: 0)
            Button("Tutorials", action: onTutorials)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(.black.opacity(0.9))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(RMPADTheme.amberGradient)
                .clipShape(Capsule())
                .buttonStyle(.plain)
            Button("News", action: onNews)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(.black.opacity(0.9))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(RMPADTheme.cyanGradient)
                .clipShape(Capsule())
                .buttonStyle(.plain)
            Image(systemName: "person").foregroundStyle(.white.opacity(0.7))
            Image(systemName: "gearshape").foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
        .background(Color(red: 0.045, green: 0.055, blue: 0.072))
        .overlay(Rectangle().fill(RMPADTheme.borderSubtle).frame(height: 1), alignment: .bottom)
    }
}

struct StartupLeftSidebar: View {
    let tutorials: [StartupTutorialItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.14, green: 0.22, blue: 0.34), Color(red: 0.06, green: 0.08, blue: 0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image("RMC136C")
                    .resizable()
                    .scaledToFill()
                    .opacity(0.35)
                    .clipped()
                VStack(alignment: .leading, spacing: 4) {
                    Text("RMC136C TOOL")
                        .font(.system(size: 12.5, weight: .black))
                        .foregroundStyle(.white)
                    Text("AUDIO DAW SOFTWARE")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(RMPADTheme.cyan)
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        ForEach(0..<8, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(i % 2 == 0 ? RMPADTheme.amber.opacity(0.8) : RMPADTheme.cyan.opacity(0.75))
                                .frame(height: CGFloat(10 + (i % 4) * 5))
                        }
                    }
                }
                .padding(10)
            }
            .frame(height: 105)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(RMPADTheme.borderHighlight, lineWidth: 1))

            Text("TUTORIALS & QUICK START")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.white.opacity(0.5))

            VStack(spacing: 12) {
                ForEach(tutorials) { item in
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(item.accent.opacity(0.18))
                                .frame(width: 52, height: 38)
                            Image(systemName: item.icon)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(item.accent)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(item.accent.opacity(0.35), lineWidth: 0.8))
                        Text(item.title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineSpacing(2)
                        Spacer(minLength: 0)
                    }
                    Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color(red: 0.065, green: 0.078, blue: 0.100))
    }
}

struct StartupRightSidebar: View {
    let tips: [StartupTipItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 4) {
                Text("RMC136C TOOL")
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(.white)
                Text("AUDIO DAW SOFTWARE")
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.9)
                    .foregroundStyle(RMPADTheme.cyan)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.09, green: 0.13, blue: 0.18), Color(red: 0.06, green: 0.08, blue: 0.11)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(RMPADTheme.borderHighlight, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 14) {
                Text("GUIDE & QUICK TIPS")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.5))
                ForEach(tips) { tip in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: tip.icon)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.5))
                            .frame(width: 18)
                        Text(tip.text)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineSpacing(2.5)
                    }
                }
            }
            .padding(14)
            .background(RMPADTheme.bgPanel)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(RMPADTheme.borderSubtle, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color(red: 0.065, green: 0.078, blue: 0.100))
    }
}

struct StartupTempoRulerSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let progress = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            let knobX = max(12, min(width - 12, progress * width))
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(RMPADTheme.bgInput)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(RMPADTheme.borderHighlight, lineWidth: 1))
                Rectangle()
                    .fill(Color.white.opacity(0.18))
                    .frame(height: 1.5)
                    .padding(.horizontal, 12)
                HStack(spacing: 0) {
                    ForEach(0..<41, id: \.self) { i in
                        Rectangle()
                            .fill(Color.white.opacity(i % 5 == 0 ? 0.35 : 0.14))
                            .frame(width: 1, height: i % 10 == 0 ? 22 : (i % 5 == 0 ? 15 : 9))
                        if i < 40 { Spacer(minLength: 0) }
                    }
                }
                .padding(.horizontal, 12)
                Capsule()
                    .fill(LinearGradient(colors: [.white, Color(white: 0.55)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 8, height: 26)
                    .shadow(color: .black.opacity(0.6), radius: 4)
                    .position(x: knobX, y: geo.size.height / 2)
                Text("\(Int(value))")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 3)
                    .background(RMPADTheme.bgInput.opacity(0.92))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let pct = min(1, max(0, gesture.location.x / width))
                        value = (range.lowerBound + Double(pct) * (range.upperBound - range.lowerBound)).rounded()
                    }
            )
        }
    }
}

struct StartupSoundPackCard: View {
    let pack: StartupSoundPack
    let onAction: (String) -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.08, green: 0.09, blue: 0.12), Color(red: 0.04, green: 0.05, blue: 0.07)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            if let asset = pack.assetName {
                Image(asset)
                    .resizable()
                    .scaledToFill()
                    .opacity(0.22)
                    .clipped()
            }
            RadialGradient(
                colors: [pack.primaryColor.opacity(0.32), .clear],
                center: .center,
                startRadius: 8,
                endRadius: 130
            )
            VStack(spacing: 10) {
                HStack(spacing: 3) {
                    ForEach(0..<28, id: \.self) { i in
                        let h = CGFloat(6 + abs(sin(Double(i) * 0.7)) * 22)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(pack.waveformColors[i % pack.waveformColors.count].opacity(0.75))
                            .frame(width: 2.5, height: h)
                    }
                }
                .padding(.top, 18)
                VStack(spacing: 2) {
                    Text(pack.subtitle)
                        .font(.system(size: 32, weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [.white, Color(white: 0.65)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: pack.primaryColor.opacity(0.6), radius: 8)
                    Text(pack.title)
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [pack.primaryColor, pack.secondaryColor], startPoint: .leading, endPoint: .trailing))
                    Text("— \(pack.tagline) —")
                        .font(.system(size: 8.5, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    StartupPackActionButton(icon: "folder", title: "Load Kit") { onAction("Loaded") }
                    StartupPackActionButton(icon: "play.circle", title: "Preview Audio") { onAction("Previewing") }
                    StartupPackActionButton(icon: "safari", title: "Explore Pack") { onAction("Exploring") }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 215)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(pack.primaryColor.opacity(0.28), lineWidth: 1))
    }
}

struct StartupPackActionButton: View {
    let icon: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 9))
                Text(title).font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(Color.black.opacity(0.55))
            .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.8))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct StartupTabPill: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(isSelected ? .black.opacity(0.9) : .white.opacity(0.75))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isSelected ? AnyShapeStyle(RMPADTheme.amberGradient) : AnyShapeStyle(Color.white.opacity(0.06)))
                .clipShape(Capsule())
                .shadow(color: isSelected ? RMPADTheme.amber.opacity(0.45) : .clear, radius: 6)
        }
        .buttonStyle(.plain)
    }
}

struct StartupBadgePill: View {
    let label: String
    let value: String
    let showChevron: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(.white.opacity(0.6))
            Text(value)
                .foregroundStyle(RMPADTheme.cyan)
                .fontWeight(.bold)
            if showChevron {
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .font(.system(size: 11))
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.06))
        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.8))
        .clipShape(Capsule())
    }
}

struct StartupBottomStatusBar: View {
    var body: some View {
        HStack(spacing: 16) {
            Label("Disk Space: 37.8 GB", systemImage: "internaldrive")
            Label("Buffer Size: 128 samples", systemImage: "arrow.left.arrow.right")
            Spacer(minLength: 0)
            Label("Connected MIDI Devices: 2", systemImage: "pianokeys")
            Label("Audio Driver: CoreAudio", systemImage: "speaker.wave.2")
        }
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(.white.opacity(0.55))
        .padding(.horizontal, 14)
        .frame(height: 28)
        .background(Color(red: 0.045, green: 0.055, blue: 0.072))
    }
}
