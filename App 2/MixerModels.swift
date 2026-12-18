import SwiftUI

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

    static let channelWidth: CGFloat = 120
    static let masterWidth: CGFloat = 136
    static let stripSpacing: CGFloat = 4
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
            lufs: -11.4
        )
    }
}

// MARK: - Live bridge helpers (CoachStore ↔ ChannelModel)

@MainActor
enum ConsoleBridge {
    static func accent(for track: DawTrack) -> Color {
        let name = track.name.lowercased()
        if track.id == "trk-master" || (track.kind == .bus && name.contains("master")) { return ConsoleTheme.cyan }
        if name.contains("lead") || name.contains("vox") || name.contains("vocal") || track.kind == .vocal { return ConsoleTheme.orange }
        if name.contains("bass") || name.contains("808") { return ConsoleTheme.gold }
        if name.contains("kick") || name.contains("snare") || name.contains("hat") { return ConsoleTheme.teal }
        if name.contains("synth") || name.contains("pad") { return ConsoleTheme.blue }
        if name.contains("guitar") || name.contains("gtr") { return ConsoleTheme.purple }
        if name.contains("key") || name.contains("piano") { return ConsoleTheme.magenta }
        if name.contains("drum") || name.contains("beat") { return ConsoleTheme.gold }
        if name.contains("fx") || name.contains("verb") || name.contains("delay") { return ConsoleTheme.indigo }
        if let hex = UInt(track.hex, radix: 16) { return Color(consoleHex: hex) }
        return ConsoleTheme.amber
    }

    static func icon(for track: DawTrack) -> String {
        let name = track.name.lowercased()
        if track.id == "trk-master" { return "slider.vertical.3" }
        if track.kind == .vocal || name.contains("vox") { return "mic.fill" }
        if name.contains("bass") { return "waveform.path.ecg" }
        if name.contains("kick") || name.contains("snare") || name.contains("drum") { return "circle.dashed.inset.filled" }
        if name.contains("guitar") { return "guitars" }
        if name.contains("piano") || name.contains("key") { return "pianokeys" }
        if name.contains("synth") || name.contains("pad") { return "square.grid.2x2" }
        if name.contains("fx") { return "sparkles" }
        return track.kind == .instrument ? "waveform" : "waveform.circle"
    }

    /// Map fader dB (-60…+12) ↔ 0…1 with 0 dB ≈ 0.833.
    static func faderNorm(fromDB db: Double) -> Double {
        min(1, max(0, (db + 60) / 72))
    }

    static func faderDB(fromNorm norm: Double) -> Double {
        -60 + min(1, max(0, norm)) * 72
    }

    /// Track pan is roughly -64…64.
    static func panNorm(fromPan pan: Double) -> Double {
        min(1, max(0, (pan + 64) / 128))
    }

    static func panValue(fromNorm norm: Double) -> Double {
        -64 + min(1, max(0, norm)) * 128
    }

    static func peakNorm(_ db: Double) -> Double {
        min(1, max(0, (db + 60) / 60))
    }

    static func model(store: CoachStore, trackID: String) -> ChannelModel {
        let track = store.tracks.first(where: { $0.id == trackID })
        let strip = store.sync.strip(for: trackID)
        let ssl = track?.ssl ?? SSLChannel()
        let meter = store.stripMeters[trackID] ?? MeterState()
        let isMaster = trackID == "trk-master" || strip?.type == .master
        let name = track?.name ?? strip?.name ?? "Channel"
        let code = track?.num.isEmpty == false ? track!.num : (isMaster ? "MASTER" : "CH")
        let accent = track.map(accent(for:)) ?? ConsoleTheme.amber

        let inserts: [InsertPlugin] = {
            let slots = strip?.audioFX ?? []
            if slots.isEmpty {
                return [
                    InsertPlugin(id: "\(trackID)-ins-0", name: "INS 1", isActive: false, color: accent),
                    InsertPlugin(id: "\(trackID)-ins-1", name: "INS 2", isActive: false, color: accent)
                ]
            }
            return slots.prefix(6).enumerated().map { index, slot in
                InsertPlugin(
                    id: "\(trackID)-ins-\(index)",
                    name: shortPlugin(slot.pluginName) ?? "INS \(index + 1)",
                    isActive: slot.pluginName != nil && slot.isBypassed == false,
                    color: accent
                )
            }
        }()

        let sends = (strip?.sends ?? []).prefix(4).map { send -> Double in
            min(1, max(0, Double((send.sendLevelDB + 60) / 60)))
        }
        var aux = Array(sends)
        while aux.count < 4 { aux.append(0) }

        let eqPoints = [
            min(1, max(0, ssl.lf)),
            min(1, max(0, ssl.lmf)),
            min(1, max(0, ssl.hmf)),
            min(1, max(0, ssl.hf)),
            min(1, max(0, (ssl.lf + ssl.hf) * 0.5))
        ]

        let volumeDB = Double(strip?.volumeDB ?? Float(track?.faderDb ?? 0))
        let pan = Double(strip?.pan ?? Float(track?.pan ?? 0))
        // Prefer track mute/solo/arm when present so arrangement stays in sync.
        let mute = track?.mute ?? strip?.isMuted ?? false
        let solo = track?.solo ?? strip?.isSoloed ?? false
        let arm = track?.arm ?? strip?.isRecordArmed ?? false

        return ChannelModel(
            id: trackID,
            code: code,
            name: name,
            icon: track.map(icon(for:)) ?? "waveform",
            accent: isMaster ? ConsoleTheme.cyan : accent,
            sampleRate: "48 kHz",
            trim: min(1, max(0, Double((strip?.inputGainDB ?? 0) + 20) / 40)),
            phaseInvert: strip?.phaseInverted ?? false,
            phantom48V: strip?.phantomPower ?? false,
            eqPoints: eqPoints,
            hpf: min(1, max(0, (ssl.hpfHz - 20) / 330)),
            lpf: min(1, max(0, (ssl.lpfHz - 3000) / 19000)),
            attack: ssl.fastAttack ? 0.2 : 0.55,
            release: ssl.release,
            threshold: ssl.threshold,
            inserts: inserts,
            auxSends: aux,
            pan: panNorm(fromPan: pan),
            fader: faderNorm(fromDB: volumeDB),
            solo: solo,
            mute: mute,
            recordArm: arm,
            inputMonitor: strip?.isInputMonitoring ?? false,
            meterL: mute ? 0 : peakNorm(meter.left),
            meterR: mute ? 0 : peakNorm(meter.right),
            grLevel: min(1, max(0, Double(strip?.gainReductionDB ?? 0) / 24)),
            isMaster: isMaster,
            lufs: -11.4 - (1 - faderNorm(fromDB: volumeDB)) * 8
        )
    }

    static func apply(_ model: ChannelModel, store: CoachStore, trackID: String) {
        let db = faderDB(fromNorm: model.fader)
        let pan = panValue(fromNorm: model.pan)
        if store.tracks.contains(where: { $0.id == trackID }) {
            store.updateTrack(trackID) { track in
                track.faderDb = db
                track.pan = pan
                track.mute = model.mute
                track.solo = model.solo
                track.arm = model.recordArm
                track.ssl.hpfHz = 20 + model.hpf * 330
                track.ssl.lpfHz = 3000 + model.lpf * 19000
                track.ssl.filterIn = model.hpf > 0.02 || model.lpf < 0.98
                track.ssl.threshold = model.threshold
                track.ssl.release = model.release
                track.ssl.fastAttack = model.attack < 0.4
                track.ssl.dynIn = model.threshold < 0.95
                if model.eqPoints.count >= 4 {
                    track.ssl.lf = model.eqPoints[0]
                    track.ssl.lmf = model.eqPoints[1]
                    track.ssl.hmf = model.eqPoints[2]
                    track.ssl.hf = model.eqPoints[3]
                    track.ssl.eqIn = true
                }
            }
        }
        store.sync.updateStrip(trackID) { strip in
            strip.volumeDB = Float(db)
            strip.pan = Float(pan)
            strip.isMuted = model.mute
            strip.isSoloed = model.solo
            strip.isRecordArmed = model.recordArm
            strip.isInputMonitoring = model.inputMonitor
            strip.phaseInverted = model.phaseInvert
            strip.phantomPower = model.phantom48V
            strip.inputGainDB = Float(model.trim * 40 - 20)
            for index in strip.sends.indices where index < model.auxSends.count {
                strip.sends[index].sendLevelDB = Float(model.auxSends[index] * 60 - 60)
                strip.sends[index].isBypassed = model.auxSends[index] < 0.02
            }
            for index in strip.audioFX.indices where index < model.inserts.count {
                let plugin = model.inserts[index]
                if plugin.name.hasPrefix("INS") == false {
                    strip.audioFX[index].pluginName = plugin.name
                }
                strip.audioFX[index].isBypassed = plugin.isActive == false
            }
        }
        store.audio.setStrip(trackID: trackID, volume: Float(min(1.4, CoachFormat.linear(db: db))), pan: Float(max(-1, min(1, pan / 64))))
    }

    private static func shortPlugin(_ name: String?) -> String? {
        guard let name, name.isEmpty == false else { return nil }
        switch name {
        case "Channel EQ": return "EQ-8"
        case "Dynamics Processor": return "Tube Comp"
        case "Peak Limiter": return "Limiter"
        case "Reverb": return "Reverb"
        case "Delay": return "Delay"
        case "Tape Sat": return "Tape Sat"
        case "RMC Comp": return "Tube Comp"
        default:
            if name.count <= 10 { return name }
            return String(name.prefix(9))
        }
    }
}
