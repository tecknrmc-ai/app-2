import AVFoundation
import AVKit
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct CoachProjectFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct SaveExporterHost: View {
    let store: CoachStore
    @State private var presented = false
    @State private var document: CoachProjectFile
    @State private var name: String

    init(store: CoachStore) {
        self.store = store
        _document = State(initialValue: CoachProjectFile(data: store.saveExportData))
        _name = State(initialValue: store.saveExportName)
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .fileExporter(
                isPresented: $presented,
                document: document,
                contentType: .json,
                defaultFilename: name
            ) { result in
                switch result {
                case .success(let url):
                    store.finishExternalSave(url)
                case .failure:
                    store.cancelExternalSave()
                }
            }
            .onAppear { presented = true }
    }
}

#if os(iOS)
private struct DesktopFullScreenChrome: UIViewControllerRepresentable {
    var on: Bool

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        guard controller.on != on else { return }
        controller.on = on
        controller.setNeedsUpdateOfHomeIndicatorAutoHidden()
        controller.setNeedsStatusBarAppearanceUpdate()
    }

    final class Controller: UIViewController {
        var on = false
        override var prefersStatusBarHidden: Bool { on }
        override var prefersHomeIndicatorAutoHidden: Bool { on }
        override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { on ? .all : [] }
    }
}
#endif

struct ContentView: View {
    @Bindable var store: CoachStore

    private var arrangementImportTypes: [UTType] {
        var types: [UTType] = [.audio, .wav, .mp3, .aiff, .mpeg4Audio]
        for ext in ["aif", "caf", "flac", "aac", "m4a", "mp4"] {
            if let type = UTType(filenameExtension: ext) { types.append(type) }
        }
        return types
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if !store.sessionOpen {
                LaunchFlow()
            } else if store.padSession {
                PadMenuSession()
            } else if store.padFull {
                SidewaysPad()
            } else if store.filmFull {
                FilmEditPage()
            } else if store.pianoFull {
                VStack(spacing: 0) {
                    SidewaysPiano()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                    if store.showPadArrangement {
                        PadArrangementStrip()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            } else if store.tab == .brands {
                framed { PhoneShell() }
            } else {
                StudioDeck()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .background(Color.coachBG.ignoresSafeArea())
            }
            if let toast = store.toast {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Text(toast)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.92))
                            .multilineTextAlignment(.trailing)
                            .lineLimit(2)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(red: 16/255, green: 20/255, blue: 30/255).opacity(0.94), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
                            .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                            .padding(.trailing, 16)
                            .padding(.bottom, 18)
                    }
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        #if os(iOS)
        .statusBarHidden(store.desktopFullScreen)
        .persistentSystemOverlays(store.desktopFullScreen ? .hidden : .automatic)
        .background(DesktopFullScreenChrome(on: store.desktopFullScreen))
        .animation(nil, value: store.desktopFullScreen)
        #endif
        .environment(store)
        .preferredColorScheme(.dark)
        #if os(macOS)
        .background(MacPlayKeys(store: store).allowsHitTesting(false))
        #endif
        .onChange(of: store.sessionOpen) { _, open in
            if open { store.warmStudioAudio() }
        }
        .onAppear {
            if store.sessionOpen { store.warmStudioAudio() }
        }
        .fileImporter(isPresented: $store.importing, allowedContentTypes: [.audio, .midi], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                store.importBeats(urls)
            }
        }
        // Arrangement Upload lives on the root so menus/sheets cannot dismiss the picker.
        .fileImporter(
            isPresented: $store.importingArrangement,
            allowedContentTypes: arrangementImportTypes,
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                store.importArrangementFiles(urls)
            } else {
                store.flash("Upload canceled")
            }
        }
        .fileImporter(isPresented: $store.importingStems, allowedContentTypes: [.audio, .movie, .midi], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                store.importStems(urls)
            }
        }
        .fileImporter(
            isPresented: $store.importingPadSound,
            allowedContentTypes: [.audio, .wav, .mp3, .aiff, .mpeg4Audio],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                store.importUserPadSounds(urls)
            }
        }
        .fileImporter(isPresented: $store.importingPlugin, allowedContentTypes: {
            var types: [UTType] = [.audio, .data, .package]
            for ext in ["sf2", "sf3", "component", "vst3", "vst", "appex"] {
                if let type = UTType(filenameExtension: ext) { types.append(type) }
            }
            return types
        }(), allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                store.importPlugins(urls)
            }
        }
        .coachFullCover(isPresented: $store.showProjects) {
            ProjectDrawer()
                .environment(store)
        }
        .sheet(isPresented: $store.showPlan) {
            PlanSheet()
                .environment(store)
        }
        .sheet(isPresented: $store.showXcode) {
            XcodeSheet()
                .environment(store)
        }
        .sheet(isPresented: $store.showTuner) {
            TunerSheet()
                .environment(store)
        }
        .sheet(item: $store.shareItem) { item in
            ActivityView(url: item.url)
                .environment(store)
                .coachPresentationDetents([.medium, .large])
        }
    }

    private func framed<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.coachBG.ignoresSafeArea())
    }
}

struct PhoneShell: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            SidewaysPad()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 0)
            tabBar
        }
        .foregroundStyle(.white)
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(CoachTab.allCases) { tab in
                Button {
                    store.open(tab)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 15, weight: .semibold))
                        Text(tab.label)
                            .font(.caption2.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(store.tab == tab ? Color.coachAmber : .white.opacity(0.38))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(Color.coachCard)
    }
}

#Preview {
    ContentView(store: CoachStore())
}

struct LaunchFlow: View {
    @Environment(CoachStore.self) private var store
    @State private var phase = LaunchIntro.played ? 3 : 0

    var body: some View {
        Group {
            if phase == 0 {
                StartupFilm(resource: "gemini_generated_video_b0ebd90e", ext: "MP4") { advance() }
            } else if phase == 1 {
                StartupFilm(resource: "RMC136_Start up_1", ext: "mov") { advance() }
            } else if phase == 2 {
                StartupFilm(resource: "PAd_2", ext: "MP4") { advance() }
            } else {
                launchMenu
            }
        }
    }

    private func advance() {
        phase += 1
        if phase >= 3 { LaunchIntro.played = true }
    }

    private var launchMenu: some View {
        StartupHub()
    }

struct StartupHub: View {
    @Environment(CoachStore.self) private var store
    @State private var page = "New Project"
    @State private var showTutorials = true
    @State private var showNews = true
    @State private var projectName = ""
    @State private var tempo = 124
    @State private var tempoText = "124"
    @State private var tempoDragStart: Int?
    @State private var tempoTaps: [Date] = []
    @FocusState private var tempoFocused: Bool
    @State private var keyName = "F Min"
    @State private var timeSig = "4/4"
    private let pages = ["New Project", "Open Project", "Templates", "Recent Projects"]
    private let keyChoices = ["C Min", "C# Min", "D Min", "D# Min", "E Min", "F Min", "F# Min", "G Min", "G# Min", "A Min", "A# Min", "B Min", "C Maj", "F Maj", "G Maj", "A Maj", "D Maj"]
    private let news: [(title: String, detail: String)] = [
        ("Project Hub", "New Project, Open Project, Templates, and Recent Projects now start every session from this screen."),
        ("Channel Strips", "Section titles open and close on click. VIBE is vertical, Auto Gain has its own row, and pan sits with the fader."),
        ("Mixer", "Strips stay on one row. Close the RMPad console when you want the arrangement mix to fill the page."),
        ("Instruments", "Tine and Reed electric pianos are built in. Load a SoundFont or an installed Audio Unit from the piano page.")
    ]

    var body: some View {
        ZStack {
            Color(red: 13/255, green: 17/255, blue: 26/255).ignoresSafeArea()
            VStack(spacing: 10) {
                header
                GeometryReader { geo in
                    let wide = geo.size.width > 980
                    let newsW: CGFloat = min(200, max(160, geo.size.width * 0.16))
                    let tutorialW: CGFloat = min(220, max(170, geo.size.width * 0.18))
                    if wide {
                        HStack(alignment: .top, spacing: 10) {
                            if showTutorials {
                                tutorialsCard
                                    .frame(width: tutorialW)
                                    .frame(maxHeight: .infinity, alignment: .top)
                                    .clipped()
                            }
                            projectCard
                                .frame(maxWidth: .infinity)
                                .frame(maxHeight: .infinity, alignment: .top)
                                .layoutPriority(1)
                                .clipped()
                            if showNews {
                                newsCard
                                    .frame(width: newsW)
                                    .frame(maxHeight: .infinity, alignment: .top)
                                    .clipped()
                            }
                        }
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        .clipped()
                    } else {
                        ScrollView {
                            VStack(spacing: 10) {
                                if showTutorials { tutorialsCard }
                                projectCard
                                if showNews { newsCard }
                            }
                            .frame(maxWidth: .infinity, alignment: .top)
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .onAppear {
            if projectName.isEmpty { projectName = store.songTitle }
            tempo = min(300, max(40, store.bpm))
            tempoText = "\(tempo)"
            keyName = "\(store.tuneKey) \(store.tuneScale == "Minor" ? "Min" : store.tuneScale)"
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(red: 242/255, green: 162/255, blue: 44/255))
                    .frame(width: 10, height: 10)
                    .shadow(color: Color(red: 242/255, green: 162/255, blue: 44/255).opacity(0.8), radius: 6)
                Text("RMPAD")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Ramped Studio • Next-Gen Pad Hub")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Text("\(String(format: "%.1f", Double(tempo))) BPM   •   48 kHz / 24-Bit   •   \(timeSig) • \(keyName)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.62))
            }
            Spacer(minLength: 8)
            HardwareClick { showTutorials.toggle() } label: {
                Text("Tutorials")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(showTutorials ? .black : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(showTutorials ? Color(red: 242/255, green: 162/255, blue: 44/255) : Color.white.opacity(0.08), in: Capsule())
            }
            HardwareClick { showNews.toggle() } label: {
                Text("News")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(showNews ? .black : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(showNews ? Color(red: 50/255, green: 215/255, blue: 120/255) : Color.white.opacity(0.08), in: Capsule())
            }
        }
        .foregroundStyle(.white)
    }

    private var tutorialsCard: some View {
        hubCard {
            VStack(alignment: .leading, spacing: 12) {
                Image("RMC136C")
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 148)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text("TUTORIALS")
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color(red: 242/255, green: 162/255, blue: 44/255))
                Text("Lessons for the studio will be added here.")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
                Text("This section stays open for arrangement, mixing, pads, and piano walkthroughs.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }

    private var projectCard: some View {
        hubCard {
            VStack(alignment: .leading, spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(pages, id: \.self) { item in
                            HardwareClick { page = item } label: {
                                Text(item)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(page == item ? .black : .white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(page == item ? Color(red: 242/255, green: 162/255, blue: 44/255) : Color.white.opacity(0.06), in: Capsule())
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(height: 32)
                ScrollView {
                    Group {
                        switch page {
                        case "Open Project": openProjectPage
                        case "Templates": templatesPage
                        case "Recent Projects": recentProjectsPage
                        default: newProjectPage
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var startFilm: some View {
        LoopFilm(resource: "Start", ext: "MP4")
            .frame(maxWidth: .infinity)
            .frame(height: 156)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var newProjectPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            startFilm
            Text("NEW PROJECT")
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color(red: 0/255, green: 191/255, blue: 222/255))
            Text("Project name")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
            TextField("Project name", text: $projectName)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .padding(8)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("TEMPO")
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                    TextField("BPM", text: $tempoText)
                        .coachNumberPad()
                        .focused($tempoFocused)
                        .font(.system(size: 22, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(red: 242/255, green: 162/255, blue: 44/255).opacity(0.7), lineWidth: 1))
                        .onSubmit { commitTempoText() }
                        .onChange(of: tempoFocused) { _, focused in
                            if focused == false { commitTempoText() }
                        }
                        .simultaneousGesture(tempoDrag)
                    Text("Drag up or down")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.4))
                }
                HardwareClick {
                    tapProjectTempo()
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "metronome")
                            .font(.system(size: 16, weight: .bold))
                        Text("TAP")
                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        Text("TEMPO")
                            .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    }
                    .foregroundStyle(.black)
                    .frame(width: 84, height: 72)
                    .background(Color(red: 242/255, green: 162/255, blue: 44/255), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            HStack(spacing: 8) {
                PressClick { cycleKey() } label: {
                    Text("Key  \(keyName)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Color.white.opacity(0.06), in: Capsule())
                }
                PressClick { timeSig = timeSig == "4/4" ? "3/4" : "4/4" } label: {
                    Text(timeSig)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .frame(width: 44, height: 24)
                        .background(Color(red: 0/255, green: 191/255, blue: 222/255), in: Capsule())
                }
            }
            PressClick { launchBlank() } label: {
                Text("Create Blank Project")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .frame(height: 28)
                    .background(
                        LinearGradient(colors: [Color(red: 242/255, green: 162/255, blue: 44/255), Color(red: 0/255, green: 191/255, blue: 222/255)], startPoint: .leading, endPoint: .trailing),
                        in: Capsule()
                    )
            }
            Text("RMC136c Sound Bank and Kits")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(red: 242/255, green: 162/255, blue: 44/255))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(["SOund", "loops", "hh", "fx", "NEF_sound", "TAM"], id: \.self) { name in
                        Image(name)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 560, height: 360)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
            .frame(height: 360)
        }
        .foregroundStyle(.white)
    }

    private var openProjectPage: some View {
        VStack(alignment: .leading, spacing: 8) {
            startFilm
            Text("OPEN PROJECT")
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color(red: 0/255, green: 191/255, blue: 222/255))
            if store.projects.isEmpty {
                emptyLine("Saved projects show up here.")
            } else {
                ForEach(store.projects) { project in
                    projectRow(project) { store.loadProject(project) }
                }
            }
        }
    }

    private var templatesPage: some View {
        VStack(alignment: .leading, spacing: 8) {
            startFilm
            Text("TEMPLATES")
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color(red: 0/255, green: 191/255, blue: 222/255))
            Button("Save Current Session as Template") { store.saveCurrentAsTemplate() }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(Color(red: 242/255, green: 162/255, blue: 44/255), in: Capsule())
            if store.sessionTemplates.isEmpty {
                emptyLine("Templates you save will start new sessions from here.")
            } else {
                ForEach(store.sessionTemplates) { template in
                    projectRow(template) { store.startFromTemplate(template) }
                }
            }
        }
    }

    private var recentProjectsPage: some View {
        VStack(alignment: .leading, spacing: 8) {
            startFilm
            Text("RECENT PROJECTS")
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color(red: 0/255, green: 191/255, blue: 222/255))
            let recent = store.projects.sorted { $0.updatedAt > $1.updatedAt }
            if recent.isEmpty {
                emptyLine("Projects you open will be listed here, newest first.")
            } else {
                ForEach(recent) { project in
                    projectRow(project) { store.loadProject(project) }
                }
            }
        }
    }

    private var newsCard: some View {
        hubCard {
            VStack(alignment: .leading, spacing: 10) {
                Image("BAnner")
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 96)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text("NEWS")
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color(red: 50/255, green: 215/255, blue: 120/255))
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(news, id: \.title) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                Text(item.detail)
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.62))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
            }
            .foregroundStyle(.white)
        }
    }

    private var tempoDrag: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                if tempoDragStart == nil { tempoDragStart = tempo }
                let delta = Int((-value.translation.height / 5).rounded())
                let next = min(300, max(40, (tempoDragStart ?? tempo) + delta))
                tempo = next
                tempoText = "\(next)"
            }
            .onEnded { _ in
                tempoDragStart = nil
                tempoFocused = false
            }
    }

    private func commitTempoText() {
        let digits = tempoText.filter(\.isNumber)
        if let value = Int(digits) {
            tempo = min(300, max(40, value))
        }
        tempoText = "\(tempo)"
    }

    private func tapProjectTempo() {
        let now = Date()
        tempoTaps.append(now)
        tempoTaps = tempoTaps.filter { now.timeIntervalSince($0) < 2.5 }
        guard tempoTaps.count >= 2 else { return }
        let intervals = zip(tempoTaps, tempoTaps.dropFirst()).map { $1.timeIntervalSince($0) }
        let average = intervals.reduce(0, +) / Double(intervals.count)
        guard average > 0.05 else { return }
        tempo = min(300, max(40, Int((60 / average).rounded())))
        tempoText = "\(tempo)"
    }

    private func cycleKey() {
        let current = keyChoices.firstIndex(of: keyName) ?? 0
        keyName = keyChoices[(current + 1) % keyChoices.count]
    }

    private var keyRoot: String {
        keyName.split(separator: " ").first.map(String.init) ?? "F"
    }

    private var keyScale: String {
        keyName.localizedCaseInsensitiveContains("maj") ? "Major" : "Minor"
    }

    private func projectRow(_ project: ProjectBundle, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(project.title)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .lineLimit(1)
                    Text("\(project.bpm) BPM  •  \(project.key) \(project.scale == "Minor" ? "Min" : project.scale)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                Text(project.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .foregroundStyle(.white)
            .padding(8)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func emptyLine(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(.white.opacity(0.45))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func launchBlank() {
        store.pendingSessionTitle = projectName.isEmpty ? "Untitled" : projectName
        store.pendingSessionBPM = tempo
        store.pendingSessionKey = keyRoot
        store.pendingSessionScale = keyScale
        store.startNewFile()
    }

    private func hubCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(red: 22/255, green: 28/255, blue: 38/255).opacity(0.7), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
            .clipped()
    }

}

    private func marquee(landscape: Bool) -> some View {
        VStack(spacing: 4) {
            Text("★ EST. STUDIO ★")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .tracking(1.6)
                .foregroundStyle(LaunchTheme.goldPale)
            Text("RMC136C")
                .font(.system(size: landscape ? 28 : 34, weight: .black, design: .serif))
                .tracking(2)
            Text("PRO AUDIO DAW")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .tracking(2.2)
            Text(store.songTitle.isEmpty ? "RM MUSIC STUDIO" : store.songTitle)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.62))
                .lineLimit(1)
        }
        .foregroundStyle(LaunchTheme.ivory)
        .frame(maxWidth: landscape ? 420 : .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 18)
        .background(LaunchTheme.glass.opacity(0.88), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    LinearGradient(colors: [LaunchTheme.goldBright, LaunchTheme.steel, LaunchTheme.laser], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
        )
        .shadow(color: LaunchTheme.gold.opacity(0.35), radius: 14, y: -2)
        .shadow(color: LaunchTheme.laser.opacity(0.28), radius: 14, y: 8)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func controls(landscape: Bool) -> some View {
        if landscape {
            HStack(spacing: 12) {
                heroButton(compact: true)
                tile("Projects", "folder.fill", LaunchTheme.gold) {
                    store.sanitizeProjects()
                    store.showProjects = true
                }
                tile("RMPad", "square.grid.2x2.fill", LaunchTheme.laser) {
                    store.startPadMenu()
                }
            }
            .frame(height: 68)
            .padding(.horizontal, 16)
        } else {
            VStack(spacing: 12) {
                heroButton(compact: false)
                    .frame(height: 76)
                HStack(spacing: 12) {
                    tile("Projects", "folder.fill", LaunchTheme.gold) {
                        store.sanitizeProjects()
                        store.showProjects = true
                    }
                    tile("RMPad", "square.grid.2x2.fill", LaunchTheme.laser) {
                        store.startPadMenu()
                    }
                }
                .frame(height: 138)
            }
            .padding(.horizontal, 16)
        }
    }

    private func heroButton(compact: Bool) -> some View {
        Button {
            store.startNewFile()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.system(size: compact ? 20 : 26, weight: .bold))
                    .foregroundStyle(LaunchTheme.rose)
                Text("Start New")
                    .font(.system(size: compact ? 16 : 19, weight: .bold, design: .serif))
                    .foregroundStyle(LaunchTheme.ivory)
                    .frame(maxWidth: .infinity)
                ZStack {
                    Circle().fill(LaunchTheme.laser.opacity(0.28))
                    Circle().stroke(LinearGradient(colors: [LaunchTheme.goldPale, LaunchTheme.laser], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    Image(systemName: "play.fill")
                        .font(.system(size: compact ? 11 : 13, weight: .bold))
                        .foregroundStyle(LaunchTheme.goldPale)
                }
                .frame(width: compact ? 28 : 34, height: compact ? 28 : 34)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RadialGradient(colors: [LaunchTheme.heroCenter, LaunchTheme.heroEdge], center: .center, startRadius: 8, endRadius: 220)
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(launchBevel(corner: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(LaunchPressStyle(accent: LaunchTheme.goldPale))
    }

    private func tile(_ title: String, _ symbol: String, _ accent: Color, action: @escaping () -> Void) -> some View {
        Button {
            action()
        } label: {
            VStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(accent)
                    .shadow(color: accent.opacity(0.65), radius: 6)
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(LaunchTheme.label)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                LinearGradient(colors: [LaunchTheme.tileTop, LaunchTheme.tileBottom], startPoint: .top, endPoint: .bottom)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(launchBevel(corner: 16, accent: accent))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(LaunchPressStyle(accent: accent))
    }

    private func launchBevel(corner: CGFloat, accent: Color = LaunchTheme.goldPale) -> some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .stroke(
                LinearGradient(colors: [accent, LaunchTheme.laser.opacity(0.85), LaunchTheme.steel], startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 1.2
            )
    }
}

private enum LaunchIntro {
    static var played = false
}

private enum LaunchTheme {
    static let obsidian = Color(red: 13/255, green: 13/255, blue: 20/255)
    static let glass = Color(red: 17/255, green: 17/255, blue: 25/255)
    static let gold = Color(red: 212/255, green: 175/255, blue: 55/255)
    static let goldBright = Color(red: 229/255, green: 193/255, blue: 88/255)
    static let goldPale = Color(red: 243/255, green: 208/255, blue: 107/255)
    static let laser = Color(red: 1, green: 0, blue: 51/255)
    static let steel = Color(red: 42/255, green: 42/255, blue: 53/255)
    static let ivory = Color(red: 245/255, green: 245/255, blue: 247/255)
    static let label = Color(red: 242/255, green: 242/255, blue: 245/255)
    static let rose = Color(red: 158/255, green: 90/255, blue: 99/255)
    static let tileTop = Color(red: 34/255, green: 34/255, blue: 44/255)
    static let tileBottom = Color(red: 16/255, green: 16/255, blue: 22/255)
    static let heroCenter = Color(red: 30/255, green: 12/255, blue: 18/255)
    static let heroEdge = Color(red: 18/255, green: 18/255, blue: 26/255)
}

private struct LaunchPressStyle: ButtonStyle {
    var accent: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .shadow(color: accent.opacity(configuration.isPressed ? 0.65 : 0.2), radius: configuration.isPressed ? 14 : 6)
            // Avoid animating the whole launch stack on macOS — that made clicks feel stuck.
            .animation(nil, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { PlatformHaptics.medium() }
            }
    }
}

private struct StartupFilm: View {
    var resource: String
    var ext: String
    var onFinish: () -> Void
    @State private var player: AVPlayer?
    @State private var finished = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let player {
                FilmLayer(player: player).ignoresSafeArea()
            }
            #if os(macOS)
            VStack {
                Spacer()
                Text("Click to continue")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.bottom, 24)
            }
            .allowsHitTesting(false)
            #endif
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .onAppear(perform: start)
        .onDisappear {
            player?.pause()
            player = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { note in
            guard let item = note.object as? AVPlayerItem, item == player?.currentItem else { return }
            finish()
        }
    }

    private func finish() {
        guard finished == false else { return }
        finished = true
        player?.pause()
        onFinish()
    }

    private func start() {
        guard player == nil else { return }
        // Try exact resource + common alternates (case / spelling of last intro clip).
        let candidates: [(String, String)] = [
            (resource, ext),
            (resource, ext.lowercased()),
            (resource, ext.uppercased()),
            (resource, "mp4"),
            (resource, "MP4"),
            (resource, "mov"),
            (resource, "MOV"),
            ("PAd_2", "MP4"),
            ("PAd_2", "mp4"),
            ("Pad_2", "MP4"),
            ("Pad_2", "mp4"),
            ("PAD_2", "MP4"),
        ]
        var url: URL?
        for (name, e) in candidates {
            if let found = Bundle.main.url(forResource: name, withExtension: e) {
                url = found
                break
            }
        }
        guard let url else {
            // Missing asset: skip this phase so launch continues.
            finish()
            return
        }
        let item = AVPlayerItem(url: url)
        let next = AVPlayer(playerItem: item)
        player = next
        next.play()
        // Fail-safe if the reel is silent, stalled, or zero-length.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 14_000_000_000)
            finish()
        }
    }
}

private struct LoopFilm: View {
    var resource: String
    var ext: String
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black
            if let player {
                FilmLayer(player: player)
            }
        }
        // Decorative hub reel — never compete with HardwareClick / hub controls for hits.
        .allowsHitTesting(false)
        .onAppear(perform: start)
        .onDisappear { player?.pause() }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { note in
            guard let item = note.object as? AVPlayerItem, item == player?.currentItem else { return }
            player?.seek(to: .zero)
            player?.play()
        }
    }

    private func start() {
        guard player == nil, let url = Bundle.main.url(forResource: resource, withExtension: ext) else { return }
        let next = AVPlayer(playerItem: AVPlayerItem(url: url))
        next.isMuted = true
        player = next
        next.play()
    }
}

#if os(iOS)
private struct FilmLayer: UIViewRepresentable {
    var player: AVPlayer

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {
        uiView.playerLayer.player = player
    }

    final class PlayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
#elseif os(macOS)
private struct FilmLayer: NSViewRepresentable {
    var player: AVPlayer

    func makeNSView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateNSView(_ nsView: PlayerView, context: Context) {
        nsView.playerLayer.player = player
    }

    final class PlayerView: NSView {
        let playerLayer = AVPlayerLayer()

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            layer?.addSublayer(playerLayer)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        // Pass clicks through so StartupFilm's onTapGesture and hub controls stay live.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            playerLayer.frame = bounds
        }
    }
}
#endif

/// RMPad from the startup menu. Full pad/piano page; arrangement sits below only when opened.
struct PadMenuSession: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        Group {
            if store.showSequencer == false, store.showPadGroupMixer {
                PadMixerPage()
            } else {
                VStack(spacing: 0) {
                    Group {
                        if store.showSequencer {
                            PadStepSequencer()
                        } else if store.pianoFull {
                            SidewaysPiano()
                        } else {
                            BeatPadView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(minHeight: 200)
                    .clipped()

                    if store.showSequencer == false, store.showPadArrangement {
                        PadArrangementStrip()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .background(Color.black.ignoresSafeArea())
    }
}

/// Full-page mixer opened from RMPad or piano. The pads stay off this screen.
struct PadMixerPage: View {
    @Environment(CoachStore.self) private var store
    @State private var showPageMenu = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                RMPadMenuButton(open: $showPageMenu)
                HardwareClick {
                    store.showPadGroupMixer = false
                    store.showPadArrangement = false
                } label: {
                    Label(store.pianoFull ? "Piano" : "RMPad", systemImage: "chevron.left")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.coachAmber, in: Capsule())
                }
                HardwareClick {
                    store.showPadGroupMixer = false
                    store.showPadArrangement = true
                } label: {
                    Text("Arrangement")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
                PageTransport()
                SessionPeakBar(full: true, onClear: { store.clearClips() })
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(red: 13/255, green: 17/255, blue: 26/255))
            .coachChromeLayer()
            RMCMixerConsoleView(scope: .padGroup)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .zIndex(0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RMCTheme.obsidian)
        .overlay(alignment: .topLeading) {
            if showPageMenu {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { showPageMenu = false }
                RMPadMenuPanel { showPageMenu = false }
                    .padding(.top, 52)
                    .padding(.leading, 10)
                    .coachButtonLayer(9_500)
            }
        }
        .onAppear {
            store.ensurePadTracks()
            store.ensurePianoTrack()
            store.warmStudioAudio()
            store.sync.attach(store)
        }
    }
}

struct PageTransport: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        let playing = store.playingBeatId != nil
        let recording = store.isRecording
        let clickOn = store.clickOn
        return HStack(spacing: 6) {
            transportButton("backward.end.fill", Color.coachAmber) { store.skipToStart() }
            transportButton(playing ? "pause.fill" : "play.fill", Color.coachAmber) { store.togglePadClock() }
            transportButton("stop.fill", Color.white.opacity(0.8)) { store.stopTransport(rewind: true) }
            transportButton("record.circle", recording ? Color.coachRose : Color.white.opacity(0.7)) { store.toggleRecord() }
            transportButton(clickOn ? "metronome.fill" : "metronome", clickOn ? Color.coachMint : Color.white.opacity(0.7)) { store.toggleClick() }
        }
        .transaction { $0.animation = nil }
    }

    private func transportButton(_ icon: String, _ tint: Color, action: @escaping () -> Void) -> some View {
        HardwareClick(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

/// Arrangement window that sits under the entire RMPad / piano page (never overlaid on pads).
struct PadArrangementStrip: View {
    @Environment(CoachStore.self) private var store
    @State private var zoom: CGFloat = 1
    @State private var pinchBase: CGFloat = 1
    @State private var fullGrid = false
    @State private var easy = false
    @State private var heldTrackID: String?
    @State private var lassoBox: CGRect?
    @State private var renamingID: String?
    @State private var renameDraft = ""

    var body: some View {
        VStack(spacing: 0) {
            header
            arrangementGrid
        }
        .frame(maxWidth: .infinity)
        .frame(height: 360)
        .simultaneousGesture(
            MagnificationGesture()
                .onChanged { value in
                    zoom = min(8, max(0.45, pinchBase * value))
                }
                .onEnded { _ in pinchBase = zoom }
        )
        .confirmationDialog("Track", isPresented: Binding(get: { heldTrackID != nil }, set: { if $0 == false { heldTrackID = nil } }), titleVisibility: .visible) {
            if let id = heldTrackID, let track = store.tracks.first(where: { $0.id == id }) {
                Button("Edit") { store.noteEditTrackID = id }
                Button("Duplicate") { store.duplicateLoop(trackID: id) }
                Button(track.mute ? "Unmute" : "Mute") { store.toggleArrangementMute(id) }
                if id != "trk-master" {
                    Button("Delete", role: .destructive) { store.deleteTrack(id) }
                }
            }
        }
        .sheet(isPresented: Binding(get: { store.noteEditTrackID != nil }, set: { if $0 == false { store.noteEditTrackID = nil } })) {
            NoteEditPage()
        }
        .onAppear {
            store.ensurePadTracks()
            store.padLanesOpen = true
        }
    }

    private var arrangementGrid: some View {
        ScrollView(.vertical, showsIndicators: true) {
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: rulerHeight)
                    ForEach(shownTracks) { track in
                        laneHeader(track)
                        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                    }
                }
                .frame(width: 118)
                ScrollView(.horizontal, showsIndicators: true) {
                    ZStack(alignment: .topLeading) {
                        VStack(spacing: 0) {
                            barRuler
                            ForEach(shownTracks) { track in
                                clipLane(track)
                                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                            }
                        }
                        gridLines
                        LivePlayheadLine(barWidth: barWidth, color: .coachAmber, lineWidth: 1.5, height: gridHeight)
                    }
                    .frame(width: gridWidth, height: gridHeight, alignment: .topLeading)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .coordinateSpace(name: "padArrange")
            .overlay {
                if store.arrangeTool == .lasso || lassoBox != nil {
                    padLassoLayer
                }
            }
        }
        .scrollDisabled(store.arrangeTool == .lasso || store.controlHeld)
        .background(Color.black.opacity(0.28))
    }

    private var padLassoLayer: some View {
        ZStack(alignment: .topLeading) {
            if store.arrangeTool == .lasso {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(padLasso)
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

    private var padLasso: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("padArrange"))
            .onChanged { value in
                let rect = CGRect(
                    x: min(value.startLocation.x, value.location.x),
                    y: min(value.startLocation.y, value.location.y),
                    width: abs(value.location.x - value.startLocation.x),
                    height: abs(value.location.y - value.startLocation.y)
                )
                lassoBox = rect
                var ids = Set<String>()
                var top = rulerHeight
                for track in shownTracks {
                    let height = trackStackHeight(track)
                    let bottom = top + height
                    if bottom >= rect.minY, top <= rect.maxY { ids.insert(track.id) }
                    top = bottom + 1
                }
                store.arrangeSelection = ids
                if let first = shownTracks.first(where: { ids.contains($0.id) }) {
                    store.selectedTrackId = first.id
                }
            }
            .onEnded { _ in lassoBox = nil }
    }

    private var barRuler: some View {
        VStack(alignment: .leading, spacing: 0) {
            SongSectionLane(barWidth: barWidth, bars: bars, originBar: 1)
            HStack(spacing: 0) {
                ForEach(1...bars, id: \.self) { bar in
                    Text("\(bar)")
                        .font(.system(size: 10, weight: bar % 4 == 1 ? .bold : .medium, design: .monospaced))
                        .foregroundStyle(bar % 4 == 1 ? Color.white.opacity(0.8) : Color.white.opacity(0.35))
                        .frame(width: barWidth, height: 18, alignment: .leading)
                        .padding(.leading, 3)
                }
            }
        }
        .frame(width: gridWidth, height: rulerHeight, alignment: .topLeading)
        .background(Color.white.opacity(0.04))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    store.seekArrangement(to: 1 + Double(value.location.x / max(barWidth, 1)))
                }
        )
    }

    private var gridLines: some View {
        Canvas { context, size in
            let divisions = fullGrid ? max(1, store.quantizeDivision ?? 4) : 1
            let steps = bars * divisions
            for step in 0...steps {
                let x = CGFloat(step) * (barWidth / CGFloat(divisions))
                var line = Path()
                line.move(to: CGPoint(x: x, y: 0))
                line.addLine(to: CGPoint(x: x, y: size.height))
                let barLine = step % divisions == 0
                let downbeat = barLine && (step / divisions) % 4 == 0
                context.stroke(line, with: .color(.white.opacity(downbeat ? 0.3 : barLine ? 0.16 : 0.07)), lineWidth: downbeat ? 1 : 0.5)
            }
        }
        .frame(width: gridWidth, height: gridHeight)
        .allowsHitTesting(false)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 6) {
            Text(padStripTitle)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    store.showPadArrangement = false
                    store.showPadGroupMixer = false
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "xmark")
                    Text(padStripCloseTitle)
                }
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.coachAmber, in: Capsule())
            }
            .buttonStyle(.plain)
            .help("Close and return to \(padStripCloseTitle)")
            PageTransport()
            Button {
                store.addSongSection(at: Int(store.playhead.rounded()), bars: 8)
            } label: {
                Text("Section")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.coachAmber, in: Capsule())
            }
            .buttonStyle(.plain)
            Button {
                easy.toggle()
                if easy { store.quantizeArrangement(division: store.quantizeDivision ?? 4) }
            } label: {
                Text("RMPadMode")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(easy ? .black : .white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(easy ? Color.coachAmber : Color.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 4)
            ArrangeMenus(gridOn: fullGrid) { fullGrid.toggle() }
            Button { zoom = min(8, zoom + 0.35); pinchBase = zoom } label: { Image(systemName: "plus.magnifyingglass") }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.8))
            Button { zoom = max(0.6, zoom - 0.2); pinchBase = zoom } label: { Image(systemName: "minus.magnifyingglass") }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.8))
        }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.coachCard)
    }

    private var padStripTitle: String {
        if store.showPadGroupMixer {
            return store.pianoFull || store.padPianoMode ? "PIANO MIXER" : "RMPAD MIXER"
        }
        return store.pianoFull || store.padPianoMode ? "PIANO ARRANGEMENT" : "RMPAD ARRANGEMENT"
    }

    /// Closing the strip returns to the page that opened it.
    private var padStripCloseTitle: String {
        if store.pianoFull, store.padSession == false, store.padFull == false { return "Piano" }
        return "RMPad"
    }

    private func trackStackHeight(_ track: DawTrack) -> CGFloat {
        rowHeight + (track.showAutomation ? automationLaneHeight : 0)
    }

    private func laneHeader(_ track: DawTrack) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(track.color)
                        .frame(width: 3, height: 10)
                    if renamingID == track.id {
                        TextField("Track", text: $renameDraft)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .textFieldStyle(.plain)
                            .foregroundStyle(.white)
                            .onSubmit {
                                store.renameTrack(track.id, to: renameDraft)
                                renamingID = nil
                            }
                    } else {
                        Text(track.name)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                store.pickTrack(track.id)
                                renameDraft = track.name
                                renamingID = track.id
                            }
                    }
                    Spacer(minLength: 0)
                    if store.arrangeTool == .move, track.id != "trk-master" {
                        Button { store.moveTrack(track.id, up: true) } label: {
                            Image(systemName: "arrow.up").font(.system(size: 9, weight: .bold))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.coachAmber)
                        Button { store.moveTrack(track.id, up: false) } label: {
                            Image(systemName: "arrow.down").font(.system(size: 9, weight: .bold))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.coachAmber)
                    }
                    Button {
                        store.pickTrack(track.id)
                        store.toggleTrackAutomation(track.id)
                    } label: {
                        Text("A")
                            .font(.system(size: 8, weight: .heavy, design: .rounded))
                            .foregroundStyle(track.showAutomation ? .black : .white.opacity(0.7))
                            .frame(width: 14, height: 14)
                            .background(track.showAutomation ? Color.coachSky : Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    Button("M") { store.toggleArrangementMute(track.id) }
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .foregroundStyle(track.mute ? .black : .white.opacity(0.7))
                        .frame(width: 14, height: 14)
                        .background(track.mute ? Color.coachAmber : Color.white.opacity(0.08), in: Circle())
                        .buttonStyle(.plain)
                }
                StudioFader(db: track.faderDb, color: track.color, meterTrackID: track.id, compact: true, horizontal: true) { value in
                    store.setTrackDecibels(track.id, value)
                }
                .scaleEffect(x: 0.9, y: 0.72, anchor: .leading)
                .frame(height: 22, alignment: .leading)
            }
            .padding(.horizontal, 4)
            .frame(width: 118, height: rowHeight, alignment: .center)
            if track.showAutomation {
                HStack(spacing: 4) {
                    Text(store.automationKind == .effect ? track.automationFX.rawValue : store.automationKind.rawValue)
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.coachSky)
                    Spacer(minLength: 0)
                    TimelineView(.periodic(from: .now, by: 1.0 / 15.0)) { _ in
                        Text(padAutomationReadout(track))
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.coachSky)
                    }
                }
                .padding(.horizontal, 6)
                .frame(width: 118, height: automationLaneHeight, alignment: .leading)
                .background(Color.coachSky.opacity(0.1))
            }
        }
        .frame(width: 118, height: trackStackHeight(track), alignment: .top)
        .background(store.arrangeSelection.contains(track.id) ? Color.coachAmber.opacity(0.16) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { store.pickTrack(track.id) }
        .onLongPressGesture(minimumDuration: 0.4) { heldTrackID = track.id }
    }

    private func padAutomationReadout(_ track: DawTrack) -> String {
        let value = store.automationValue(trackID: track.id, kind: store.automationKind, at: store.playhead)
        switch store.automationKind {
        case .volume:
            let db = track.faderDb + 20 * log10(max(0.0001, value))
            return String(format: "%+.0f", db)
        case .speed:
            return String(format: "%.2fx", 0.5 + value)
        case .effect:
            return "\(Int(value * 100))%"
        }
    }

    private func clipLane(_ track: DawTrack) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                ForEach(track.clips) { clip in
                    padClip(track, clip)
                }
            }
            .frame(width: gridWidth, height: rowHeight, alignment: .topLeading)
            .contentShape(Rectangle())
            .coordinateSpace(name: "padLane-\(track.id)")
            .background(store.arrangeSelection.contains(track.id) ? Color.coachAmber.opacity(0.08) : Color.clear)
            .onTapGesture { store.pickTrack(track.id) }
            .onLongPressGesture(minimumDuration: 0.4) { heldTrackID = track.id }
            if track.showAutomation {
                ArrangeAutomationLane(
                    track: track,
                    kind: store.automationKind,
                    barWidth: barWidth,
                    songBars: bars,
                    baseline: store.automationBaseline(for: store.automationKind),
                    height: automationLaneHeight
                )
            }
        }
        .frame(width: gridWidth, height: trackStackHeight(track), alignment: .top)
    }

    private func padClip(_ track: DawTrack, _ clip: DawClip) -> some View {
        let x = CGFloat(clip.startBar - 1) * barWidth
        let width = max(22, CGFloat(clip.lenBars) * barWidth - 2)
        let selected = store.selectedClipId == clip.id
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(track.color.opacity(track.mute ? 0.22 : 0.82))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(selected ? Color.white : Color.clear, lineWidth: 1.5))
            ForEach(clip.notes) { note in
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(Color.black.opacity(0.55))
                    .frame(width: max(3, CGFloat(note.lenBars) * barWidth - 1), height: 6)
                    .offset(x: CGFloat(note.startBar - clip.startBar) * barWidth, y: 3 + CGFloat(note.slot % 5) * 5)
            }
        }
        .frame(width: width, height: rowHeight - 10, alignment: .topLeading)
        .overlay(alignment: .leading) { padEdge(track, clip, leading: true) }
        .overlay(alignment: .trailing) { padEdge(track, clip, leading: false) }
        .contentShape(Rectangle())
        .onTapGesture {
            store.selectedTrackId = track.id
            store.selectedClipId = clip.id
            store.arrangeSelection = [track.id]
        }
        .offset(x: x + 1, y: 5)
    }

    private func padEdge(_ track: DawTrack, _ clip: DawClip, leading: Bool) -> some View {
        Color.clear
            .frame(width: 18)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("padLane-\(track.id)"))
                    .onChanged { value in
                        store.beginArrangementEdit()
                        let bar = 1 + Double(value.location.x / max(barWidth, 1))
                        if leading {
                            store.trimClipEdge(trackID: track.id, clipID: clip.id, edgeStart: bar)
                        } else {
                            store.trimClipEdge(trackID: track.id, clipID: clip.id, edgeEnd: bar)
                        }
                    }
                    .onEnded { _ in store.endArrangementEdit() }
            )
            .overlay {
                Image(systemName: leading ? "chevron.left" : "chevron.right")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(.white)
            }
    }

    private var shownTracks: [DawTrack] { store.arrangementTracks }
    private var bars: Int { easy ? 8 : max(4, store.songBars) }
    private var barWidth: CGFloat { (easy ? 52 : 36) * zoom }
    private var gridWidth: CGFloat { barWidth * CGFloat(bars) }
    private var rowHeight: CGFloat { 46 }
    private var automationLaneHeight: CGFloat { 52 }
    private var rulerHeight: CGFloat { 34 }
    private var gridHeight: CGFloat {
        let rows = shownTracks.reduce(CGFloat(0)) { $0 + trackStackHeight($1) + 1 }
        return rulerHeight + max(rows, rowHeight + 1)
    }
}

struct NoteEditPage: View {
    @Environment(CoachStore.self) private var store
    @State private var zoom: CGFloat = 1
    @State private var pinchBase: CGFloat = 1

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                Text("Pinch to zoom. Hold a note to expand, shrink, duplicate, or delete it.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
                editTransport
                if let id = store.noteEditTrackID, let slot = Int(id.dropFirst("trk-pad-".count)), id.hasPrefix("trk-pad-") {
                    let file = store.padChannels.indices.contains(slot) ? store.padChannels[slot].fileName : nil
                    SliceWave(url: file.flatMap { store.resolvedPadURL($0) }, start: store.padChannels.indices.contains(slot) ? store.padChannels[slot].trimStart : 0, end: store.padChannels.indices.contains(slot) ? store.padChannels[slot].trimEnd : 1)
                        .frame(height: 90)
                }
                if let id = store.noteEditTrackID {
                    ArrangeRollGrid(trackID: id, barWidth: 56 * zoom, height: 320, scrolls: true)
                        .frame(maxWidth: .infinity)
                        .frame(height: 320)
                        .gesture(
                            MagnificationGesture()
                                .onChanged { value in zoom = min(4, max(0.5, pinchBase * value)) }
                                .onEnded { _ in pinchBase = zoom }
                        )
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(Color(hex: "121318"))
            .navigationTitle("Edit Notes")
            .coachInlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { store.noteEditTrackID = nil }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var editTransport: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                editButton("backward.end.fill") { store.skipToStart() }
                editButton(store.playingBeatId == nil ? "play.fill" : "pause.fill") { store.toggleArrangement() }
                editButton("stop.fill") { store.stopTransport(rewind: false) }
                editButton("repeat") { store.loopOn.toggle() }
                    .contextMenu {
                        Button("4 Bar Loop") { store.setLoopLength(4) }
                        Button("8 Bar Loop") { store.setLoopLength(8) }
                    }
                editButton("arrow.up") {
                    if let id = store.noteEditTrackID { store.transposeNotes(trackID: id, semitones: 1) }
                }
                editButton("arrow.down") {
                    if let id = store.noteEditTrackID { store.transposeNotes(trackID: id, semitones: -1) }
                }
                Menu {
                    Button("1/4") { quantizeOpenTrack(4) }
                    Button("1/8") { quantizeOpenTrack(8) }
                    Button("1/16") { quantizeOpenTrack(16) }
                    Button("1/32") { quantizeOpenTrack(32) }
                } label: {
                    Text("Quantize")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.coachAmber, in: Capsule())
                }
            }
        }
    }

    private func quantizeOpenTrack(_ division: Int) {
        guard let id = store.noteEditTrackID,
              let track = store.tracks.first(where: { $0.id == id }) else { return }
        let clips = track.clips.filter { $0.notes.isEmpty == false }
        if clips.isEmpty {
            store.quantizeDivision = division
            return
        }
        for clip in clips {
            store.quantize(trackID: id, clipID: clip.id, division: division)
        }
    }

    private func editButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 28)
                .background(Color.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

#Preview("RMPAD Startup Hub") {
    LaunchFlow.StartupHub()
        .environment(CoachStore())
}

/// Video Edit / Film mode — lives in ContentView so Xcode always resolves the type.
struct FilmEditPage: View {
    @Environment(CoachStore.self) private var store
    @State private var showPageMenu = false
    @State private var player = AVPlayer()
    @State private var duration: Double = 0
    @State private var exporting = false
    @State private var importPresented = false
    @State private var lastSeekBar: Double = -1

    private var filmImportTypes: [UTType] {
        var types: [UTType] = [.movie, .mpeg4Movie, .quickTimeMovie, .audiovisualContent]
        if let mp4 = UTType(filenameExtension: "mp4") { types.append(mp4) }
        if let mov = UTType(filenameExtension: "mov") { types.append(mov) }
        return types
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0.05, green: 0.06, blue: 0.08).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                preview
                timelineStrip
                toolRow
            }
            if showPageMenu {
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.001)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { showPageMenu = false }
                    RMPadMenuPanel { showPageMenu = false }
                        .padding(.top, 52)
                        .padding(.leading, 12)
                }
            }
        }
        .onAppear {
            store.warmStudioAudio()
            if let url = store.filmClipURL { load(url) }
        }
        // playhead is ObservationIgnored — poll while transport runs.
        .background {
            TimelineView(.periodic(from: .now, by: 1.0 / 12.0)) { _ in
                Color.clear
                    .onChange(of: store.playingBeatId) { _, id in
                        if id == nil { player.pause() }
                        else if store.filmClipURL != nil { player.play() }
                    }
                    .onAppear { syncPlayer(to: store.playhead) }
                    .task(id: store.playingBeatId) {
                        while !Task.isCancelled {
                            syncPlayer(to: store.playhead)
                            try? await Task.sleep(nanoseconds: 80_000_000)
                            if store.playingBeatId == nil { break }
                        }
                    }
            }
        }
        .fileImporter(
            isPresented: $importPresented,
            allowedContentTypes: filmImportTypes,
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            importVideo(url)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            RMPadMenuButton(open: $showPageMenu)
            HardwareClick { store.closeFilmScreen() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Studio")
                }
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.coachAmber, in: Capsule())
            }
            Text("VIDEO EDIT")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            SessionPeakBar(full: true, onClear: { store.clearClips() })
            Spacer(minLength: 4)
            PageTransport()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(red: 13/255, green: 17/255, blue: 26/255).opacity(0.95))
    }

    private var preview: some View {
        ZStack {
            Color.black
            if store.filmClipURL != nil {
                FilmEditPlayerView(player: player)
                    .aspectRatio(16 / 9, contentMode: .fit)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "film")
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(.white.opacity(0.45))
                    Text("Import a video clip to edit against the arrangement")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                    HardwareClick { importPresented = true } label: {
                        Text("Import Video")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Color.coachAmber, in: Capsule())
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(12)
    }

    private var timelineStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                    if duration > 0.05 {
                        let inX = CGFloat(store.filmInPoint / duration) * width
                        let outX = CGFloat(max(store.filmInPoint, store.filmOutPoint) / duration) * width
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.coachAmber.opacity(0.35))
                            .frame(width: max(4, outX - inX))
                            .offset(x: inX)
                        ForEach(Array(store.filmMarkers.enumerated()), id: \.offset) { _, mark in
                            Rectangle()
                                .fill(Color.coachMint)
                                .frame(width: 2, height: geo.size.height)
                                .offset(x: CGFloat(mark / duration) * width)
                        }
                    }
                    Rectangle()
                        .fill(Color.coachSky)
                        .frame(width: 2, height: geo.size.height)
                        .offset(x: playheadX(in: width))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let bar = bar(at: value.location.x, width: width)
                            store.seekArrangement(to: bar)
                            syncPlayer(to: bar, force: true)
                        }
                )
            }
            .frame(height: 36)
            HStack {
                Text(timeLabel(secondsFromPlayhead()))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
                Spacer()
                Text("IN \(timeLabel(store.filmInPoint))  OUT \(timeLabel(store.filmOutPoint))")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var toolRow: some View {
        HStack(spacing: 8) {
            HardwareClick { importPresented = true } label: { chip("Import", "square.and.arrow.down") }
            HardwareClick { markIn() } label: { chip("Mark In", "arrow.left.to.line") }
            HardwareClick { markOut() } label: { chip("Mark Out", "arrow.right.to.line") }
            HardwareClick { addMarker() } label: { chip("Marker", "flag.fill") }
            HardwareClick { clearMarkers() } label: { chip("Clear Marks", "trash") }
            Spacer(minLength: 4)
            HardwareClick { exportFilm() } label: {
                Text(exporting ? "Exporting…" : "Export Cut")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(exporting ? .white.opacity(0.5) : .black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(exporting ? Color.white.opacity(0.12) : Color.coachAmber, in: Capsule())
            }
            .disabled(exporting || store.filmClipURL == nil)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    private func chip(_ title: String, _ system: String) -> some View {
        Label(title, systemImage: system)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.08), in: Capsule())
    }

    private func importVideo(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let dest = store.filmFileURL("film-\(UUID().uuidString).\(url.pathExtension.isEmpty ? "mp4" : url.pathExtension)")
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.copyItem(at: url, to: dest)
            store.filmClipURL = dest
            store.filmMarkers = []
            load(dest)
            store.flash("Video loaded — drag the strip to scrub with the playhead")
        } catch {
            store.flash("Could not import that video")
        }
    }

    private func load(_ url: URL) {
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        player.isMuted = false
        Task {
            let asset = item.asset
            let seconds = (try? await asset.load(.duration))?.seconds
                ?? CMTimeGetSeconds(asset.duration)
            guard seconds.isFinite, seconds > 0 else { return }
            await MainActor.run {
                duration = seconds
                if store.filmOutPoint <= 0.05 || store.filmOutPoint > seconds {
                    store.filmOutPoint = seconds
                }
                store.filmInPoint = min(store.filmInPoint, max(0, seconds - 0.1))
                syncPlayer(to: store.playhead, force: true)
            }
        }
    }

    private func syncPlayer(to bar: Double, force: Bool = false) {
        guard duration > 0.05 else { return }
        if force == false, abs(bar - lastSeekBar) < 0.01 { return }
        lastSeekBar = bar
        let progress = min(1, max(0, (bar - 1) / max(1, Double(store.songBars))))
        let span = max(0.05, store.filmOutPoint - store.filmInPoint)
        let mapped = store.filmInPoint + progress * min(span, duration)
        let target = min(duration - 0.01, max(0, mapped))
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func playheadX(in width: CGFloat) -> CGFloat {
        let progress = min(1, max(0, (store.playhead - 1) / max(1, Double(store.songBars))))
        return progress * width
    }

    private func bar(at x: CGFloat, width: CGFloat) -> Double {
        let progress = min(1, max(0, Double(x / max(1, width))))
        return 1 + progress * Double(max(1, store.songBars))
    }

    private func secondsFromPlayhead() -> Double {
        guard duration > 0.05 else { return 0 }
        let progress = min(1, max(0, (store.playhead - 1) / max(1, Double(store.songBars))))
        let span = max(0.05, store.filmOutPoint - store.filmInPoint)
        return store.filmInPoint + progress * min(span, duration)
    }

    private func timeLabel(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func markIn() {
        store.filmInPoint = min(secondsFromPlayhead(), max(0, store.filmOutPoint - 0.05))
        store.flash("In point set")
    }

    private func markOut() {
        store.filmOutPoint = max(secondsFromPlayhead(), store.filmInPoint + 0.05)
        store.flash("Out point set")
    }

    private func addMarker() {
        let mark = secondsFromPlayhead()
        store.filmMarkers.append(mark)
        store.filmMarkers.sort()
        store.flash("Marker at \(timeLabel(mark))")
    }

    private func clearMarkers() {
        store.filmMarkers.removeAll()
        store.filmInPoint = 0
        store.filmOutPoint = duration
        store.flash("Marks cleared")
    }

    private func exportFilm() {
        guard let url = store.filmClipURL, exporting == false else { return }
        exporting = true
        let asset = AVURLAsset(url: url)
        let start = CMTime(seconds: store.filmInPoint, preferredTimescale: 600)
        let end = CMTime(seconds: max(store.filmInPoint + 0.05, store.filmOutPoint), preferredTimescale: 600)
        let dest = store.filmFileURL("film-export-\(UUID().uuidString).mp4")
        try? FileManager.default.removeItem(at: dest)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            exporting = false
            store.flash("Export unavailable on this clip")
            return
        }
        session.outputURL = dest
        session.outputFileType = .mp4
        session.timeRange = CMTimeRange(start: start, end: end)
        session.exportAsynchronously {
            DispatchQueue.main.async {
                exporting = false
                if session.status == .completed {
                    store.flash("Exported cut to Film folder")
                    #if os(macOS)
                    NSWorkspace.shared.activateFileViewerSelecting([dest])
                    #endif
                } else {
                    store.flash("Export failed")
                }
            }
        }
    }
}

#if os(iOS)
private struct FilmEditPlayerView: UIViewControllerRepresentable {
    var player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        controller.player = player
    }
}
#else
private struct FilmEditPlayerView: NSViewRepresentable {
    var player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        view.player = player
    }
}
#endif

