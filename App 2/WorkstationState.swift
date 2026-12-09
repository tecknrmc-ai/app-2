import SwiftUI
import Combine

enum WorkstationPage: String, CaseIterable, Identifiable {
    case studio = "Studio"
    case arrangement = "Arrangement"
    case piano = "RMPad Pro"
    case soundBanks = "Sound Banks"

    var id: String { rawValue }
}

enum AutomationKind: String, CaseIterable, Identifiable {
    case speed = "Speed"
    case volume = "Volume"
    case effect = "FX"

    var id: String { rawValue }
}

enum AutomationEffect: String, CaseIterable, Identifiable {
    case filter = "Filter"
    case reverb = "Reverb"
    case echo = "Echo"

    var id: String { rawValue }
}

struct AutomationPoint: Identifiable {
    let id: UUID
    var position: Double
    var value: Double

    init(id: UUID = UUID(), position: Double, value: Double) {
        self.id = id
        self.position = position
        self.value = value
    }
}

struct ArrangementTrack: Identifiable {
    let id: Int
    var name: String
    var color: Color
    var volume: Double
    var pan = 0.0
    var muted = false
    var soloed = false
    var automation: [AutomationPoint]
}

@MainActor
final class WorkstationState: ObservableObject {
    @Published var page: WorkstationPage = .studio
    @Published var bpm = 120.0
    @Published var isPlaying = false
    @Published var loopEnabled = true
    @Published var metronomeEnabled = false
    @Published var isRecording = false
    @Published var automationKind: AutomationKind = .volume
    @Published var automationEffect: AutomationEffect = .filter
    @Published var selectedTrackID = 1
    @Published var selectedPad = 0
    @Published var activePatch = 0
    @Published var selectedBank = "All"
    @Published var tracks = WorkstationState.makeTracks()
    @Published private var playbackAnchor: Date?
    @Published private var pausedBeat = 0.0

    private let loopLengthInBeats = 16.0

    func beatPosition(at date: Date) -> Double {
        guard isPlaying, let playbackAnchor else { return pausedBeat }
        let elapsedBeats = max(0, date.timeIntervalSince(playbackAnchor) * bpm / 60)
        if loopEnabled {
            return elapsedBeats.truncatingRemainder(dividingBy: loopLengthInBeats)
        }
        return elapsedBeats
    }

    func togglePlayback(at date: Date = .now) {
        if isPlaying {
            pausedBeat = beatPosition(at: date)
            playbackAnchor = nil
            isPlaying = false
        } else {
            playbackAnchor = date.addingTimeInterval(-pausedBeat * 60 / bpm)
            isPlaying = true
        }
    }

    func stopPlayback() {
        pausedBeat = 0
        playbackAnchor = nil
        isPlaying = false
    }

    func toggleLoop(at date: Date = .now) {
        let currentBeat = beatPosition(at: date)
        loopEnabled.toggle()
        pausedBeat = currentBeat
        if isPlaying {
            playbackAnchor = date.addingTimeInterval(-currentBeat * 60 / bpm)
        }
    }

    func returnToStart() {
        pausedBeat = 0
        if isPlaying {
            playbackAnchor = .now
        }
    }

    func setTempo(_ newTempo: Double, at date: Date = .now) {
        let currentBeat = beatPosition(at: date)
        bpm = min(240, max(40, newTempo))
        pausedBeat = currentBeat
        if isPlaying {
            playbackAnchor = date.addingTimeInterval(-currentBeat * 60 / bpm)
        }
    }

    func updateAutomation(trackID: Int, pointID: UUID, position: Double, value: Double) {
        guard let trackIndex = tracks.firstIndex(where: { $0.id == trackID }),
              let pointIndex = tracks[trackIndex].automation.firstIndex(where: { $0.id == pointID }) else {
            return
        }
        tracks[trackIndex].automation[pointIndex].position = min(1, max(0, position))
        tracks[trackIndex].automation[pointIndex].value = min(1, max(0, value))
        tracks[trackIndex].automation.sort { $0.position < $1.position }
    }

    func addAutomationPoint(trackID: Int, position: Double, value: Double) -> UUID? {
        guard let trackIndex = tracks.firstIndex(where: { $0.id == trackID }) else { return nil }
        let point = AutomationPoint(position: min(1, max(0, position)), value: min(1, max(0, value)))
        tracks[trackIndex].automation.append(point)
        tracks[trackIndex].automation.sort { $0.position < $1.position }
        return point.id
    }

    private static func makeTracks() -> [ArrangementTrack] {
        let colors: [Color] = [.mint, .cyan, .purple, .orange, .red, .purple, .blue, .green]
        let names = ["BEAT", "LEAD", "RMPAD", "Trap Kick", "Crushed 808 Bass", "808 Snare", "Hat", "Perc"]
        return names.enumerated().map { index, name in
            ArrangementTrack(
                id: index + 1,
                name: name,
                color: colors[index],
                volume: index == 3 ? 0.82 : 0.72,
                automation: [
                    AutomationPoint(position: 0.04, value: 0.70),
                    AutomationPoint(position: 0.68, value: 0.70),
                    AutomationPoint(position: 0.84, value: 0.88),
                    AutomationPoint(position: 0.98, value: 0.38)
                ]
            )
        }
    }
}

enum WorkstationPalette {
    static let background = Color(red: 0.05, green: 0.06, blue: 0.09)
    static let surface = Color(red: 0.08, green: 0.09, blue: 0.13)
    static let raised = Color(red: 0.11, green: 0.13, blue: 0.18)
    static let inset = Color(red: 0.035, green: 0.045, blue: 0.065)
    static let amber = Color(red: 1.0, green: 0.66, blue: 0.17)
    static let cyan = Color(red: 0.13, green: 0.82, blue: 0.92)
    static let muted = Color(red: 0.54, green: 0.59, blue: 0.68)
    static let border = Color.white.opacity(0.10)
}
