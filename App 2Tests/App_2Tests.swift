//
//  App_2Tests.swift
//  App 2Tests
//
//  Created by Kymeyka brown on 11/30/26.
//

import AVFoundation
import Foundation
import Testing
@testable import App_2

struct App_2Tests {

    @MainActor
    @Test func arrangementUploadPlacesAudioTrack() throws {
        let store = CoachStore()
        let before = store.tracks.count
        let url = try Self.writeToneWAV()
        defer { try? FileManager.default.removeItem(at: url) }

        store.importArrangementFiles([url])

        #expect(store.importingArrangement == false)
        #expect(store.tracks.count > before)
        let audioTracks = store.tracks.filter { track in
            track.kind == .vocal && track.clips.contains { $0.fileName?.hasPrefix("stem-") == true }
        }
        #expect(audioTracks.isEmpty == false)
        #expect(store.subview == .timeline)
    }

    @MainActor
    @Test func padAndPianoPlayPathsDoNotThrow() {
        let store = CoachStore()
        store.warmStudioAudio()
        store.ensurePadTracks()
        store.ensurePianoTrack()
        store.playPad(slot: 0, velocity: 0.8, capture: false)
        store.playPiano(midi: 60, velocity: 0.8, hold: false)
        store.releasePiano(midi: 60)
        #expect(store.padChannels.isEmpty == false)
    }

    private static func writeToneWAV() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rmc-test-\(UUID().uuidString).wav")
        let sampleRate = 44_100.0
        let frames = Int(sampleRate * 0.4)
        var data = Data()
        func u32(_ v: UInt32) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        func u16(_ v: UInt16) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        let dataSize = UInt32(frames * 2)
        data.append(contentsOf: Array("RIFF".utf8))
        u32(36 + dataSize)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        u32(16); u16(1); u16(1); u32(UInt32(sampleRate)); u32(UInt32(sampleRate * 2)); u16(2); u16(16)
        data.append(contentsOf: Array("data".utf8))
        u32(dataSize)
        for i in 0..<frames {
            let t = Double(i) / sampleRate
            let sample = Int16((sin(2 * Double.pi * 440 * t) * 0.3 * Double(Int16.max)).rounded())
            var le = sample.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        try data.write(to: url, options: .atomic)
        return url
    }


    @MainActor
    @Test func loopPositionWrapsAtExactMusicalBoundary() {
        let state = WorkstationState()
        let start = Date(timeIntervalSince1970: 1_000)
        state.togglePlayback(at: start)

        #expect(abs(state.beatPosition(at: start.addingTimeInterval(7.5)) - 15) < 0.000_001)
        #expect(abs(state.beatPosition(at: start.addingTimeInterval(8)) - 0) < 0.000_001)
        #expect(abs(state.beatPosition(at: start.addingTimeInterval(8.5)) - 1) < 0.000_001)
    }

    @MainActor
    @Test func automationPointCanBeAddedAndMoved() {
        let state = WorkstationState()
        let pointID = state.addAutomationPoint(trackID: 1, position: 0.5, value: 0.5)

        #expect(pointID != nil)
        if let pointID {
            state.updateAutomation(trackID: 1, pointID: pointID, position: 0.75, value: 0.25)
            let point = state.tracks[0].automation.first { $0.id == pointID }
            #expect(point?.position == 0.75)
            #expect(point?.value == 0.25)
        }
    }

    @MainActor
    @Test func pausedTransportResumesWithoutLosingItsPosition() {
        let state = WorkstationState()
        let start = Date(timeIntervalSince1970: 2_000)
        state.loopEnabled = false
        state.togglePlayback(at: start)
        state.togglePlayback(at: start.addingTimeInterval(2))
        #expect(abs(state.beatPosition(at: start.addingTimeInterval(2)) - 4) < 0.000_001)

        state.togglePlayback(at: start.addingTimeInterval(4))
        #expect(abs(state.beatPosition(at: start.addingTimeInterval(6)) - 8) < 0.000_001)
    }

    @MainActor
    @Test func togglingLoopPreservesTheCurrentBeat() {
        let state = WorkstationState()
        let start = Date(timeIntervalSince1970: 3_000)
        state.togglePlayback(at: start)
        let toggleDate = start.addingTimeInterval(5)
        let beatBeforeToggle = state.beatPosition(at: toggleDate)

        state.toggleLoop(at: toggleDate)

        #expect(abs(state.beatPosition(at: toggleDate) - beatBeforeToggle) < 0.000_001)
        #expect(abs(state.beatPosition(at: toggleDate.addingTimeInterval(1)) - (beatBeforeToggle + 2)) < 0.000_001)
    }

}
