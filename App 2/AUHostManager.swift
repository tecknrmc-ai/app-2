import AVFoundation
import Foundation

struct ImportedSoundFont: Identifiable, Hashable {
    var fileName: String
    var name: String
    var id: String { fileName }
}

/// Scans installed Audio Units and remembers SoundFonts the user loads.
/// Free third-party plugins are not bundled. They appear here after the user installs the Audio Unit.
@MainActor
final class AUHostManager {
    static let shared = AUHostManager()

    private(set) var instruments: [AUPluginInfo] = []
    private(set) var effects: [AUPluginInfo] = []
    private var hosted: [String: AVAudioUnit] = [:]

    static let electricPianoCatalog: [(title: String, tokens: [String], note: String)] = [
        ("Spitfire LABS Electric Piano", ["LABS", "Spitfire"], "Warm sampled vintage tine electric piano. Install the free Audio Unit, then load it here."),
        ("Keyzone Classic", ["Keyzone"], "Rhodes and electric piano presets with detune, velocity, and reverb. Install the free Audio Unit."),
        ("Dexed", ["Dexed"], "Yamaha DX7 FM electric piano, including E.PIANO 1. Install the free Audio Unit.")
    ]

    static let compressorCatalog: [(title: String, tokens: [String], note: String)] = [
        ("TDR Kotelnikov", ["Kotelnikov"], "Clean mastering and mix-bus compressor. Install the free macOS Audio Unit."),
        ("RoughRider 3", ["RoughRider", "Rough Rider"], "Punchy compressor for drums, 808s, and trap pumping. Audio Unit on Mac, AUv3 on iPhone and iPad."),
        ("Klanghelm MJUCjr", ["MJUC"], "Variable-mu compressor with one dial and three timing modes."),
        ("Xfer OTT", ["OTT"], "Multiband upward and downward compression for leads and pads."),
        ("BPB Dirty LA", ["Dirty LA", "BPB"], "LA-2A-style optical limiter with a little harmonic saturation.")
    ]

    var featuredElectricPianos: [AUPluginInfo] {
        matching(Self.electricPianoCatalog.flatMap(\.tokens), in: instruments)
    }

    var featuredCompressors: [AUPluginInfo] {
        matching(Self.compressorCatalog.flatMap(\.tokens), in: effects)
    }

    func scan() {
        let manager = AVAudioUnitComponentManager.shared()
        instruments = components(manager, type: kAudioUnitType_MusicDevice, kind: "Instrument")
            + components(manager, type: kAudioUnitType_MusicEffect, kind: "Music Effect")
        effects = components(manager, type: kAudioUnitType_Effect, kind: "Effect").filter { info in
            let name = info.name.lowercased()
            let apple = info.manufacturer.localizedCaseInsensitiveContains("Apple")
            if apple && (name.contains("dynamics processor") || name.contains("peak limiter")) { return false }
            return true
        }
    }

    func isElectricPiano(_ info: AUPluginInfo) -> Bool {
        Self.electricPianoCatalog.contains { entry in
            entry.tokens.contains { token in
                info.name.localizedCaseInsensitiveContains(token) || info.manufacturer.localizedCaseInsensitiveContains(token)
            }
        }
    }

    func isElectricPiano(id: String) -> Bool {
        instruments.contains { $0.id == id && isElectricPiano($0) }
    }

    func info(for id: String) -> AUPluginInfo? {
        (instruments + effects).first { $0.id == id }
    }

    func instantiate(id: String, completion: @escaping (AVAudioUnit?) -> Void) {
        if let existing = hosted[id] {
            completion(existing)
            return
        }
        guard let info = info(for: id) else {
            completion(nil)
            return
        }
        let parts = info.id.split(separator: "|").compactMap { UInt32($0) }
        guard parts.count == 3 else {
            completion(nil)
            return
        }
        let desc = AudioComponentDescription(
            componentType: parts[0],
            componentSubType: parts[1],
            componentManufacturer: parts[2],
            componentFlags: 0,
            componentFlagsMask: 0
        )
        AVAudioUnit.instantiate(with: desc, options: []) { unit, _ in
            DispatchQueue.main.async {
                if let unit {
                    self.hosted[id] = unit
                }
                completion(unit)
            }
        }
    }

    func importedSoundFonts() -> [ImportedSoundFont] {
        let folder = soundFontDirectory()
        guard let urls = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        return urls
            .filter { ["sf2", "sf3"].contains($0.pathExtension.lowercased()) && $0.lastPathComponent.hasPrefix("._") == false }
            .map { ImportedSoundFont(fileName: $0.lastPathComponent, name: $0.deletingPathExtension().lastPathComponent) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func soundFontURL(_ fileName: String) -> URL? {
        let url = soundFontDirectory().appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Copies a user-downloaded Audio Unit, VST, or open-license SoundFont into the locations this DAW can use.
    func importUserFile(_ url: URL) -> String {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "sf2", "sf3":
            return copySoundFont(url)
        case "component", "appex":
            return copyPlugin(url, folder: componentsDirectory(), kind: "Audio Unit")
        case "vst3", "vst":
            let saved = copyPlugin(url, folder: vstDirectory(), kind: "VST")
            scan()
            return saved + " This DAW plays Audio Units. If the download also contains a .component, load that file and it will show up in the insert list."
        default:
            return "Load an Audio Unit (.component), an AUv3, a VST, or an .sf2 / .sf3 electric piano SoundFont."
        }
    }

    private func matching(_ tokens: [String], in list: [AUPluginInfo]) -> [AUPluginInfo] {
        list.filter { info in
            tokens.contains { token in
                info.name.localizedCaseInsensitiveContains(token) || info.manufacturer.localizedCaseInsensitiveContains(token)
            }
        }
    }

    private func components(_ manager: AVAudioUnitComponentManager, type: OSType, kind: String) -> [AUPluginInfo] {
        let desc = AudioComponentDescription(
            componentType: type,
            componentSubType: 0,
            componentManufacturer: 0,
            componentFlags: 0,
            componentFlagsMask: 0
        )
        return manager.components(matching: desc).map { component in
            let description = component.audioComponentDescription
            return AUPluginInfo(
                id: "\(description.componentType)|\(description.componentSubType)|\(description.componentManufacturer)",
                name: component.name,
                manufacturer: component.manufacturerName,
                kind: kind
            )
        }
    }

    private func soundFontDirectory() -> URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let folder = root.appendingPathComponent("RMC136C/SoundFonts", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func componentsDirectory() -> URL {
        userAudioPlugInsDirectory("Components")
    }

    private func vstDirectory() -> URL {
        userAudioPlugInsDirectory("VST3")
    }

    private func userAudioPlugInsDirectory(_ folder: String) -> URL {
        #if os(macOS)
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Audio/Plug-Ins/\(folder)", isDirectory: true)
        #else
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return root.appendingPathComponent("RMC136C/Plug-Ins/\(folder)", isDirectory: true)
        #endif
    }

    private func copySoundFont(_ url: URL) -> String {
        let folder = soundFontDirectory()
        let dest = folder.appendingPathComponent(url.lastPathComponent)
        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: url, to: dest)
            return "Electric piano SoundFont ready: \(dest.deletingPathExtension().lastPathComponent)."
        } catch {
            return "Could not save that SoundFont."
        }
    }

    private func copyPlugin(_ url: URL, folder: URL, kind: String) -> String {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let dest = folder.appendingPathComponent(url.lastPathComponent)
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: url, to: dest)
            scan()
            return "\(kind) saved. \(url.deletingPathExtension().lastPathComponent) is ready to insert."
        } catch {
            let fallback = soundFontDirectory().deletingLastPathComponent().appendingPathComponent("Plugins", isDirectory: true)
            try? FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: true)
            let dest = fallback.appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: dest)
            if (try? FileManager.default.copyItem(at: url, to: dest)) != nil {
                return "Saved \(url.lastPathComponent) in the app support Plugins folder. macOS scans Audio Units from ~/Library/Audio/Plug-Ins/Components."
            }
            return "Could not install that \(kind). On Mac, put the Audio Unit in ~/Library/Audio/Plug-Ins/Components and open this list again."
        }
    }
}

typealias VSTPluginManager = AUHostManager
