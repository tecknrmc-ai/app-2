import AVFoundation
import Foundation

let folder = FileManager.default.temporaryDirectory.appendingPathComponent("rmc-sim-\(UUID().uuidString)", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func writeTone(to url: URL, seconds: Double = 1.2) throws {
    let rate: Double = 44100
    guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 2, interleaved: false),
          let file = try? AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false),
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate * seconds)) else {
        throw NSError(domain: "sim", code: 1)
    }
    buffer.frameLength = buffer.frameCapacity
    let frames = Int(buffer.frameLength)
    for channel in 0..<2 {
        guard let samples = buffer.floatChannelData?[channel] else { continue }
        for index in 0..<frames {
            let t = Float(index) / Float(rate)
            samples[index] = sin(2 * Float.pi * 440 * t) * 0.45
        }
    }
    try file.write(from: buffer)
}

func peak(of url: URL) -> Float {
    guard let file = try? AVAudioFile(forReading: url),
          let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return -1 }
    do { try file.read(into: buffer) } catch { return -1 }
    guard let channels = buffer.floatChannelData else { return -1 }
    var maxSample: Float = 0
    let count = Int(buffer.frameLength)
    for channel in 0..<Int(buffer.format.channelCount) {
        for index in 0..<count {
            maxSample = max(maxSample, abs(channels[channel][index]))
        }
    }
    return maxSample
}

func transcode(from source: URL, to destination: URL) -> Bool {
    guard let input = try? AVAudioFile(forReading: source) else {
        print("  transcode: cannot read \(source.lastPathComponent)")
        return false
    }
    let inFormat = input.processingFormat
    guard inFormat.channelCount > 0, inFormat.sampleRate > 0,
          let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: inFormat.sampleRate, channels: inFormat.channelCount, interleaved: false),
          let output = try? AVAudioFile(forWriting: destination, settings: outFormat.settings, commonFormat: .pcmFormatFloat32, interleaved: false) else {
        print("  transcode: cannot open writer")
        return false
    }
    let chunk: AVAudioFrameCount = 8192
    guard let inBuffer = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: chunk) else { return false }
    let same = inFormat.commonFormat == outFormat.commonFormat
        && inFormat.sampleRate == outFormat.sampleRate
        && inFormat.channelCount == outFormat.channelCount
        && inFormat.isInterleaved == outFormat.isInterleaved
    if same {
        while true {
            inBuffer.frameLength = 0
            do { try input.read(into: inBuffer) } catch { break }
            if inBuffer.frameLength == 0 { break }
            do { try output.write(from: inBuffer) } catch { return false }
        }
        return input.length > 0
    }
    guard let converter = AVAudioConverter(from: inFormat, to: outFormat),
          let outBuffer = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: chunk) else { return false }
    var wrote = false
    while true {
        inBuffer.frameLength = 0
        do { try input.read(into: inBuffer) } catch { break }
        if inBuffer.frameLength == 0 { break }
        var fed = false
        var error: NSError?
        converter.convert(to: outBuffer, error: &error) { _, status in
            if fed {
                status.pointee = .noDataNow
                return nil
            }
            fed = true
            status.pointee = .haveData
            return inBuffer
        }
        if error != nil || outBuffer.frameLength == 0 { return wrote }
        do { try output.write(from: outBuffer) } catch { return false }
        wrote = true
    }
    return wrote
}

func playLikeStrips(_ url: URL) -> String {
    guard let player = try? AVAudioPlayer(contentsOf: url), player.duration > 0.05 else {
        return "player failed to open"
    }
    player.volume = 1
    player.isMeteringEnabled = true
    player.prepareToPlay()
    let clock = player.deviceCurrentTime
    let started = player.play(atTime: clock + 0.06)
    Thread.sleep(forTimeInterval: 0.35)
    player.updateMeters()
    let power = player.averagePower(forChannel: 0)
    let playing = player.isPlaying
    player.stop()
    return "play(atTime)=\(started) isPlaying=\(playing) duration=\(String(format: "%.2f", player.duration))s meter=\(String(format: "%.1f", power)) dB"
}

let wav = folder.appendingPathComponent("tone.wav")
try writeTone(to: wav)
let aiff = folder.appendingPathComponent("tone.aiff")
let mp3 = folder.appendingPathComponent("tone.mp3")
let wavStatus = shell("afconvert -f AIFF -d BEI16 \"\(wav.path)\" \"\(aiff.path)\"")
let mp3Status = shell("afconvert -f MPG3 -d .mp3 \"\(wav.path)\" \"\(mp3.path)\"")
print("afconvert aiff \(wavStatus) mp3 \(mp3Status)")

@discardableResult
func shell(_ command: String) -> Int32 {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/bin/zsh")
    task.arguments = ["-c", command]
    try? task.run()
    task.waitUntilExit()
    return task.terminationStatus
}

var failed = 0
for source in [wav, aiff, mp3] {
    print("FILE \(source.lastPathComponent) exists=\(FileManager.default.fileExists(atPath: source.path)) sourcePeak=\(peak(of: source))")
    let caf = folder.appendingPathComponent(source.deletingPathExtension().lastPathComponent + ".caf")
    let ok = transcode(from: source, to: caf)
    let cafPeak = peak(of: caf)
    print("  transcode=\(ok) cafPeak=\(cafPeak)")
    print("  playback \(playLikeStrips(ok && cafPeak > 0.05 ? caf : source))")
    if ok == false || cafPeak < 0.05 {
        failed += 1
    }
}
print(failed == 0 ? "SIMULATION PASSED" : "SIMULATION FAILED \(failed)")
exit(failed == 0 ? 0 : 1)
