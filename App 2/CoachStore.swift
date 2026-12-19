import AVFoundation
import Combine
import Foundation
import Observation
#if canImport(AppKit)
import AppKit
#endif
#if canImport(UIKit)
import UIKit
#endif

struct PadSeqHit: Equatable {
    var on: Bool = false
    var velocity: Float = 0.85
}

struct LiveHit: Identifiable, Equatable {
    var id: String
    var slot: Int
    var startBar: Double
    var lenBars: Double
    var name: String
}

enum ArrangeTool: String {
    case arrow
    case lasso
    case move

    var symbol: String {
        switch self {
        case .arrow: return "cursorarrow"
        case .lasso: return "lasso"
        case .move: return "arrow.up.arrow.down"
        }
    }
}

@MainActor
@Observable
final class CoachStore {
    let sync = DAWSyncCoordinator()
    var onboarded = false
    /// True after the startup menu hands the session to the studio, pad, or a saved project.
    var sessionOpen = false
    /// iPad desktop full screen. Mac uses the window's own full-screen animation.
    var desktopFullScreen = false
    var pianoFromPad = false
    /// Inside RMPad: swap the pad grid for an on-page piano without leaving the pad shell.
    var padPianoMode = false
    /// Computer-keyboard → piano mapping (A/W/S/E/D/F…), mainly for macOS.
    var padQuickKeys = false
    /// Mac RMPad page: show the 1–8 key map. Number keys play the pads either way.
    var padKeyControl = false
    /// Earphones, interface, or nothing. Refreshed when the studio opens and when record is pressed.
    var captureInputs: [StudioAudio.CaptureInput] = []
    var captureKind = "None"
    var captureName = "Plug in earphones or an interface"
    var selectedCaptureID = ""
    /// Set when the user picks an input on the strip. Nil follows earphones, then the computer mic.
    var captureUserID: String?
    var seenEarphoneID = ""
    /// Arrangement side strip. C toggles it.
    var studioChannelOpen = true
    /// M splits the arrangement: studio on top, mixer on the bottom.
    var studioMixerSplit = false
    /// "vocal" lays the mic on a vocal track. "instrument" lays the interface on an instrument track.
    var externalRecordLane = "vocal"
    /// Keys currently held on the Mac computer keyboard.
    var heldComputerKeys: Set<Character> = []
    /// Pad slots currently held from the Mac number keys.
    var heldPadKeys: Set<Int> = []
    /// Startup RMPad stays on the pad and piano. It does not open the full studio.
    var padSession = false
    /// RMArrangement strip under the full RMPad / piano page. Closed until the user opens it.
    var showPadArrangement = false
    /// Pad subgroup mixer on the RMPad arrangement page.
    var showPadGroupMixer = false
    /// When true, RMPad/piano mixer fills the window; when false, pads stay visible above a large mixer strip.
    var padMixerFullscreen = false
    var showSequencer = false
    /// Length of the step loop. Independent of the song length. Starts as an 8-bar cycle.
    var seqBars = 8
    /// Steps inside one quarter note. 4 is a 1/16 grid, locked to the arrangement playhead.
    var seqStepsPerBeat = 4
    var seqGrid: [[PadSeqHit]] = Array(repeating: [], count: 8)
    private var lastSeqStep = -1
    private var noteScanHead = 1.0
    @ObservationIgnored private var soundedNoteIDs = Set<String>()
    var step = 1
    var artistName = ""
    var city = ""
    var genre = "Hip-Hop/Trap"
    var goal = "Drop 8-Track Album & Monetize"
    var platform = "spotify"
    var assess = Assess()
    var xp = 320
    var streak = 9
    var lastOpenDay = ""
    var tab: CoachTab = .studio
    var dawLandscape = false {
        didSet {
            if padSession, dawLandscape { dawLandscape = false }
        }
    }
    var arrangementFull = false {
        didSet {
            if padSession, arrangementFull { arrangementFull = false }
        }
    }
    var padFull = false
    var pianoFull = false
    /// Opens the studio settings sheet from the shared page menu.
    var showStudioSettings = false
    var showStudioMetro = false
    var pianoPatch = "Real Grand Piano" {
        didSet {
            if let plugin = AUHostManager.shared.instruments.first(where: { $0.name == pianoPatch && AUHostManager.shared.isElectricPiano($0) }) {
                audio.useHostedInstrument(plugin.id)
                return
            }
            audio.useHostedInstrument(nil)
            // Huge SF2 banks must not load on the click path — that froze macOS.
            let file = pianoBankFile(pianoPatch)
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 30_000_000)
                self?.audio.loadPianoBank(file)
            }
        }
    }
    var pianoOctave = 4
    /// Semitone transpose for live keyboard (−12…+12). Z / X nudge this.
    var pianoTranspose = 0
    /// Fine tune bar 0…1 (0.5 = concert pitch).
    var pianoTune = 0.5 {
        didSet { audio.setPianoPerformance(tune: Float(pianoTune), mod: Float(pianoMod)) }
    }
    /// Modulation bar 0…1 — opens filter / expression.
    var pianoMod = 0.0 {
        didSet { audio.setPianoPerformance(tune: Float(pianoTune), mod: Float(pianoMod)) }
    }
    var pianoCategory = "All"
    var pianoFilter = 1.0 {
        didSet { audio.setPianoTone(cutoff: Float(pianoFilter), reverb: Float(pianoReverb)) }
    }
    var pianoReverb = 0.0 {
        didSet { audio.setPianoTone(cutoff: Float(pianoFilter), reverb: Float(pianoReverb)) }
    }
    var pianoSustain = false
    var pianoLabels = true
    var pianoHeld = 0
    var pianoLastMidi: Int?
    var padLanesOpen = true
    var quantizeDivision: Int? = 16
    /// Live pad quantize. Stays off until the LED control or a pad's own quantize is turned on.
    var padAutoQuantize = false
    var padInputDivision = 16
    var padQuantizeSlots: Set<Int> = []
    /// When set, the piano page plays this pad's sample at every key.
    var padMapSlot: Int?
    /// Quarter index where the count-in hands the downbeat to the recorder.
    var countPunchBeat = -1
    /// Shared by the studio arrangement and the RMPad arrangement.
    var arrangeTool: ArrangeTool = .arrow
    /// Held while a knob or fader is under the pointer, so the page does not scroll.
    var controlHeld = false
    var arrangeSelection: Set<String> = []
    /// Active automation lane kind for the arrangement editor.
    var automationKind: AutomationKind = .volume
    var noteEditTrackID: String?
    var toast: String?
    var plan = "pro"
    var showPlan = false
    var showProjects = false
    var showXcode = false
    var showTuner = false
    var importing = false
    var savePrompt = false
    var saveDraft = ""

    var uploaded: [BeatItem] = []
    var playingBeatId: String?
    var selectedBeatId = CoachCatalog.beats[0].id
    var licenses: [String: String] = [:]
    /// Pattern step LED only — never observe (would rebuild transport every tick).
    @ObservationIgnored var beatStep = -1

    var tracks = CoachCatalog.seedTracks()
    var selectedTrackId = "trk-lead"
    var bpm = 142
    /// Painted by a clock, not by SwiftUI. Observing this redrew the whole studio every frame.
    @ObservationIgnored var playhead = 1.0
    /// Pad hit meters — separate from `padChannels` so play hits do not rebuild transport.
    @ObservationIgnored var padHitPeak: [Double] = Array(repeating: 0, count: 8)
    @ObservationIgnored var padHitAt: [Date] = Array(repeating: .distantPast, count: 8)
    var songBars = 16
    var songSections: [SongMark] = []
    var sectionDraft = "Intro"
    var clickOn = true
    var loopOn = false
    /// Left locator in playhead units. Bar 0 on screen is 1.
    var loopStart = 1.0
    /// Cycle length in bars. Shortest sequence is 4, longest is the arrangement.
    var loopBars = 4.0
    var countInOn = false
    var countInBars = 1
    @ObservationIgnored var countIn = 0
    var countInBar = 0
    var countingIn = false
    var selectedNoteId: String?
    var monitorOn = false
    var isRecording = false
    var padChannels = PadChannel.console
    var selectedPad = 0
    var userPadSounds: [UserPadSound] = []
    var importingPadSound = false
    @ObservationIgnored var meter = MeterState()
    @ObservationIgnored var stripMeters: [String: MeterState] = [:]
    var takes: [VocalTake] = []

    var preampId = "neve-1073"
    var phantomOn = true
    var hpfOn = false
    var padOn = false
    var drive = 28.0
    var reverb = 0.0
    var cypherIndex = 0
    var pitchMode: PitchEngine = .auv3
    var installed: [String] = ["audiotune", "pitchlock"]
    var loadedPlug = "audiotune"
    var tuneOn = false
    var tuneStrength = 80.0
    /// Flex-Tune: natural pitch variation allowed near scale notes (0–100%).
    var flexTune = 35.0
    /// Softens hard snaps for a more human vocal take (0–100%).
    var humanize = 20.0
    var vibrato = 15.0
    var pitchDrift = 8.0
    /// Speed/Response rack: higher = faster catch-up.
    var speedResponse = 78.0
    var tuneModern = true
    /// false = Vocal tracking, true = Lead tracking.
    var tuneLeadTracking = false
    /// false = Alto, true = Tenor.
    var tuneTenorRange = false
    /// Scale-lock pitch classes from the AutoTune piano strip.
    var tuneLockedKeys: Set<Int> = [1, 3, 4, 6, 8, 9, 11]
    /// Antares-style tracking sensitivity (0–100).
    var tuneTracking = 40.0
    /// Input type: Soprano / Alto / Tenor / Bass / Instrumental.
    var tuneInputType = "Alto"
    var tuneAutoKey = false
    /// true = Auto Mode, false = Graph Mode.
    var tuneAutoMode = true
    var tuneHarmony = false
    var tuneTranspose = 0
    var tuneDetune = 0.0
    /// Wet/dry mix of correction (0–100).
    var tuneMix = 100.0
    var tuneHold = false
    var tuneBypass = false
    var tunePresetIndex = 0
    var tuneShowAdvanced = false
    var pendingKind: TrackKind = .vocal
    var pendingStereo = false
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    private var undoStack: [(tracks: [DawTrack], songBars: Int)] = []
    private var redoStack: [(tracks: [DawTrack], songBars: Int)] = []
    private var lastRemember = Date.distantPast
    var tuneKey = "C#"
    var tuneScale = "Minor"
    var retuneMs = 11
    var formant = 0
    /// Live pitch trails for the AutoTune oscilloscope (raw + corrected Hz).
    @ObservationIgnored var pitchTrailRaw: [Double] = Array(repeating: 0, count: 160)
    @ObservationIgnored var pitchTrailCorr: [Double] = Array(repeating: 0, count: 160)
    @ObservationIgnored private var pitchTrailWrite = 0
    var clickGain = 0.75
    var importingStems = false
    var importingPlugin = false
    /// Arrangement upload. Lives on the root so the phone and Mac pickers are not dismissed by a menu.
    var importingArrangement = false
    /// Files waiting for the arrangement “new track or existing audio track” choice.
    var pendingArrangementAudio: [StagedArrangementAudio] = []
    var selectedClipId: String?
    var tunerPreset = 0
    var tunerSpeed = 95
    var xcodeTab = "disk"
    var subview: DawSub = .timeline
    /// Studio arrangement number keys: 1 master strip, 2 mixer, 3 RMPad, 4 piano.
    var studioNumberKey = 0
    var mixerAutotuneEditID: String?

    var studioKeysActive: Bool {
        sessionOpen && tab != .brands && padFull == false && padSession == false && pianoFull == false
    }

    /// Space and R can arrive from the Mac key monitor and from SwiftUI in the same turn.
    private var lastTransportKey = 0.0

    func claimTransportKey() -> Bool {
        let now = Date().timeIntervalSinceReferenceDate
        if now - lastTransportKey < 0.25 { return false }
        lastTransportKey = now
        return true
    }

    func handleStudioNumberKey(_ key: Int) {
        studioNumberKey = key
    }

    var songTitle = "Untitled Project"
    var pendingSessionTitle: String?
    var pendingSessionBPM: Int?
    var pendingSessionKey: String?
    var pendingSessionScale: String?
    /// Core Audio output device id (0 = system default).
    var playbackDeviceID: UInt32 = 0
    /// Cached so arrangement menus never enumerate Core Audio on every SwiftUI refresh.
    var playbackDevices: [StudioAudio.PlaybackDevice] = [
        .init(id: 0, name: "System Default", kind: "Computer Speakers")
    ]

    /// Top-right title: Untitled until the user names/saves the song.
    var displaySongTitle: String {
        let trimmed = songTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.compare("Untitled Project", options: .caseInsensitive) == .orderedSame {
            return "Untitled"
        }
        return trimmed
    }
    var lyrics = CoachCatalog.seedLyrics()
    var contributors = CoachCatalog.seedWriters()

    var projects: [ProjectBundle] = []
    var currentProjectId = "proj_default_01"
    var diskStatus = "DISK SYNCED"
    var saveProgress: Double = 0
    var showSaveExporter = false
    var saveExportData = Data()
    var saveExportName = "Untitled"
    var metaBytes = 0
    var stemBytes = 0

    var seasonIndex = 0
    var quiz: [String: Int] = [:]
    var grades: [String: SeasonGrade] = [:]
    var brand = SeasonBrand()
    var ddex = DDEXInfo()
    var qc: [String] = ["wav", "lufs", "art", "splits"]
    var telemetry = Telemetry()
    var deals: [Deal] = [
        Deal(id: "d1", brand: "APEX Streetwear", title: "Sneaker Drop 30s Anthem", amount: 2500, status: "50% ($1,250) escrow funded • 0% artist fee")
    ]
    var epkScout = false
    var doneMissions: [String] = []
    var adaptive: Mission?
    var brandsTab = "briefs"
    var releaseTab = "ddex"
    var shareItem: ShareItem?

    @ObservationIgnored let audio = StudioAudio()
    /// Combine control plane (meters / route). Does not sit on the realtime audio path.
    @ObservationIgnored let audioControlBus = AudioControlBus()
    @ObservationIgnored private var audioControlBag = Set<AnyCancellable>()
    @ObservationIgnored private var uiTimer: Timer?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var recordToken = 0
    @ObservationIgnored private var recordTrackId: String?
    @ObservationIgnored private var recordMode = ""
    @ObservationIgnored private var recordOriginBar = 1.0
    @ObservationIgnored private var recordStartedAt: Date?
    @ObservationIgnored private var padHits: [(slot: Int, seconds: Double, velocity: Float)] = []
    @ObservationIgnored private var pianoHits: [(midi: Int, start: Double, velocity: Float, end: Double)] = []
    @ObservationIgnored private var holdStampL: TimeInterval = 0
    @ObservationIgnored private var holdStampR: TimeInterval = 0
    @ObservationIgnored private var ready = false
    @ObservationIgnored private let root: URL
    @ObservationIgnored private let beatsURL: URL
    @ObservationIgnored private let stemsURL: URL
    @ObservationIgnored private let padsURL: URL
    @ObservationIgnored private let stateURL: URL
    @ObservationIgnored private let templatesURL: URL
    var sessionTemplates: [ProjectBundle] = []

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RMCoach", isDirectory: true)
        root = base
        beatsURL = base.appendingPathComponent("beats", isDirectory: true)
        stemsURL = base.appendingPathComponent("stems", isDirectory: true)
        padsURL = base.appendingPathComponent("pads", isDirectory: true)
        stateURL = base.appendingPathComponent("state.json")
        templatesURL = base.appendingPathComponent("templates.json")
        // Directory creates + JSON load run after the first frame so the window can open on Mac/Lexar.
        audio.onStep = { [weak self] step in
            self?.beatStep = step
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            await Task.yield()
            try? FileManager.default.createDirectory(at: self.beatsURL, withIntermediateDirectories: true)
            try? FileManager.default.createDirectory(at: self.stemsURL, withIntermediateDirectories: true)
            try? FileManager.default.createDirectory(at: self.padsURL, withIntermediateDirectories: true)
            await Task.yield()
            self.loadUserPadSounds()
            if self.load() == false { self.seed() }
            self.sanitizeProjects()
            self.loadSessionTemplates()
            self.loadExternalSaves()
            self.sanitizeLegacyProfiles()
            self.ready = true
            self.touchStreak()
            self.refreshPlaybackDevices()
        }
    }

    func refreshPlaybackDevices() {
        playbackDevices = audio.listPlaybackDevices()
        if playbackDevices.contains(where: { $0.id == playbackDeviceID }) == false {
            playbackDeviceID = 0
        }
    }


    private func sanitizeLegacyProfiles() {
        if artistName == "Kairo Vance" || artistName == "" { artistName = "Artist" }
        if city == "Los Angeles, CA" { city = "" }
        if brand.labelName == "Vance Sound Group LLC" { brand.labelName = "Independent Artist" }
        if brand.albumTitle == "FREQUENCY ARCHITECTURE" { brand.albumTitle = "Untitled Project" }
        if brand.pressHeadline.contains("Kairo Vance") {
            brand.pressHeadline = "Independent Artist Announces New Release"
        }
        if brand.pressBody.contains("Kairo Vance") || brand.pressBody.contains("Vance Sound Group") {
            brand.pressBody = "Independent artist unveils a new release with full ownership and distribution rights."
        }
        for p in projects.indices {
            if projects[p].title == "Midnight Frequency" {
                projects[p].title = "Untitled Project"
            }
            for c in projects[p].contributors.indices {
                let n = projects[p].contributors[c].name
                if n == "Kairo Vance" { projects[p].contributors[c].name = "Artist" }
                if n == "Kobe808" { projects[p].contributors[c].name = "Producer" }
            }
        }
        for c in contributors.indices {
            if contributors[c].name == "Kairo Vance" { contributors[c].name = "Artist" }
            if contributors[c].name == "Kobe808" { contributors[c].name = "Producer" }
        }
        if songTitle == "Midnight Frequency" { songTitle = "Untitled Project" }
    }

    var allBeats: [BeatItem] { uploaded + CoachCatalog.beats }
    var currentBeat: BeatItem { allBeats.first { $0.id == selectedBeatId } ?? CoachCatalog.beats[0] }
    var selectedTrack: DawTrack {
        if let match = tracks.first(where: { $0.id == selectedTrackId }) { return match }
        if let first = tracks.first { return first }
        return CoachCatalog.blankTracks()[0]
    }
    var masterTrack: DawTrack {
        if let master = tracks.first(where: { $0.id == "trk-master" }) { return master }
        return tracks.last ?? CoachCatalog.blankTracks()[2]
    }
    var scores: CraftScores { CoachFormat.scores(from: assess) }
    var loadedPlugin: Auv3Plug { CoachCatalog.auv3.first { $0.id == loadedPlug } ?? CoachCatalog.auv3[0] }
    var activePreamp: PreampVoice { CoachCatalog.preamps.first { $0.id == preampId } ?? CoachCatalog.preamps[0] }

    var splitTotals: (master: Int, pub: Int, valid: Bool) {
        let master = contributors.reduce(0) { $0 + $1.master }
        let publishing = contributors.reduce(0) { $0 + $1.pub }
        return (master, publishing, master == 100 && publishing == 100)
    }

    var missions: [Mission] {
        var list: [Mission] = []
        if let adaptive { list.append(adaptive) }
        list.append(Mission(id: "m1", title: "Check booth gain (−12 to −6 dBFS)", xp: 45, tab: .studio))
        list.append(Mission(id: "m2", title: "Lay a pad loop on RMPad", xp: 50, tab: .brands))
        list.append(Mission(id: "m3", title: "Arrange and export a take", xp: 35, tab: .studio))
        return list
    }

    var gradedCount: Int {
        ["video1", "audio1", "video2", "audio2"].filter { grades[$0] != nil }.count
    }

    var ddexXML: String {
        let ai = (ddex.aiVocals != "None" || ddex.aiBeat != "None") ? "Partly" : "None"
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <ern:NewReleaseMessage xmlns:ern="http://ddex.net/xml/ern/432" MessageSchemaVersionId="ern/432">
          <SoundRecording>
            <ISRC>\(ddex.isrc)</ISRC>
            <TitleText>\(songTitle)</TitleText>
            <ContainsAI>\(ai)</ContainsAI>
            <ISWC>\(ddex.iswc)</ISWC>
          </SoundRecording>
          <Release><ICPN>\(ddex.upc)</ICPN></Release>
        </ern:NewReleaseMessage>
        """
    }

    func flash(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_150_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    func finishOnboarding() {
        if artistName.trimmingCharacters(in: .whitespaces).isEmpty {
            artistName = "Artist"
        }
        if city.isEmpty { city = "Los Angeles, CA" }
        onboarded = true
        scheduleSave()
    }

    func skipDemo() {
        artistName = "Artist"
        city = "Los Angeles, CA"
        onboarded = true
        flash("Studio is live")
        scheduleSave()
    }

    func open(_ next: CoachTab) {
        if padSession {
            pianoFull = false
            padFull = true
            arrangementFull = false
            tab = .brands
            return
        }
        tab = next
        if next != .studio { dawLandscape = false }
        if next != .brands { padFull = false }
        pianoFull = false
    }

    var arrangementTracks: [DawTrack] {
        tracks.filter { track in
            if track.id.hasPrefix("grp-") || track.id.hasPrefix("trk-group-") { return false }
            return track.parentId == nil || padLanesOpen
        }
    }

    /// Studio arrangement shows the RMPad group as one track. Pad lanes, group masters, and the master bus stay off this page.
    var studioArrangementTracks: [DawTrack] {
        tracks.filter { track in
            if track.id == "trk-master" || track.id.hasPrefix("trk-pad-") || track.id.hasPrefix("grp-") || track.id.hasPrefix("trk-group-") { return false }
            return track.parentId == nil
        }
    }

    /// Mixer strips exclude nested pad children.
    var mixerTracks: [DawTrack] {
        tracks.filter { $0.parentId == nil }
    }

    func openPadScreen() {
        padFull = true
        arrangementFull = false
        pianoFull = false
        padPianoMode = false
        dawLandscape = false
        showPadArrangement = false
        showPadGroupMixer = false
        tab = .brands
        sessionOpen = true
        onboarded = true
        warmStudioAudio()
        ensurePadTracks()
        Task { @MainActor in
            await waitUntilReady()
            await Task.yield()
            ensurePadTracks()
            warmStudioAudio()
        }
    }

    func openPadGroupMixer() {
        openPadScreen()
        // Mixer page shows channel strips; do not also open the arrangement strip.
        showPadArrangement = false
        showPadGroupMixer = true
    }

    func openArrangementStudio() {
        padSession = false
        showPadArrangement = false
        padFull = false
        pianoFull = false
        padPianoMode = false
        arrangementFull = true
        tab = .studio
        dawLandscape = false
        showProjects = false
        onboarded = true
        sessionOpen = true
    }

    func startNewFile() {
        // Flip the shell first so macOS does not sit frozen while audio/project work runs.
        padSession = false
        showPadArrangement = false
        padFull = false
        pianoFull = false
        padPianoMode = false
        padQuickKeys = false
        arrangementFull = true
        tab = .studio
        dawLandscape = false
        showProjects = false
        onboarded = true
        sessionOpen = true
        Task { @MainActor in
            await waitUntilReady()
            await Task.yield()
            blankProject()
        }
    }

    /// Menu RMPad: full pad page. Arrangement stays closed until the user opens RMArrangement.
    func startPadMenu() {
        // Navigate on the click. Never prepare AVAudioEngine here — that froze the Mac pad page.
        padSession = true
        seqBars = 8
        seqGrid = Array(repeating: [], count: 8)
        lastSeqStep = -1
        pianoFromPad = true
        padFull = true
        pianoFull = false
        padPianoMode = false
        padQuickKeys = false
        arrangementFull = false
        showPadArrangement = false
        dawLandscape = false
        tab = .brands
        showProjects = false
        showSequencer = false
        onboarded = true
        sessionOpen = true
        Task { @MainActor in
            await waitUntilReady()
            await Task.yield()
            if playingBeatId != nil || isRecording || countingIn {
                stopTransport(rewind: true)
            }
            await Task.yield()
            capture()
            var bundle = makeBundle(id: "proj_\(UUID().uuidString)", title: "RMPad")
            bundle.bpm = 120
            bundle.key = "C"
            bundle.scale = "Minor"
            bundle.tracks = CoachCatalog.blankTracks()
            bundle.lyrics = Lyrics(hook: "", verse1: "", bridge: "")
            bundle.contributors = []
            bundle.takes = []
            projects.insert(bundle, at: 0)
            await Task.yield()
            apply(bundle)
            await Task.yield()
            ensurePadTracks()
        }
    }

    @MainActor
    private func waitUntilReady() async {
        var spins = 0
        while ready == false, spins < 200 {
            await Task.yield()
            spins += 1
        }
    }

    /// Close RMPad window and show arrangement-only studio.
    func closePadScreen() {
        padSession = false
        padFull = false
        pianoFull = false
        pianoFromPad = false
        padPianoMode = false
        padQuickKeys = false
        showPadArrangement = false
        arrangementFull = true
        tab = .studio
    }

    func openPianoScreen() {
        // From RMPad / pad session: keep the pad chrome and swap only the pad grid.
        if padSession || padFull || padPianoMode {
            openPadPianoSurface()
            return
        }
        pianoFromPad = false
        pianoFull = true
        padFull = false
        padPianoMode = false
        padMapSlot = nil
        padQuickKeys = false
        arrangementFull = false
        dawLandscape = false
        showPadArrangement = false
        showPadGroupMixer = false
        tab = .studio
        sessionOpen = true
        onboarded = true
        warmStudioAudio()
        ensurePianoTrack()
        Task { @MainActor in
            await Task.yield()
            ensurePianoTrack()
            warmStudioAudio()
        }
    }

    /// Swap the RMPad pad grid for a playable keyboard (same page).
    func openPadPianoSurface(mapSlot: Int? = nil) {
        if let mapSlot { padMapSlot = mapSlot }
        pianoFromPad = true
        padPianoMode = true
        pianoFull = false
        arrangementFull = false
        dawLandscape = false
        if padSession == false {
            padFull = true
            tab = .brands
        }
        sessionOpen = true
        onboarded = true
        Task { @MainActor in
            await Task.yield()
            ensurePianoTrack()
        }
    }

    func closePadPianoSurface() {
        padPianoMode = false
        padQuickKeys = false
        releaseHeldComputerKeys()
        padMapSlot = nil
        pianoHeld = 0
        pianoLastMidi = nil
    }

    func togglePadQuickKeys() {
        if padPianoMode == false { openPadPianoSurface() }
        padQuickKeys.toggle()
        if padQuickKeys == false { releaseHeldComputerKeys() }
    }

    /// Mac piano pages. Turns the computer keyboard into a Logic-style piano without leaving the page.
    func toggleComputerKeyboard() {
        padQuickKeys.toggle()
        if padQuickKeys {
            audio.warmUpIfNeeded()
        } else {
            releaseHeldComputerKeys()
        }
    }

    /// Mac RMPad page. Opens the 1–8 key map. The number keys keep playing the pads.
    func togglePadKeyControl() {
        padKeyControl.toggle()
        if padKeyControl {
            audio.warmUpIfNeeded()
        } else {
            heldPadKeys.removeAll()
        }
    }

    func releaseHeldComputerKeys() {
        for key in heldComputerKeys {
            if let midi = pianoMidi(forQuickKey: key) { releasePiano(midi: midi) }
        }
        heldComputerKeys.removeAll()
    }

    var padsFromNumberKeys: Bool {
        sessionOpen && (padFull || padSession || padKeyControl) && pianoFull == false && padPianoMode == false
    }

    var pianoComputerLive: Bool {
        sessionOpen && padQuickKeys && (pianoFull || padPianoMode)
    }

    /// Returns true when the Mac key was used for a pad, the computer piano, or a studio shortcut.
    func handleComputerKeyDown(_ characters: String, isRepeat: Bool) -> Bool {
        let onPiano = pianoFull || padPianoMode
        if characters == " " && sessionOpen && onPiano == false {
            if isRepeat { return true }
            guard claimTransportKey() else { return true }
            toggleArrangement()
            return true
        }
        if characters == "r" {
            if onPiano { return true }
            guard studioKeysActive else { return false }
            if isRepeat { return true }
            guard claimTransportKey() else { return true }
            toggleRecord()
            return true
        }
        if studioKeysActive && (characters == "c" || characters == "m") {
            if isRepeat { return true }
            if characters == "c" {
                studioChannelOpen.toggle()
            } else {
                studioMixerSplit.toggle()
                if studioMixerSplit { subview = .timeline }
            }
            return true
        }
        if padsFromNumberKeys, let digit = Int(characters), (1...8).contains(digit) {
            heldPadKeys.insert(digit)
            playPad(slot: digit - 1, velocity: 0.9)
            return true
        }
        guard pianoComputerLive, let key = characters.lowercased().first else { return false }
        if key == "z", isRepeat == false {
            nudgeTranspose(-1)
            return true
        }
        if key == "x", isRepeat == false {
            nudgeTranspose(1)
            return true
        }
        guard let midi = pianoMidi(forQuickKey: key) else {
            if let digit = Int(String(key)), (1...8).contains(digit) { return true }
            return false
        }
        if isRepeat || heldComputerKeys.contains(key) { return true }
        heldComputerKeys.insert(key)
        playPiano(midi: midi, velocity: 0.9)
        return true
    }

    func handleComputerKeyUp(_ characters: String) -> Bool {
        if let digit = Int(characters), heldPadKeys.remove(digit) != nil { return true }
        guard let key = characters.lowercased().first, heldComputerKeys.remove(key) != nil else { return false }
        if let midi = pianoMidi(forQuickKey: key) { releasePiano(midi: midi) }
        return true
    }

    /// Back from piano to RMPad when opened from the pad; otherwise arrangement-only.
    func closePianoScreen() {
        if padPianoMode {
            closePadPianoSurface()
            return
        }
        pianoFull = false
        padMapSlot = nil
        if padSession || pianoFromPad {
            padFull = true
            arrangementFull = false
            tab = .brands
            if padSession == false { pianoFromPad = false }
            return
        }
        showPadArrangement = false
        arrangementFull = true
        tab = .studio
    }

    /// Close piano (and pad session) so only the arrangement page remains.
    func closePianoToArrangement() {
        padSession = false
        pianoFromPad = false
        pianoFull = false
        padFull = false
        showPadArrangement = false
        arrangementFull = true
        tab = .studio
    }

    func ensurePianoTrack() {
        guard tracks.contains(where: { $0.id == "trk-piano" }) == false else { return }
        let track = DawTrack(
            id: "trk-piano",
            num: "PNO",
            name: "PIANO",
            hex: "38BDF8",
            faderDb: -3,
            pan: 0,
            mute: false,
            solo: false,
            arm: false,
            tuned: false,
            kind: .instrument,
            stereo: false,
            clips: []
        )
        if let master = tracks.firstIndex(where: { $0.id == "trk-master" }) {
            tracks.insert(track, at: master)
        } else {
            tracks.append(track)
        }
        scheduleSave()
    }

    func ensurePadTracks() {
        let colors = ["E86A33", "E63946", "9B5DE5", "3A86FF", "4CC9F0", "2EC4B6", "52B788", "E9C46A"]
        if tracks.contains(where: { $0.id == "trk-rmpad" }) == false {
            let parent = DawTrack(
                id: "trk-rmpad",
                num: "PAD",
                name: "RMPAD",
                hex: "F59E0B",
                faderDb: 0,
                pan: 0,
                mute: false,
                solo: false,
                arm: false,
                tuned: false,
                kind: .instrument,
                stereo: false,
                clips: []
            )
            if let master = tracks.firstIndex(where: { $0.id == "trk-master" }) {
                tracks.insert(parent, at: master)
            } else {
                tracks.append(parent)
            }
        }
        for slot in 0..<8 {
            let id = "trk-pad-\(slot)"
            let name = padChannels.indices.contains(slot) ? padChannels[slot].name : "Pad \(slot + 1)"
            if let index = tracks.firstIndex(where: { $0.id == id }) {
                tracks[index].name = name
                tracks[index].hex = colors[slot]
                tracks[index].parentId = "trk-rmpad"
                continue
            }
            let child = DawTrack(
                id: id,
                num: String(format: "PD %02d", slot + 1),
                name: name,
                hex: colors[slot],
                faderDb: 0,
                pan: 0,
                mute: false,
                solo: false,
                arm: false,
                tuned: false,
                kind: .instrument,
                stereo: false,
                clips: [],
                parentId: "trk-rmpad"
            )
            if let parent = tracks.firstIndex(where: { $0.id == "trk-rmpad" }) {
                let insertAt = tracks.index(after: parent) + slot
                tracks.insert(child, at: min(insertAt, tracks.count))
            } else {
                tracks.append(child)
            }
        }
        scheduleSave()
    }

    func selectBeat(_ beat: BeatItem) {
        selectedBeatId = beat.id
        bpm = beat.bpm
        let parts = beat.key.split(separator: " ")
        if let root = parts.first, CoachCatalog.roots.contains(String(root)) {
            tuneKey = String(root)
        }
        if parts.count > 1 {
            let scale = parts.dropFirst().joined(separator: " ")
            if CoachCatalog.scales.contains(scale) { tuneScale = scale }
        }
        if let fileName = beat.fileName, let index = tracks.firstIndex(where: { $0.id == "trk-beat" }) {
            let url = beatsURL.appendingPathComponent(fileName)
            let seconds = AVAudioFile.lengthSeconds(url)
            let bars = seconds > 0.2 ? max(1, (seconds * Double(bpm) / 240 * 10).rounded() / 10) : Double(songBars)
            if Int(ceil(bars)) > songBars { setSongBars(Int(ceil(bars))) }
            tracks[index].clips = [
                DawClip(id: "beat-\(beat.id)", startBar: 1, lenBars: min(Double(songBars), bars), label: beat.name, seed: beat.id, fileName: fileName)
            ]
        }
        relockTempo()
        scheduleSave()
    }

    func togglePlay(_ beat: BeatItem) {
        selectBeat(beat)
        if playingBeatId == beat.id {
            stopTransport(rewind: false)
            return
        }
        audio.stopAll()
        if let fileName = beat.fileName {
            let url = beatsURL.appendingPathComponent(fileName)
            guard audio.playFile(url) else {
                flash("Couldn't play \(beat.name)")
                return
            }
            playingBeatId = beat.id
            refreshClock()
        } else {
            flash("Import the song file. This beat has no audio of its own.")
        }
    }

    func toggleArrangement() {
        if playingBeatId != nil {
            stopTransport(rewind: false)
            return
        }
        startArrangement(allowEmpty: true)
    }

    /// Starts the arrangement clock. Pad recording uses an empty timeline, so playback can run with only the metronome.
    private func startArrangement(allowEmpty: Bool) {
        // Flip transport + click immediately so play/record feel instant.
        playhead = max(1, playhead)
        if loopOn, playhead >= loopEnd {
            playhead = loopStart
        }
        playingBeatId = "arrangement"
        warmStudioAudio()
        audio.setTempo(bpm)
        // Arm metronome on the same press — do not wait for strip open.
        if clickOn || countingIn {
            audio.setClick(
                on: true,
                gain: max(clickGain, countingIn ? 0.45 : 0),
                bpm: bpm,
                playhead: playhead,
                playing: true
            )
        }
        refreshClock()
        _ = audio.setPlaybackDevice(id: playbackDeviceID)
        let voices = stripVoices()
        if voices.isEmpty {
            guard allowEmpty else {
                playingBeatId = nil
                audio.killClick()
                refreshClock()
                flash("Add a song file to a strip. Empty strips stay silent.")
                return
            }
            // Empty pad/piano clock: metronome only when the user already armed click.
            if clickOn == false, countingIn == false {
                // Keep playhead moving silently for pad capture without inventing a click.
            } else if clickOn == false {
                clickOn = true
                audio.setClick(on: true, gain: max(clickGain, 0.45), bpm: bpm, playhead: playhead, playing: true)
            }
        } else {
            let started = audio.playStrips(voices, silenceClick: false)
            if started == 0 {
                flash("Couldn't open the audio on the strips")
                if allowEmpty == false {
                    playingBeatId = nil
                    audio.killClick()
                    refreshClock()
                    return
                }
            }
        }
        pushMix()
        if clickOn || countingIn {
            audio.setClick(
                on: true,
                gain: max(clickGain, countingIn ? 0.45 : 0),
                bpm: bpm,
                playhead: playhead,
                playing: true
            )
        }
    }

    var loopEnd: Double { loopStart + loopBars }

    /// Sets the cycle the way a Logic locator pair does, snapped to bars. Dragging it turns the loop on.
    func setLoop(start: Double, bars: Double) {
        let song = Double(max(4, songBars))
        let step = 0.25
        var length = (bars / step).rounded() * step
        length = min(song, max(1, length))
        var origin = ((start - 1) / step).rounded() * step + 1
        if origin < 1 { origin = 1 }
        if origin + length > song + 1 {
            origin = max(1, song + 1 - length)
        }
        if origin + length > song + 1 {
            length = max(1, song + 1 - origin)
        }
        loopStart = origin
        loopBars = length
        loopOn = true
    }

    func grabControl() {
        if controlHeld == false {
            remember()
            controlHeld = true
        }
    }

    func releaseControl() {
        let wasHeld = controlHeld
        controlHeld = false
        if wasHeld { scheduleSave() }
    }

    func pickTrack(_ id: String) {
        selectedTrackId = id
        if id.hasPrefix("trk-pad-"), let slot = Int(id.dropFirst("trk-pad-".count)) {
            selectedPad = slot
        }
        sync.selectedTrackID = id
        switch arrangeTool {
        case .arrow:
            arrangeSelection = [id]
        case .lasso:
            var next = arrangeSelection
            if next.contains(id) { next.remove(id) } else { next.insert(id) }
            arrangeSelection = next
        case .move:
            if arrangeSelection.contains(id) == false { arrangeSelection = [id] }
        }
    }

    /// Moves the lasso selection, or the selected track, one row at a time.
    func shiftSelectedTracks(up: Bool) {
        let chosen = Set((arrangeSelection.isEmpty ? [selectedTrackId] : Array(arrangeSelection)).filter { $0 != "trk-master" })
        guard chosen.isEmpty == false else { return }
        remember()
        let slotIndexes = tracks.indices.filter { index in
            let track = tracks[index]
            return track.id != "trk-master" && (track.parentId == nil || padLanesOpen)
        }
        var order = slotIndexes.map { tracks[$0] }
        let picked = order.indices.filter { chosen.contains(order[$0].id) }.sorted()
        if up {
            for index in picked where index > 0 && chosen.contains(order[index - 1].id) == false {
                order.swapAt(index, index - 1)
            }
        } else {
            for index in picked.reversed() where index + 1 < order.count && chosen.contains(order[index + 1].id) == false {
                order.swapAt(index, index + 1)
            }
        }
        for (offset, index) in slotIndexes.enumerated() {
            tracks[index] = order[offset]
        }
        reindexChannelNumbers()
        scheduleSave()
    }

    /// Swaps one track with the neighbor above or below it in the arrangement list.
    func moveTrack(_ id: String, up: Bool) {
        guard id != "trk-master" else { return }
        arrangeSelection = [id]
        selectedTrackId = id
        let before = arrangementTracks.map(\.id)
        shiftSelectedTracks(up: up)
        if arrangementTracks.map(\.id) == before {
            guard let index = tracks.firstIndex(where: { $0.id == id }) else { return }
            let step = up ? -1 : 1
            let dest = index + step
            guard tracks.indices.contains(dest), tracks[dest].id != "trk-master" else { return }
            remember()
            tracks.swapAt(index, dest)
            reindexChannelNumbers()
            scheduleSave()
        }
    }

    func nudgePlayhead(by bars: Double) {
        var next = playhead + bars
        if loopOn {
            let span = max(loopBars, 1)
            while next >= loopEnd { next -= span }
            while next < loopStart { next += span }
        }
        seekArrangement(to: next)
    }

    func setLoopLength(_ bars: Int) {
        setLoop(start: loopStart, bars: Double(bars))
    }

    func toggleTrackAutomation(_ id: String) {
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { return }
        tracks[index].showAutomation.toggle()
        if tracks[index].showAutomation {
            selectedTrackId = id
            arrangeSelection = [id]
        }
    }

    /// Turns this track's lane on and writes the chosen volume, speed, or effect curve.
    func armTrackAutomation(_ id: String, kind: AutomationKind, effect: AutomationEffect? = nil) {
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { return }
        automationKind = kind
        if let effect {
            tracks[index].automationFX = effect
        }
        tracks[index].showAutomation = true
        selectedTrackId = id
        arrangeSelection = [id]
        scheduleSave()
    }

    func setAutomationKind(_ kind: AutomationKind) {
        automationKind = kind
    }

    func setAutomationEffect(_ effect: AutomationEffect, trackID: String? = nil) {
        let id = trackID ?? selectedTrackId
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { return }
        tracks[index].automationFX = effect
        scheduleSave()
    }

    func automationBaseline(for kind: AutomationKind) -> Double {
        switch kind {
        case .volume: return 1
        case .speed: return 0.5
        case .effect: return 0
        }
    }

    func automationValue(trackID: String, kind: AutomationKind, at bar: Double) -> Double {
        guard let track = tracks.first(where: { $0.id == trackID }) else {
            return automationBaseline(for: kind)
        }
        return interpolateAutomation(track.automationPoints(for: kind), at: bar, baseline: automationBaseline(for: kind))
    }

    func upsertAutomationPoint(trackID: String, kind: AutomationKind, bar: Double, value: Double, pointID: String? = nil) {
        guard let index = tracks.firstIndex(where: { $0.id == trackID }) else { return }
        remember()
        var points = tracks[index].automationPoints(for: kind)
        let snappedBar = max(1, (bar * 4).rounded() / 4)
        let clamped = min(1, max(0, value))
        if let pointID, let hit = points.firstIndex(where: { $0.id == pointID }) {
            points[hit].bar = snappedBar
            points[hit].value = clamped
        } else if let near = points.firstIndex(where: { abs($0.bar - snappedBar) < 0.12 }) {
            points[near].bar = snappedBar
            points[near].value = clamped
        } else {
            points.append(TrackAutomationPoint(id: pointID ?? "ap-\(UUID().uuidString)", bar: snappedBar, value: clamped))
        }
        tracks[index].setAutomationPoints(points, for: kind)
        scheduleSave()
    }

    func moveAutomationPoint(trackID: String, kind: AutomationKind, pointID: String, bar: Double, value: Double) {
        guard let index = tracks.firstIndex(where: { $0.id == trackID }) else { return }
        var points = tracks[index].automationPoints(for: kind)
        guard let hit = points.firstIndex(where: { $0.id == pointID }) else { return }
        points[hit].bar = max(1, (bar * 4).rounded() / 4)
        points[hit].value = min(1, max(0, value))
        tracks[index].setAutomationPoints(points, for: kind)
    }

    func removeAutomationPoint(trackID: String, kind: AutomationKind, pointID: String) {
        guard let index = tracks.firstIndex(where: { $0.id == trackID }) else { return }
        remember()
        var points = tracks[index].automationPoints(for: kind)
        points.removeAll { $0.id == pointID }
        tracks[index].setAutomationPoints(points, for: kind)
        scheduleSave()
    }

    private func interpolateAutomation(_ points: [TrackAutomationPoint], at bar: Double, baseline: Double) -> Double {
        let ordered = points.sorted { $0.bar < $1.bar }
        guard let first = ordered.first else { return baseline }
        if bar <= first.bar { return first.value }
        guard let last = ordered.last else { return baseline }
        if bar >= last.bar { return last.value }
        for index in 0..<(ordered.count - 1) {
            let left = ordered[index]
            let right = ordered[index + 1]
            if bar >= left.bar, bar <= right.bar {
                let span = max(0.0001, right.bar - left.bar)
                let t = (bar - left.bar) / span
                return left.value + (right.value - left.value) * t
            }
        }
        return baseline
    }

    func setVocalTune(_ on: Bool) {
        tuneOn = on
        let vocal = tracks.firstIndex { $0.kind == .vocal && ($0.id == selectedTrackId || $0.arm) }
            ?? tracks.firstIndex { $0.kind == .vocal }
        guard let vocal else { return }
        tracks[vocal].tuned = on
        if on {
            for index in tracks.indices { tracks[index].arm = tracks[index].id == tracks[vocal].id }
            selectedTrackId = tracks[vocal].id
        }
        scheduleSave()
    }

    func arm(_ id: String) {
        let turningOn = tracks.first { $0.id == id }?.arm != true
        for index in tracks.indices {
            tracks[index].arm = turningOn && tracks[index].id == id
        }
        if turningOn { selectedTrackId = id }
        scheduleSave()
    }

    func duplicateTrack(_ id: String) {
        guard var track = tracks.first(where: { $0.id == id }), id != "trk-master" else { return }
        let copyID = "trk-\(UUID().uuidString.prefix(6))"
        track.id = String(copyID)
        track.name = "\(track.name) COPY"
        track.num = String(format: "CH %02d", tracks.count)
        track.arm = false
        track.clips = track.clips.map { clip in
            var copy = clip
            copy.id = "cl-\(UUID().uuidString.prefix(6))"
            return copy
        }
        if let master = tracks.firstIndex(where: { $0.id == "trk-master" }) {
            tracks.insert(track, at: master)
        } else {
            tracks.append(track)
        }
        scheduleSave()
    }

    /// Rewinds the arrangement to bar 0 and restarts playback from that point.
    func skipToStart() {
        if playingBeatId == "arrangement" {
            seekArrangement(to: 1)
            return
        }
        playhead = 1
        guard let id = playingBeatId,
              let beat = allBeats.first(where: { $0.id == id }),
              let fileName = beat.fileName else { return }
        let url = beatsURL.appendingPathComponent(fileName)
        guard audio.playFile(url) else { return }
        pushMix()
        refreshClock()
    }

    func stopTransport(rewind: Bool) {
        // Kill metronome first so scheduled click buffers cannot ring after pause/stop.
        recordToken += 1
        countingIn = false
        countIn = 0
        countInBar = 0
        countPunchBeat = -1
        audio.killClick()
        playingBeatId = nil
        beatStep = -1
        lastSeqStep = -1
        if isRecording { stopRecording() }
        audio.stopAll()
        if rewind { playhead = 1 }
        noteScanHead = playhead
        soundedNoteIDs.removeAll()
        audio.setClick(on: false, gain: clickGain, bpm: bpm, playhead: playhead, playing: false)
        refreshClock()
    }

    func toggleClick() {
        clickOn.toggle()
        audio.setClick(on: clickOn, gain: clickGain, bpm: bpm, playhead: playhead, playing: playingBeatId != nil)
        refreshClock()
    }

    func nudgeTempo(_ delta: Int) {
        setBPM(bpm + delta)
    }

    func setBPM(_ value: Int) {
        bpm = min(300, max(40, value))
        relockTempo()
        scheduleSave()
    }

    /// Leaves the current project in memory and returns to the startup menu.
    func returnToMainMenu() {
        stopTransport(rewind: true)
        showSequencer = false
        showPadArrangement = false
        pianoFull = false
        padFull = false
        padPianoMode = false
        padQuickKeys = false
        showProjects = false
        sessionOpen = false
    }

    /// Keeps the playhead and the metronome on the same quarter-note grid at the current BPM.
    func relockTempo() {
        audio.setTempo(bpm)
        let moving = playingBeatId != nil || isRecording || countingIn
        audio.setClick(on: clickOn || countingIn, gain: max(clickGain, countingIn ? 0.45 : 0), bpm: bpm, playhead: playhead, playing: moving)
    }

    func nudgeOctave(_ delta: Int) {
        pianoOctave = min(5, max(1, pianoOctave + delta))
    }

    /// Z = transpose down, X = transpose up (live keyboard).
    func nudgeTranspose(_ delta: Int) {
        pianoTranspose = min(12, max(-12, pianoTranspose + delta))
    }

    func cycleCountIn() {
        switch countInBars {
        case 1: countInBars = 2
        case 2: countInBars = 4
        default: countInBars = 1
        }
    }

    var countInLabel: String { "\(countInBars) BAR" }

    /// Beat count while counting in. One bar is four beats. Longer counts repeat 1–4.
    var countInReadout: String {
        guard countIn > 0 else { return "" }
        return "\(countIn)"
    }

    func remember() {
        let now = Date()
        if now.timeIntervalSince(lastRemember) < 0.7 { return }
        lastRemember = now
        undoStack.append((tracks, songBars))
        if undoStack.count > 40 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    func undo() {
        guard let last = undoStack.popLast() else {
            flash("Nothing to undo")
            return
        }
        redoStack.append((tracks, songBars))
        tracks = last.tracks
        songBars = last.songBars
        restoreHistorySelection()
        flash("Undone")
    }

    func redo() {
        guard let next = redoStack.popLast() else {
            flash("Nothing to redo")
            return
        }
        undoStack.append((tracks, songBars))
        tracks = next.tracks
        songBars = next.songBars
        restoreHistorySelection()
        flash("Redone")
    }

    private func restoreHistorySelection() {
        if tracks.contains(where: { $0.id == selectedTrackId }) == false {
            selectedTrackId = tracks.first?.id ?? "trk-master"
        }
        if let clipID = selectedClipId, tracks.contains(where: { $0.clips.contains { $0.id == clipID } }) == false {
            selectedClipId = nil
        }
        sync.pullFromStore(syncAudio: false)
        sync.selectedTrackID = selectedTrackId
        pushMix()
        refreshStripMeters()
        scheduleSave()
    }

    func updateTrack(_ id: String, _ patch: (inout DawTrack) -> Void) {
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { return }
        if controlHeld == false { remember() }
        let beforeDb = tracks[index].faderDb
        patch(&tracks[index])
        if tracks[index].id.hasPrefix("trk-group-"), let group = Int(tracks[index].id.dropFirst("trk-group-".count)) {
            let delta = tracks[index].faderDb - beforeDb
            if abs(delta) > 0.001 {
                for member in tracks.indices where tracks[member].groupIndex == group {
                    tracks[member].faderDb = min(6, max(-60, tracks[member].faderDb + delta))
                    sync.mirrorTrack(tracks[member])
                }
            }
        }
        if let slot = padSlot(id), padChannels.indices.contains(slot) {
            let db = tracks[index].faderDb
            padChannels[slot].volume = db <= -59 ? 0 : pow(10, db / 20)
            padChannels[slot].mute = tracks[index].mute
        }
        pushMix()
        refreshStripMeters()
        sync.mirrorTrack(tracks[index])
        if controlHeld == false { scheduleSave() }
    }

    func beginArrangementEdit() { remember() }

    func endArrangementEdit() {
        pushMix()
        scheduleSave()
    }

    func moveClip(trackID: String, clipID: String, startBar: Double) {
        guard let trackIndex = tracks.firstIndex(where: { $0.id == trackID }),
              let index = tracks[trackIndex].clips.firstIndex(where: { $0.id == clipID }) else { return }
        let length = tracks[trackIndex].clips[index].lenBars
        let start = min(Double(songBars) + 1 - length, max(1, startBar))
        let next = snapped(start, division: quantizeDivision ?? 4)
        let delta = next - tracks[trackIndex].clips[index].startBar
        guard delta != 0 else { return }
        tracks[trackIndex].clips[index].startBar = next
        for noteIndex in tracks[trackIndex].clips[index].notes.indices {
            tracks[trackIndex].clips[index].notes[noteIndex].startBar += delta
        }
    }

    func moveNote(trackID: String, clipID: String, noteID: String, startBar: Double, slot: Int? = nil) {
        let pads = trackID == "trk-rmpad" || trackID.hasPrefix("trk-pad-")
        updateTrack(trackID) { track in
            guard let index = track.clips.firstIndex(where: { $0.id == clipID }),
                  let noteIndex = track.clips[index].notes.firstIndex(where: { $0.id == noteID }) else { return }
            if let slot {
                if pads {
                    let next = min(7, max(0, slot))
                    track.clips[index].notes[noteIndex].slot = next
                    let name = self.padChannels.indices.contains(next) ? self.padChannels[next].name : "Pad \(next + 1)"
                    track.clips[index].notes[noteIndex].name = name
                } else {
                    let next = min(96, max(24, slot))
                    track.clips[index].notes[noteIndex].slot = next
                    track.clips[index].notes[noteIndex].name = self.pianoNoteName(next)
                }
            }
            let length = track.clips[index].notes[noteIndex].lenBars
            let start = min(Double(self.songBars) + 1 - length, max(1, startBar))
            track.clips[index].notes[noteIndex].startBar = self.snapped(start, division: self.quantizeDivision ?? 4)
        }
        selectedNoteId = noteID
        selectedClipId = clipID
        selectedTrackId = trackID
    }

    func finishNoteEdit(trackID: String, clipID: String) {
        renderMidiClip(trackID: trackID, clipID: clipID)
    }

    func deleteNote(trackID: String, clipID: String, noteID: String) {
        updateTrack(trackID) { track in
            guard let index = track.clips.firstIndex(where: { $0.id == clipID }) else { return }
            track.clips[index].notes.removeAll { $0.id == noteID }
            if track.clips[index].notes.isEmpty {
                if let fileName = track.clips[index].fileName {
                    try? FileManager.default.removeItem(at: self.stemsURL.appendingPathComponent(fileName))
                }
                track.clips.remove(at: index)
            } else {
                self.fitClip(&track.clips[index])
            }
        }
        if selectedNoteId == noteID { selectedNoteId = nil }
        if tracks.contains(where: { $0.clips.contains { $0.id == clipID && $0.notes.isEmpty == false } }) {
            renderMidiClip(trackID: trackID, clipID: clipID)
        }
        flash("Hit deleted")
    }

    func resizeNote(trackID: String, clipID: String, noteID: String, delta: Double) {
        let step = 1.0 / Double(max(1, quantizeDivision ?? 4))
        updateTrack(trackID) { track in
            guard let clipIndex = track.clips.firstIndex(where: { $0.id == clipID }),
                  let noteIndex = track.clips[clipIndex].notes.firstIndex(where: { $0.id == noteID }) else { return }
            let next = min(8, max(step, track.clips[clipIndex].notes[noteIndex].lenBars + delta))
            track.clips[clipIndex].notes[noteIndex].lenBars = (next / step).rounded() * step
            self.fitClip(&track.clips[clipIndex])
        }
        finishNoteEdit(trackID: trackID, clipID: clipID)
    }

    func duplicateNote(trackID: String, clipID: String, noteID: String) {
        var created: String?
        updateTrack(trackID) { track in
            guard let clipIndex = track.clips.firstIndex(where: { $0.id == clipID }),
                  let noteIndex = track.clips[clipIndex].notes.firstIndex(where: { $0.id == noteID }) else { return }
            var copy = track.clips[clipIndex].notes[noteIndex]
            copy.id = "nt-\(UUID().uuidString.prefix(8))"
            copy.startBar = self.snapped(copy.startBar + copy.lenBars, division: self.quantizeDivision ?? 4)
            track.clips[clipIndex].notes.append(copy)
            self.fitClip(&track.clips[clipIndex])
            created = copy.id
        }
        if let created { selectedNoteId = created }
        finishNoteEdit(trackID: trackID, clipID: clipID)
    }

    func duplicateLoop(trackID: String) {
        updateTrack(trackID) { track in
            let copies: [DawClip] = track.clips.map { clip in
                var copy = clip
                copy.id = "cl-\(UUID().uuidString.prefix(8))"
                copy.startBar = clip.startBar + max(clip.lenBars, 1)
                copy.notes = clip.notes.map { note in
                    var hit = note
                    hit.id = "nt-\(UUID().uuidString.prefix(8))"
                    hit.startBar += max(clip.lenBars, 1)
                    return hit
                }
                return copy
            }
            track.clips.append(contentsOf: copies)
        }
        flash("Loop duplicated")
    }

    func quantizeArrangement(division: Int) {
        quantizeDivision = division
        let targets = tracks.filter { $0.id == "trk-rmpad" || $0.id.hasPrefix("trk-pad-") || $0.id == "trk-piano" || $0.id.hasPrefix("trk-inst-") || $0.kind == .instrument }
        for track in targets {
            for clip in track.clips where clip.notes.isEmpty == false {
                quantize(trackID: track.id, clipID: clip.id, division: division)
            }
        }
        if targets.allSatisfy({ $0.clips.allSatisfy { $0.notes.isEmpty } }) {
            flash("Quantize set to 1/\(division)")
        }
    }

    /// Adds or removes bars. Clips that already ran the full song grow with it.
    func extendSong(by delta: Int) {
        setSongBars(songBars + delta)
    }

    func setSongBars(_ count: Int, recordUndo: Bool = true, adjustClips: Bool = true) {
        let next = min(128, max(4, count))
        let previous = songBars
        guard next != previous else { return }
        if recordUndo { remember() }
        songBars = next
        if adjustClips {
            applySongLength(from: previous, to: next)
        } else if playhead > Double(next) + 1 {
            playhead = Double(next) + 1
        }
        let song = Double(songBars)
        loopBars = min(song, max(4, loopBars))
        if loopStart + loopBars > song + 1 {
            loopStart = max(1, song + 1 - loopBars)
        }
        ensureSeqGrid()
        if adjustClips { scheduleSave() }
    }

    /// Applies clip grow or trim once, after the ruler drag settles, so the playhead does not chase every tick.
    func finishSongBarsDrag(from original: Int) {
        let start = min(128, max(4, original))
        guard start != songBars else { return }
        applySongLength(from: start, to: songBars)
        scheduleSave()
    }

    private func applySongLength(from previous: Int, to next: Int) {
        guard next != previous else { return }
        if next > previous {
            let added = Double(next - previous)
            for trackIndex in tracks.indices {
                for clipIndex in tracks[trackIndex].clips.indices {
                    let clip = tracks[trackIndex].clips[clipIndex]
                    if clip.looped {
                        tracks[trackIndex].clips[clipIndex].lenBars = max(0.25, Double(next) + 1 - clip.startBar)
                        continue
                    }
                    let end = clip.startBar + clip.lenBars
                    if clip.startBar <= 1.05, end >= Double(previous) - 0.2 {
                        tracks[trackIndex].clips[clipIndex].lenBars += added
                    }
                }
            }
        } else {
            let limit = Double(next) + 1
            for trackIndex in tracks.indices {
                tracks[trackIndex].clips = tracks[trackIndex].clips.compactMap { clip in
                    var clip = clip
                    if clip.startBar >= limit { return nil }
                    let end = clip.startBar + clip.lenBars
                    if end > limit { clip.lenBars = max(0.5, limit - clip.startBar) }
                    return clip
                }
            }
            if playhead > limit { playhead = limit }
        }
    }

    /// Moves the arrangement playhead. Playback starts only from the play button.
    func seekArrangement(to bar: Double) {
        let limit = Double(max(1, songBars)) + 0.99
        playhead = min(limit, max(1, bar))
        if playingBeatId == "arrangement" {
            resumeArrangement()
        }
        lastSeqStep = -1
    }

    /// Pad transport. Starts the arrangement clock even when the strips have no audio file, so the sequencer and metronome stay on the same playhead.
    func togglePadClock() {
        if playingBeatId != nil {
            stopTransport(rewind: false)
            return
        }
        startArrangement(allowEmpty: true)
    }

    var seqStepCount: Int { max(1, seqBars) * 4 * max(1, seqStepsPerBeat) }

    func setSeqBars(_ count: Int) {
        let next = min(128, max(1, count))
        guard next != seqBars else { return }
        seqBars = next
        ensureSeqGrid()
        lastSeqStep = -1
    }

    var seqPlayheadStep: Int {
        let musical = max(0, playhead - 1)
        let cycle = Double(max(1, seqBars))
        let wrapped = musical.truncatingRemainder(dividingBy: cycle)
        let step = Int(floor(wrapped * Double(4 * max(1, seqStepsPerBeat)) + 0.0001))
        return min(max(0, seqStepCount - 1), step)
    }

    func ensureSeqGrid() {
        let count = seqStepCount
        if seqGrid.count != 8 {
            seqGrid = Array(repeating: [], count: 8)
        }
        for slot in 0..<8 {
            if seqGrid[slot].count < count {
                seqGrid[slot].append(contentsOf: Array(repeating: PadSeqHit(), count: count - seqGrid[slot].count))
            } else if seqGrid[slot].count > count {
                seqGrid[slot].removeLast(seqGrid[slot].count - count)
            }
        }
    }

    func seqIsOn(slot: Int, step: Int) -> Bool {
        guard seqGrid.indices.contains(slot), seqGrid[slot].indices.contains(step) else { return false }
        return seqGrid[slot][step].on
    }

    func toggleSeq(slot: Int, step: Int) {
        ensureSeqGrid()
        guard seqGrid.indices.contains(slot), seqGrid[slot].indices.contains(step) else { return }
        seqGrid[slot][step].on.toggle()
        if seqGrid[slot][step].on {
            playPad(slot: slot, velocity: seqGrid[slot][step].velocity, capture: false)
        }
    }

    func setSeqDivision(_ stepsPerBeat: Int) {
        let next = [1, 2, 4, 8].contains(stepsPerBeat) ? stepsPerBeat : 4
        guard next != seqStepsPerBeat else { return }
        ensureSeqGrid()
        let oldCount = max(1, seqBars) * 4 * seqStepsPerBeat
        let previous = seqGrid
        seqStepsPerBeat = next
        let newCount = seqStepCount
        var mapped = Array(repeating: Array(repeating: PadSeqHit(), count: newCount), count: 8)
        for slot in 0..<8 {
            for step in 0..<min(oldCount, previous[slot].count) where previous[slot][step].on {
                let ratio = Double(step) / Double(oldCount)
                let dest = min(newCount - 1, Int((ratio * Double(newCount)).rounded()))
                mapped[slot][dest] = previous[slot][step]
            }
        }
        seqGrid = mapped
        lastSeqStep = -1
    }

    /// Writes the step grid onto the RMPad arrangement track. Playback stays on the pad engine and the same playhead.
    func sendSequenceToTimeline() {
        ensurePadTracks()
        ensureSeqGrid()
        let stepBars = 1.0 / Double(4 * max(1, seqStepsPerBeat))
        var notes: [MidiNote] = []
        for slot in 0..<8 {
            for step in 0..<seqGrid[slot].count where seqGrid[slot][step].on {
                let name = padChannels.indices.contains(slot) ? padChannels[slot].name : "Pad \(slot + 1)"
                notes.append(MidiNote(
                    id: "nt-\(UUID().uuidString)",
                    slot: slot,
                    startBar: 1 + Double(step) * stepBars,
                    lenBars: stepBars,
                    velocity: seqGrid[slot][step].velocity,
                    name: name
                ))
            }
        }
        if songBars < seqBars { setSongBars(seqBars) }
        let clip = DawClip(
            id: "cl-seq-rmpad",
            startBar: 1,
            lenBars: Double(max(1, seqBars)),
            label: "SEQ \(seqBars) BARS",
            seed: "seq-rmpad",
            fileName: nil,
            looped: false,
            notes: notes
        )
        if let index = tracks.firstIndex(where: { $0.id == "trk-rmpad" }) {
            tracks[index].clips.removeAll { $0.id == "cl-seq-rmpad" }
            tracks[index].clips.insert(clip, at: 0)
        }
        selectedTrackId = "trk-rmpad"
        selectedClipId = clip.id
        showPadArrangement = true
        flash(notes.isEmpty ? "Cleared the sequence on the timeline" : "Sequence is on the RMPad timeline")
        scheduleSave()
    }

    private func fireSequenceStep() {
        guard showSequencer || seqGrid.contains(where: { $0.contains(where: \.on) }) else { return }
        guard playingBeatId != nil || (isRecording && countingIn == false) else {
            lastSeqStep = -1
            return
        }
        ensureSeqGrid()
        let step = seqPlayheadStep
        guard step != lastSeqStep else { return }
        if lastSeqStep < 0 || step < lastSeqStep {
            triggerSeq(step)
        } else {
            var index = lastSeqStep + 1
            while index <= step && index - lastSeqStep <= 8 {
                triggerSeq(index)
                index += 1
            }
        }
        lastSeqStep = step
    }

    private func triggerSeq(_ step: Int) {
        guard step >= 0 else { return }
        for slot in 0..<8 where seqIsOn(slot: slot, step: step) {
            playPad(slot: slot, velocity: seqGrid[slot][step].velocity, capture: false)
        }
    }

    /// Plays piano MIDI when the RMPad playhead reaches a note on an instrument track.
    private func soundTimelinePiano() {
        let head = playhead
        var from = noteScanHead
        if head + 0.05 < from || head > from + 1 {
            soundedNoteIDs.removeAll()
            from = head - 0.02
        }
        for track in tracks where track.mute == false && (track.id == "trk-piano" || track.id.hasPrefix("trk-inst-")) {
            for clip in track.clips {
                for note in clip.notes where note.startBar >= from && note.startBar <= head {
                    guard soundedNoteIDs.insert(note.id).inserted else { continue }
                    audio.setPianoTone(cutoff: Float(pianoFilter), reverb: Float(pianoReverb))
                    audio.playPianoNote(note.slot, velocity: note.velocity, kind: pianoEngine(pianoPatch), filter: Float(pianoFilter), bankFile: pianoBankFile(pianoPatch))
                }
            }
        }
        noteScanHead = head
    }

    private func resumeArrangement() {
        let voices = stripVoices()
        guard !voices.isEmpty else { return }
        audio.setTempo(bpm)
        let started = audio.playStrips(voices, silenceClick: false)
        guard started > 0 else { return }
        playingBeatId = "arrangement"
        pushMix()
        applyLiveAutomation()
        audio.setClick(on: clickOn, gain: clickGain, bpm: bpm, playhead: playhead, playing: true)
        refreshClock()
    }

    /// Soft loop wrap: retarget strip files to the new playhead without stopping the click clock.
    private func retargetArrangementLoop() {
        let voices = stripVoices()
        if voices.isEmpty == false {
            audio.retargetStrips(voices)
        }
        pushMix()
        applyLiveAutomation()
    }

    private func applyLiveAutomation() {
        let soloed = tracks.contains { $0.solo && $0.id != "trk-master" }
        for track in tracks where track.id != "trk-master" {
            let audible = track.mute == false && (soloed == false || track.solo)
            let volumeAuto = automationValue(trackID: track.id, kind: .volume, at: playhead)
            let speedAuto = automationValue(trackID: track.id, kind: .speed, at: playhead)
            let fxAuto = automationValue(trackID: track.id, kind: .effect, at: playhead)
            let base = audible ? Float(min(1.4, CoachFormat.linear(db: track.faderDb))) : 0
            var gain = base * Float(volumeAuto)
            switch track.automationFX {
            case .filter, .eq:
                gain *= Float(0.35 + 0.65 * fxAuto)
            case .reverb, .chorus:
                gain *= Float(max(0.25, 1 - fxAuto * 0.35))
            case .echo, .delay:
                gain *= Float(max(0.3, 1 - fxAuto * 0.25))
            case .compressor:
                gain *= Float(1 + fxAuto * 0.2)
            case .distortion:
                gain *= Float(1 + fxAuto * 0.35)
            }
            if track.insertFX.contains(where: { $0 == "Compressor" }) { gain *= 1.15 }
            if track.insertFX.contains(where: { $0 == "Distortion" }) { gain *= 1.25 }
            if track.insertFX.contains(where: { $0 == "Reverb" || $0 == "Chorus" }) { gain *= 0.9 }
            audio.setStrip(trackID: track.id, volume: gain, pan: Float(max(-1, min(1, track.pan / 64))))
            let rate = Float(0.5 + speedAuto)
            audio.setStripRate(trackID: track.id, rate: rate)
            if track.id == "trk-piano" || track.id.hasPrefix("trk-inst-") {
                let cutoff = Float(0.2 + 0.8 * (track.automationFX == .filter || track.automationFX == .eq ? fxAuto : pianoFilter))
                let wet = Float(track.automationFX == .reverb || track.automationFX == .chorus ? fxAuto : pianoReverb)
                audio.setPianoTone(cutoff: cutoff, reverb: wet)
            }
            if track.insertFX.isEmpty == false {
                audio.applyInsertStack(trackID: track.id, names: track.insertFX)
            } else if fxAuto > 0.02 {
                audio.setStripFX(trackID: track.id, effect: track.automationFX, amount: Float(fxAuto))
            } else {
                // No insert / no FX automation — keep the file dry and full-level.
                audio.setStripFX(trackID: track.id, effect: track.automationFX, amount: 0)
            }
        }
    }

    func duplicateClip(trackID: String, clipID: String) {
        guard let track = tracks.first(where: { $0.id == trackID }),
              let clip = track.clips.first(where: { $0.id == clipID }),
              clip.fileName != nil || clip.notes.isEmpty == false else { return }
        updateTrack(trackID) { track in
            var copy = clip
            copy.id = "cl-\(UUID().uuidString)"
            copy.notes = clip.notes.map { note in
                var copyNote = note
                copyNote.id = "nt-\(UUID().uuidString)"
                return copyNote
            }
            copy.looped = false
            let room = Double(songBars) + 1 - clip.startBar
            let natural = min(clip.lenBars, room)
            let next = clip.startBar + (clip.looped ? natural : clip.lenBars)
            if next < Double(songBars) + 0.5 {
                copy.startBar = next
                copy.lenBars = min(natural, Double(songBars) + 1 - next)
            } else {
                copy.startBar = clip.startBar
                copy.lenBars = natural
            }
            track.clips.append(copy)
        }
        flash("Clip duplicated")
    }

    func loopClipToEnd(trackID: String, clipID: String) {
        guard let clip = tracks.first(where: { $0.id == trackID })?.clips.first(where: { $0.id == clipID }),
              clip.fileName != nil || clip.notes.isEmpty == false else { return }
        updateTrack(trackID) { track in
            guard let index = track.clips.firstIndex(where: { $0.id == clipID }) else { return }
            track.clips[index].looped.toggle()
            if track.clips[index].looped {
                track.clips[index].lenBars = max(0.25, Double(songBars) + 1 - track.clips[index].startBar)
            } else if let url = audioURL(for: track.clips[index]) {
                let bar = 4 * 60 / Double(max(bpm, 1))
                let natural = max(0.25, AVAudioFile.lengthSeconds(url) / bar)
                let room = Double(songBars) + 1 - track.clips[index].startBar
                track.clips[index].lenBars = min(room, natural)
            }
        }
        flash(clip.looped ? "Clip plays once" : "Clip loops to the last bar")
    }

    func splitClipAtPlayhead(trackID: String, clipID: String) {
        let cut = snapped(playhead, division: quantizeDivision ?? 4)
        remember()
        var didSplit = false
        updateTrack(trackID) { track in
            guard let index = track.clips.firstIndex(where: { $0.id == clipID }) else { return }
            let clip = track.clips[index]
            let end = clip.startBar + clip.lenBars
            guard cut > clip.startBar + 0.05, cut < end - 0.05 else { return }
            var left = clip
            left.lenBars = cut - clip.startBar
            left.notes = clip.notes.compactMap { note in
                var next = note
                if next.startBar >= cut { return nil }
                if next.startBar + next.lenBars > cut { next.lenBars = max(0.05, cut - next.startBar) }
                return next
            }
            var right = clip
            right.id = "cl-\(UUID().uuidString)"
            right.startBar = cut
            right.lenBars = end - cut
            right.looped = false
            right.notes = clip.notes.compactMap { note in
                guard note.startBar >= cut - 0.001 else { return nil }
                var next = note
                next.id = "nt-\(UUID().uuidString)"
                return next
            }
            track.clips[index] = left
            track.clips.insert(right, at: index + 1)
            didSplit = true
        }
        if didSplit {
            flash("Split at the playhead")
            scheduleSave()
        }
    }

    func playPad(slot: Int, velocity: Float = 1, capture: Bool = true) {
        guard padChannels.indices.contains(slot) else { return }
        if let division = activePadQuantize(slot) {
            let target = inputGrid(playhead, division: division)
            let delay = (target - playhead) * (4 * 60 / Double(max(bpm, 1)))
            if delay > 0.02 {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    self.firePad(slot: slot, velocity: velocity, capture: capture, bar: target)
                }
                return
            }
            firePad(slot: slot, velocity: velocity, capture: capture, bar: target)
            return
        }
        firePad(slot: slot, velocity: velocity, capture: capture, bar: playhead)
    }

    private func firePad(slot: Int, velocity: Float, capture: Bool, bar: Double) {
        guard padChannels.indices.contains(slot) else { return }
        var lane = padChannels[slot]
        // Never play the synthetic blip kit when a bundled one-shot exists.
        if lane.fileName == nil || resolvedPadURL(lane.fileName ?? "") == nil,
           PadChannel.console.indices.contains(slot),
           let fallback = PadChannel.console[slot].fileName,
           resolvedPadURL(fallback) != nil {
            padChannels[slot].fileName = fallback
            lane = padChannels[slot]
        }
        let soloed = padChannels.contains { $0.solo }
        let audible = lane.mute == false && (soloed == false || lane.solo)
        let gain = audible ? Float(lane.volume) * velocity * rmpadGroupGain() : 0
        // Play first, then paint meters — keeps the Mac key path snappy.
        let file = lane.fileName.flatMap(resolvedPadURL)
        if gain > 0.02 {
            audio.playStudioPad(slot, velocity: gain, file: file, pan: Float(lane.pan), trimStart: lane.trimStart, trimEnd: lane.trimEnd)
        }
        // Sequencer hits must not flip selectedPad — that rebuilt the whole pad chrome.
        if capture, selectedPad != slot { selectedPad = slot }
        paintPadHit(slot: slot, velocity: Double(velocity))
        guard gain > 0.02 else { return }
        let punched = recordMode == "pads" && countPunchBeat >= 0 && audio.clickBeatNow + 0.03 >= Double(countPunchBeat)
        let recording = capture && recordMode == "pads" && ((isRecording && countingIn == false && recordStartedAt != nil) || punched)
        guard recording else { return }
        padHits.append((slot: slot, seconds: bar, velocity: gain))
    }

    func activePadQuantize(_ slot: Int) -> Int? {
        guard padAutoQuantize || padQuantizeSlots.contains(slot) else { return nil }
        return max(1, padInputDivision)
    }

    func setPadQuantize(slot: Int, division: Int?, enabled: Bool) {
        var slots = padQuantizeSlots
        if enabled {
            slots.insert(slot)
            if let division { padInputDivision = division }
        } else {
            slots.remove(slot)
        }
        padQuantizeSlots = slots
    }

    /// Nearest grid line, or the next one when the hit is clearly between lines.
    func inputGrid(_ bar: Double, division: Int) -> Double {
        let step = 1.0 / Double(max(1, division))
        let fromZero = max(0, bar - 1)
        let nearest = (fromZero / step).rounded() * step
        let seconds = abs(fromZero - nearest) * (4 * 60 / Double(max(bpm, 1)))
        if seconds <= 0.03 { return min(Double(songBars) + 0.99, max(1, nearest + 1)) }
        let next = (fromZero / step).rounded(.up) * step
        return min(Double(songBars) + 0.99, max(1, next + 1))
    }

    func openPadPiano(_ slot: Int) {
        pianoFull = false
        showSequencer = false
        openPadPianoSurface(mapSlot: slot)
    }

    /// Computer key → MIDI for Quick Keys (A=C … K=C+1), relative to `pianoOctave`.
    func pianoMidi(forQuickKey key: Character) -> Int? {
        let base = (pianoOctave + 1) * 12
        let map: [Character: Int] = [
            "a": 0, "w": 1, "s": 2, "e": 3, "d": 4,
            "f": 5, "t": 6, "g": 7, "y": 8, "h": 9,
            "u": 10, "j": 11, "k": 12
        ]
        guard let lowered = key.lowercased().first, let semi = map[lowered] else { return nil }
        return base + semi
    }

    /// Plays a bank sound on the pad without replacing the loaded sample.
    func previewPad(slot: Int, fileName: String?) {
        guard padChannels.indices.contains(slot) else { return }
        let lane = padChannels[slot]
        let file = fileName.flatMap(resolvedPadURL)
        paintPadHit(slot: slot, velocity: 0.9)
        audio.playStudioPad(slot, velocity: Float(max(0.2, lane.volume)) * 0.9 * rmpadGroupGain(), file: file, pan: Float(lane.pan))
    }

    /// Meter paint only — must not touch observed `padChannels` or transport rebuilds every hit.
    private func paintPadHit(slot: Int, velocity: Double) {
        guard padHitPeak.indices.contains(slot) else { return }
        padHitPeak[slot] = velocity
        padHitAt[slot] = Date()
    }

    func padHitLevel(slot: Int, at date: Date = Date()) -> Double {
        guard padHitPeak.indices.contains(slot), padChannels.indices.contains(slot) else { return 0 }
        let lane = padChannels[slot]
        if lane.mute { return 0 }
        let age = date.timeIntervalSince(padHitAt[slot])
        return padHitPeak[slot] * max(0, 1 - age / 0.45) * lane.volume
    }

    /// Pad lanes sum into the single RMPAD arrangement channel.
    private func rmpadGroupGain() -> Float {
        guard let group = tracks.first(where: { $0.id == "trk-rmpad" }) else { return 1 }
        if group.mute || group.faderDb <= -59 { return 0 }
        let arrangementSolo = tracks.contains {
            $0.solo && $0.id != "trk-master" && $0.id.hasPrefix("trk-pad-") == false
        }
        if arrangementSolo && group.solo == false { return 0 }
        return Float(min(1.4, CoachFormat.linear(db: group.faderDb)))
    }

    func playPiano(midi: Int, velocity: Float, hold: Bool = true) {
        let sounded = midi + pianoTranspose
        audio.setPianoPerformance(tune: Float(pianoTune), mod: Float(pianoMod))
        if pianoFull { padMapSlot = nil }
        if pianoFull == false, let slot = padMapSlot, padChannels.indices.contains(slot) {
            let file = padChannels[slot].fileName.flatMap(resolvedPadURL)
            audio.playPitchedPad(slot, midi: sounded, velocity: velocity * Float(max(0.2, padChannels[slot].volume)), file: file)
        } else {
            // Prefer the SF2 bank (Real Grand → YDP). Keep the bank warm so keys are not sine beeps.
            if let bank = pianoBankFile(pianoPatch) {
                audio.loadPianoBank(bank)
            }
            audio.setPianoTone(cutoff: Float(pianoFilter), reverb: Float(pianoReverb))
            audio.playPianoNote(
                sounded,
                velocity: velocity * Float(0.55 + pianoFilter * 0.45),
                kind: pianoEngine(pianoPatch),
                filter: Float(pianoFilter),
                bankFile: pianoBankFile(pianoPatch),
                hold: hold
            )
        }
        pianoHeld += 1
        pianoLastMidi = sounded
        let punched = recordMode == "piano" && countPunchBeat >= 0 && audio.clickBeatNow + 0.03 >= Double(countPunchBeat)
        guard isRecording, recordMode == "piano", recordStartedAt != nil || punched, countingIn == false || punched else { return }
        let start = quantizeDivision == nil ? playhead : gridBar(playhead)
        pianoHits.append((midi: sounded, start: start, velocity: velocity, end: -1))
    }

    func renameTrack(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false, let index = tracks.firstIndex(where: { $0.id == id }) else { return }
        tracks[index].name = trimmed
        if id.hasPrefix("trk-pad-"), let slot = Int(id.dropFirst("trk-pad-".count)), padChannels.indices.contains(slot) {
            padChannels[slot].name = trimmed
        }
        sync.mirrorTrack(tracks[index])
        scheduleSave()
    }

    func setPlaybackOutput(_ deviceID: UInt32, announce: Bool = true) {
        playbackDeviceID = deviceID
        _ = audio.setPlaybackDevice(id: deviceID)
        if playingBeatId == "arrangement" {
            let voices = stripVoices()
            if voices.isEmpty == false {
                audio.playStrips(voices, silenceClick: false)
            }
        }
        refreshPlaybackDevices()
        guard announce else { return }
        let label = playbackDevices.first(where: { $0.id == deviceID })?.name ?? "System Default"
        flash("Audio out · \(label)")
    }

    func releasePiano(midi: Int) {
        let sounded = midi + pianoTranspose
        audio.releasePianoNote(sounded)
        // Also release the raw midi in case transpose changed while held.
        if sounded != midi { audio.releasePianoNote(midi) }
        pianoHeld = max(0, pianoHeld - 1)
        guard recordStartedAt != nil, recordMode == "piano" else { return }
        if let index = pianoHits.lastIndex(where: { ($0.midi == sounded || $0.midi == midi) && $0.end < 0 }) {
            pianoHits[index].end = gridBar(playhead)
        }
    }

    func clearPianoLane() {
        guard let index = tracks.firstIndex(where: { $0.id == "trk-piano" }) else { return }
        for clip in tracks[index].clips {
            if let fileName = clip.fileName {
                try? FileManager.default.removeItem(at: stemsURL.appendingPathComponent(fileName))
            }
        }
        tracks[index].clips.removeAll()
        scheduleSave()
    }

    func cycleQuantize() {
        switch quantizeDivision {
        case nil: quantizeDivision = 8
        case 8: quantizeDivision = 16
        default: quantizeDivision = nil
        }
    }

    var quantizeLabel: String {
        switch quantizeDivision {
        case 8: "1/8"
        case 16: "1/16"
        case 4: "1/4"
        default: "OFF"
        }
    }

    /// Hits captured during the current pad or piano pass. The arrangement draws them before record stops.
    var liveHits: [LiveHit] {
        if recordMode == "pads" {
            return padHits.enumerated().map { index, hit in
                let slot = hit.slot % 8
                let name = padChannels.indices.contains(slot) ? padChannels[slot].name : "Pad \(slot + 1)"
                let length = 1.0 / Double(activePadQuantize(slot) ?? 16)
                return LiveHit(id: "live-pad-\(index)", slot: slot, startBar: hit.seconds, lenBars: length, name: name)
            }
        }
        if recordMode == "piano" {
            return pianoHits.enumerated().map { index, hit in
                let step = 1.0 / Double(quantizeDivision ?? 4)
                let length = hit.end < 0 ? step : max(step, hit.end - hit.start)
                return LiveHit(id: "live-key-\(index)", slot: hit.midi, startBar: hit.start, lenBars: length, name: pianoNoteName(hit.midi))
            }
        }
        return []
    }

    /// Musical position locked to the metronome. Quantize uses subdivisions of that same quarter-note grid.
    func gridBar(_ bar: Double) -> Double {
        snapped(bar, division: quantizeDivision ?? 4)
    }

    func previewPianoPhrase() {
        let base = (pianoOctave + 1) * 12
        let steps = [0, 4, 7, 12, 7, 4, 0]
        Task { @MainActor in
            for semi in steps {
                self.playPiano(midi: base + semi, velocity: 0.72)
                try? await Task.sleep(nanoseconds: 160_000_000)
                self.releasePiano(midi: base + semi)
            }
        }
    }

    func importPlugins(_ urls: [URL]) {
        let notes = urls.map { AUHostManager.shared.importUserFile($0) }
        AUHostManager.shared.scan()
        flash(notes.joined(separator: " "))
    }

    private func pianoBankFile(_ name: String) -> String? {
        switch name {
        case "Real Grand Piano", "YDP Grand Piano": return "YDPGrandPiano.sf2"
        case "Upright Piano KW": return "UprightPianoKW.sf2"
        default:
            return AUHostManager.shared.importedSoundFonts().first { $0.name == name }?.fileName
        }
    }

    private func pianoEngine(_ name: String) -> String {
        if AUHostManager.shared.instruments.contains(where: { $0.name == name && AUHostManager.shared.isElectricPiano($0) }) {
            return "ep"
        }
        switch name {
        case "Trap Horns", "Studio Trumpets", "Trumpets": return "brass"
        case "Orchestral Violins", "Violins": return "strings"
        case "Dark Trap Keys", "Crystal DX7", "Crystal", "Dark Keys": return "keys"
        case "Tine Electric Piano": return "ep"
        case "Reed Electric Piano": return "wurli"
        case "Trap Synth Lead", "Synth Lead": return "lead"
        case "Moog Sub 808", "Sub 808": return "bass"
        default: return "grand"
        }
    }

    func setPadPan(_ slot: Int, _ pan: Double) {
        guard padChannels.indices.contains(slot) else { return }
        padChannels[slot].pan = min(1, max(-1, pan))
    }

    func setPadVolume(_ slot: Int, _ volume: Double) {
        guard padChannels.indices.contains(slot) else { return }
        padChannels[slot].volume = min(1, max(0, volume))
    }

    func togglePadMute(_ slot: Int) {
        guard padChannels.indices.contains(slot) else { return }
        padChannels[slot].mute.toggle()
        if let index = tracks.firstIndex(where: { $0.id == "trk-pad-\(slot)" }) {
            tracks[index].mute = padChannels[slot].mute
        }
    }

    func togglePadSolo(_ slot: Int) {
        guard padChannels.indices.contains(slot) else { return }
        padChannels[slot].solo.toggle()
    }

    func padDecibels(_ slot: Int) -> Double {
        guard padChannels.indices.contains(slot) else { return -60 }
        let volume = padChannels[slot].volume
        return volume <= 0.001 ? -60 : 20 * log10(volume)
    }

    func setPadDecibels(_ slot: Int, _ decibels: Double) {
        guard padChannels.indices.contains(slot) else { return }
        let clamped = min(CoachFormat.gainCeilingDb, max(CoachFormat.gainFloorDb, decibels))
        padChannels[slot].volume = clamped <= -59 ? 0 : pow(10, clamped / 20)
        if let index = tracks.firstIndex(where: { $0.id == "trk-pad-\(slot)" }) {
            tracks[index].faderDb = clamped
        }
    }

    func setTrackDecibels(_ id: String, _ decibels: Double) {
        let clamped = min(CoachFormat.gainCeilingDb, max(CoachFormat.gainFloorDb, decibels))
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { return }
        tracks[index].faderDb = clamped
        if let slot = padSlot(id) {
            padChannels[slot].volume = clamped <= -59 ? 0 : pow(10, clamped / 20)
        }
        pushMix()
        refreshStripMeters()
    }

    func toggleArrangementMute(_ id: String) {
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { return }
        tracks[index].mute.toggle()
        if let slot = padSlot(id) {
            padChannels[slot].mute = tracks[index].mute
        }
        pushMix()
        refreshStripMeters()
    }

    func setPadTrim(_ slot: Int, start: Double, end: Double) {
        guard padChannels.indices.contains(slot) else { return }
        let lo = min(0.98, max(0, start))
        let hi = min(1, max(lo + 0.02, end))
        padChannels[slot].trimStart = lo
        padChannels[slot].trimEnd = hi
    }

    private var bundledSampleIndex: [String: URL]?

    func resolvedPadURL(_ stored: String) -> URL? {
        if stored.hasPrefix("sample:") == false {
            let local = padsURL.appendingPathComponent(stored)
            if FileManager.default.fileExists(atPath: local.path) { return local }
        }
        let relative = stored.hasPrefix("sample:") ? String(stored.dropFirst("sample:".count)) : stored
        let file = relative.split(separator: "/").last.map(String.init) ?? relative
        if bundledSampleIndex == nil { bundledSampleIndex = indexBundledSamples() }
        return bundledSampleIndex?[file.lowercased()]
    }

    /// Finds bundled wav and mp3 one-shots whether Xcode keeps the folder or copies them flat.
    private func indexBundledSamples() -> [String: URL] {
        var found: [String: URL] = [:]
        guard let root = Bundle.main.resourceURL else { return found }
        let manager = FileManager.default
        func take(_ url: URL) {
            let ext = url.pathExtension.lowercased()
            guard ["wav", "mp3", "aif", "aiff", "caf"].contains(ext) else { return }
            guard url.lastPathComponent.hasPrefix("._") == false else { return }
            found[url.lastPathComponent.lowercased()] = url
        }
        func walk(_ url: URL, depth: Int) {
            var isDirectory: ObjCBool = false
            guard manager.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return }
            if isDirectory.boolValue == false {
                take(url)
                return
            }
            guard depth < 6, let children = try? manager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else { return }
            for child in children { walk(child, depth: depth + 1) }
        }
        walk(root, depth: 0)
        return found
    }

    func assignSample(_ slot: Int, _ sample: PadSample) {
        guard padChannels.indices.contains(slot) else { return }
        padChannels[slot].name = sample.name
        padChannels[slot].fileName = sample.storedName
        padChannels[slot].trimStart = 0
        padChannels[slot].trimEnd = 1
        selectedPad = slot
        if let index = tracks.firstIndex(where: { $0.id == "trk-pad-\(slot)" }) {
            tracks[index].name = sample.name
        }
        keepInUserBank(name: sample.name, fileName: sample.storedName)
        playPad(slot: slot, velocity: 0.9, capture: false)
    }

    func assignPad(_ slot: Int, name: String) {
        guard padChannels.indices.contains(slot) else { return }
        padChannels[slot].name = name
        padChannels[slot].fileName = nil
        padChannels[slot].trimStart = 0
        padChannels[slot].trimEnd = 1
        selectedPad = slot
        if let index = tracks.firstIndex(where: { $0.id == "trk-pad-\(slot)" }) {
            tracks[index].name = name
        }
        playPad(slot: slot, velocity: 0.9, capture: false)
    }

    func assignUserPad(_ slot: Int, _ sound: UserPadSound) {
        guard padChannels.indices.contains(slot) else { return }
        padChannels[slot].name = sound.name
        padChannels[slot].fileName = sound.fileName
        padChannels[slot].trimStart = 0
        padChannels[slot].trimEnd = 1
        selectedPad = slot
        if let index = tracks.firstIndex(where: { $0.id == "trk-pad-\(slot)" }) {
            tracks[index].name = sound.name
        }
        playPad(slot: slot, velocity: 0.9, capture: false)
    }

    @discardableResult
    func importUserPadSounds(_ urls: [URL], kind: String = "pad") -> [URL] {
        var copies: [URL] = []
        let bankKind = kind == "loop" ? "loop" : "pad"
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let destination = storePlayableAudio(from: url, into: padsURL, prefix: "pad") else { continue }
            let fileName = destination.lastPathComponent
            userPadSounds.insert(UserPadSound(name: url.deletingPathExtension().lastPathComponent, fileName: fileName, kind: bankKind), at: 0)
            copies.append(destination)
        }
        guard copies.isEmpty == false else {
            flash("Could not add that sound")
            return []
        }
        saveUserPadSounds()
        let label = bankKind == "loop" ? "Loop" : "RMPad sound"
        flash(copies.count == 1 ? "\(label) added to your sound bank" : "\(copies.count) \(label.lowercased())s added to your sound bank")
        return copies
    }

    /// Loads a sound already stored in the user bank onto its own arrangement track.
    func placeBankSoundOnArrangement(_ sound: UserPadSound) {
        guard let url = resolvedPadURL(sound.fileName) else {
            flash("That sound is missing from the bank")
            return
        }
        importArrangementFiles([url])
    }

    /// Copies a pack's one-shots and loops into the user sound bank so they can be dragged onto the arrangement.
    func installSoundPack(name: String, samples: [PadSample]) {
        var added = 0
        for sample in samples {
            guard userPadSounds.contains(where: { $0.fileName == sample.storedName }) == false else { continue }
            userPadSounds.insert(UserPadSound(name: sample.name, fileName: sample.storedName, kind: "loop"), at: 0)
            added += 1
        }
        saveUserPadSounds()
        flash(added == 0 ? "\(name) is already in your sound bank" : "\(name) downloaded to your sound bank")
    }

    func deleteUserPadSound(_ sound: UserPadSound) {
        userPadSounds.removeAll { $0.fileName == sound.fileName }
        if sound.fileName.hasPrefix("sample:") == false {
            try? FileManager.default.removeItem(at: padsURL.appendingPathComponent(sound.fileName))
        }
        saveUserPadSounds()
        flash("Removed from your sound bank")
    }

    private func keepInUserBank(name: String, fileName: String) {
        guard userPadSounds.contains(where: { $0.fileName == fileName }) == false else { return }
        userPadSounds.insert(UserPadSound(name: name, fileName: fileName), at: 0)
        saveUserPadSounds()
    }

    func deleteTake(_ id: String) {
        guard let take = takes.first(where: { $0.id == id }) else { return }
        takes.removeAll { $0.id == id }
        for index in tracks.indices {
            let removed = tracks[index].clips.filter { clip in
                clip.seed == id || clip.id == "cl-\(id)" || (take.fileName != nil && clip.fileName == take.fileName)
            }
            for clip in removed {
                if let fileName = clip.fileName, fileName != take.fileName {
                    try? FileManager.default.removeItem(at: stemsURL.appendingPathComponent(fileName))
                }
            }
            tracks[index].clips.removeAll { clip in
                removed.contains { $0.id == clip.id }
            }
        }
        if selectedClipId?.hasSuffix(id) == true { selectedClipId = nil }
        if let fileName = take.fileName {
            let stillUsed = takes.contains { $0.fileName == fileName }
            if stillUsed == false {
                try? FileManager.default.removeItem(at: stemsURL.appendingPathComponent(fileName))
            }
        }
        flash("Take deleted")
        scheduleSave()
    }

    private func loadUserPadSounds() {
        let index = padsURL.appendingPathComponent("index.json")
        guard let data = try? Data(contentsOf: index),
              let sounds = try? JSONDecoder().decode([UserPadSound].self, from: data) else { return }
        userPadSounds = sounds
    }

    private func saveUserPadSounds() {
        let index = padsURL.appendingPathComponent("index.json")
        guard let data = try? JSONEncoder().encode(userPadSounds) else { return }
        try? data.write(to: index, options: .atomic)
    }

    func suspendStudio() {
        stopTransport(rewind: false)
        audio.suspend()
    }

    func resumeStudio() {
        audio.resume()
    }

    func importPadRenders(_ files: [(name: String, url: URL)], bpm: Int) {
        guard !files.isEmpty else {
            flash("Record some pad hits first")
            return
        }
        remember()
        self.bpm = min(180, max(70, bpm))
        audio.setTempo(self.bpm)
        var added = 0
        for file in files {
            let ext = file.url.pathExtension.isEmpty ? "wav" : file.url.pathExtension
            let fileName = "pad-\(UUID().uuidString).\(ext)"
            let destination = stemsURL.appendingPathComponent(fileName)
            do {
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.copyItem(at: file.url, to: destination)
            } catch {
                continue
            }
            let seconds = max(0.25, AVAudioFile.lengthSeconds(destination))
            let bars = max(1, (seconds * Double(self.bpm) / 240 * 10).rounded() / 10)
            if Int(ceil(bars)) > songBars { songBars = min(128, max(songBars, Int(ceil(bars)))) }
            let id = "trk-\(UUID().uuidString.prefix(6))"
            let clip = DawClip(
                id: "cl-\(id)",
                startBar: 1,
                lenBars: min(bars, Double(songBars)),
                label: file.name,
                seed: String(id),
                fileName: fileName
            )
            let colors = ["38BDF8", "FF375F", "F59E0B", "A855F7", "10B981", "F472B6"]
            let track = DawTrack(
                id: String(id),
                num: String(format: "CH %02d", tracks.count),
                name: file.name.uppercased(),
                hex: colors[tracks.count % colors.count],
                faderDb: -3,
                pan: 0,
                mute: false,
                solo: false,
                arm: false,
                tuned: false,
                kind: .instrument,
                stereo: true,
                clips: [clip]
            )
            if let master = tracks.firstIndex(where: { $0.id == "trk-master" }) {
                tracks.insert(track, at: master)
            } else {
                tracks.append(track)
            }
            added += 1
        }
        pushMix()
        refreshStripMeters()
        scheduleSave()
        tab = .studio
        dawLandscape = false
        arrangementFull = false
        flash(added == 1 ? "Pad track added to the arrangement" : "\(added) pad tracks added to the arrangement")
    }

    func trimClipEdge(trackID: String, clipID: String, edgeStart: Double? = nil, edgeEnd: Double? = nil) {
        guard let trackIndex = tracks.firstIndex(where: { $0.id == trackID }),
              let index = tracks[trackIndex].clips.firstIndex(where: { $0.id == clipID }) else { return }
        var clip = tracks[trackIndex].clips[index]
        let oldEnd = clip.startBar + clip.lenBars
        if let edgeStart {
            let start = min(oldEnd - 0.25, max(1, (edgeStart * 4).rounded() / 4))
            clip.startBar = start
            clip.lenBars = max(0.25, oldEnd - start)
            clip.notes = clip.notes.compactMap { note in
                var note = note
                let noteEnd = note.startBar + note.lenBars
                if noteEnd <= start + 0.01 { return nil }
                if note.startBar < start {
                    note.lenBars = max(0.05, noteEnd - start)
                    note.startBar = start
                }
                return note
            }
        }
        if let edgeEnd {
            let end = max(clip.startBar + 0.25, min(Double(songBars) + 1, (edgeEnd * 4).rounded() / 4))
            clip.lenBars = end - clip.startBar
            clip.notes = clip.notes.compactMap { note in
                var note = note
                if note.startBar >= end - 0.01 { return nil }
                if note.startBar + note.lenBars > end {
                    note.lenBars = max(0.05, end - note.startBar)
                }
                return note
            }
        }
        tracks[trackIndex].clips[index] = clip
    }

    func transposeNotes(trackID: String, semitones: Int) {
        guard semitones != 0 else { return }
        let pads = trackID == "trk-rmpad" || trackID.hasPrefix("trk-pad-")
        updateTrack(trackID) { track in
            for clipIndex in track.clips.indices {
                for noteIndex in track.clips[clipIndex].notes.indices {
                    if pads {
                        let next = min(7, max(0, track.clips[clipIndex].notes[noteIndex].slot + semitones))
                        track.clips[clipIndex].notes[noteIndex].slot = next
                        let name = self.padChannels.indices.contains(next) ? self.padChannels[next].name : "Pad \(next + 1)"
                        track.clips[clipIndex].notes[noteIndex].name = name
                    } else {
                        let next = min(108, max(21, track.clips[clipIndex].notes[noteIndex].slot + semitones))
                        track.clips[clipIndex].notes[noteIndex].slot = next
                        track.clips[clipIndex].notes[noteIndex].name = self.pianoNoteName(next)
                    }
                }
            }
        }
        if let clips = tracks.first(where: { $0.id == trackID })?.clips {
            for clip in clips where clip.notes.isEmpty == false {
                renderMidiClip(trackID: trackID, clipID: clip.id)
            }
        }
    }

    func resizeClip(trackID: String, clipID: String, lenBars: Double) {
        guard let trackIndex = tracks.firstIndex(where: { $0.id == trackID }),
              let index = tracks[trackIndex].clips.firstIndex(where: { $0.id == clipID }) else { return }
        let clip = tracks[trackIndex].clips[index]
        let room = Double(songBars) + 1 - clip.startBar
        let step = 0.25
        let length = min(room, max(step, (lenBars / step).rounded() * step))
        guard abs(length - clip.lenBars) > 0.001 else { return }
        tracks[trackIndex].clips[index].lenBars = length
    }

    func deleteClip(trackID: String, clipID: String) {
        updateTrack(trackID) { track in
            track.clips.removeAll { $0.id == clipID }
        }
        if selectedClipId == clipID { selectedClipId = nil }
    }

    func assignGroup(_ trackID: String, group: Int?) {
        guard trackID.hasPrefix("trk-group-") == false, trackID != "trk-master" else { return }
        updateTrack(trackID) { $0.groupIndex = group }
        if let group {
            ensureGroupStrip(group)
        }
        pruneEmptyGroups()
    }

    func ensureGroupStrip(_ group: Int) {
        let id = "trk-group-\(group)"
        guard tracks.contains(where: { $0.id == id }) == false else { return }
        let colors = ["F59E0B", "38BDF8", "A855F7", "10B981", "FF375F", "F472B6", "22D3EE", "FACC15", "818CF8", "FB7185"]
        let track = DawTrack(
            id: id,
            num: "G\(group)",
            name: "GROUP \(group)",
            hex: colors[(group - 1) % colors.count],
            faderDb: 0,
            pan: 0,
            mute: false,
            solo: false,
            arm: false,
            tuned: false,
            kind: .bus,
            stereo: true,
            clips: []
        )
        if let master = tracks.firstIndex(where: { $0.id == "trk-master" }) {
            tracks.insert(track, at: master)
        } else {
            tracks.append(track)
        }
        reindexChannelNumbers()
        sync.pullFromStore(syncAudio: false)
    }

    private func pruneEmptyGroups() {
        let used = Set(tracks.compactMap(\.groupIndex))
        let before = tracks.count
        tracks.removeAll { track in
            guard track.id.hasPrefix("trk-group-"), let group = Int(track.id.dropFirst("trk-group-".count)) else { return false }
            return used.contains(group) == false
        }
        if tracks.count != before {
            sync.pullFromStore(syncAudio: false)
        }
    }

    func addSongSection(at bar: Int, bars: Int = 8) {
        let names = ["Intro", "Verse", "Hook", "Bridge", "Drop"]
        let colors = ["F59E0B", "38BDF8", "FF375F", "A855F7", "10B981"]
        let index = songSections.count
        let start = min(max(1, bar), max(1, songBars))
        let length = min(max(1, bars), max(1, songBars - start + 1))
        songSections.append(SongMark(id: "sec-\(UUID().uuidString.prefix(6))", name: names[index % names.count], startBar: start, lengthBars: length, colorHex: colors[index % colors.count]))
        songSections.sort { $0.startBar < $1.startBar }
        scheduleSave()
    }

    func deleteSongSection(_ id: String) {
        songSections.removeAll { $0.id == id }
        scheduleSave()
    }

    func updateSongSection(_ id: String, _ patch: (inout SongMark) -> Void) {
        guard let index = songSections.firstIndex(where: { $0.id == id }) else { return }
        patch(&songSections[index])
        songSections[index].lengthBars = max(1, songSections[index].lengthBars)
        songSections[index].startBar = max(1, songSections[index].startBar)
        scheduleSave()
    }

    func addTrack(kind: TrackKind, stereo: Bool) {
        remember()
        let id = "trk-\(UUID().uuidString.prefix(6))"
        let vocal = kind == .vocal
        let name = vocal ? (stereo ? "VOCAL ST" : "VOCAL") : (stereo ? "INST ST" : "INST")
        let colors = ["38BDF8", "FF375F", "F59E0B", "A855F7", "10B981", "F472B6"]
        let track = DawTrack(
            id: String(id),
            num: String(format: "CH %02d", tracks.count),
            name: name,
            hex: colors[tracks.count % colors.count],
            faderDb: vocal ? -3 : -6,
            pan: 0,
            mute: false,
            solo: false,
            arm: vocal,
            tuned: false,
            kind: kind,
            stereo: stereo,
            clips: []
        )
        if let master = tracks.firstIndex(where: { $0.id == "trk-master" }) {
            tracks.insert(track, at: master)
        } else {
            tracks.append(track)
        }
        selectedTrackId = track.id
        reindexChannelNumbers()
        sync.pullFromStore(syncAudio: false)
        sync.selectedTrackID = track.id
        if vocal {
            arm(track.id)
            flash(stereo ? "Stereo vocal track added to the arrangement and mixer" : "Mono vocal track added to the arrangement and mixer")
        } else {
            flash(stereo ? "Stereo instrument track added to the arrangement and mixer" : "Mono instrument track added to the arrangement and mixer")
        }
        pushMix()
        refreshStripMeters()
        scheduleSave()
    }

    /// Autotune follows one vocal track. Other tracks stay dry.
    func applyTune(to id: String) {
        guard let track = tracks.first(where: { $0.id == id }) else { return }
        guard track.kind == .vocal else {
            flash("Autotune goes on a vocal track")
            return
        }
        remember()
        for index in tracks.indices {
            tracks[index].tuned = tracks[index].id == id
        }
        selectedTrackId = id
        tuneOn = true
        scheduleSave()
        flash("Autotune is on \(track.name)")
    }

    /// Mixer quick Autotune — grey off by default; click to arm that vocal strip.
    func toggleVocalTune(_ id: String) {
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { return }
        guard tracks[index].kind == .vocal else { return }
        remember()
        tracks[index].tuned.toggle()
        selectedTrackId = id
        tuneOn = tracks.contains { $0.tuned && $0.kind == .vocal }
        scheduleSave()
        flash(tracks[index].tuned ? "Autotune on \(tracks[index].name)" : "Autotune off \(tracks[index].name)")
    }

    func setTrackColor(_ id: String, hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted).uppercased()
        guard cleaned.count == 6 else { return }
        remember()
        updateTrack(id) { $0.hex = cleaned }
        scheduleSave()
    }

    func addMixerInsert(trackID: String, name: String) {
        remember()
        updateTrack(trackID) { track in
            if track.insertFX.contains(name) == false {
                track.insertFX.append(name)
            }
            if let effect = AutomationEffect(rawValue: name) {
                track.automationFX = effect
            }
        }
        audio.applyInsertStack(trackID: trackID, names: tracks.first(where: { $0.id == trackID })?.insertFX ?? [name])
        pushMix()
        scheduleSave()
    }

    func removeMixerInsert(trackID: String, name: String) {
        remember()
        updateTrack(trackID) { track in
            track.insertFX.removeAll { $0 == name }
        }
        let names = tracks.first(where: { $0.id == trackID })?.insertFX ?? []
        audio.applyInsertStack(trackID: trackID, names: names)
        pushMix()
        scheduleSave()
    }

    enum EQBand { case high, mid, low }

    func setEQ(_ id: String, band: EQBand, value: Double) {
        let amount = min(1, max(0, value))
        updateTrack(id) { track in
            switch band {
            case .high: track.eqHigh = amount
            case .mid: track.eqMid = amount
            case .low: track.eqLow = amount
            }
        }
    }

    func assignQuickFX(_ id: String, slot: Int, name: String) {
        guard (0..<3).contains(slot) else { return }
        updateTrack(id) { track in
            track.quickFX[slot] = name
        }
        let level = tracks.first(where: { $0.id == id })?.quickFXLevel[slot] ?? 0.5
        applyQuickFX(id, name: name, level: level)
    }

    func setQuickFXLevel(_ id: String, slot: Int, value: Double) {
        guard (0..<3).contains(slot) else { return }
        let amount = min(1, max(0, value))
        updateTrack(id) { track in
            track.quickFXLevel[slot] = amount
        }
        let name = tracks.first(where: { $0.id == id })?.quickFX[slot] ?? ""
        applyQuickFX(id, name: name, level: amount)
    }

    private func applyQuickFX(_ id: String, name: String, level: Double) {
        guard let effect = AutomationEffect(rawValue: name) else { return }
        audio.setStripFX(trackID: id, effect: effect, amount: Float(level))
    }

    private func reindexChannelNumbers() {
        var number = 1
        for index in tracks.indices {
            let id = tracks[index].id
            if id == "trk-master" || id == "trk-rmpad" || id.hasPrefix("trk-pad-") { continue }
            tracks[index].num = String(format: "%02d", number)
            number += 1
        }
    }

    func updateSSL(_ id: String, _ patch: (inout SSLChannel) -> Void) {
        guard let before = tracks.first(where: { $0.id == id })?.ssl else { return }
        updateTrack(id) { track in
            patch(&track.ssl)
            if track.ssl.eqIn {
                track.eqHigh = track.ssl.hf
                track.eqMid = (track.ssl.hmf + track.ssl.lmf) / 2
                track.eqLow = track.ssl.lf
            } else {
                track.eqHigh = 0.5
                track.eqMid = 0.5
                track.eqLow = 0.5
            }
        }
        guard let ssl = tracks.first(where: { $0.id == id })?.ssl else { return }
        let filterChanged = before.filterIn != ssl.filterIn || before.hpfHz != ssl.hpfHz || before.lpfHz != ssl.lpfHz
        if filterChanged {
            if ssl.filterIn {
                let amount = Float(min(1, max(0, (ssl.hpfHz - 20) / 330)))
                let lowpass = Float(min(1, max(0, (22000 - ssl.lpfHz) / 19000)))
                audio.setStripFX(trackID: id, effect: .filter, amount: amount * 0.4 + lowpass * 0.4)
            } else {
                audio.setStripFX(trackID: id, effect: .filter, amount: 0)
            }
        }
        if before.dynIn != ssl.dynIn {
            audio.setTrackDynamics(trackID: id, names: ssl.dynIn ? ["Dynamics Processor"] : [])
        }
    }

    func setMixerNotes(trackID: String, text: String) {
        updateTrack(trackID) { $0.mixerNotes = text }
        scheduleSave()
    }

    func deleteSelectedArrangementTrack() {
        let id = arrangeSelection.first ?? selectedTrackId
        guard id != "trk-master" else { return }
        deleteTrack(id)
        arrangeSelection.removeAll()
    }

    /// Prepares Core Audio so the first pad/piano hit is audible on Mac.
    func warmStudioAudio() {
        audio.warmUpIfNeeded()
        audio.keepEngineRunning()
        startAudioControlPipeline()
        // Preload the active piano bank so the first key is a real sample, not a sine beep.
        if let bank = pianoBankFile(pianoPatch) {
            audio.loadPianoBank(bank)
        }
        // Heal empty pad slots that still point at nil / missing sample: paths.
        for slot in padChannels.indices where PadChannel.console.indices.contains(slot) {
            let name = padChannels[slot].fileName
            let missing = name == nil || resolvedPadURL(name ?? "") == nil
            guard missing, let fallback = PadChannel.console[slot].fileName, resolvedPadURL(fallback) != nil else { continue }
            padChannels[slot].fileName = fallback
            if padChannels[slot].name == "Tone" { padChannels[slot].name = PadChannel.console[slot].name }
        }
    }

    /// Control-plane only: 30 Hz meters + iOS route refresh. Does not change pad/playback paths.
    private func startAudioControlPipeline() {
        audioControlBus.bindMeters(to: audio)
        audioControlBus.bindRouteChanges { [weak self] in
            self?.refreshCaptureInputs()
            self?.refreshPlaybackDevices()
        }
        if audioControlBag.isEmpty {
            audioControlBus.loadErrors
                .receive(on: DispatchQueue.main)
                .sink { [weak self] message in
                    self?.flash(message)
                }
                .store(in: &audioControlBag)
        }
    }

    func deleteTrack(_ id: String) {
        guard id != "trk-master" else {
            flash("The master bus stays on the session")
            return
        }
        remember()
        if id.hasPrefix("trk-group-"), let group = Int(id.dropFirst("trk-group-".count)) {
            for index in tracks.indices where tracks[index].groupIndex == group {
                tracks[index].groupIndex = nil
            }
        }
        let ids = Set(tracks.filter { $0.id == id || $0.parentId == id }.map(\.id))
        for track in tracks where ids.contains(track.id) {
            for clip in track.clips {
                if let fileName = clip.fileName {
                    try? FileManager.default.removeItem(at: stemsURL.appendingPathComponent(fileName))
                }
            }
        }
        tracks.removeAll { ids.contains($0.id) }
        pruneEmptyGroups()
        for gone in ids {
            audio.setStrip(trackID: gone, volume: 0, pan: 0)
        }
        if ids.contains(selectedTrackId) { selectedTrackId = tracks.first?.id ?? "trk-master" }
        selectedClipId = nil
        selectedNoteId = nil
        reindexChannelNumbers()
        sync.pullFromStore(syncAudio: false)
        sync.selectedTrackID = selectedTrackId
        pushMix()
        refreshStripMeters()
        scheduleSave()
        flash("Track deleted")
    }

    /// A dropped mp3, wav, or aiff copied into the session before the user picks a track.
    struct StagedArrangementAudio: Identifiable, Hashable {
        var id: String
        var displayName: String
        var fileName: String
        var seconds: Double
        var channels: Int
    }

    func stageArrangementAudio(_ urls: [URL]) -> [StagedArrangementAudio] {
        var staged: [StagedArrangementAudio] = []
        for url in urls {
            guard let copied = copyArrangementFile(url) else { continue }
            let opened = try? AVAudioFile(forReading: copied)
            let channels = Int(opened?.processingFormat.channelCount ?? 2)
            let seconds = opened == nil ? 8 : max(0.25, AVAudioFile.lengthSeconds(copied))
            staged.append(StagedArrangementAudio(
                id: copied.lastPathComponent,
                displayName: url.deletingPathExtension().lastPathComponent,
                fileName: copied.lastPathComponent,
                seconds: seconds,
                channels: max(1, channels)
            ))
        }
        return staged
    }

    /// Copies a security-scoped picker or drop URL into the session before the system revokes it.
    private func copyArrangementFile(_ url: URL) -> URL? {
        storePlayableAudio(from: url, into: stemsURL, prefix: "stem")
    }

    /// Copies wav, mp3, or aiff into the project. A PCM caf is preferred; the original file is kept if that fails.
    private func storePlayableAudio(from url: URL, into folder: URL, prefix: String) -> URL? {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let id = UUID().uuidString
        let caf = folder.appendingPathComponent("\(prefix)-\(id).caf")
        if audio.transcodeForPlayback(from: url, to: caf) {
            let size = (try? FileManager.default.attributesOfItem(atPath: caf.path)[.size] as? NSNumber)?.intValue ?? 0
            if size > 64 { return caf }
            try? FileManager.default.removeItem(at: caf)
        }
        let ext = url.pathExtension.lowercased()
        let safe = ["wav", "wave", "mp3", "aiff", "aif", "m4a", "caf", "aac", "flac"].contains(ext) ? ext : "wav"
        let raw = folder.appendingPathComponent("\(prefix)-\(id).\(safe)")
        if (try? FileManager.default.copyItem(at: url, to: raw)) != nil {
            return raw
        }
        if let data = try? Data(contentsOf: url), data.count > 64, (try? data.write(to: raw, options: .atomic)) != nil {
            return raw
        }
        try? FileManager.default.removeItem(at: raw)
        return nil
    }

    /// Puts each chosen file on its own arrangement track so it can play back immediately.
    func importArrangementFiles(_ urls: [URL]) {
        importingArrangement = false
        guard urls.isEmpty == false else { return }
        let staged = stageArrangementAudio(urls)
        guard staged.isEmpty == false else {
            flash("Could not read that audio file. Use wav, mp3, aiff, or m4a.")
            return
        }
        arrangementFull = true
        padFull = false
        pianoFull = false
        subview = .timeline
        tab = .studio
        sessionOpen = true
        placeArrangementAudio(staged, onTrack: nil)
        warmStudioAudio()
    }

    func discardStagedArrangementAudio(_ files: [StagedArrangementAudio]) {
        for file in files {
            try? FileManager.default.removeItem(at: stemsURL.appendingPathComponent(file.fileName))
        }
    }

    func offerArrangementAudio(_ urls: [URL]) {
        let staged = stageArrangementAudio(urls)
        for url in urls where url.path.hasPrefix(FileManager.default.temporaryDirectory.path) {
            try? FileManager.default.removeItem(at: url)
        }
        guard staged.isEmpty == false else {
            flash("Could not read that audio file. Use wav, mp3, aiff, or m4a.")
            return
        }
        if pendingArrangementAudio.isEmpty == false {
            discardStagedArrangementAudio(pendingArrangementAudio)
        }
        pendingArrangementAudio = staged
    }

    func cancelArrangementAudioOffer() {
        discardStagedArrangementAudio(pendingArrangementAudio)
        pendingArrangementAudio = []
    }

    func commitArrangementAudioOffer(on trackID: String?) {
        let files = pendingArrangementAudio
        pendingArrangementAudio = []
        placeArrangementAudio(files, onTrack: trackID)
    }

    /// `trackID` nil creates one new audio track per file. An id appends the files, in order, on that audio track.
    func placeArrangementAudio(_ files: [StagedArrangementAudio], onTrack trackID: String?) {
        guard files.isEmpty == false else { return }
        if let trackID {
            guard let index = tracks.firstIndex(where: { $0.id == trackID }),
                  tracks[index].kind == .vocal,
                  tracks[index].id != "trk-master",
                  tracks[index].id != "trk-rmpad" else {
                discardStagedArrangementAudio(files)
                flash("Choose an audio track")
                return
            }
            var cursor = tracks[index].clips.map { $0.startBar + $0.lenBars }.max() ?? 1
            if tracks[index].clips.isEmpty { cursor = 1 }
            let total = files.reduce(0.0) { $0 + arrangementBars(for: $1.seconds) }
            let barsBefore = songBars
            fitSong(through: cursor + total)
            if songBars == barsBefore { remember() }
            var placed = 0
            for file in files {
                let room = Double(songBars) + 1 - cursor
                let bars = min(arrangementBars(for: file.seconds), room)
                guard bars >= 0.25 else {
                    try? FileManager.default.removeItem(at: stemsURL.appendingPathComponent(file.fileName))
                    continue
                }
                let clipID = "cl-\(UUID().uuidString.prefix(8))"
                tracks[index].clips.append(DawClip(
                    id: clipID,
                    startBar: cursor,
                    lenBars: bars,
                    label: file.displayName,
                    seed: clipID,
                    fileName: file.fileName
                ))
                takes.insert(VocalTake(
                    id: clipID,
                    title: file.displayName,
                    durationSec: max(1, Int(file.seconds.rounded())),
                    fileName: file.fileName,
                    pocket: 0, breath: 0, energy: 0, overall: 0,
                    note: "Dropped onto \(tracks[index].name)."
                ), at: 0)
                selectedClipId = clipID
                cursor += bars
                placed += 1
            }
            selectedTrackId = trackID
            pushMix()
            scheduleSave()
            flash(placed == 1 ? "Added to \(tracks[index].name)" : "Added \(placed) files to \(tracks[index].name)")
            return
        }
        let longest = files.map { arrangementBars(for: $0.seconds) }.max() ?? 1
        let barsBefore = songBars
        fitSong(through: 1 + longest)
        if songBars == barsBefore { remember() }
        let colors = ["38BDF8", "FF375F", "F59E0B", "A855F7", "10B981", "F472B6"]
        var added = 0
        var lastID = ""
        for file in files {
            let bars = min(arrangementBars(for: file.seconds), Double(songBars))
            guard bars >= 0.25 else {
                try? FileManager.default.removeItem(at: stemsURL.appendingPathComponent(file.fileName))
                continue
            }
            let id = "trk-\(UUID().uuidString.prefix(6))"
            let clipID = "cl-\(id)"
            let clip = DawClip(
                id: clipID,
                startBar: 1,
                lenBars: bars,
                label: file.displayName,
                seed: String(id),
                fileName: file.fileName
            )
            let name = String(file.displayName.uppercased().prefix(22))
            let track = DawTrack(
                id: String(id),
                num: String(format: "CH %02d", tracks.count),
                name: name.isEmpty ? "AUDIO" : name,
                hex: colors[(tracks.count + added) % colors.count],
                faderDb: -3,
                pan: 0,
                mute: false,
                solo: false,
                arm: false,
                tuned: false,
                kind: .vocal,
                stereo: file.channels > 1,
                clips: [clip]
            )
            if let master = tracks.firstIndex(where: { $0.id == "trk-master" }) {
                tracks.insert(track, at: master)
            } else {
                tracks.append(track)
            }
            takes.insert(VocalTake(
                id: String(id),
                title: track.name,
                durationSec: max(1, Int(file.seconds.rounded())),
                fileName: file.fileName,
                pocket: 0, breath: 0, energy: 0, overall: 0,
                note: "Dropped onto a new audio track."
            ), at: 0)
            lastID = track.id
            selectedClipId = clipID
            added += 1
        }
        guard added > 0 else {
            flash("Could not add that file")
            return
        }
        selectedTrackId = lastID
        reindexChannelNumbers()
        sync.pullFromStore(syncAudio: false)
        sync.selectedTrackID = lastID
        pushMix()
        refreshStripMeters()
        scheduleSave()
        flash(added == 1 ? "New audio track added" : "\(added) audio tracks added")
    }

    private func arrangementBars(for seconds: Double) -> Double {
        let raw = seconds * Double(max(bpm, 1)) / 240
        return max(0.25, (raw * 10).rounded() / 10)
    }

    private func fitSong(through endBar: Double) {
        let needed = Int(ceil(endBar - 1))
        if needed > songBars { setSongBars(needed) }
    }

    func importStems(_ urls: [URL]) {
        remember()
        var added = 0
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let ext = url.pathExtension.isEmpty ? "caf" : url.pathExtension
            let fileName = "stem-\(UUID().uuidString).\(ext)"
            let destination = stemsURL.appendingPathComponent(fileName)
            do {
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.copyItem(at: url, to: destination)
            } catch {
                continue
            }
            let channels = (try? AVAudioFile(forReading: destination))?.processingFormat.channelCount ?? 1
            let seconds = max(1, Int((AVAudioFile.lengthSeconds(destination)).rounded()))
            let bars = max(1, (Double(seconds * bpm) / 240 * 10).rounded() / 10)
            if Int(ceil(bars)) > songBars { setSongBars(Int(ceil(bars))) }
            let id = "trk-\(UUID().uuidString.prefix(6))"
            let clip = DawClip(id: "cl-\(id)", startBar: 1, lenBars: bars, label: url.deletingPathExtension().lastPathComponent, seed: String(id), fileName: fileName)
            let colors = ["38BDF8", "FF375F", "F59E0B", "A855F7", "10B981", "F472B6"]
            let track = DawTrack(
                id: String(id),
                num: String(format: "CH %02d", tracks.count),
                name: url.deletingPathExtension().lastPathComponent.uppercased(),
                hex: colors[tracks.count % colors.count],
                faderDb: -3,
                pan: 0,
                mute: false,
                solo: false,
                arm: pendingKind == .vocal,
                tuned: false,
                kind: pendingKind,
                stereo: pendingStereo || channels > 1,
                clips: [clip]
            )
            if let master = tracks.firstIndex(where: { $0.id == "trk-master" }) {
                tracks.insert(track, at: master)
            } else {
                tracks.append(track)
            }
            takes.insert(VocalTake(
                id: String(id),
                title: track.name,
                durationSec: seconds,
                fileName: fileName,
                pocket: 0, breath: 0, energy: 0, overall: 0,
                note: "Stem added to the session."
            ), at: 0)
            added += 1
        }
        if added > 0 {
            flash(added == 1 ? "Stem added" : "\(added) stems added")
            scheduleSave()
        } else {
            flash("Could not add that file")
        }
    }

    func toggleMonitor() {
        monitorOn.toggle()
        if monitorOn {
            requestMic { [weak self] ok in
                guard let self else { return }
                if ok {
                    do { try self.audio.enableInput() }
                    catch {
                        self.monitorOn = false
                        self.flash("Mic input is unavailable here")
                    }
                } else {
                    self.monitorOn = false
                    self.flash("Mic access is off")
                }
                self.refreshClock()
            }
        } else if !isRecording {
            audio.disableInput()
        }
        refreshClock()
    }

    func toggleRecord() {
        if isRecording || countingIn {
            // Same hard stop as pause — kill click + transport on this press.
            stopTransport(rewind: false)
            return
        }
        if pianoFull {
            ensurePianoTrack()
            armEasyLoop()
            recordMode = "piano"
            recordTrackId = "trk-piano"
            isRecording = true
            monitorOn = false
            runFourBarCount()
            return
        }
        if tab == .brands || padFull {
            ensurePadTracks()
            armEasyLoop()
            recordMode = "pads"
            recordTrackId = "trk-rmpad"
            isRecording = true
            monitorOn = false
            runFourBarCount()
            return
        }
        // Logic-style: arm selected/armed track, count in from the playhead, then punch.
        refreshCaptureInputs()
        var track = recordTarget() ?? externalRecordTrack()
        if track == nil || track?.id == "trk-master" {
            track = tracks.first(where: { $0.id == selectedTrackId && $0.id != "trk-master" })
                ?? tracks.first(where: { $0.kind == .vocal })
                ?? tracks.first(where: { $0.id != "trk-master" })
        }
        if track == nil {
            addTrack(kind: .vocal, stereo: false)
            track = tracks.first(where: { $0.kind == .vocal })
        }
        guard let track else {
            flash("Select a track, then press Record (R)")
            return
        }
        for index in tracks.indices { tracks[index].arm = tracks[index].id == track.id }
        selectedTrackId = track.id
        recordTrackId = track.id

        if track.id == "trk-piano" {
            ensurePianoTrack()
            armEasyLoop()
            recordMode = "piano"
            isRecording = true
            monitorOn = false
            runFourBarCount()
            return
        }
        if track.id == "trk-rmpad" || track.id.hasPrefix("trk-pad-") {
            ensurePadTracks()
            armEasyLoop()
            recordMode = "pads"
            recordTrackId = "trk-rmpad"
            isRecording = true
            monitorOn = false
            runFourBarCount()
            return
        }

        if track.kind == .instrument && (isExternalInstrument(track) || captureKind == "Interface") {
            recordMode = "instrument"
        } else {
            recordMode = "vocal"
        }
        // Light the record button immediately (Logic-style armed + transport Record).
        isRecording = true
        monitorOn = true
        if selectedCaptureID.isEmpty == false {
            audio.preferCapture(selectedCaptureID)
        }
        ensureMicAccess { [weak self] ok in
            guard let self else { return }
            guard ok else {
                self.isRecording = false
                self.monitorOn = false
                self.flash("Microphone access is off — enable it in System Settings → Privacy & Security → Microphone")
                self.openMicrophonePrivacySettings()
                return
            }
            self.refreshCaptureInputs()
            if self.captureKind == "None", let first = self.captureInputs.first {
                self.useCaptureInput(first.id)
            }
            self.runFourBarCount()
        }
    }

    /// Turns record into a 4-bar loop unless the artist already set a longer cycle.
    private func armEasyLoop() {
        if loopOn, loopBars >= 4 { return }
        let origin = max(1, ((playhead - 1) / 4).rounded(.down) * 4 + 1)
        setLoop(start: origin, bars: 4)
    }

    private func runFourBarCount() {
        recordToken += 1
        let token = recordToken
        let bars = [1, 2, 4].contains(countInBars) ? countInBars : 1
        let parked = max(1, playhead)
        // Pre-roll: play `bars` ahead of the parked playhead, then punch exactly there.
        let preRollStart = max(1, parked - Double(bars))
        countingIn = true
        countIn = 1
        countInBar = 1
        isRecording = true
        playhead = preRollStart
        noteScanHead = preRollStart
        padHits.removeAll()
        pianoHits.removeAll()
        let gain = max(clickGain, 0.45)
        // Audible pre-roll: arrangement + click advance through the bars before punch-in.
        playingBeatId = "arrangement"
        startArrangement(allowEmpty: true)
        audio.setClick(on: true, gain: gain, bpm: bpm, playhead: preRollStart, playing: true)
        refreshClock()
        countPunchBeat = audio.clickQuarterIndex + bars * 4
        flash(bars == 4
            ? "Count-in 4 bars — recording starts at bar \(Int(parked.rounded()))"
            : "Count-in \(bars) bar\(bars == 1 ? "" : "s") — recording starts at the playhead")
        Task { @MainActor in
            // Wait until the playhead reaches the parked punch-in (or click quarters complete as backup).
            let startBeat = self.audio.clickQuarterIndex
            let totalQuarters = bars * 4
            while token == self.recordToken {
                let heard = max(0, self.audio.clickQuarterIndex - startBeat)
                self.countIn = (heard % 4) + 1
                self.countInBar = min(bars, heard / 4 + 1)
                if self.playhead + 0.02 >= parked { break }
                if heard >= totalQuarters { break }
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
            guard token == self.recordToken else { return }
            self.countIn = 0
            self.countInBar = 0
            self.countingIn = false
            // Exact punch at the timeline position the user parked.
            self.playhead = parked
            self.noteScanHead = parked
            if self.recordMode == "pads" {
                self.beginPadRecording()
            } else if self.recordMode == "piano" {
                self.beginPianoRecording()
            } else {
                self.audio.setClick(on: self.clickOn, gain: self.clickGain, bpm: self.bpm, playhead: parked, playing: self.clickOn)
                self.beginRecording()
            }
        }
    }

    func simulateTake() {
        let id = "take-\(Int(Date().timeIntervalSince1970 * 1000))"
        commit(VocalTake(
            id: id, title: "VOCAL TAKE \(takes.count + 1)", durationSec: 16, fileName: nil,
            pocket: 91, breath: 88, energy: 92, overall: 90,
            note: "Snare pocket is locked. Ready for the stereo bus."
        ), bars: 4)
        flash("Vocal take saved · 90")
    }

    func importBeats(_ urls: [URL]) {
        var added: [BeatItem] = []
        for (index, url) in urls.enumerated() {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let ext = url.pathExtension.isEmpty ? "caf" : url.pathExtension
            let name = "beat-\(UUID().uuidString).\(ext)"
            let dest = beatsURL.appendingPathComponent(name)
            do {
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.copyItem(at: url, to: dest)
            } catch {
                continue
            }
            let title = url.deletingPathExtension().lastPathComponent
            added.append(BeatItem(
                id: "up-\(name)",
                name: title,
                producer: artistName.isEmpty ? "Custom" : artistName,
                bpm: 120 + ((index * 7) % 25),
                key: "\(CoachCatalog.roots[index % 12]) Minor",
                pattern: "trap",
                leases: Lease(mp3: 29, wav: 79, exclusive: 350),
                fileName: name
            ))
        }
        guard !added.isEmpty else {
            flash("No audio files found")
            return
        }
        uploaded.insert(contentsOf: added, at: 0)
        selectBeat(added[0])
        xp += 30
        flash("Imported \(added.count) beat\(added.count == 1 ? "" : "s") · +30 XP")
        scheduleSave()
    }

    func complete(_ mission: Mission) {
        if !doneMissions.contains(mission.id) {
            doneMissions.append(mission.id)
            xp += mission.xp
            flash("+\(mission.xp) XP")
        }
        open(mission.tab)
        if mission.tab == .studio { dawLandscape = false }
        scheduleSave()
    }

    func answer(page: SeasonPage, choice: Int) {
        let previous = quiz[page.id]
        quiz[page.id] = choice
        if previous != page.quiz.ans, choice == page.quiz.ans {
            xp += 100
            flash("+100 XP")
        }
        scheduleSave()
    }

    func grade(key: String, seconds: Int, target: Int, label: String) {
        let ratio = Double(seconds) / Double(max(target, 1))
        let time = (ratio >= 0.85 && ratio <= 1.25) ? 96 : 86
        let overall = (time + 94) / 2
        grades[key] = SeasonGrade(
            label: label,
            overall: overall,
            letter: CoachFormat.grade(overall),
            timeEff: time,
            rules: 94,
            feedback: "Pocket holds on \(currentBeat.name)."
        )
        xp += 65
        flash("\(label): \(CoachFormat.grade(overall)) · +65 XP")
        scheduleSave()
    }

    func syncSeasonTake(_ page: SeasonPage) {
        guard let key = page.subKey else { return }
        let label = takes.first?.title ?? "DAW vocal take"
        grade(key: key, seconds: page.targetSec, target: page.targetSec, label: label)
    }

    func pushAdaptive() {
        adaptive = Mission(
            id: "ad-\(Int(Date().timeIntervalSince1970))",
            title: "Trim the intro to 4 bars and post the 30s hook",
            xp: 75,
            tab: .studio
        )
        open(.studio)
        flash("Adaptive mission is on the studio desk · +75 XP ready")
        scheduleSave()
    }

    func pitch(_ brief: BrandBrief) {
        deals.insert(Deal(
            id: "d-\(Int(Date().timeIntervalSince1970))",
            brand: brief.brand,
            title: brief.title,
            amount: brief.amount,
            status: "Pitch submitted · 0% artist fee"
        ), at: 0)
        brandsTab = "escrow"
        flash("Sent to 0% fee escrow")
        scheduleSave()
    }

    func setLicense(_ beatId: String, _ tier: String) {
        licenses[beatId] = tier
        scheduleSave()
    }

    func lockSplit(producer: String) {
        if contributors.count > 1 {
            contributors[1].name = producer
        }
        subview = .splits
        open(.studio)
        flash("50/50 split locked with \(producer)")
        scheduleSave()
    }

    func install(_ plug: Auv3Plug) {
        if !installed.contains(plug.id) { installed.append(plug.id) }
        loadedPlug = plug.id
        scheduleSave()
    }

    func askSave() {
        saveDraft = songTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled" : songTitle
        savePrompt = true
    }

    func commitNamedSave() {
        let name = saveDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let currentTitle = projects.first { $0.id == currentProjectId }?.title ?? songTitle
        if currentTitle.compare(name, options: .caseInsensitive) != .orderedSame {
            if let match = projects.first(where: { $0.title.compare(name, options: .caseInsensitive) == .orderedSame }) {
                currentProjectId = match.id
            } else {
                currentProjectId = "proj_\(Int(Date().timeIntervalSince1970))"
            }
        }
        songTitle = name
        savePrompt = false
        capture()
        writeDisk()
        flash("Saved \(name) in Projects")
    }

    func saveNow() {
        let title = songTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        saveDraft = title.isEmpty ? "Untitled" : title
        showSaveExporter = false
        showProjects = true
        savePrompt = true
    }

    func finishExternalSave(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        rememberExternalSave(url, version: 1)
        saveProgress = 1
        diskStatus = "SAVED"
        flash("Saved \(url.deletingPathExtension().lastPathComponent)")
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            if saveProgress >= 1 {
                saveProgress = 0
                if diskStatus == "SAVED" { diskStatus = "DISK SYNCED" }
            }
        }
    }

    func cancelExternalSave() {
        showSaveExporter = false
        saveProgress = 0
        diskStatus = "SAVE CANCELED"
        flash("Save canceled")
    }

    func newProject() {
        capture()
        let bundle = makeBundle(id: "proj_\(Int(Date().timeIntervalSince1970))", title: "Studio Session #\(projects.count + 1)")
        projects.insert(bundle, at: 0)
        apply(bundle)
        showProjects = false
        flash("New bundle: \(bundle.title)")
        scheduleSave()
    }

    func blankProject() {
        stopTransport(rewind: true)
        capture()
        var bundle = makeBundle(id: "proj_\(UUID().uuidString)", title: pendingSessionTitle?.isEmpty == false ? pendingSessionTitle! : "Untitled")
        bundle.bpm = pendingSessionBPM ?? 120
        bundle.key = pendingSessionKey ?? "C"
        bundle.scale = pendingSessionScale ?? "Minor"
        bundle.tracks = CoachCatalog.blankTracks()
        bundle.lyrics = Lyrics(hook: "", verse1: "", bridge: "")
        bundle.contributors = []
        bundle.takes = []
        projects.insert(bundle, at: 0)
        apply(bundle)
        showProjects = false
        padSession = false
        padFull = false
        pianoFull = false
        showPadArrangement = false
        arrangementFull = true
        tab = .studio
        onboarded = true
        sessionOpen = true
        pendingSessionTitle = nil
        pendingSessionBPM = nil
        pendingSessionKey = nil
        pendingSessionScale = nil
        flash("Blank session is ready")
        scheduleSave()
    }

    func duplicate(_ project: ProjectBundle) {
        var copy = project
        copy.id = "proj_\(Int(Date().timeIntervalSince1970))"
        copy.title = "\(project.title) Copy"
        copy.takes = []
        copy.updatedAt = Date()
        projects.insert(copy, at: 0)
        flash("Duplicated \(copy.title)")
        scheduleSave()
    }

    func loadProject(_ project: ProjectBundle) {
        capture()
        stopTransport(rewind: true)
        apply(project)
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index].updatedAt = Date()
        }
        showProjects = false
        padSession = false
        padFull = false
        pianoFull = false
        showPadArrangement = false
        arrangementFull = true
        tab = .studio
        onboarded = true
        sessionOpen = true
        flash("Loaded \(project.title)")
        scheduleSave()
    }

    func renameProject(_ id: String, to title: String) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.isEmpty == false, let index = projects.firstIndex(where: { $0.id == id }) else { return }
        projects[index].title = name
        projects[index].updatedAt = Date()
        if id == currentProjectId { songTitle = name }
        flash("Renamed to \(name)")
        scheduleSave()
    }

    func deleteProject(_ project: ProjectBundle) {
        guard projects.count > 1 else { return }
        for take in project.takes {
            if let fileName = take.fileName {
                try? FileManager.default.removeItem(at: stemsURL.appendingPathComponent(fileName))
            }
        }
        projects.removeAll { $0.id == project.id }
        if project.id == currentProjectId, let next = projects.first {
            apply(next)
        }
        flash("Deleted \(project.title)")
        scheduleSave()
    }

    func exportText(name: String, body: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try body.write(to: url, atomically: true, encoding: .utf8)
            shareItem = ShareItem(url: url)
        } catch {
            flash("Export failed")
        }
    }

    func exportPackage() {
        let body = """
        RM MUSIC COACH — 90-DAY PACKAGE
        ARTIST: \(artistName.isEmpty ? "Artist" : artistName)
        LABEL: \(brand.labelName)
        PRO: \(brand.proChoice)
        ALBUM: \(brand.albumTitle)
        HEADLINE: \(brand.pressHeadline)
        BODY: \(brand.pressBody)
        ROLLOUT: TikTok 15s hooks • IG Reels • YouTube 4K + Shorts + Content ID
        """
        exportText(name: "RM_90Day_Launch_Package.txt", body: body)
    }

    func exportDDEX() {
        exportText(name: "DDEX_ERN432.xml", body: ddexXML)
    }

    func exportProject() {
        let payload: [String: String] = [
            "title": songTitle,
            "bpm": "\(bpm)",
            "key": "\(tuneKey) \(tuneScale)"
        ]
        let body = payload.map { "\($0.key): \($0.value)" }.joined(separator: "\n")
            + "\n\n" + lyrics.hook
        exportText(name: "\(songTitle).rmproj.txt", body: body)
    }

    func loadSessionTemplates() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let data = try? Data(contentsOf: templatesURL),
              let items = try? decoder.decode([ProjectBundle].self, from: data) else { return }
        sessionTemplates = items
    }

    func saveCurrentAsTemplate() {
        capture()
        guard var current = projects.first(where: { $0.id == currentProjectId }) else { return }
        current.id = "tmpl_\(UUID().uuidString)"
        current.updatedAt = Date()
        sessionTemplates.insert(current, at: 0)
        writeSessionTemplates()
        flash("Saved template \(current.title)")
    }

    func startFromTemplate(_ template: ProjectBundle) {
        var bundle = template
        bundle.id = "proj_\(UUID().uuidString)"
        bundle.updatedAt = Date()
        projects.insert(bundle, at: 0)
        loadProject(bundle)
    }

    private func writeSessionTemplates() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(sessionTemplates) else { return }
        try? data.write(to: templatesURL, options: .atomic)
    }

    func sanitizeProjects() {
        var seen = Set<String>()
        for index in projects.indices {
            if seen.insert(projects[index].id).inserted == false {
                projects[index].id = "proj_\(UUID().uuidString)"
            }
            if projects[index].tracks.isEmpty {
                projects[index].tracks = CoachCatalog.blankTracks()
            }
        }
    }

    func refreshStats() {
        capture()
        let encoder = JSONEncoder()
        metaBytes = (try? encoder.encode(snapshot()))?.count ?? 0
        stemBytes = directoryBytes(stemsURL) + directoryBytes(beatsURL)
    }

    func audition(_ take: VocalTake) {
        guard let url = stemURL(take) else { return }
        audio.stopAll()
        audio.playFile(url)
        playingBeatId = take.id
        refreshClock()
    }

    func stemURL(_ take: VocalTake) -> URL? {
        guard let fileName = take.fileName else { return nil }
        let url = stemsURL.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private func recordTarget() -> DawTrack? {
        if let armed = tracks.first(where: { $0.arm && $0.id != "trk-master" }) { return armed }
        return tracks.first { $0.id == selectedTrackId && $0.id != "trk-master" }
    }

    private func beginPadRecording() {
        ensurePadTracks()
        // Keep the parked / punched playhead — never snap to bar 1 after count-in.
        playhead = loopOn ? loopStart : max(1, playhead)
        recordOriginBar = playhead
        recordStartedAt = Date()
        recordMode = "pads"
        recordTrackId = "trk-rmpad"
        isRecording = true
        monitorOn = false
        countingIn = false
        countPunchBeat = -1
        countIn = 0
        countInBar = 0
        startArrangement(allowEmpty: true)
        let bar = Int(max(0, playhead - 1))
        flash(loopOn ? "Recording pads in the \(Int(loopBars)) bar loop." : "Recording pads from bar \(bar). Hit record again to stop.")
    }

    private func beginPianoRecording() {
        recordOriginBar = playhead
        recordStartedAt = Date()
        recordMode = "piano"
        recordTrackId = "trk-piano"
        isRecording = true
        monitorOn = false
        countingIn = false
        countPunchBeat = -1
        countIn = 0
        countInBar = 0
        noteScanHead = playhead
        soundedNoteIDs.removeAll()
        audio.setClick(on: clickOn, gain: clickGain, bpm: bpm, playhead: playhead, playing: true)
        startArrangement(allowEmpty: true)
        let bar = Int(max(0, playhead - 1))
        flash(loopOn ? "Recording piano in the \(Int(loopBars)) bar loop." : "Recording piano from bar \(bar). Hit record again to stop.")
    }

    private func beginRecording() {
        var mode = recordMode == "instrument" ? "instrument" : "vocal"
        guard var track = tracks.first(where: { $0.id == recordTrackId })
            ?? recordTarget()
            ?? externalRecordTrack()
            ?? tracks.first(where: { $0.kind == .vocal })
            ?? tracks.first(where: { $0.id != "trk-master" })
        else {
            isRecording = false
            monitorOn = false
            flash("Select a track, then press Record")
            return
        }
        // Any arrangement lane can take a mic punch — map mode to the lane kind.
        if track.kind == .instrument {
            mode = "instrument"
        } else if track.kind == .vocal {
            mode = "vocal"
        } else if track.id == "trk-master" {
            if let vocal = tracks.first(where: { $0.kind == .vocal }) {
                track = vocal
                mode = "vocal"
            }
        }
        recordTrackId = track.id
        recordMode = mode
        for index in tracks.indices { tracks[index].arm = tracks[index].id == track.id }
        selectedTrackId = track.id
        // Logic-style: punch from the current playhead (or loop start when looping).
        let origin = loopOn ? loopStart : max(1, playhead)
        playhead = origin
        recordOriginBar = origin
        recordStartedAt = Date()
        padHits.removeAll()
        let id = "take-\(Int(Date().timeIntervalSince1970 * 1000))"
        let url = stemsURL.appendingPathComponent("\(id).caf")
        if selectedCaptureID.isEmpty == false {
            audio.preferCapture(selectedCaptureID)
        }
        ensureMicAccess { [weak self] ok in
            guard let self else { return }
            guard ok else {
                self.isRecording = false
                self.monitorOn = false
                self.flash("Microphone access is off — enable it in System Settings")
                self.openMicrophonePrivacySettings()
                return
            }
            do {
                try self.audio.startWriter(url: url, tuned: mode == "vocal" && self.tuneOn && self.tuneTargetArmed)
                self.isRecording = true
                self.monitorOn = true
                self.startArrangement(allowEmpty: true)
                self.refreshClock()
                self.flash(mode == "vocal"
                    ? "Recording vocals onto \(track.name). Hit record again to stop."
                    : "Recording onto \(track.name). Hit record again to stop.")
            } catch {
                self.isRecording = false
                self.monitorOn = false
                self.flash("The input didn't open. Check the earphones or interface, or enable Microphone access.")
            }
        }
    }

    func refreshCaptureInputs() {
        let inputs = audio.captureInputs()
        let earphones = inputs.first { $0.kind == "Earphones" }
        let computer = inputs.first { $0.kind == "Computer" }
        let interface = inputs.first { $0.kind == "Interface" }
        if let earphones, earphones.id != seenEarphoneID {
            seenEarphoneID = earphones.id
            captureUserID = nil
        }
        if earphones == nil { seenEarphoneID = "" }
        let manual = captureUserID.flatMap { id in inputs.first { $0.id == id } }
        let chosen = manual ?? earphones ?? computer ?? interface
        let nextID = chosen?.id ?? ""
        let nextKind = chosen?.kind ?? "None"
        let nextName = chosen?.name ?? "No microphone"
        // Skip identical writes — refreshing every second was rebuilding the studio and eating clicks.
        if captureInputs != inputs {
            captureInputs = inputs
        }
        if selectedCaptureID != nextID {
            selectedCaptureID = nextID
            if nextID.isEmpty == false { audio.preferCapture(nextID) }
        }
        if captureKind != nextKind { captureKind = nextKind }
        if captureName != nextName { captureName = nextName }
    }

    func useCaptureInput(_ id: String) {
        captureUserID = id
        selectedCaptureID = id
        audio.preferCapture(id)
        if let input = audio.captureInputs().first(where: { $0.id == id }) {
            captureKind = input.kind
            captureName = input.name
        }
        refreshCaptureInputs()
    }

    /// Interface can feed a vocal or an instrument track. Earphones lay temporary vocals.
    func chooseExternalLane(_ lane: String) {
        refreshCaptureInputs()
        if lane == "instrument" {
            guard let interface = captureInputs.first(where: { $0.kind == "Interface" }) else {
                flash("Plug in an interface to record an external instrument")
                externalRecordLane = "vocal"
                return
            }
            externalRecordLane = "instrument"
            useCaptureInput(interface.id)
            if let track = externalInstrumentTrack() {
                selectedTrackId = track.id
                for index in tracks.indices { tracks[index].arm = tracks[index].id == track.id }
                flash("Interface \(interface.name) records onto \(track.name)")
            }
            return
        }
        externalRecordLane = "vocal"
        if let track = tracks.first(where: { $0.kind == .vocal && $0.id != "trk-master" }) {
            selectedTrackId = track.id
            for index in tracks.indices { tracks[index].arm = tracks[index].id == track.id }
            let source = captureKind == "None" ? "No microphone" : "\(captureKind) · \(captureName)"
            flash("\(source) records vocals onto \(track.name)")
        }
    }

    private func inputAccepted(for mode: String) -> Bool {
        if mode == "instrument" { return captureKind == "Interface" }
        return captureKind == "Interface" || captureKind == "Earphones" || captureKind == "Computer"
    }

    private func isExternalInstrument(_ track: DawTrack) -> Bool {
        track.kind == .instrument
            && track.id != "trk-piano"
            && track.id != "trk-rmpad"
            && track.id.hasPrefix("trk-pad-") == false
            && track.id.hasPrefix("trk-group-") == false
    }

    private func externalInstrumentTrack() -> DawTrack? {
        if let selected = recordTarget(), isExternalInstrument(selected) { return selected }
        if let other = tracks.first(where: { isExternalInstrument($0) && $0.id != "trk-beat" }) { return other }
        return tracks.first(where: isExternalInstrument)
    }

    /// Selected vocal stays a vocal. An armed instrument, or the interface instrument choice, records the instrument.
    private func externalRecordTrack() -> DawTrack? {
        let selected = recordTarget()
        if let selected, isExternalInstrument(selected) { return selected }
        if externalRecordLane == "instrument", captureKind == "Interface", let instrument = externalInstrumentTrack() {
            return instrument
        }
        if let selected, selected.kind == .vocal { return selected }
        return tracks.first { $0.kind == .vocal && $0.id != "trk-master" }
    }

    private func stopRecording() {
        recordToken += 1
        countIn = 0
        countInBar = 0
        let (micURL, seconds) = audio.stopWriter()
        for index in pianoHits.indices where pianoHits[index].end < 0 {
            pianoHits[index].end = gridBar(playhead)
        }
        let hits = padHits
        let keys = pianoHits
        let origin = recordOriginBar
        let trackID = recordTrackId
        let mode = recordMode
        isRecording = false
        recordStartedAt = nil
        recordMode = ""
        padHits.removeAll()
        pianoHits.removeAll()
        if !monitorOn { audio.disableInput() }
        if mode == "pads" {
            commitPadHits(hits, origin: origin)
            refreshClock()
            return
        }
        if mode == "piano" {
            commitPianoHits(keys, origin: origin)
            refreshClock()
            return
        }
        let track = tracks.first { $0.id == trackID }
        let vocal = track?.kind == .vocal
        if let micURL {
            placeRecording(
                url: micURL,
                title: vocal ? "VOCAL TAKE \(takes.count + 1)" : "INSTRUMENT TAKE \(takes.count + 1)",
                seconds: seconds,
                origin: origin,
                trackID: trackID
            )
            flash(vocal ? "Vocal recorded" : "Instrument recorded")
        } else {
            flash("Nothing was recorded")
        }
        refreshClock()
    }

    private func padSlot(_ id: String) -> Int? {
        guard id.hasPrefix("trk-pad-") else { return nil }
        return Int(id.dropFirst("trk-pad-".count))
    }

    func quantize(trackID: String, clipID: String, division: Int) {
        quantizeDivision = division
        guard let clip = tracks.first(where: { $0.id == trackID })?.clips.first(where: { $0.id == clipID }) else { return }
        let seed = clip.seed
        for index in tracks.indices where tracks[index].kind == .instrument || tracks[index].parentId != nil {
            for clipIndex in tracks[index].clips.indices {
                let note = tracks[index].clips[clipIndex]
                let included = note.id == clipID || (seed.isEmpty == false && note.seed == seed)
                guard included else { continue }
                if tracks[index].clips[clipIndex].notes.isEmpty {
                    tracks[index].clips[clipIndex].startBar = snapped(note.startBar, division: division)
                } else {
                    for noteIndex in tracks[index].clips[clipIndex].notes.indices {
                        let hit = tracks[index].clips[clipIndex].notes[noteIndex]
                        tracks[index].clips[clipIndex].notes[noteIndex].startBar = snapped(hit.startBar, division: division)
                    }
                    fitClip(&tracks[index].clips[clipIndex])
                }
            }
        }
        renderMidiClip(trackID: trackID, clipID: clipID)
        flash("Quantized to 1/\(division)")
        scheduleSave()
    }

    func snapped(_ bar: Double, division: Int) -> Double {
        let step = 1.0 / Double(max(1, division))
        let fromZero = max(0, bar - 1)
        let grid = (fromZero / step).rounded() * step
        return min(Double(songBars) + 0.99, max(1, grid + 1))
    }

    private func replaceLastTake(title: String) {
        guard let previous = takes.first(where: { $0.title == title }) else { return }
        for index in tracks.indices {
            let removed = tracks[index].clips.filter { $0.seed == previous.id }
            for clip in removed {
                if let fileName = clip.fileName {
                    try? FileManager.default.removeItem(at: stemsURL.appendingPathComponent(fileName))
                }
            }
            tracks[index].clips.removeAll { $0.seed == previous.id }
        }
        takes.removeAll { $0.id == previous.id }
    }

    private func commitPadHits(_ hits: [(slot: Int, seconds: Double, velocity: Float)], origin: Double) {
        ensurePadTracks()
        replaceLastTake(title: "PAD BEAT")
        guard hits.isEmpty == false else {
            flash("Nothing was recorded")
            return
        }
        let takeID = "pad-\(Int(Date().timeIntervalSince1970 * 1000))"
        let fileName = "\(takeID).caf"
        var notes: [MidiNote] = []
        var longest = 0.0
        for hit in hits {
            let slot = hit.slot % 8
            let division = activePadQuantize(slot)
            let start = division.map { snapped(hit.seconds, division: $0) } ?? hit.seconds
            let name = padChannels.indices.contains(slot) ? padChannels[slot].name : "Pad \(slot + 1)"
            let length = 1.0 / Double(division ?? 16)
            notes.append(MidiNote(id: "nt-\(UUID().uuidString.prefix(8))", slot: slot, startBar: start, lenBars: length, velocity: hit.velocity, name: name))
            longest = max(longest, (hit.seconds - 1) * 4 * 60 / Double(max(bpm, 1)))
            if start + length > Double(songBars) + 1 {
                setSongBars(Int(ceil(start + length - 1)))
            }
        }
        var clip = DawClip(id: "cl-\(takeID)", startBar: 1, lenBars: 1, label: "PAD BEAT", seed: takeID, fileName: fileName, notes: notes)
        fitClip(&clip)
        if loopOn {
            clip.startBar = loopStart
            clip.lenBars = loopBars
        }
        guard let index = tracks.firstIndex(where: { $0.id == "trk-rmpad" }) else {
            flash("The pad recording didn't save")
            return
        }
        tracks[index].clips.append(clip)
        renderMidiClip(trackID: "trk-rmpad", clipID: clip.id)
        takes.insert(VocalTake(
            id: takeID,
            title: "PAD BEAT",
            durationSec: Int(longest.rounded()),
            fileName: fileName,
            pocket: 0, breath: 0, energy: 0, overall: 0,
            note: "MIDI pad hits on one track."
        ), at: 0)
        padLanesOpen = false
        selectedTrackId = "trk-rmpad"
        selectedClipId = clip.id
        flash("Pad MIDI is on the arrangement")
        scheduleSave()
    }

    private func commitPianoHits(_ hits: [(midi: Int, start: Double, velocity: Float, end: Double)], origin: Double) {
        guard hits.isEmpty == false else {
            flash("Nothing was recorded")
            return
        }
        let takeID = "pno-\(Int(Date().timeIntervalSince1970 * 1000))"
        let fileName = "\(takeID).caf"
        var notes: [MidiNote] = []
        var longest = 0.0
        for hit in hits {
            let start = snapped(hit.start, division: quantizeDivision ?? 4)
            let step = 1.0 / Double(quantizeDivision ?? 4)
            let length = max(step, snapped(max(hit.end, hit.start + step), division: quantizeDivision ?? 4) - start)
            notes.append(MidiNote(id: "nt-\(UUID().uuidString.prefix(8))", slot: hit.midi, startBar: start, lenBars: length, velocity: hit.velocity, name: pianoNoteName(hit.midi)))
            longest = max(longest, (max(hit.end, hit.start) - 1) * 4 * 60 / Double(max(bpm, 1)))
            if start + length > Double(songBars) + 1 {
                setSongBars(Int(ceil(start + length - 1)))
            }
        }
        var clip = DawClip(id: "cl-\(takeID)", startBar: max(1, origin), lenBars: 1, label: pianoPatch, seed: takeID, fileName: fileName, notes: notes)
        fitClip(&clip)
        let trackID = "trk-inst-\(takeID)"
        let number = tracks.filter { $0.id.hasPrefix("trk-inst-") }.count + 1
        let track = DawTrack(
            id: trackID,
            num: String(format: "IN %02d", number),
            name: pianoPatch.uppercased(),
            hex: "7DD3FC",
            faderDb: -3,
            pan: 0,
            mute: false,
            solo: false,
            arm: false,
            tuned: false,
            kind: .instrument,
            stereo: false,
            clips: [clip]
        )
        if let master = tracks.firstIndex(where: { $0.id == "trk-master" }) {
            tracks.insert(track, at: master)
        } else {
            tracks.append(track)
        }
        renderMidiClip(trackID: trackID, clipID: clip.id)
        takes.insert(VocalTake(
            id: takeID,
            title: pianoPatch.uppercased(),
            durationSec: Int(max(1, longest.rounded())),
            fileName: fileName,
            pocket: 0, breath: 0, energy: 0, overall: 0,
            note: "Piano MIDI on the RMPad timeline."
        ), at: 0)
        selectedTrackId = trackID
        selectedClipId = clip.id
        showPadArrangement = true
        noteScanHead = playhead
        soundedNoteIDs.removeAll()
        flash("\(pianoPatch) is on the timeline at bar \(Int(max(0, clip.startBar - 1)))")
        scheduleSave()
    }

    private func pianoNoteName(_ midi: Int) -> String {
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        return "\(names[((midi % 12) + 12) % 12])\(midi / 12 - 1)"
    }

    private func fitClip(_ clip: inout DawClip) {
        guard let first = clip.notes.map(\.startBar).min(),
              let last = clip.notes.map({ $0.startBar + $0.lenBars }).max() else { return }
        clip.startBar = max(1, first)
        clip.lenBars = max(0.25, last - clip.startBar)
    }

    private func renderMidiClip(trackID: String, clipID: String) {
        guard let track = tracks.first(where: { $0.id == trackID }),
              let clip = track.clips.first(where: { $0.id == clipID }),
              clip.notes.isEmpty == false else { return }
        if trackID == "trk-piano" || trackID.hasPrefix("trk-inst-") {
            let bar = 4 * 60 / Double(max(bpm, 1))
            let events = clip.notes.map { note in
                (midi: note.slot, seconds: max(0, (note.startBar - clip.startBar) * bar), velocity: note.velocity)
            }
            let fileName = clip.fileName ?? "\(clipID).caf"
            let url = stemsURL.appendingPathComponent(fileName)
            do {
                try audio.renderPianoTake(events, kind: pianoEngine(pianoPatch), filter: Float(pianoFilter), to: url)
            } catch {
                flash("The piano audio didn't render")
                return
            }
            updateTrack(trackID) { track in
                guard let index = track.clips.firstIndex(where: { $0.id == clipID }) else { return }
                track.clips[index].fileName = fileName
            }
            return
        }
        let files = padChannels.map { channel -> URL? in
            channel.fileName.flatMap(resolvedPadURL)
        }
        let bar = 4 * 60 / Double(max(bpm, 1))
        let events = clip.notes.map { note in
            (slot: note.slot % 8, seconds: max(0, (note.startBar - clip.startBar) * bar), velocity: note.velocity)
        }
        let fileName = clip.fileName ?? "\(clipID).caf"
        let url = stemsURL.appendingPathComponent(fileName)
        do {
            let trims = padChannels.map { ($0.trimStart, $0.trimEnd) }
            try audio.renderPadTake(events, files: files, trims: trims, to: url)
        } catch {
            flash("The MIDI audio didn't render")
            return
        }
        updateTrack(trackID) { track in
            guard let index = track.clips.firstIndex(where: { $0.id == clipID }) else { return }
            track.clips[index].fileName = fileName
        }
    }

    private func placeRecording(url: URL, title: String, seconds: Int, origin: Double, trackID: String?) {
        let id = url.deletingPathExtension().lastPathComponent
        let bars = max(0.25, Double(seconds) * Double(max(bpm, 1)) / 240)
        takes.insert(VocalTake(
            id: id,
            title: title,
            durationSec: seconds,
            fileName: url.lastPathComponent,
            pocket: 0, breath: 0, energy: 0, overall: 0,
            note: "Recorded until stop."
        ), at: 0)
        let start = max(1, origin)
        if start + bars > Double(songBars) + 1 {
            setSongBars(Int(ceil(start + bars - 1)))
        }
        let clip = DawClip(id: "cl-\(id)", startBar: start, lenBars: bars, label: title, seed: id, fileName: url.lastPathComponent)
        guard let index = tracks.firstIndex(where: { $0.id == trackID }) else { return }
        tracks[index].clips.append(clip)
        selectedTrackId = tracks[index].id
        selectedClipId = clip.id
        scheduleSave()
    }

    private func commit(_ take: VocalTake, bars: Double) {
        takes.insert(take, at: 0)
        let start = (playhead * 10).rounded() / 10
        let length = max(1, (bars * 10).rounded() / 10)
        if start + length > Double(songBars) + 1 {
            setSongBars(Int(ceil(start + length - 1)))
        }
        let clip = DawClip(
            id: "cl-\(take.id)",
            startBar: start,
            lenBars: length,
            label: take.title,
            seed: take.id,
            fileName: take.fileName
        )
        let armed = tracks.indices.filter { tracks[$0].arm && tracks[$0].id != "trk-master" }
        let targets = armed.isEmpty ? tracks.indices.filter { tracks[$0].id == selectedTrackId } : armed
        for index in targets {
            tracks[index].clips.append(clip)
        }
        xp += 40
        scheduleSave()
    }

    private func pushMix() {
        let master = tracks.first { $0.id == "trk-master" }
        audio.setMix(
            beatDb: -60,
            beatPan: 0,
            beatMute: true,
            masterDb: master?.faderDb ?? 0,
            masterMute: master?.mute == true
        )
        applyLiveAutomation()
    }

    /// Public entry for mixer strips / console bridge.
    func pushMixNow() {
        pushMix()
    }

    private func stripVoices() -> [StudioAudio.StripVoice] {
        let bar = 4 * 60 / Double(max(bpm, 1))
        let head = max(0, playhead - 1) * bar
        let soloed = tracks.contains { $0.solo && $0.id != "trk-master" }
        return tracks.flatMap { track -> [StudioAudio.StripVoice] in
            guard track.id != "trk-master" else { return [] }
            guard track.id != "trk-piano", track.id.hasPrefix("trk-inst-") == false else { return [] }
            let audible = track.mute == false && (soloed == false || track.solo)
            let volume = audible ? Float(min(1.4, CoachFormat.linear(db: track.faderDb))) : 0
            let pan = Float(max(-1, min(1, track.pan / 64)))
            return track.clips.compactMap { clip in
                guard let url = audioURL(for: clip) else { return nil }
                let start = (clip.startBar - 1) * bar
                let delay = start - head
                let span = max(0.2, clip.lenBars * bar)
                if delay + span <= 0 { return nil }
                return StudioAudio.StripVoice(
                    id: "\(track.id)|\(clip.id)",
                    url: url,
                    delay: max(0, delay),
                    offset: max(0, -delay),
                    length: delay < 0 ? span + delay : span,
                    volume: volume,
                    pan: pan,
                    loops: clip.looped
                )
            }
        }
    }

    func mediaURL(for clip: DawClip) -> URL? {
        audioURL(for: clip)
    }

    private func audioURL(for clip: DawClip) -> URL? {
        let names = [clip.fileName, takes.first { $0.id == clip.seed }?.fileName].compactMap { $0 }
        for name in names {
            for folder in [stemsURL, beatsURL] {
                let url = folder.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: url.path) { return url }
            }
        }
        return nil
    }

    private func refreshClock() {
        let live = playingBeatId != nil || isRecording || monitorOn || countIn > 0
        if live, uiTimer == nil {
            let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.tickUI()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            uiTimer = timer
        } else if !live {
            uiTimer?.invalidate()
            uiTimer = nil
        }
    }

    private func tickUI() {
        // Advance during count-in pre-roll too — otherwise “4 bars ahead” never plays.
        if playingBeatId != nil || isRecording || countingIn {
            let barsPerSecond = Double(bpm) / 60 / 4
            let next = playhead + barsPerSecond / 30
            let end = Double(max(1, songBars)) + 1
            if countingIn {
                // Pre-roll never wraps or stops — punch handler owns the end.
                playhead = next
            } else if loopOn, next >= loopEnd {
                let span = max(0.25, loopEnd - loopStart)
                var wrapped = next
                while wrapped >= loopEnd { wrapped -= span }
                if wrapped < loopStart { wrapped = loopStart }
                playhead = wrapped
                noteScanHead = wrapped
                lastSeqStep = -1
                if playingBeatId == "arrangement" {
                    retargetArrangementLoop()
                }
            } else if next >= end {
                if isRecording, (recordMode == "pads" || recordMode == "piano"), songBars < 128, loopOn == false {
                    setSongBars(min(128, songBars + 16))
                    playhead = min(next, Double(songBars) + 0.99)
                } else if playingBeatId == "arrangement" {
                    stopTransport(rewind: false)
                    playhead = end
                } else {
                    stopTransport(rewind: false)
                    playhead = end
                }
            } else {
                playhead = next
            }
            if countingIn == false, playingBeatId != nil || isRecording {
                fireSequenceStep()
                soundTimelinePiano()
                // Skip strip automation while the user is dragging — keeps the studio page fluent.
                if controlHeld == false {
                    applyLiveAutomation()
                }
            }
        } else {
            lastSeqStep = -1
        }
        // Do not re-arm the click every frame — that re-schedules buffers and hiccups playback.
        let clicking = (playingBeatId != nil || countingIn) && (clickOn || countingIn)
        if clicking {
            audio.advanceClickSchedule(playhead: playhead)
            let next = (audio.clickQuarterIndex % 4) + 1
            if countIn != next { countIn = next }
        } else {
            if countingIn == false, countIn != 0 { countIn = 0 }
        }
        let sample = audio.snapshot()
        let target = sample.hz > 55
            ? PitchMath.snap(
                sample.hz,
                root: tuneKey,
                scale: tuneScale,
                flexTune: flexTune,
                lockedKeys: tuneLockedKeys.isEmpty ? nil : tuneLockedKeys
            )
            : 0
        // Auto-Key: nudge root toward the strongest live pitch class.
        if tuneAutoKey, sample.hz > 55 {
            let pc = PitchMath.noteName(sample.hz).replacingOccurrences(of: "[0-9]", with: "", options: .regularExpression)
            if CoachCatalog.roots.contains(pc) { tuneKey = pc }
        }
        var correctedTarget = target
        if tuneTranspose != 0, correctedTarget > 55 {
            correctedTarget *= pow(2.0, Double(tuneTranspose) / 12.0)
        }
        if abs(tuneDetune) > 0.01, correctedTarget > 55 {
            correctedTarget *= pow(2.0, tuneDetune / 1200.0)
        }
        pushPitchTrail(raw: sample.hz, corrected: correctedTarget)
        let responseBoost = 0.55 + (speedResponse / 100.0) * 1.2
        let trackBoost = 0.7 + (tuneTracking / 100.0) * 0.9
        let effectiveRetune = max(1, Int((Double(retuneMs) / (responseBoost * trackBoost)).rounded()))
        let rangeTenor = tuneInputType == "Tenor" || tuneInputType == "Bass" || tuneTenorRange
        let leadTrack = tuneInputType == "Soprano" || tuneLeadTracking
        let mixAmt = max(0, min(1, tuneMix / 100))
        audio.chasePitch(
            sourceHz: sample.hz,
            targetHz: correctedTarget,
            retuneMs: effectiveRetune,
            formant: formant,
            reverb: reverb,
            enabled: tuneOn && !tuneBypass && tuneTargetArmed && (monitorOn || isRecording),
            monitor: monitorOn || isRecording,
            strength: (tuneStrength / 100) * mixAmt,
            flexTune: flexTune,
            humanize: humanize,
            vibrato: vibrato,
            pitchDrift: pitchDrift,
            modern: tuneModern,
            leadTracking: leadTrack,
            tenorRange: rangeTenor
        )
        audio.setMonitorGain(drive: drive, pad: padOn, open: monitorOn || isRecording)
        let now = Date().timeIntervalSince1970
        refreshStripMeters(now: now)
        let output = audio.outputLevels()
        if playingBeatId != nil {
            if output.playing {
                paintMeter(left: output.left, right: output.right, rms: output.rms, hz: 0, now: now)
            } else {
                paintMeter(left: -60, right: -60, rms: -60, hz: 0, now: now)
            }
        } else if monitorOn || isRecording {
            paintMeter(left: sample.peak, right: sample.peak, rms: sample.rms, hz: sample.hz, now: now)
        }
    }

    private func pushPitchTrail(raw: Double, corrected: Double) {
        let idx = pitchTrailWrite % pitchTrailRaw.count
        pitchTrailRaw[idx] = raw
        pitchTrailCorr[idx] = corrected > 55 ? corrected : raw
        pitchTrailWrite = (pitchTrailWrite + 1) % pitchTrailRaw.count
    }

    /// Chronological pitch samples for the AutoTune live waveform.
    func pitchTrailSamples() -> (raw: [Double], corr: [Double]) {
        let n = pitchTrailRaw.count
        guard n > 0 else { return ([], []) }
        var raw: [Double] = []
        var corr: [Double] = []
        raw.reserveCapacity(n)
        corr.reserveCapacity(n)
        for i in 0..<n {
            let idx = (pitchTrailWrite + i) % n
            raw.append(pitchTrailRaw[idx])
            corr.append(pitchTrailCorr[idx])
        }
        return (raw, corr)
    }

    private var tuneTargetArmed: Bool {
        let armed = tracks.first { $0.arm && $0.id != "trk-master" }
        let target = armed ?? tracks.first { $0.id == selectedTrackId }
        return target?.tuned == true
    }

    func refreshStripMeters(now: TimeInterval = Date().timeIntervalSince1970) {
        let strips = audio.stripLevels()
        let bus = audio.outputLevels()
        var next: [String: MeterState] = [:]
        for track in tracks {
            let reading: (left: Double, right: Double, rms: Double, playing: Bool)
            if let slot = padSlot(track.id), padChannels.indices.contains(slot) {
                let level = padHitLevel(slot: slot, at: Date(timeIntervalSince1970: now))
                let decibels = level <= 0.001 ? -60.0 : min(0, 20 * log10(level))
                reading = (decibels, decibels, decibels, level > 0.02)
            } else if track.id == "trk-master" {
                reading = bus
            } else if let live = strips[track.id], live.playing, track.mute == false {
                reading = live
            } else {
                reading = (-60, -60, -60, false)
            }
            next[track.id] = heldMeter(track.id, left: reading.left, right: reading.right, rms: reading.rms, now: now)
        }
        stripMeters = next
    }

    private func heldMeter(_ id: String, left rawLeft: Double, right rawRight: Double, rms: Double, now: TimeInterval) -> MeterState {
        let previous = stripMeters[id] ?? MeterState()
        let left = min(0, max(-60, rawLeft))
        let right = min(0, max(-60, rawRight))
        var holdL = previous.holdL
        var holdR = previous.holdR
        if left >= holdL || now - holdStamp(id, channel: 0) > 1.5 {
            holdL = left
            setHoldStamp(id, channel: 0, now)
        }
        if right >= holdR || now - holdStamp(id, channel: 1) > 1.5 {
            holdR = right
            setHoldStamp(id, channel: 1, now)
        }
        return MeterState(
            left: left,
            right: right,
            rms: min(0, max(-60, rms)),
            holdL: holdL,
            holdR: holdR,
            clipL: previous.clipL || left >= -0.2,
            clipR: previous.clipR || right >= -0.2,
            hz: 0
        )
    }

    private var stripHoldStamps: [String: TimeInterval] = [:]

    private func holdStamp(_ id: String, channel: Int) -> TimeInterval {
        stripHoldStamps["\(id)#\(channel)"] ?? 0
    }

    private func setHoldStamp(_ id: String, channel: Int, _ now: TimeInterval) {
        stripHoldStamps["\(id)#\(channel)"] = now
    }

    private func monitorOffset() -> Double {
        let lead = tracks.first { $0.id == "trk-lead" }
        let muted = lead?.mute == true
        let fader = muted ? -60 : (lead?.faderDb ?? 0) + masterTrack.faderDb
        let pad = padOn ? -12.0 : 0
        let driveOffset = (drive - 28) * 0.25
        return fader + pad + driveOffset
    }

    private func paintMeter(left rawLeft: Double, right rawRight: Double, rms: Double, hz: Double, now: TimeInterval) {
        let left = min(0, max(-60, rawLeft))
        let right = min(0, max(-60, rawRight))
        var holdL = meter.holdL
        var holdR = meter.holdR
        if left >= holdL || now - holdStampL > 1.5 {
            holdL = left
            holdStampL = now
        }
        if right >= holdR || now - holdStampR > 1.5 {
            holdR = right
            holdStampR = now
        }
        meter = MeterState(
            left: left,
            right: right,
            rms: min(0, max(-60, rms)),
            holdL: holdL,
            holdR: holdR,
            clipL: meter.clipL || left >= -0.2,
            clipR: meter.clipR || right >= -0.2,
            hz: hz
        )
    }

    func clearClips() {
        meter.clipL = false
        meter.clipR = false
    }

    private func requestMic(_ done: @escaping (Bool) -> Void) {
        ensureMicAccess(done)
    }

    /// Shared mic gate — honors already-authorized / denied status without hanging.
    private func ensureMicAccess(_ done: @escaping (Bool) -> Void) {
        #if os(macOS) || os(iOS)
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        switch status {
        case .authorized:
            done(true)
        case .denied, .restricted:
            done(false)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { ok in
                Task { @MainActor in done(ok) }
            }
        @unknown default:
            AVAudioApplication.requestRecordPermission { ok in
                Task { @MainActor in done(ok) }
            }
        }
        #else
        done(true)
        #endif
    }

    private func openMicrophonePrivacySettings() {
        #if os(macOS)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
        #elseif os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #endif
    }

    private func seed() {
        var bundle = makeBundle(id: "proj_default_01", title: "Untitled Project")
        bundle.bpm = 142
        bundle.key = "F"
        bundle.scale = "Minor"
        projects = [bundle]
        currentProjectId = bundle.id
        lastOpenDay = dayStamp(Date())
    }

    private func makeBundle(id: String, title: String) -> ProjectBundle {
        ProjectBundle(
            id: id,
            title: title,
            bpm: bpm,
            key: tuneKey,
            scale: tuneScale,
            tracks: CoachCatalog.seedTracks(),
            lyrics: CoachCatalog.seedLyrics(),
            contributors: CoachCatalog.seedWriters(),
            takes: [],
            updatedAt: Date(),
            songBars: songBars,
            songSections: songSections
        )
    }

    private func apply(_ project: ProjectBundle) {
        currentProjectId = project.id
        songTitle = project.title
        bpm = project.bpm
        tuneKey = project.key
        tuneScale = project.scale
        tracks = project.tracks.isEmpty ? CoachCatalog.blankTracks() : project.tracks
        // Existing saves may still have dyn/eq/insert on — force clean module buttons off.
        for i in tracks.indices {
            tracks[i].ssl.dynIn = false
            tracks[i].ssl.eqIn = false
            tracks[i].ssl.insertIn = false
            tracks[i].ssl.filterIn = false
            tracks[i].tuned = false
        }
        // Natural playback until the user arms tune / plate / HPF.
        tuneOn = false
        reverb = 0
        hpfOn = false
        pianoReverb = 0
        audio.setBusSends(verbDB: -60, delayDB: -60, extraDB: -60)
        audio.setTrackDynamics(trackID: "trk-master", names: [])
        if tracks.contains(where: { $0.id == selectedTrackId }) == false {
            selectedTrackId = tracks.first { $0.id != "trk-master" }?.id ?? tracks.first?.id ?? "trk-lead"
        }
        songBars = min(128, max(4, project.songBars))
        songSections = project.songSections
        lyrics = project.lyrics
        contributors = project.contributors
        takes = project.takes
        playhead = 1
        audio.setTempo(bpm)
        refreshStripMeters()
    }

    private func capture() {
        let bundle = ProjectBundle(
            id: currentProjectId,
            title: songTitle,
            bpm: bpm,
            key: tuneKey,
            scale: tuneScale,
            tracks: tracks,
            lyrics: lyrics,
            contributors: contributors,
            takes: takes,
            updatedAt: Date(),
            songBars: songBars,
            songSections: songSections
        )
        if let index = projects.firstIndex(where: { $0.id == currentProjectId }) {
            projects[index] = bundle
        } else {
            projects.insert(bundle, at: 0)
        }
    }

    private func touchStreak() {
        let today = dayStamp(Date())
        guard !lastOpenDay.isEmpty, lastOpenDay != today else {
            if lastOpenDay.isEmpty { lastOpenDay = today }
            return
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        if let previous = formatter.date(from: lastOpenDay),
           let next = Calendar.current.date(byAdding: .day, value: 1, to: previous),
           dayStamp(next) == today {
            streak += 1
        } else {
            streak = 1
        }
        lastOpenDay = today
        scheduleSave()
    }

    private func dayStamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func scheduleSave() {
        guard ready else { return }
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            self?.capture()
            self?.writeDisk()
        }
    }

    private func load() -> Bool {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let data = try? Data(contentsOf: stateURL),
              let snap = try? decoder.decode(Snapshot.self, from: data) else { return false }
        onboarded = snap.onboarded
        artistName = snap.artistName
        city = snap.city
        genre = snap.genre
        goal = snap.goal
        platform = snap.platform
        assess = snap.assess
        xp = snap.xp
        streak = snap.streak
        lastOpenDay = snap.lastOpenDay
        plan = snap.plan
        uploaded = snap.uploaded
        licenses = snap.licenses
        projects = snap.projects
        currentProjectId = snap.currentProjectId
        seasonIndex = snap.seasonIndex
        quiz = snap.quiz
        grades = snap.grades
        brand = snap.brand
        ddex = snap.ddex
        qc = snap.qc
        telemetry = snap.telemetry
        deals = snap.deals
        doneMissions = snap.doneMissions
        adaptive = snap.adaptive
        installed = snap.installed
        preampId = snap.preampId
        if let current = snap.projects.first(where: { $0.id == snap.currentProjectId }) ?? snap.projects.first {
            apply(current)
        }
        return true
    }

    private struct ExternalSaveRecord: Codable {
        var bookmark: Data
        var version: Int
    }

    @ObservationIgnored private var externalSaves: [String: ExternalSaveRecord] = [:]

    private var externalSaveFile: URL { root.appendingPathComponent("external-saves.json") }

    private func loadExternalSaves() {
        guard let data = try? Data(contentsOf: externalSaveFile),
              let saved = try? JSONDecoder().decode([String: ExternalSaveRecord].self, from: data) else { return }
        externalSaves = saved
    }

    private func storeExternalSaves() {
        guard let data = try? JSONEncoder().encode(externalSaves) else { return }
        try? data.write(to: externalSaveFile, options: .atomic)
    }

    private func exportFileStem() -> String {
        let raw = songTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = raw.isEmpty ? "Untitled" : raw
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        return cleaned.components(separatedBy: bad).joined(separator: " ")
    }

    private func currentProjectData() -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let bundle = projects.first { $0.id == currentProjectId }
        return (try? encoder.encode(bundle)) ?? Data()
    }

    private func bookmarkOptions() -> URL.BookmarkCreationOptions {
        #if os(macOS)
        return .withSecurityScope
        #else
        return []
        #endif
    }

    private func bookmarkResolveOptions() -> URL.BookmarkResolutionOptions {
        #if os(macOS)
        return .withSecurityScope
        #else
        return []
        #endif
    }

    private func rememberExternalSave(_ url: URL, version: Int) {
        guard let bookmark = try? url.bookmarkData(options: bookmarkOptions(), includingResourceValuesForKeys: nil, relativeTo: nil) else { return }
        externalSaves[currentProjectId] = ExternalSaveRecord(bookmark: bookmark, version: version)
        storeExternalSaves()
    }

    private func resolveExternalSave() -> URL? {
        guard let record = externalSaves[currentProjectId] else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: record.bookmark, options: bookmarkResolveOptions(), relativeTo: nil, bookmarkDataIsStale: &stale) else {
            return nil
        }
        if stale { rememberExternalSave(url, version: record.version) }
        return url
    }

    /// Overwrites the chosen file, then writes the next numbered copy beside it.
    private func writeExternalProject(to url: URL) -> Bool {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = currentProjectData()
        guard data.isEmpty == false else { return false }
        do {
            try data.write(to: url, options: .atomic)
            let version = (externalSaves[currentProjectId]?.version ?? 1) + 1
            let folder = url.deletingLastPathComponent()
            let stem = url.deletingPathExtension().lastPathComponent
            let copy = folder.appendingPathComponent("\(stem) v\(version).json")
            try data.write(to: copy, options: .atomic)
            rememberExternalSave(url, version: version)
            return true
        } catch {
            return false
        }
    }

    private func writeDisk() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(snapshot()) else { return }
        try? data.write(to: stateURL, options: .atomic)
    }

    private func snapshot() -> Snapshot {
        Snapshot(
            onboarded: onboarded,
            artistName: artistName,
            city: city,
            genre: genre,
            goal: goal,
            platform: platform,
            assess: assess,
            xp: xp,
            streak: streak,
            lastOpenDay: lastOpenDay,
            plan: plan,
            uploaded: uploaded,
            licenses: licenses,
            projects: projects,
            currentProjectId: currentProjectId,
            seasonIndex: seasonIndex,
            quiz: quiz,
            grades: grades,
            brand: brand,
            ddex: ddex,
            qc: qc,
            telemetry: telemetry,
            deals: deals,
            doneMissions: doneMissions,
            adaptive: adaptive,
            installed: installed,
            preampId: preampId
        )
    }

    private func directoryBytes(_ url: URL) -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { sum, file in
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return sum + size
        }
    }
}

private struct Snapshot: Codable {
    var onboarded: Bool
    var artistName: String
    var city: String
    var genre: String
    var goal: String
    var platform: String
    var assess: Assess
    var xp: Int
    var streak: Int
    var lastOpenDay: String
    var plan: String
    var uploaded: [BeatItem]
    var licenses: [String: String]
    var projects: [ProjectBundle]
    var currentProjectId: String
    var seasonIndex: Int
    var quiz: [String: Int]
    var grades: [String: SeasonGrade]
    var brand: SeasonBrand
    var ddex: DDEXInfo
    var qc: [String]
    var telemetry: Telemetry
    var deals: [Deal]
    var doneMissions: [String]
    var adaptive: Mission?
    var installed: [String]
    var preampId: String
}

private extension AVAudioFile {
    static func lengthSeconds(_ url: URL) -> Double {
        guard let file = try? AVAudioFile(forReading: url), file.processingFormat.sampleRate > 0 else { return 4 }
        return Double(file.length) / file.processingFormat.sampleRate
    }
}
