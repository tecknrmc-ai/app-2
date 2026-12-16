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
