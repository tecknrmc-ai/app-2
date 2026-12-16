#!/usr/bin/env swift
import Foundation
import AVFoundation

/// Standalone smoke: write a short WAV, copy like the app does, prove the file is readable.
/// Does not launch the UI — verifies the upload copy/read path that importArrangementFiles uses.

func writeToneWAV(to url: URL, seconds: Double = 0.35, hz: Double = 440) throws {
    let sampleRate = 44_100.0
    let frames = Int(sampleRate * seconds)
    var data = Data()
    func appendUInt32(_ v: UInt32) {
        var le = v.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
    func appendUInt16(_ v: UInt16) {
        var le = v.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
    let dataSize = UInt32(frames * 2)
    data.append(contentsOf: Array("RIFF".utf8))
    appendUInt32(36 + dataSize)
    data.append(contentsOf: Array("WAVE".utf8))
    data.append(contentsOf: Array("fmt ".utf8))
    appendUInt32(16)
    appendUInt16(1)
    appendUInt16(1)
    appendUInt32(UInt32(sampleRate))
    appendUInt32(UInt32(sampleRate * 2))
    appendUInt16(2)
    appendUInt16(16)
    data.append(contentsOf: Array("data".utf8))
    appendUInt32(dataSize)
    for i in 0..<frames {
        let t = Double(i) / sampleRate
        let sample = Int16((sin(2 * Double.pi * hz * t) * 0.35 * Double(Int16.max)).rounded())
        var le = sample.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
    try data.write(to: url, options: .atomic)
}

func copyLikeApp(_ url: URL, into folder: URL) throws -> URL {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let dest = folder.appendingPathComponent("stem-\(UUID().uuidString).wav")
    try FileManager.default.copyItem(at: url, to: dest)
    return dest
}

do {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("rmc-smoke-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }

    let source = tmp.appendingPathComponent("tone.wav")
    try writeToneWAV(to: source)
    guard FileManager.default.fileExists(atPath: source.path) else {
        fputs("FAIL: source wav missing\n", stderr)
        exit(1)
    }

    let stems = tmp.appendingPathComponent("stems", isDirectory: true)
    let copied = try copyLikeApp(source, into: stems)
    let file = try AVAudioFile(forReading: copied)
    let seconds = Double(file.length) / file.processingFormat.sampleRate
    guard seconds > 0.2, file.length > 1000 else {
        fputs("FAIL: copied audio unreadable (len=\(file.length))\n", stderr)
        exit(1)
    }

    // Simulate picker temp-copy then second copy into stems (AudioFilePicker → importArrangementFiles).
    let pick = tmp.appendingPathComponent("rmc-pick-\(UUID().uuidString).wav")
    try FileManager.default.copyItem(at: source, to: pick)
    let staged = try copyLikeApp(pick, into: stems)
    let stagedFile = try AVAudioFile(forReading: staged)
    guard stagedFile.length > 1000 else {
        fputs("FAIL: staged picker copy unreadable\n", stderr)
        exit(1)
    }

    print("OK upload-path: \(Int(seconds * 1000))ms wav → stem copy → readable")
    exit(0)
} catch {
    fputs("FAIL: \(error)\n", stderr)
    exit(1)
}
