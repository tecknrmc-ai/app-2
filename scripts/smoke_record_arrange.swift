#!/usr/bin/env swift
/// Static smoke checks for record / arrangement invariants in CoachStore + StudioDeck.
/// Exits 0 when the source still encodes the expected Logic-style behaviors.
import Foundation

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : FileManager.default.currentDirectoryPath)
let files = [
    "App 2/CoachStore.swift",
    "App 2/StudioDeck.swift",
    "App 2/RMCChannelStripView.swift",
    "App 2/RMCMixerConsoleView.swift",
    "App 2/CoachChrome.swift"
]

var failed = 0
func need(_ path: String, _ needle: String, label: String) {
    let url = root.appendingPathComponent(path)
    guard let text = try? String(contentsOf: url, encoding: .utf8) else {
        fputs("MISS file \(path)\n", stderr)
        failed += 1
        return
    }
    if text.contains(needle) == false {
        fputs("FAIL \(label): missing `\(needle)` in \(path)\n", stderr)
        failed += 1
    } else {
        print("OK  \(label)")
    }
}

func ban(_ path: String, _ needle: String, label: String) {
    let url = root.appendingPathComponent(path)
    guard let text = try? String(contentsOf: url, encoding: .utf8) else {
        fputs("MISS file \(path)\n", stderr)
        failed += 1
        return
    }
    if text.contains(needle) {
        fputs("FAIL \(label): found banned `\(needle)` in \(path)\n", stderr)
        failed += 1
    } else {
        print("OK  \(label)")
    }
}

need("App 2/CoachStore.swift", "ensureMicAccess", label: "mic gate")
need("App 2/CoachStore.swift", "openMicrophonePrivacySettings", label: "mic settings opener")
need("App 2/CoachStore.swift", "Punch from the parked playhead", label: "count-in keeps parked playhead")
ban("App 2/CoachStore.swift", "loopOn ? loopStart : 1)", label: "no reset-to-bar-1 on count-in start")
need("App 2/StudioDeck.swift", "square.and.arrow.up", label: "Upload in chrome")
need("App 2/StudioDeck.swift", "rectangle.split.3x1", label: "Section in chrome")
need("App 2/StudioDeck.swift", "line.3.horizontal", label: "tools menu in chrome")
need("App 2/StudioDeck.swift", ".scrollDisabled(store.arrangeTool == .lasso)", label: "arrangement scroll not frozen by controlHeld")
need("App 2/StudioDeck.swift", "allowsHitTesting(false)", label: "overlays pass hits")
need("App 2/CoachChrome.swift", "// Entire clock must pass clicks", label: "playhead line passes hits")
need("App 2/RMCChannelStripView.swift", ".frame(maxHeight: 52)", label: "compact I/O lists")
need("App 2/RMCMixerConsoleView.swift", ".allowsHitTesting(false)", label: "signature bar chips-only")

if failed > 0 {
    fputs("\n\(failed) smoke check(s) failed\n", stderr)
    exit(1)
}
print("\nAll record/arrange smoke checks passed.")
