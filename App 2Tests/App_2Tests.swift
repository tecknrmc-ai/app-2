//
//  App_2Tests.swift
//  App 2Tests
//
//  Created by Kymeyka brown on 11/30/26.
//

import Foundation
import Testing
@testable import App_2

struct App_2Tests {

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
