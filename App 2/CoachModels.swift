import Foundation
import SwiftUI

enum CoachTab: String, CaseIterable, Identifiable, Codable {
    case studio, brands
    var id: String { rawValue }
    var label: String {
        switch self {
        case .studio: "Studio"
        case .brands: "RMPAD"
        }
    }
    var symbol: String {
        switch self {
        case .studio: "mic.fill"
        case .brands: "square.grid.2x2.fill"
        }
    }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = CoachTab(rawValue: raw) ?? .studio
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

struct PadChannel: Identifiable, Equatable {
    var id: Int
    var name: String
    var volume: Double
    var mute: Bool
    var solo: Bool
    var peak: Double
    var peakedAt: Date
    var fileName: String?
    var pan: Double
    /// Fraction of the sample. 0 is the first sample, 1 is the last.
    var trimStart: Double = 0
    var trimEnd: Double = 1

    static let console: [PadChannel] = [
        ("Trap Kick", "sample:Kick/Kick_Trap.wav"),
        ("Crushed 808 Bass", "sample:808_Bass/808_Hard.wav"),
        ("808 Snare", "sample:Snare/Snare_808.wav"),
        ("Thin Rim", "sample:Rim/Rim_505.wav"),
        ("Hat", "sample:HiHat_Closed/Hat_Closed_Trap.wav"),
        ("Open", "sample:HiHat_Open/Hat_Open_Trap.wav"),
        ("Perc", "sample:Rim/Perc_Trap.wav"),
        ("Crash", "sample:Crash/Crash_909.wav")
    ].enumerated().map { index, item in
        PadChannel(id: index, name: item.0, volume: 0.82, mute: false, solo: false, peak: 0, peakedAt: .distantPast, fileName: item.1, pan: 0)
    }
}

struct UserPadSound: Identifiable, Codable, Equatable {
    var id: String { fileName }
    var name: String
    var fileName: String
    /// `pad` shows on the RMPad sound page. `loop` is a sound-bank loop for the arrangement.
    var kind: String

    init(name: String, fileName: String, kind: String = "pad") {
        self.name = name
        self.fileName = fileName
        self.kind = kind
    }

    private enum CodingKeys: String, CodingKey { case name, fileName, kind }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        fileName = try container.decode(String.self, forKey: .fileName)
        kind = try container.decodeIfPresent(String.self, forKey: .kind) ?? "pad"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(fileName, forKey: .fileName)
        try container.encode(kind, forKey: .kind)
    }
}

struct PadSample: Identifiable, Hashable {
    var name: String
    var fileName: String
    var folder: String
    var id: String { "\(folder)/\(fileName)" }
    var storedName: String { "sample:\(folder)/\(fileName)" }
}

enum PadBank: String, CaseIterable, Identifiable {
    case kick = "Kick"
    case bass = "808 Bass"
    case snare = "Snare"
    case clap = "Clap"
    case hat = "Closed Hat"
    case openHat = "Open Hat"
    case crash = "Crash"
    case rim = "Rim"
    case instruments = "Instruments"
    case sfx = "SFX"
    case random = "Random"
    case openLibrary = "Open Library"
    case user = "User Sound Bank"
    var id: String { rawValue }
    var sounds: [String] {
        switch self {
        case .instruments: ["Rhodes", "Keys", "Lead", "Pluck", "Guitar", "Strings", "Bell"]
        case .sfx: ["Riser", "Impact", "Vinyl", "Sweep", "Whoosh", "Downlifter", "Reverse", "Noise"]
        case .random: ["Tone", "Blip", "Chord", "Stab", "Zap", "Laser", "Siren", "Click"]
        case .kick, .bass, .snare, .clap, .hat, .openHat, .crash, .rim, .openLibrary, .user: []
        }
    }
    var samples: [PadSample] {
        switch self {
        case .kick:
            [
                PadSample(name: "Kick Trap", fileName: "Kick_Trap.wav", folder: "Kick"),
                PadSample(name: "Kick 909", fileName: "Kick_909.wav", folder: "Kick"),
                PadSample(name: "Kick 808", fileName: "Kick_808.wav", folder: "Kick"),
                PadSample(name: "Trap Kick", fileName: "trap-kick.wav", folder: "Kick"),
                PadSample(name: "Hard Kick", fileName: "hard-ashtray-kick.wav", folder: "Kick"),
                PadSample(name: "Basic Kick", fileName: "u_d4gn9nspox-kick-basic-476019.mp3", folder: "Kick"),
                PadSample(name: "Deep Kick", fileName: "u_id15birb4y-deep-kick-397047.mp3", folder: "Kick"),
                PadSample(name: "808 Kick", fileName: "van_wiese-808-kick-sample-9192.mp3", folder: "Kick"),
                PadSample(name: "CC0 Kick 04", fileName: "Kick04.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Kick 06", fileName: "Kick06.wav", folder: "OpenLibrary")
            ]
        case .bass:
            [
                PadSample(name: "808 Hard", fileName: "808_Hard.wav", folder: "808_Bass"),
                PadSample(name: "808 Bounce", fileName: "808_Bounce.wav", folder: "808_Bass"),
                PadSample(name: "808 Vintage", fileName: "808_Vintage.wav", folder: "808_Bass"),
                PadSample(name: "Crushed 808 Bass", fileName: "crushed-808-bass_C.wav", folder: "Bass"),
                PadSample(name: "Trap 808 Bass", fileName: "trap-bass-808-kick.wav", folder: "Bass"),
                PadSample(name: "808 Bass Trap", fileName: "808-kick-bass-trap_A_minor.wav", folder: "Bass"),
                PadSample(name: "808 Bass Drum", fileName: "mrstokes302-808-bass-drum-mrstokes302-421219.mp3", folder: "Bass"),
                PadSample(name: "808 Bass Drum 2", fileName: "mrstokes302-808-bass-drum-2-mrstokes302-431735.mp3", folder: "Bass"),
                PadSample(name: "808 Evil", fileName: "u_mbgl0qvodl-808-evil-303888.mp3", folder: "Bass")
            ]
        case .snare:
            [
                PadSample(name: "Snare Trap", fileName: "Snare_Trap.wav", folder: "Snare"),
                PadSample(name: "Snare 808", fileName: "Snare_808.wav", folder: "Snare"),
                PadSample(name: "Snare 909", fileName: "Snare_909.wav", folder: "Snare"),
                PadSample(name: "Trap Snare", fileName: "trap-snare-low.wav", folder: "Snare"),
                PadSample(name: "808 Snare", fileName: "808-snare-low-short_C_minor.wav", folder: "Snare"),
                PadSample(name: "Low Snare", fileName: "uicideboy-type-snare-low.wav", folder: "Snare"),
                PadSample(name: "CC0 Snare 09", fileName: "Snare09.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Snare 14", fileName: "Snare14.wav", folder: "OpenLibrary")
            ]
        case .clap:
            [
                PadSample(name: "Clap Tight", fileName: "Clap_Tight.wav", folder: "Clap"),
                PadSample(name: "Clap 808", fileName: "Clap_808.wav", folder: "Clap"),
                PadSample(name: "CC0 Clap", fileName: "Clap01.wav", folder: "OpenLibrary")
            ]
        case .hat:
            [
                PadSample(name: "Hat Closed Trap", fileName: "Hat_Closed_Trap.wav", folder: "HiHat_Closed"),
                PadSample(name: "Hat Closed 808", fileName: "Hat_Closed_808.wav", folder: "HiHat_Closed"),
                PadSample(name: "CC0 Hat 01", fileName: "ClosedHiHat01-01.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Hat 02", fileName: "ClosedHiHat02-01.wav", folder: "OpenLibrary")
            ]
        case .openHat:
            [
                PadSample(name: "Hat Open Trap", fileName: "Hat_Open_Trap.wav", folder: "HiHat_Open"),
                PadSample(name: "Hat Open 909", fileName: "Hat_Open_909.wav", folder: "HiHat_Open"),
                PadSample(name: "CC0 Open Hat", fileName: "OpenHiHat02-01.wav", folder: "OpenLibrary")
            ]
        case .crash:
            [
                PadSample(name: "Crash 909", fileName: "Crash_909.wav", folder: "Crash"),
                PadSample(name: "Cymbal 808", fileName: "Cymbal_808.wav", folder: "Crash"),
                PadSample(name: "CC0 Cymbal 01", fileName: "Cymbal01-01.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Cymbal 02", fileName: "Cymbal02.wav", folder: "OpenLibrary")
            ]
        case .rim:
            [
                PadSample(name: "Rim 505", fileName: "Rim_505.wav", folder: "Rim"),
                PadSample(name: "Perc Trap", fileName: "Perc_Trap.wav", folder: "Rim"),
                PadSample(name: "Wood Rim", fileName: "wood-rim_G_minor.wav", folder: "Rim"),
                PadSample(name: "808 Rim", fileName: "808-rim_G#_minor.wav", folder: "Rim"),
                PadSample(name: "Thin Rim", fileName: "uptempo-snare-rim-thin-shot_97bpm_D#.wav", folder: "Rim")
            ]
        case .sfx:
            [
                PadSample(name: "SFX Cymbal", fileName: "SFX_Cymbal.wav", folder: "SFX"),
                PadSample(name: "SFX Hit", fileName: "SFX_Hit.wav", folder: "SFX"),
                PadSample(name: "SFX Lofi", fileName: "SFX_Lofi.wav", folder: "SFX")
            ]
        case .openLibrary:
            [
                PadSample(name: "CC0 Kick 04", fileName: "Kick04.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Kick 06", fileName: "Kick06.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Snare 09", fileName: "Snare09.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Snare 14", fileName: "Snare14.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Clap", fileName: "Clap01.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Hat 01", fileName: "ClosedHiHat01-01.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Hat 02", fileName: "ClosedHiHat02-01.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Open Hat", fileName: "OpenHiHat02-01.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Cymbal 01", fileName: "Cymbal01-01.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Cymbal 02", fileName: "Cymbal01-02.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Cymbal 03", fileName: "Cymbal01-03.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Crash", fileName: "Cymbal02.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Low Tom 01", fileName: "LowTom02-01.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Low Tom 02", fileName: "LowTom02-02.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Mid Tom 01", fileName: "MidTom02-01.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Mid Tom 02", fileName: "MidTom02-02.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 High Tom 01", fileName: "HighTom02-01.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 High Tom 02", fileName: "HighTom02-02.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Claves", fileName: "Claves01.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Shaker", fileName: "Shaker04.wav", folder: "OpenLibrary"),
                PadSample(name: "CC0 Shaker Long", fileName: "ShakerLong01.wav", folder: "OpenLibrary")
            ]
        default:
            []
        }
    }
}

enum DawSub: String, CaseIterable, Identifiable {
    case timeline, mixer, auv3, lyrics, splits
    var id: String { rawValue }
    var label: String {
        switch self {
        case .timeline: "Tracks"
        case .mixer: "Mixer"
        case .auv3: "Tune"
        case .lyrics: "Lyrics"
        case .splits: "Splits"
        }
    }

    var symbol: String {
        switch self {
        case .timeline: "waveform"
        case .mixer: "slider.vertical.3"
        case .auv3: "music.mic"
        case .lyrics: "text.quote"
        case .splits: "person.2"
        }
    }
}

enum PitchEngine: String, Codable {
    case auv3, native
}

enum SeasonKind: String, Codable {
    case branding, pro, video, audio, press, marketing, launch
}

struct Lease: Codable, Hashable {
    var mp3: Int
    var wav: Int
    var exclusive: Int
}

struct BeatItem: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var producer: String
    var bpm: Int
    var key: String
    var pattern: String
    var leases: Lease
    var fileName: String?
}

struct MidiNote: Identifiable, Codable, Hashable {
    var id: String
    var slot: Int
    var startBar: Double
    var lenBars: Double
    var velocity: Float
    var name: String
}

struct DawClip: Identifiable, Codable, Hashable {
    var id: String
    var startBar: Double
    var lenBars: Double
    var label: String
    var seed: String
    var fileName: String?
    var looped: Bool
    var notes: [MidiNote]

    init(id: String, startBar: Double, lenBars: Double, label: String, seed: String, fileName: String? = nil, looped: Bool = false, notes: [MidiNote] = []) {
        self.id = id
        self.startBar = startBar
        self.lenBars = lenBars
        self.label = label
        self.seed = seed
        self.fileName = fileName
        self.looped = looped
        self.notes = notes
    }

    enum CodingKeys: String, CodingKey {
        case id, startBar, lenBars, label, seed, fileName, looped, notes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        startBar = try container.decode(Double.self, forKey: .startBar)
        lenBars = try container.decode(Double.self, forKey: .lenBars)
        label = try container.decode(String.self, forKey: .label)
        seed = try container.decode(String.self, forKey: .seed)
        fileName = try container.decodeIfPresent(String.self, forKey: .fileName)
        looped = try container.decodeIfPresent(Bool.self, forKey: .looped) ?? false
        notes = try container.decodeIfPresent([MidiNote].self, forKey: .notes) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(startBar, forKey: .startBar)
        try container.encode(lenBars, forKey: .lenBars)
        try container.encode(label, forKey: .label)
        try container.encode(seed, forKey: .seed)
        try container.encodeIfPresent(fileName, forKey: .fileName)
        try container.encode(looped, forKey: .looped)
        try container.encode(notes, forKey: .notes)
    }
}

enum TrackKind: String, Codable, Hashable {
    case vocal
    case instrument
    case bus
}

enum AutomationKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case volume = "Volume"
    case speed = "Speed"
    case effect = "FX"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .volume: return "speaker.wave.2"
        case .speed: return "gauge.with.dots.needle.67percent"
        case .effect: return "slider.horizontal.2.square"
        }
    }
}

enum AutomationEffect: String, Codable, CaseIterable, Identifiable, Hashable {
    case filter = "Filter"
    case reverb = "Reverb"
    case echo = "Echo"
    case compressor = "Compressor"
    case eq = "EQ"
    case distortion = "Distortion"
    case chorus = "Chorus"
    case delay = "Delay"

    var id: String { rawValue }
}

struct TrackAutomationPoint: Identifiable, Codable, Hashable {
    var id: String
    /// Playhead bar position. Bar 1 is the left edge of the arrangement.
    var bar: Double
    /// 0...1 control amount. Volume multiplies the fader. Speed 0.5 is 1x. FX is wet amount.
    var value: Double

    init(id: String = "ap-\(UUID().uuidString)", bar: Double, value: Double) {
        self.id = id
        self.bar = bar
        self.value = min(1, max(0, value))
    }
}

struct SSLChannel: Codable, Hashable {
    var hpfHz: Double = 80
    var lpfHz: Double = 16000
    var filterIn: Bool = false
    var filtToDyn: Bool = false
    var dynPreEQ: Bool = true
    var eqPostIns: Bool = true
    var ratio: Double = 0.25
    var threshold: Double = 0.45
    var release: Double = 0.35
    var range: Double = 0.3
    var fastAttack: Bool = false
    var dynIn: Bool = false
    var hf: Double = 0.5
    var hmf: Double = 0.5
    var q: Double = 0.45
    var lmf: Double = 0.5
    var lf: Double = 0.5
    var eqIn: Bool = false
    var eqCurve: Bool = false
    var hfShelf: Bool = true
    var lfShelf: Bool = true
    var bus3DB: Double = -18
    var bus4DB: Double = -18
    var busPre: [Bool] = [false, false, false, false]
    var insertPost: Bool = true
    /// When off, the insert matrix stays out of the signal path.
    var insertIn: Bool = false

    enum CodingKeys: String, CodingKey {
        case hpfHz, lpfHz, filterIn, filtToDyn, dynPreEQ, eqPostIns
        case ratio, threshold, release, range, fastAttack, dynIn
        case hf, hmf, q, lmf, lf, eqIn, eqCurve, hfShelf, lfShelf
        case bus3DB, bus4DB, busPre, insertPost, insertIn
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hpfHz = try c.decodeIfPresent(Double.self, forKey: .hpfHz) ?? 80
        lpfHz = try c.decodeIfPresent(Double.self, forKey: .lpfHz) ?? 16000
        filterIn = try c.decodeIfPresent(Bool.self, forKey: .filterIn) ?? false
        filtToDyn = try c.decodeIfPresent(Bool.self, forKey: .filtToDyn) ?? false
        dynPreEQ = try c.decodeIfPresent(Bool.self, forKey: .dynPreEQ) ?? true
        eqPostIns = try c.decodeIfPresent(Bool.self, forKey: .eqPostIns) ?? true
        ratio = try c.decodeIfPresent(Double.self, forKey: .ratio) ?? 0.25
        threshold = try c.decodeIfPresent(Double.self, forKey: .threshold) ?? 0.45
        release = try c.decodeIfPresent(Double.self, forKey: .release) ?? 0.35
        range = try c.decodeIfPresent(Double.self, forKey: .range) ?? 0.3
        fastAttack = try c.decodeIfPresent(Bool.self, forKey: .fastAttack) ?? false
        // Missing keys mean modules off — never revive EQ/dyn/insert from old saves.
        dynIn = try c.decodeIfPresent(Bool.self, forKey: .dynIn) ?? false
        hf = try c.decodeIfPresent(Double.self, forKey: .hf) ?? 0.5
        hmf = try c.decodeIfPresent(Double.self, forKey: .hmf) ?? 0.5
        q = try c.decodeIfPresent(Double.self, forKey: .q) ?? 0.45
        lmf = try c.decodeIfPresent(Double.self, forKey: .lmf) ?? 0.5
        lf = try c.decodeIfPresent(Double.self, forKey: .lf) ?? 0.5
        eqIn = try c.decodeIfPresent(Bool.self, forKey: .eqIn) ?? false
        eqCurve = try c.decodeIfPresent(Bool.self, forKey: .eqCurve) ?? false
        hfShelf = try c.decodeIfPresent(Bool.self, forKey: .hfShelf) ?? true
        lfShelf = try c.decodeIfPresent(Bool.self, forKey: .lfShelf) ?? true
        bus3DB = try c.decodeIfPresent(Double.self, forKey: .bus3DB) ?? -18
        bus4DB = try c.decodeIfPresent(Double.self, forKey: .bus4DB) ?? -18
        busPre = try c.decodeIfPresent([Bool].self, forKey: .busPre) ?? [false, false, false, false]
        insertPost = try c.decodeIfPresent(Bool.self, forKey: .insertPost) ?? true
        insertIn = try c.decodeIfPresent(Bool.self, forKey: .insertIn) ?? false
    }

    init() {}

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(hpfHz, forKey: .hpfHz)
        try c.encode(lpfHz, forKey: .lpfHz)
        try c.encode(filterIn, forKey: .filterIn)
        try c.encode(filtToDyn, forKey: .filtToDyn)
        try c.encode(dynPreEQ, forKey: .dynPreEQ)
        try c.encode(eqPostIns, forKey: .eqPostIns)
        try c.encode(ratio, forKey: .ratio)
        try c.encode(threshold, forKey: .threshold)
        try c.encode(release, forKey: .release)
        try c.encode(range, forKey: .range)
        try c.encode(fastAttack, forKey: .fastAttack)
        try c.encode(dynIn, forKey: .dynIn)
        try c.encode(hf, forKey: .hf)
        try c.encode(hmf, forKey: .hmf)
        try c.encode(q, forKey: .q)
        try c.encode(lmf, forKey: .lmf)
        try c.encode(lf, forKey: .lf)
        try c.encode(eqIn, forKey: .eqIn)
        try c.encode(eqCurve, forKey: .eqCurve)
        try c.encode(hfShelf, forKey: .hfShelf)
        try c.encode(lfShelf, forKey: .lfShelf)
        try c.encode(bus3DB, forKey: .bus3DB)
        try c.encode(bus4DB, forKey: .bus4DB)
        try c.encode(busPre, forKey: .busPre)
        try c.encode(insertPost, forKey: .insertPost)
        try c.encode(insertIn, forKey: .insertIn)
    }
}

struct DawTrack: Identifiable, Codable, Hashable {
    var id: String
    var num: String
    var name: String
    var hex: String
    var faderDb: Double
    var pan: Double
    var mute: Bool
    var solo: Bool
    var arm: Bool
    var tuned: Bool
    var kind: TrackKind
    var stereo: Bool
    var clips: [DawClip]
    var parentId: String?
    /// SSL-style group 1–10. Nil means the strip is not in a group.
    var groupIndex: Int?
    var volumeAutomation: [TrackAutomationPoint]
    var speedAutomation: [TrackAutomationPoint]
    var effectAutomation: [TrackAutomationPoint]
    var automationFX: AutomationEffect
    /// Opens the editable automation lane under the track clips.
    var showAutomation: Bool
    /// Insert FX names shown in the mixer strip slots (Logic/Pro Tools style).
    var insertFX: [String]
    /// Freeform notes pinned to the bottom of a mixer strip.
    var mixerNotes: String
    /// SSL-style tone. 0.5 is flat.
    var eqHigh: Double
    var eqMid: Double
    var eqLow: Double
    /// Three quick-FX slots. Empty string means the knob is unassigned.
    var quickFX: [String]
    var quickFXLevel: [Double]
    var ssl: SSLChannel
    var color: Color { Color(hex: hex) }
    var takesMic: Bool { kind == .vocal }

    init(
        id: String,
        num: String,
        name: String,
        hex: String,
        faderDb: Double,
        pan: Double,
        mute: Bool,
        solo: Bool,
        arm: Bool,
        tuned: Bool = false,
        kind: TrackKind = .vocal,
        stereo: Bool = false,
        clips: [DawClip],
        parentId: String? = nil,
        groupIndex: Int? = nil,
        volumeAutomation: [TrackAutomationPoint] = [],
        speedAutomation: [TrackAutomationPoint] = [],
        effectAutomation: [TrackAutomationPoint] = [],
        automationFX: AutomationEffect = .filter,
        showAutomation: Bool = false,
        insertFX: [String] = [],
        mixerNotes: String = "",
        eqHigh: Double = 0.5,
        eqMid: Double = 0.5,
        eqLow: Double = 0.5,
        quickFX: [String] = ["", "", ""],
        quickFXLevel: [Double] = [0.5, 0.5, 0.5],
        ssl: SSLChannel = SSLChannel()
    ) {
        self.id = id
        self.num = num
        self.name = name
        self.hex = hex
        self.faderDb = faderDb
        self.pan = pan
        self.mute = mute
        self.solo = solo
        self.arm = arm
        self.tuned = tuned
        self.kind = kind
        self.stereo = stereo
        self.clips = clips
        self.parentId = parentId
        self.groupIndex = groupIndex
        self.volumeAutomation = volumeAutomation
        self.speedAutomation = speedAutomation
        self.effectAutomation = effectAutomation
        self.automationFX = automationFX
        self.showAutomation = showAutomation
        self.insertFX = insertFX
        self.mixerNotes = mixerNotes
        self.eqHigh = eqHigh
        self.eqMid = eqMid
        self.eqLow = eqLow
        self.quickFX = Self.three(quickFX, fill: "")
        self.quickFXLevel = Self.three(quickFXLevel, fill: 0.5)
        self.ssl = ssl
    }

    private static func three<T>(_ values: [T], fill: T) -> [T] {
        var next = Array(values.prefix(3))
        while next.count < 3 { next.append(fill) }
        return next
    }

    enum CodingKeys: String, CodingKey {
        case id, num, name, hex, faderDb, pan, mute, solo, arm, tuned, kind, stereo, clips, parentId, groupIndex
        case volumeAutomation, speedAutomation, effectAutomation, automationFX, showAutomation
        case insertFX, mixerNotes
        case eqHigh, eqMid, eqLow, quickFX, quickFXLevel, ssl
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        num = try container.decode(String.self, forKey: .num)
        name = try container.decode(String.self, forKey: .name)
        hex = try container.decode(String.self, forKey: .hex)
        faderDb = try container.decode(Double.self, forKey: .faderDb)
        pan = try container.decode(Double.self, forKey: .pan)
        mute = try container.decode(Bool.self, forKey: .mute)
        solo = try container.decode(Bool.self, forKey: .solo)
        arm = try container.decode(Bool.self, forKey: .arm)
        tuned = try container.decodeIfPresent(Bool.self, forKey: .tuned) ?? false
        if let stored = try container.decodeIfPresent(TrackKind.self, forKey: .kind) {
            kind = stored
        } else if id == "trk-master" {
            kind = .bus
        } else if id == "trk-beat" {
            kind = .instrument
        } else {
            kind = .vocal
        }
        stereo = try container.decodeIfPresent(Bool.self, forKey: .stereo) ?? false
        clips = try container.decode([DawClip].self, forKey: .clips)
        parentId = try container.decodeIfPresent(String.self, forKey: .parentId)
        groupIndex = try container.decodeIfPresent(Int.self, forKey: .groupIndex)
        volumeAutomation = try container.decodeIfPresent([TrackAutomationPoint].self, forKey: .volumeAutomation) ?? []
        speedAutomation = try container.decodeIfPresent([TrackAutomationPoint].self, forKey: .speedAutomation) ?? []
        effectAutomation = try container.decodeIfPresent([TrackAutomationPoint].self, forKey: .effectAutomation) ?? []
        automationFX = try container.decodeIfPresent(AutomationEffect.self, forKey: .automationFX) ?? .filter
        showAutomation = try container.decodeIfPresent(Bool.self, forKey: .showAutomation) ?? false
        insertFX = try container.decodeIfPresent([String].self, forKey: .insertFX) ?? []
        mixerNotes = try container.decodeIfPresent(String.self, forKey: .mixerNotes) ?? ""
        eqHigh = try container.decodeIfPresent(Double.self, forKey: .eqHigh) ?? 0.5
        eqMid = try container.decodeIfPresent(Double.self, forKey: .eqMid) ?? 0.5
        eqLow = try container.decodeIfPresent(Double.self, forKey: .eqLow) ?? 0.5
        quickFX = Self.three(try container.decodeIfPresent([String].self, forKey: .quickFX) ?? [], fill: "")
        quickFXLevel = Self.three(try container.decodeIfPresent([Double].self, forKey: .quickFXLevel) ?? [], fill: 0.5)
        ssl = try container.decodeIfPresent(SSLChannel.self, forKey: .ssl) ?? SSLChannel()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(num, forKey: .num)
        try container.encode(name, forKey: .name)
        try container.encode(hex, forKey: .hex)
        try container.encode(faderDb, forKey: .faderDb)
        try container.encode(pan, forKey: .pan)
        try container.encode(mute, forKey: .mute)
        try container.encode(solo, forKey: .solo)
        try container.encode(arm, forKey: .arm)
        try container.encode(tuned, forKey: .tuned)
        try container.encode(kind, forKey: .kind)
        try container.encode(stereo, forKey: .stereo)
        try container.encode(clips, forKey: .clips)
        try container.encodeIfPresent(parentId, forKey: .parentId)
        try container.encodeIfPresent(groupIndex, forKey: .groupIndex)
        try container.encode(volumeAutomation, forKey: .volumeAutomation)
        try container.encode(speedAutomation, forKey: .speedAutomation)
        try container.encode(effectAutomation, forKey: .effectAutomation)
        try container.encode(automationFX, forKey: .automationFX)
        try container.encode(showAutomation, forKey: .showAutomation)
        try container.encode(insertFX, forKey: .insertFX)
        try container.encode(mixerNotes, forKey: .mixerNotes)
        try container.encode(eqHigh, forKey: .eqHigh)
        try container.encode(eqMid, forKey: .eqMid)
        try container.encode(eqLow, forKey: .eqLow)
        try container.encode(quickFX, forKey: .quickFX)
        try container.encode(quickFXLevel, forKey: .quickFXLevel)
        try container.encode(ssl, forKey: .ssl)
    }

    func automationPoints(for kind: AutomationKind) -> [TrackAutomationPoint] {
        switch kind {
        case .volume: return volumeAutomation
        case .speed: return speedAutomation
        case .effect: return effectAutomation
        }
    }

    mutating func setAutomationPoints(_ points: [TrackAutomationPoint], for kind: AutomationKind) {
        let ordered = points.sorted { $0.bar < $1.bar }
        switch kind {
        case .volume: volumeAutomation = ordered
        case .speed: speedAutomation = ordered
        case .effect: effectAutomation = ordered
        }
    }
}

struct VocalTake: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var durationSec: Int
    var fileName: String?
    var pocket: Int
    var breath: Int
    var energy: Int
    var overall: Int
    var note: String
}

struct Contributor: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var role: String
    var pro: String
    var master: Int
    var pub: Int
}

struct Lyrics: Codable, Hashable {
    var hook: String
    var verse1: String
    var bridge: String
}

struct SongMark: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var startBar: Int
    var lengthBars: Int
    var colorHex: String
}

struct ProjectBundle: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var bpm: Int
    var key: String
    var scale: String
    var tracks: [DawTrack]
    var lyrics: Lyrics
    var contributors: [Contributor]
    var takes: [VocalTake]
    var updatedAt: Date
    var songBars: Int
    var songSections: [SongMark]

    init(id: String, title: String, bpm: Int, key: String, scale: String, tracks: [DawTrack], lyrics: Lyrics, contributors: [Contributor], takes: [VocalTake], updatedAt: Date, songBars: Int = 16, songSections: [SongMark] = []) {
        self.id = id
        self.title = title
        self.bpm = bpm
        self.key = key
        self.scale = scale
        self.tracks = tracks
        self.lyrics = lyrics
        self.contributors = contributors
        self.takes = takes
        self.updatedAt = updatedAt
        self.songBars = songBars
        self.songSections = songSections
    }

    enum CodingKeys: String, CodingKey {
        case id, title, bpm, key, scale, tracks, lyrics, contributors, takes, updatedAt, songBars, songSections
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        bpm = try container.decode(Int.self, forKey: .bpm)
        key = try container.decode(String.self, forKey: .key)
        scale = try container.decode(String.self, forKey: .scale)
        tracks = try container.decode([DawTrack].self, forKey: .tracks)
        lyrics = try container.decode(Lyrics.self, forKey: .lyrics)
        contributors = try container.decode([Contributor].self, forKey: .contributors)
        takes = try container.decode([VocalTake].self, forKey: .takes)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        songBars = try container.decodeIfPresent(Int.self, forKey: .songBars) ?? 16
        songSections = try container.decodeIfPresent([SongMark].self, forKey: .songSections) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(bpm, forKey: .bpm)
        try container.encode(key, forKey: .key)
        try container.encode(scale, forKey: .scale)
        try container.encode(tracks, forKey: .tracks)
        try container.encode(lyrics, forKey: .lyrics)
        try container.encode(contributors, forKey: .contributors)
        try container.encode(takes, forKey: .takes)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(songBars, forKey: .songBars)
        try container.encode(songSections, forKey: .songSections)
    }
}

struct Assess: Codable, Hashable {
    var breath: Int = 7
    var pocket: Int = 7
    var lyricism: Int = 8
    var structure: Int = 6
    var mix: Int = 6
    var stage: Int = 7
}

struct CraftScores {
    var writing: Int
    var recording: Int
    var performance: Int
    var overall: Int
}

struct MeterState: Equatable {
    var left: Double = -60
    var right: Double = -60
    var rms: Double = -60
    var holdL: Double = -60
    var holdR: Double = -60
    var clipL = false
    var clipR = false
    var hz: Double = 0
}

struct DDEXInfo: Codable, Hashable {
    var upc: String = "198429004128"
    var isrc: String = "US-RM2-26-00001"
    var iswc: String = "T-314.892.041-7"
    var ipi: String = "00842910412"
    var aiVocals: String = "None"
    var aiBeat: String = "None"
    var aiArt: String = "None"
}

struct Telemetry: Codable, Hashable {
    var streams: Int = 640
    var saveRate: Double = 8.4
    var skipRate30s: Double = 43
    var completionRate: Double = 54
}

struct SeasonBrand: Codable, Hashable {
    var labelName: String = "Independent Artist"
    var visualIdentity: String = "Obsidian Titanium & Signal Amber"
    var proChoice: String = "BMI (Self-Published Direct 200% • $0 Fee)"
    var albumTitle: String = "Untitled Project"
    var pressHeadline: String = "Independent Artist Announces New Release"
    var pressBody: String = "Independent artist unveils a new release with full ownership and distribution rights."
}

struct SeasonGrade: Codable, Hashable {
    var label: String
    var overall: Int
    var letter: String
    var timeEff: Int
    var rules: Int
    var feedback: String
}

struct Deal: Identifiable, Codable, Hashable {
    var id: String
    var brand: String
    var title: String
    var amount: Int
    var status: String
}

struct Mission: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var xp: Int
    var tab: CoachTab
}

struct Quiz {
    var q: String
    var opts: [String]
    var ans: Int
}

struct SeasonPage: Identifiable {
    var id: String
    var month: Int
    var pageNum: Int
    var days: String
    var title: String
    var brief: String
    var quiz: Quiz
    var kind: SeasonKind
    var targetSec: Int = 0
    var subKey: String?
    var subLabel: String?
}

struct BrandBrief: Identifiable {
    var id: String
    var brand: String
    var title: String
    var budget: String
    var amount: Int
    var desc: String
}

struct MicProfile: Identifiable {
    var id: String
    var name: String
    var price: String
    var tag: String
    var warmth: Int
    var air: Int
    var desc: String
}

struct PreampVoice: Identifiable {
    var id: String
    var name: String
    var chip: String
    var hex: String
}

struct Auv3Plug: Identifiable {
    var id: String
    var name: String
    var dev: String
    var code: String
    var presets: [String]
}

struct PlatformInfo: Identifiable {
    var id: String
    var name: String
    var badge: String
}

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

enum CoachCatalog {
    static let genres = ["Hip-Hop/Trap", "Boom Bap / Lyrical", "Melodic Rap / R&B", "Drill", "West Coast", "Afrobeats"]
    static let roots = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    static let scales = ["Minor", "Major", "Harmonic Minor", "Pentatonic"]
    static let cypher = [
        "808 sub drops at midnight — switch to double-time on bar 4!",
        "Studio mic hot, Neve iron glowing — hit the hook punchline clean!",
        "Crowd hands up in the cypher — ride the snare pocket with zero breath slip!"
    ]
    static let platforms = [
        PlatformInfo(id: "spotify", name: "Spotify", badge: "Algorithmic • Discover Weekly • 1k Gate"),
        PlatformInfo(id: "apple", name: "Apple Music", badge: "24-Bit/192kHz Lossless • Spatial Atmos"),
        PlatformInfo(id: "tiktok", name: "TikTok", badge: "15s Viral Hook • Commercial Sound Library"),
        PlatformInfo(id: "youtube", name: "YouTube", badge: "4K Official Video • Shorts • Content ID")
    ]
    static let beats: [BeatItem] = [
        BeatItem(id: "beat-midnight", name: "Midnight Frequency", producer: "Kobe808", bpm: 142, key: "F Minor", pattern: "trap", leases: Lease(mp3: 29, wav: 79, exclusive: 350)),
        BeatItem(id: "beat-concrete", name: "Concrete Roses 94", producer: "DillaVibe", bpm: 92, key: "A Minor", pattern: "boombap", leases: Lease(mp3: 25, wav: 69, exclusive: 300)),
        BeatItem(id: "beat-pacific", name: "Pacific Coast Bounce", producer: "MustardSeed", bpm: 98, key: "C Minor", pattern: "westcoast", leases: Lease(mp3: 35, wav: 89, exclusive: 400)),
        BeatItem(id: "beat-velvet", name: "Velvet Skyline", producer: "LunaKeys", bpm: 124, key: "D Minor", pattern: "melodic", leases: Lease(mp3: 29, wav: 79, exclusive: 350)),
        BeatItem(id: "beat-drill", name: "808 Static Drill", producer: "GhostSub", bpm: 144, key: "G Minor", pattern: "drill", leases: Lease(mp3: 35, wav: 95, exclusive: 450)),
        BeatItem(id: "beat-lagos", name: "Lagos Sunset Bounce", producer: "AfroPulse", bpm: 108, key: "E Minor", pattern: "afro", leases: Lease(mp3: 29, wav: 79, exclusive: 350))
    ]
    static let preamps = [
        PreampVoice(id: "neve-1073", name: "Neve 1073 Warmth", chip: "MARINAIR IRON", hex: "F59E0B"),
        PreampVoice(id: "ssl-4000e", name: "SSL 4000E Punch", chip: "SUPER-ANALOGUE", hex: "38BDF8"),
        PreampVoice(id: "sony-c800g", name: "Sony C-800G Air", chip: "PELTIER TUBE", hex: "FF375F"),
        PreampVoice(id: "neumann-u87", name: "Neumann U87 Velvet", chip: "K67 FET WARMTH", hex: "10B981")
    ]
    static let auv3 = [
        Auv3Plug(id: "audiotune", name: "AudioTune + AUv3", dev: "Coda Labs / AudioKit", code: "AU-1514", presets: ["Hard Trap 0ms", "Melodic 808", "144-Scale R&B", "MIDI Lock"]),
        Auv3Plug(id: "pitchlock", name: "PitchLock Tuner", dev: "Nathan T. Mathis", code: "PL-6791", presets: ["Tenor Trap", "Baritone Drill", "Chromatic Subtle", "Full Lock"]),
        Auv3Plug(id: "sltune", name: "SL Tune", dev: "SessionLoops DSP", code: "SL-8820", presets: ["Robot Mode 100%", "Hard + Formant", "Natural Humanized", "Parallel 65%"]),
        Auv3Plug(id: "vocaltunepro", name: "Vocal Tune PRO", dev: "MixBox Audio", code: "VT-4410", presets: ["Radio Lead", "Deep Formant", "Pop-Rap Hook", "Wide Double"])
    ]
    static let briefs = [
        BrandBrief(id: "b1", brand: "APEX Streetwear", title: "Sneaker Drop 30s Anthem", budget: "$2,500 + Gear", amount: 2500, desc: "Explosive 30s hook + 8-bar verse for the flagship sneaker spot. One-stop clearance."),
        BrandBrief(id: "b2", brand: "VOLT Hydration", title: "Summer Hook Challenge", budget: "$4,000 Buyout", amount: 4000, desc: "Chantable 15–30s melodic hook for TikTok and Reels. 50/50 escrow, 0% artist fee."),
        BrandBrief(id: "b3", brand: "NEXUS Esports", title: "Finals Walkout Theme", budget: "$3,200 + Credit", amount: 3200, desc: "Heavy 808 arena walkout with a TV mix and stems.")
    ]
    static let mics = [
        MicProfile(id: "c800g", name: "Sony C-800G", price: "~$10,500", tag: "Major Label Standard", warmth: 78, air: 96, desc: "Peltier-cooled tube condenser with silky top-end air that cuts through dense 808s."),
        MicProfile(id: "u87", name: "Neumann U 87 Ai", price: "~$3,750", tag: "Studio Legend", warmth: 88, air: 74, desc: "Transformer midrange authority and smooth sibilance control for lyrical and R&B vocals."),
        MicProfile(id: "tlm103", name: "Neumann TLM 103", price: "~$1,295", tag: "Crisp & Immediate", warmth: 62, air: 90, desc: "Ultra-low 7 dB-A self-noise with a modern presence lift for a treated booth."),
        MicProfile(id: "sm7b", name: "Shure SM7B", price: "~$399", tag: "Home Booth Hero", warmth: 84, air: 58, desc: "Cardioid dynamic that rejects untreated room reflections and wants clean gain.")
    ]
    static let proChoices = [
        "BMI (Self-Published Direct 200% • $0 Fee)",
        "ASCAP (Writer+Publisher • $50 Fee Waived)"
    ]
    static let aiOptions = ["None", "Partly", "All"]
    static let plans = [
        ("free", "Artist Free", "$0/mo"),
        ("pro", "Artist Pro", "$19.99/mo"),
        ("brand", "Brand / A&R Portal", "$299/mo")
    ]
    static let qcItems = [
        ("wav", "24-bit / 48 kHz lossless WAV master"),
        ("lufs", "-14.0 LUFS / -1.0 dBTP streaming loudness"),
        ("art", "3000×3000 RGB artwork, no URLs or logos"),
        ("splits", "Master and publishing splits locked at 100%")
    ]
    static let pages: [SeasonPage] = [
        SeasonPage(id: "m1-p1", month: 1, pageNum: 1, days: "DAYS 1–10", title: "Company Branding & LLC Setup", brief: "Form an LLC or DBA, get a free IRS EIN, open business banking, and lock matching handles and brand colors before you release.", quiz: Quiz(q: "Why form an LLC/DBA and a business bank account before launching?", opts: ["Guarantees playlisting", "Shields personal assets, unlocks gear write-offs, and separates label accounting", "Required to upload WAVs"], ans: 1), kind: .branding),
        SeasonPage(id: "m1-p2", month: 1, pageNum: 2, days: "DAYS 11–20", title: "ASCAP, BMI & 2026 Royalties", brief: "Register the composition and the sound recording. BMI is $0 for a direct writer payout. ASCAP Writer + Publisher together waives the $50 fee. Add The MLC and SoundExchange.", quiz: Quiz(q: "How do self-published artists collect performance royalties?", opts: ["Join both ASCAP and BMI", "Join BMI direct, or ASCAP as Writer and Publisher together", "Distributor only"], ans: 1), kind: .pro),
        SeasonPage(id: "m1-p3", month: 1, pageNum: 3, days: "DAYS 21–30", title: "Album Blueprint & Camera Freestyle #1", brief: "A waterfall release compounds streams across singles and retriggers Release Radar. Record a 30-second camera freestyle right now.", quiz: Quiz(q: "What is the main benefit of a waterfall release?", opts: ["Compounds streams and retriggers Release Radar", "Deletes old singles", "Skips ISRCs"], ans: 0), kind: .video, targetSec: 30, subKey: "video1", subLabel: "Camera Freestyle #1 (30s)"),
        SeasonPage(id: "m2-p4", month: 2, pageNum: 4, days: "DAYS 31–40", title: "Lead Single Hook Vocal", brief: "Track with −12 to −6 dBFS of headroom. Neve 1073 into the tuner, then sync the booth take to this page.", quiz: Quiz(q: "What peak headroom do you want while tracking vocals?", opts: ["0.0 dBFS clipping", "−12 dBFS to −6 dBFS", "−48 dBFS"], ans: 1), kind: .audio, targetSec: 45, subKey: "audio1", subLabel: "Lead Hook Vocal"),
        SeasonPage(id: "m2-p5", month: 2, pageNum: 5, days: "DAYS 41–50", title: "Third-Person Press Release", brief: "Send journalistic third-person copy 21 days out, with a pull quote and a private stream link.", quiz: Quiz(q: "Which pitch gets the highest blog pickup?", opts: ["All-caps DM spam", "Third-person copy with a pull quote and private stream link", "A four-page childhood bio"], ans: 1), kind: .press),
        SeasonPage(id: "m2-p6", month: 2, pageNum: 6, days: "DAYS 51–60", title: "Camera Freestyle #2", brief: "Put the strongest punchline in the first 3 seconds and switch cadence at bar 8 so Reels and TikTok hold the watch-through.", quiz: Quiz(q: "Why switch cadence around bar 8 of a 45s freestyle?", opts: ["Resets attention and lifts completion", "Beats end at bar 8", "It lowers the BPM"], ans: 0), kind: .video, targetSec: 45, subKey: "video2", subLabel: "Camera Freestyle #2 (45s)"),
        SeasonPage(id: "m3-p7", month: 3, pageNum: 7, days: "DAYS 61–75", title: "IG, TikTok, YouTube & Facebook", brief: "Post 12–22s hook clips, run an IG broadcast channel, and link 3+ Shorts a week to the 4K video with Content ID on.", quiz: Quiz(q: "How do Shorts support the official video?", opts: ["Delete the long video", "Point Related Video at the long cut so watch time hits Content ID", "Shorts forbid music"], ans: 1), kind: .marketing),
        SeasonPage(id: "m3-p8", month: 3, pageNum: 8, days: "DAYS 76–85", title: "Album Finale & Editorial Pitch", brief: "Deliver DDEX masters 21 days early. Spotify for Artists pitching closes about T-14. Apple Music closes about T-10.", quiz: Quiz(q: "Which week-1 metric most affects Discover Weekly?", opts: ["15–25%+ save rate and under 35% 30s skips", "Bot streams", "Zero pre-saves"], ans: 0), kind: .audio, targetSec: 60, subKey: "audio2", subLabel: "Album Finale Vocal"),
        SeasonPage(id: "m3-p9", month: 3, pageNum: 9, days: "DAYS 86–90", title: "90-Day Launch Package", brief: "The album blueprint, press release, and multi-platform suite are ready to export.", quiz: Quiz(q: "How do you keep album revenue after release week?", opts: ["Stop promoting", "Drop clean, instrumental, and sped-up versions and pitch sync", "Cancel the PROs"], ans: 1), kind: .launch)
    ]
    static let snippets: [(id: String, title: String, code: String)] = [
        ("disk", "Disk", """
        // LocalProjectStore.swift — atomic bundle save
        func saveAtomically(_ meta: Data, to url: URL) throws {
            let tmp = url.appendingPathExtension("tmp")
            try meta.write(to: tmp, options: .atomic)
            _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
        }
        """),
        ("auv3", "AUv3", """
        // AUv3HostManager.swift — scan installed tuners
        let desc = AudioComponentDescription(
            componentType: kAudioUnitType_Effect,
            componentSubType: 0, componentManufacturer: 0,
            componentFlags: 0, componentFlagsMask: 0)
        return AVAudioUnitComponentManager.shared().components(matching: desc)
            .filter { $0.name.localizedCaseInsensitiveContains("Tune") }
        """),
        ("booth", "Booth", """
        // 48 kHz / 64-frame booth session
        let s = AVAudioSession.sharedInstance()
        try s.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
        try s.setPreferredSampleRate(48_000)
        try s.setPreferredIOBufferDuration(64.0 / 48_000.0)
        try s.setActive(true)
        """),
        ("cpp", "Tune", """
        // Snap a vocal fundamental to the nearest semitone.
        float snapToScaleHz(float hz) {
            if (hz < 55.f || hz > 1400.f) return hz;
            float midi = 69.f + 12.f * log2f(hz / 440.f);
            return 440.f * powf(2.f, (roundf(midi) - 69.f) / 12.f);
        }
        """)
    ]

    static func blankTracks() -> [DawTrack] {
        [
            DawTrack(id: "trk-beat", num: "CH 01", name: "BEAT", hex: "38BDF8", faderDb: 0, pan: 0, mute: false, solo: false, arm: false, kind: .instrument, stereo: true, clips: []),
            DawTrack(id: "trk-lead", num: "CH 02", name: "LEAD", hex: "FF375F", faderDb: 0, pan: 0, mute: false, solo: false, arm: true, tuned: false, kind: .vocal, clips: []),
            DawTrack(id: "trk-master", num: "BUS A", name: "MASTER", hex: "10B981", faderDb: 0, pan: 0, mute: false, solo: false, arm: false, kind: .bus, stereo: true, clips: [])
        ]
    }

    static func seedTracks() -> [DawTrack] {
        [
            DawTrack(id: "trk-beat", num: "CH 01", name: "BEAT", hex: "38BDF8", faderDb: 0, pan: 0, mute: false, solo: false, arm: false, kind: .instrument, stereo: true, clips: [
                DawClip(id: "c-b1", startBar: 1, lenBars: 4, label: "INTRO 4B", seed: "b1"),
                DawClip(id: "c-b2", startBar: 5, lenBars: 8, label: "HOOK / VERSE", seed: "b2"),
                DawClip(id: "c-b3", startBar: 13, lenBars: 4, label: "OUTRO", seed: "b3")
            ]),
            DawTrack(id: "trk-lead", num: "CH 02", name: "LEAD", hex: "FF375F", faderDb: 0, pan: 0, mute: false, solo: false, arm: true, tuned: false, clips: [
                DawClip(id: "c-v1", startBar: 5, lenBars: 4, label: "HOOK LEAD", seed: "v1")
            ]),
            DawTrack(id: "trk-doubles", num: "CH 03", name: "DOUBLES", hex: "F59E0B", faderDb: 0, pan: -32, mute: false, solo: false, arm: false, clips: [
                DawClip(id: "c-d1", startBar: 5, lenBars: 4, label: "L/R STACK", seed: "d1")
            ]),
            DawTrack(id: "trk-adlibs", num: "CH 04", name: "AD-LIBS", hex: "A855F7", faderDb: 0, pan: 36, mute: false, solo: false, arm: false, clips: [
                DawClip(id: "c-a1", startBar: 6, lenBars: 2, label: "THROW", seed: "a1"),
                DawClip(id: "c-a2", startBar: 10, lenBars: 2, label: "HYPES", seed: "a2")
            ]),
            DawTrack(id: "trk-master", num: "BUS A", name: "MASTER", hex: "10B981", faderDb: 0, pan: 0, mute: false, solo: false, arm: false, kind: .bus, stereo: true, clips: [
                DawClip(id: "c-m1", startBar: 1, lenBars: 16, label: "SSL • -14 LUFS", seed: "m1")
            ])
        ]
    }

    static func seedLyrics() -> Lyrics {
        Lyrics(
            hook: "City lights flicker when the 808s drop\nBuilding up a legacy we never gonna stop\nEvery bar locked in on the studio grid\nTurned a bedroom dream to the top of the list",
            verse1: "Late nights in the booth dialing up the gain\nNeve on the preamp, Sony on the chain",
            bridge: "Hands up in the crowd when the bassline hits\nHundred percent masters, never signing bad splits"
        )
    }

    static func seedWriters() -> [Contributor] {
        [
            Contributor(id: "c1", name: "Artist", role: "Artist", pro: "BMI", master: 100, pub: 100)
        ]
    }
}

enum CoachFormat {
    static func grade(_ score: Int) -> String {
        switch score {
        case 93...: "A+"
        case 87...: "A"
        case 82...: "A-"
        case 77...: "B+"
        case 72...: "B"
        default: "C+"
        }
    }

    static func db(_ value: Double) -> String {
        if value <= -59.5 { return "-∞ dB" }
        return String(format: "%@%.1f dB", value > 0 ? "+" : "", value)
    }

    static func pan(_ value: Double) -> String {
        if abs(value) < 0.5 { return "C" }
        return value < 0 ? "L\(Int(abs(value.rounded())))" : "R\(Int(value.rounded()))"
    }

    static func dbfs(_ value: Double) -> String {
        value <= -59 ? "-60.0" : String(format: "%.1f", value)
    }

    static func bytes(_ count: Int) -> String {
        if count < 1_048_576 { return String(format: "%.1f KB", Double(max(count, 0)) / 1024) }
        return String(format: "%.2f MB", Double(count) / 1_048_576)
    }

    /// Pad and channel gain. 0 dB is unity. The top of the knob is +6 dB, the same ceiling as the channel fader.
    static let gainFloorDb = -60.0
    static let gainCeilingDb = 6.0

    static func linear(db: Double) -> Double {
        db <= -59.5 ? 0 : pow(10, db / 20)
    }

    static func percent(dbfs: Double) -> Double {
        min(100, max(0, (dbfs + 60) / 60 * 100))
    }

    static func barClock(_ playhead: Double, bars: Int = 512) -> String {
        let musical = min(Double(max(1, bars)), max(0, playhead - 1))
        let bar = Int(musical)
        let frac = musical - Double(bar)
        let beat = min(4, Int(frac * 4) + 1)
        let tick = Int((frac * 4 - Double(Int(frac * 4))) * 100)
        return String(format: "%03d.%d.%02d", bar, beat, tick)
    }

    static func timeClock(_ playhead: Double, bpm: Int) -> String {
        let sec = max(0, (playhead - 1) * 4 * 60 / Double(max(bpm, 1)))
        let whole = Int(sec)
        let cs = Int((sec - Double(whole)) * 100)
        return String(format: "%02d:%02d.%02d", whole / 60, whole % 60, cs)
    }

    static func scores(from assess: Assess) -> CraftScores {
        let writing = min(99, Int((((Double(assess.lyricism + assess.structure) / 20) * 100).rounded())))
        let recording = min(99, Int((((Double(assess.breath + assess.mix) / 20) * 100).rounded())))
        let performance = min(99, Int((((Double(assess.pocket + assess.stage) / 20) * 100).rounded())))
        let overall = (writing + recording + performance) / 3
        return CraftScores(writing: writing, recording: recording, performance: performance, overall: overall)
    }
}

enum PitchMath {
    static func degrees(for scale: String) -> [Int] {
        switch scale {
        case "Major": [0, 2, 4, 5, 7, 9, 11]
        case "Harmonic Minor": [0, 2, 3, 5, 7, 8, 11]
        case "Pentatonic": [0, 3, 5, 7, 10]
        default: [0, 2, 3, 5, 7, 8, 10]
        }
    }

    static func snap(
        _ hz: Double,
        root: String,
        scale: String,
        flexTune: Double = 0,
        lockedKeys: Set<Int>? = nil
    ) -> Double {
        guard hz > 55, hz < 1400 else { return hz }
        let rootIndex = CoachCatalog.roots.firstIndex(of: root) ?? 5
        var allowed = Set(degrees(for: scale).map { (rootIndex + $0) % 12 })
        if let lockedKeys, lockedKeys.isEmpty == false {
            allowed = allowed.intersection(lockedKeys)
            if allowed.isEmpty { allowed = lockedKeys }
        }
        let midi = 69.0 + 12.0 * log2(hz / 440.0)
        var best = midi
        var bestDistance = 99.0
        let center = Int(midi.rounded())
        for note in (center - 4)...(center + 4) {
            let pc = ((note % 12) + 12) % 12
            guard allowed.contains(pc) else { continue }
            let distance = abs(Double(note) - midi)
            if distance < bestDistance {
                bestDistance = distance
                best = Double(note)
            }
        }
        let targetHz = 440.0 * pow(2, (best - 69) / 12)
        // Flex-Tune keeps near-in-tune notes closer to the raw pitch.
        let flex = min(1, max(0, flexTune / 100))
        let deadZoneCents = 8 + flex * 42
        let errCents = abs(1200 * log2(hz / max(55, targetHz)))
        if errCents < deadZoneCents {
            let blend = errCents / max(1, deadZoneCents)
            return hz + (targetHz - hz) * blend * (1 - flex * 0.85)
        }
        return targetHz
    }

    static func noteName(_ hz: Double) -> String {
        guard hz > 55, hz < 2000 else { return "—" }
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let midi = Int((69.0 + 12.0 * log2(hz / 440.0)).rounded())
        let pc = ((midi % 12) + 12) % 12
        return "\(names[pc])\(midi / 12 - 1)"
    }

    static func corrected(hz: Double, root: String, scale: String, retuneMs: Int, formant: Int) -> Double {
        let target = snap(hz, root: root, scale: scale)
        let lock = 1 - min(1, max(0, Double(retuneMs) / 100))
        let voiced = hz + (target - hz) * lock
        return voiced * pow(2, Double(formant) / 12)
    }
}

enum PeakCache {
    private static var memo: [String: [CGFloat]] = [:]

    static func peaks(_ seed: String, count: Int = 24) -> [CGFloat] {
        let key = "\(seed)#\(count)"
        if let hit = memo[key] { return hit }
        var hash: UInt32 = 2_166_136_261
        for byte in seed.utf8 {
            hash = (hash ^ UInt32(byte)) &* 16_777_619
        }
        let values: [CGFloat] = (0..<count).map { index in
            let shaped = abs(sin(Double(hash &+ UInt32(index * 73)) * 0.19))
            return CGFloat(22 + shaped * 75)
        }
        memo[key] = values
        return values
    }
}

extension Color {
    init(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: text).scanHexInt64(&value)
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

extension Color {
    static let coachBG = Color(red: 0.031, green: 0.035, blue: 0.047)
    static let coachCard = Color(red: 0.055, green: 0.063, blue: 0.090)
    static let coachInset = Color(red: 0.016, green: 0.020, blue: 0.031)
    static let coachAmber = Color(red: 0.984, green: 0.749, blue: 0.141)
    static let coachSky = Color(red: 0.220, green: 0.741, blue: 0.973)
    static let coachRose = Color(red: 1.0, green: 0.216, blue: 0.373)
    static let coachMint = Color(red: 0.063, green: 0.725, blue: 0.506)
}
