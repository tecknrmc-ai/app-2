import Foundation
import SwiftUI

enum ChannelType: String, Codable, CaseIterable {
    case audio, instrument, aux, bus, vca, master
}

enum ChannelFormat: String, Codable, CaseIterable {
    case mono = "○"
    case stereo = "○○"
    case left = "L"
    case right = "R"
    case surround = "5.1"
}

enum AutomationMode: String, CaseIterable, Codable, Identifiable {
    case off = "Off"
    case read = "Read"
    case touch = "Touch"
    case latch = "Latch"
    case write = "Write"

    var id: String { rawValue }

    var tint: Color {
        switch self {
        case .off: return Color.white.opacity(0.35)
        case .read: return Color(hex: "10B981")
        case .touch, .latch: return Color(hex: "FFAA2B")
        case .write: return Color(hex: "EF4444")
        }
    }
}

enum SendTapPoint: String, Codable, CaseIterable, Identifiable {
    case postPan = "Post-Pan"
    case postFader = "Post-Fader"
    case preFader = "Pre-Fader"
    var id: String { rawValue }
}

enum AutomationParam: String, Codable, CaseIterable, Identifiable {
    case volume = "Volume"
    case pan = "Pan"
    case filterCutoff = "Filter Cutoff"
    case bus1Send = "Bus 1 Send"
    case bus2Send = "Bus 2 Send"
    case eq = "Channel EQ"
    var id: String { rawValue }
}

struct InsertSlot: Identifiable, Codable, Hashable {
    var id: UUID
    var pluginName: String?
    var isBypassed: Bool
    var isHostedAU: Bool
    var auIdentifier: String?

    init(
        id: UUID = UUID(),
        pluginName: String? = nil,
        isBypassed: Bool = false,
        isHostedAU: Bool = false,
        auIdentifier: String? = nil
    ) {
        self.id = id
        self.pluginName = pluginName
        self.isBypassed = isBypassed
        self.isHostedAU = isHostedAU
        self.auIdentifier = auIdentifier
    }
}

struct BusSendSlot: Identifiable, Codable, Hashable {
    var id: UUID
    var busIndex: Int
    var busName: String
    var sendLevelDB: Float
    var tapPoint: SendTapPoint
    var isBypassed: Bool

    init(
        id: UUID = UUID(),
        busIndex: Int,
        busName: String,
        sendLevelDB: Float,
        tapPoint: SendTapPoint = .postPan,
        isBypassed: Bool = false
    ) {
        self.id = id
        self.busIndex = busIndex
        self.busName = busName
        self.sendLevelDB = sendLevelDB
        self.tapPoint = tapPoint
        self.isBypassed = isBypassed
    }
}

struct ChannelStripState: Identifiable, Codable, Hashable {
    var id: UUID
    var trackID: String
    var trackNumber: Int
    var name: String
    var accentHex: String
    var type: ChannelType
    var format: ChannelFormat

    var inputSource: String
    var inputGainDB: Float
    var phantomPower: Bool
    var phaseInverted: Bool
    var highPassEnabled: Bool

    var midiFX: [InsertSlot]
    var audioFX: [InsertSlot]
    var sends: [BusSendSlot]

    var outputDestination: String
    var groupName: String?
    var vcaName: String?
    var automationMode: AutomationMode

    var pan: Float
    var volumeDB: Float
    var isMuted: Bool
    var isSoloed: Bool
    var isRecordArmed: Bool
    var isInputMonitoring: Bool
    var soloSafe: Bool

    var currentPeakDB: Float
    var maxPeakHoldDB: Float
    var gainReductionDB: Float

    var presetName: String
    var snapshotA: Data?
    var snapshotB: Data?
    var usingSnapshotB: Bool

    var glide: Float
    var subLock: Bool
    var punch: Float
    var tail: Float
    var vibe: Float
    var autoGain: Bool
    var dropArmed: Bool
    var frozen: Bool
    var powered: Bool
    var preFaderMeter: Bool
    var stereoPan: Bool

    var accent: Color { Color(hex: accentHex) }

    static func make(
        trackID: String,
        number: Int,
        name: String,
        hex: String,
        type: ChannelType,
        stereo: Bool,
        instrument: Bool
    ) -> ChannelStripState {
        ChannelStripState(
            id: UUID(),
            trackID: trackID,
            trackNumber: number,
            name: name,
            accentHex: hex,
            type: type,
            format: stereo ? .stereo : .mono,
            inputSource: instrument ? "RMPad Synth" : (type == .master ? "Stereo Mix" : "In 1-2"),
            inputGainDB: 0,
            phantomPower: false,
            phaseInverted: false,
            highPassEnabled: false,
            midiFX: instrument ? [InsertSlot(pluginName: nil)] : [],
            audioFX: [
                InsertSlot(pluginName: nil),
                InsertSlot(pluginName: nil),
                InsertSlot(pluginName: nil),
                // Master limiter slot exists but stays bypassed so files play full/loud until armed.
                InsertSlot(pluginName: type == .master ? "Peak Limiter" : nil, isBypassed: true)
            ],
            sends: [
                BusSendSlot(busIndex: 1, busName: "Verb", sendLevelDB: -60, isBypassed: true),
                BusSendSlot(busIndex: 2, busName: "Delay", sendLevelDB: -60, isBypassed: true),
                BusSendSlot(busIndex: 3, busName: "Par", sendLevelDB: -60, isBypassed: true),
                BusSendSlot(busIndex: 4, busName: "FX", sendLevelDB: -60, isBypassed: true)
            ],
            outputDestination: type == .master ? "Stereo Out 1-2" : "Stereo Out",
            groupName: nil,
            vcaName: nil,
            automationMode: .off,
            pan: 0,
            volumeDB: 0,
            isMuted: false,
            isSoloed: false,
            isRecordArmed: false,
            isInputMonitoring: false,
            soloSafe: type == .aux || type == .master,
            currentPeakDB: -60,
            maxPeakHoldDB: -60,
            gainReductionDB: 0,
            presetName: name.uppercased(),
            snapshotA: nil,
            snapshotB: nil,
            usingSnapshotB: false,
            glide: 0.2,
            subLock: false,
            punch: 0.5,
            tail: 0.5,
            vibe: 0.35,
            autoGain: false,
            dropArmed: false,
            frozen: false,
            powered: true,
            preFaderMeter: false,
            stereoPan: stereo
        )
    }
}

struct ArrangementClip: Identifiable, Codable, Hashable {
    var id: String
    var trackID: String
    var startBar: Double
    var lengthBars: Double
    var name: String
    var fadeIn: Double
    var fadeOut: Double
    var gain: Double
    var transpose: Int
}

struct ArrangementSection: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var startBar: Double
    var lengthBars: Double
    var transition: String
}

struct AUPluginInfo: Identifiable, Hashable {
    var id: String
    var name: String
    var manufacturer: String
    var kind: String
}

enum RMCTheme {
    static let obsidian = Color(hex: "0D0D14")
    static let panel = Color(hex: "10131A")
    static let amber = Color(hex: "FFAA2B")
    static let cyan = Color(hex: "22D3EE")
    static let crimson = Color(hex: "EF4444")
    static let violet = Color(hex: "A855F7")
    static let emerald = Color(hex: "10B981")
}

// MARK: - Console theme (hardware-meets-glass)

enum ConsoleTheme {
    static let bg = Color(consoleHex: 0x101116)
    static let stripTop = Color(consoleHex: 0x181A22)
    static let stripBottom = Color(consoleHex: 0x13141A)
    static let moduleBg = Color(consoleHex: 0x0E1015)
    static let moduleDeep = Color(consoleHex: 0x0B0D12)
    static let moduleBorder = Color(consoleHex: 0x252834)
    static let stripBorder = Color(consoleHex: 0x2B2F3D)
    static let textPrimary = Color(consoleHex: 0xDCE1EE)
    static let textSecondary = Color(consoleHex: 0x7C8296)
    static let amber = Color(consoleHex: 0xF59E0B)
    static let green = Color(consoleHex: 0x22C55E)
    static let lime = Color(consoleHex: 0x84CC16)
    static let red = Color(consoleHex: 0xEF4444)
    static let cyan = Color(consoleHex: 0x38BDF8)
    static let teal = Color(consoleHex: 0x22B8A6)
    static let orange = Color(consoleHex: 0xE86A33)
    static let gold = Color(consoleHex: 0xD4A02A)
    static let blue = Color(consoleHex: 0x3B82F6)
    static let purple = Color(consoleHex: 0x8B5CF6)
    static let magenta = Color(consoleHex: 0xA855F7)
    static let indigo = Color(consoleHex: 0x6366F1)

    /// SSL-style strip width (−10% from the prior wide size).
    #if os(iOS)
    static let channelWidth: CGFloat = 153
    static let masterWidth: CGFloat = 153
    static let sideChannelWidth: CGFloat = 108
    #else
    static let channelWidth: CGFloat = 190
    static let masterWidth: CGFloat = 190
    /// Studio home Channel chrome beside arrangement (narrower than mixer strips).
    static let sideChannelWidth: CGFloat = 121
    #endif
    static let stripSpacing: CGFloat = 4

    /// Short columns (split / mini mixer) use the slim Volume+EQ+Comp layout.
    static func stripMini(forHeight height: CGFloat) -> Bool {
        #if os(iOS)
        return height < 420
        #else
        return height < 380
        #endif
    }

    /// Dense modules only on short columns (phones / split mixer).
    static func stripCompact(forHeight height: CGFloat) -> Bool {
        stripMini(forHeight: height)
    }
}

/// Full console vs clean mini (volume + EQ + compression only).
enum ChannelStripMode: Equatable {
    case full
    case mini
}

extension Color {
    /// Console palette from a packed RGB hex (does not collide with `Color(hex: String)`).
    init(consoleHex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((consoleHex >> 16) & 0xFF) / 255,
            green: Double((consoleHex >> 8) & 0xFF) / 255,
            blue: Double(consoleHex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

// MARK: - Demo / live channel model

struct InsertPlugin: Identifiable, Equatable {
    var id: String
    var name: String
    var isActive: Bool
    var color: Color
}

struct ChannelModel: Identifiable, Equatable {
    var id: String
    var code: String
    var name: String
    var icon: String
    var accent: Color
    var sampleRate: String = "48 kHz"
    var trim: Double = 0.5
    var phaseInvert: Bool = false
    var phantom48V: Bool = false
    var eqPoints: [Double]
    var hpf: Double = 0.25
    var lpf: Double = 0.80
    var attack: Double = 0.35
    var release: Double = 0.50
    var threshold: Double = 0.60
    var inserts: [InsertPlugin]
    var auxSends: [Double]
    var pan: Double = 0.5
    var fader: Double = 0.72
    var solo: Bool = false
    var mute: Bool = false
    var recordArm: Bool = false
    var inputMonitor: Bool = false
    var meterL: Double = 0.0
    var meterR: Double = 0.0
    var grLevel: Double = 0.0
    var isMaster: Bool = false
    var lufs: Double = -14.0
    /// Footer type label: VOCAL / INSTRUMENT / MIDI / MASTER / BUS
    var channelType: String = "AUDIO"
}

extension ChannelModel {
    static func defaultRack() -> [ChannelModel] {
        [
            ChannelModel(
                id: "demo-lead", code: "CH 01", name: "Lead Vox", icon: "mic.fill", accent: ConsoleTheme.orange,
                trim: 0.62, phantom48V: true,
                eqPoints: [0.42, 0.60, 0.45, 0.58, 0.48], hpf: 0.28, lpf: 0.82,
                inserts: [
                    .init(id: "d0-0", name: "Tube Comp", isActive: true, color: ConsoleTheme.orange),
                    .init(id: "d0-1", name: "De-Esser", isActive: true, color: ConsoleTheme.orange),
                    .init(id: "d0-2", name: "Tape Sat", isActive: true, color: ConsoleTheme.gold)
                ],
                auxSends: [0.45, 0.30, 0.55, 0.20], fader: 0.76
            ),
            ChannelModel(
                id: "demo-back", code: "CH 02", name: "Back Vox", icon: "mic", accent: ConsoleTheme.orange,
                trim: 0.54, phantom48V: true,
                eqPoints: [0.35, 0.52, 0.50, 0.65, 0.45], hpf: 0.32, lpf: 0.78,
                inserts: [
                    .init(id: "d1-0", name: "Tube Comp", isActive: true, color: ConsoleTheme.orange),
                    .init(id: "d1-1", name: "De-Esser", isActive: true, color: ConsoleTheme.orange),
                    .init(id: "d1-2", name: "Tape Sat", isActive: true, color: ConsoleTheme.gold)
                ],
                auxSends: [0.50, 0.40, 0.25, 0.15], fader: 0.68
            ),
            ChannelModel(
                id: "demo-bass", code: "CH 03", name: "Bass", icon: "waveform.path.ecg", accent: ConsoleTheme.gold,
                trim: 0.58, eqPoints: [0.68, 0.55, 0.40, 0.48, 0.42], hpf: 0.15, lpf: 0.60,
                inserts: [
                    .init(id: "d2-0", name: "Tube Comp", isActive: true, color: ConsoleTheme.cyan),
                    .init(id: "d2-1", name: "EQ-8", isActive: true, color: ConsoleTheme.gold),
                    .init(id: "d2-2", name: "Reverb", isActive: false, color: ConsoleTheme.indigo)
                ],
                auxSends: [0.20, 0.15, 0.35, 0.10], fader: 0.73
            ),
            ChannelModel(
                id: "demo-kick", code: "CH 04", name: "Kick", icon: "circle.dashed.inset.filled", accent: ConsoleTheme.teal,
                trim: 0.70, eqPoints: [0.72, 0.40, 0.35, 0.52, 0.40], hpf: 0.12, lpf: 0.70,
                inserts: [
                    .init(id: "d3-0", name: "Tube Comp", isActive: true, color: ConsoleTheme.teal),
                    .init(id: "d3-1", name: "Reverb", isActive: true, color: ConsoleTheme.cyan),
                    .init(id: "d3-2", name: "Tape Sat", isActive: true, color: ConsoleTheme.gold)
                ],
                auxSends: [0.15, 0.40, 0.20, 0.10], fader: 0.78
            ),
            ChannelModel(
                id: "demo-snare", code: "CH 05", name: "Snare", icon: "dot.circle", accent: ConsoleTheme.teal,
                trim: 0.64, eqPoints: [0.38, 0.62, 0.48, 0.58, 0.52], hpf: 0.22, lpf: 0.85,
                inserts: [
                    .init(id: "d4-0", name: "Tube Comp", isActive: true, color: ConsoleTheme.teal),
                    .init(id: "d4-1", name: "Reverb", isActive: true, color: ConsoleTheme.cyan),
                    .init(id: "d4-2", name: "Tape Sat", isActive: true, color: ConsoleTheme.gold)
                ],
                auxSends: [0.55, 0.45, 0.30, 0.20], fader: 0.72
            ),
            ChannelModel(
                id: "demo-synth", code: "CH 06", name: "Synth", icon: "square.grid.2x2", accent: ConsoleTheme.blue,
                trim: 0.50, eqPoints: [0.45, 0.50, 0.55, 0.60, 0.52], hpf: 0.25, lpf: 0.90,
                inserts: [
                    .init(id: "d5-0", name: "Tube Comp", isActive: true, color: ConsoleTheme.blue),
                    .init(id: "d5-1", name: "Reverb", isActive: true, color: ConsoleTheme.indigo),
                    .init(id: "d5-2", name: "Tape Sat", isActive: true, color: ConsoleTheme.gold)
                ],
                auxSends: [0.60, 0.35, 0.45, 0.30], fader: 0.66
            ),
            ChannelModel(
                id: "demo-guitar", code: "CH 07", name: "Guitar", icon: "guitars", accent: ConsoleTheme.purple,
                trim: 0.56, eqPoints: [0.38, 0.56, 0.62, 0.50, 0.44], hpf: 0.26, lpf: 0.78,
                inserts: [
                    .init(id: "d6-0", name: "Tube Comp", isActive: true, color: ConsoleTheme.purple),
                    .init(id: "d6-1", name: "EQ-8", isActive: true, color: ConsoleTheme.cyan),
                    .init(id: "d6-2", name: "Tape Sat", isActive: true, color: ConsoleTheme.gold)
                ],
                auxSends: [0.40, 0.50, 0.25, 0.35], fader: 0.70
            ),
            ChannelModel(
                id: "demo-keys", code: "CH 08", name: "Keys", icon: "pianokeys", accent: ConsoleTheme.magenta,
                trim: 0.52, eqPoints: [0.42, 0.48, 0.54, 0.62, 0.50], hpf: 0.20, lpf: 0.88,
                inserts: [
                    .init(id: "d7-0", name: "Tube Comp", isActive: true, color: ConsoleTheme.magenta),
                    .init(id: "d7-1", name: "Reverb", isActive: true, color: ConsoleTheme.indigo),
                    .init(id: "d7-2", name: "Tape Sat", isActive: true, color: ConsoleTheme.gold)
                ],
                auxSends: [0.45, 0.55, 0.35, 0.25], fader: 0.64
            ),
            ChannelModel(
                id: "demo-drums", code: "BUS A", name: "Drums", icon: "point.3.connected.trianglepath.dotted", accent: ConsoleTheme.gold,
                trim: 0.50, eqPoints: [0.58, 0.46, 0.50, 0.60, 0.48], hpf: 0.14, lpf: 0.86,
                inserts: [
                    .init(id: "d8-0", name: "Reverb", isActive: true, color: ConsoleTheme.gold),
                    .init(id: "d8-1", name: "EQ-8", isActive: true, color: ConsoleTheme.orange)
                ],
                auxSends: [0.30, 0.25, 0.40, 0.15], fader: 0.75
            ),
            ChannelModel(
                id: "demo-fx", code: "BUS B", name: "FX", icon: "sparkles", accent: ConsoleTheme.indigo,
                trim: 0.48, eqPoints: [0.35, 0.52, 0.56, 0.64, 0.54], hpf: 0.30, lpf: 0.92,
                inserts: [
                    .init(id: "d9-0", name: "Limiter", isActive: true, color: ConsoleTheme.gold),
                    .init(id: "d9-1", name: "Limiter", isActive: true, color: ConsoleTheme.indigo)
                ],
                auxSends: [0.50, 0.45, 0.35, 0.40], fader: 0.69
            )
        ]
    }

    static func defaultMaster() -> ChannelModel {
        ChannelModel(
            id: "demo-master",
            code: "MASTER",
            name: "Master",
            icon: "slider.vertical.3",
            accent: ConsoleTheme.cyan,
            eqPoints: [0.5, 0.5, 0.5, 0.5, 0.5],
            inserts: [],
            auxSends: [0, 0, 0, 0],
            fader: 0.76,
            isMaster: true,
            lufs: -11.4,
            channelType: "MASTER"
        )
    }
}
