#!/usr/bin/env python3
"""Startup video fallback, hub news width, mobile clip, SSL modules off on load."""
from pathlib import Path

# ---------- ContentView ----------
cv = Path("App 2/ContentView.swift")
t = cv.read_text()

# 1) StartupFilm: try multiple names/extensions; never hang if asset missing
old_start = '''    private func start() {
        guard player == nil else { return }
        guard let url = Bundle.main.url(forResource: resource, withExtension: ext) else {
            finish()
            return
        }
        let next = AVPlayer(playerItem: AVPlayerItem(url: url))
        player = next
        next.play()
        #if os(macOS)
        // Fail-safe: never leave the Mac parked on a silent/stuck intro reel.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            finish()
        }
        #endif
    }
}'''

new_start = '''    private func start() {
        guard player == nil else { return }
        // Try exact resource + common alternates (case / spelling of last intro clip).
        let candidates: [(String, String)] = [
            (resource, ext),
            (resource, ext.lowercased()),
            (resource, ext.uppercased()),
            (resource, "mp4"),
            (resource, "MP4"),
            (resource, "mov"),
            (resource, "MOV"),
            ("PAd_2", "MP4"),
            ("PAd_2", "mp4"),
            ("Pad_2", "MP4"),
            ("Pad_2", "mp4"),
            ("PAD_2", "MP4"),
        ]
        var url: URL?
        for (name, e) in candidates {
            if let found = Bundle.main.url(forResource: name, withExtension: e) {
                url = found
                break
            }
        }
        guard let url else {
            // Missing asset: skip this phase so launch continues.
            finish()
            return
        }
        let item = AVPlayerItem(url: url)
        let next = AVPlayer(playerItem: item)
        player = next
        next.play()
        // Fail-safe if the reel is silent, stalled, or zero-length.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 14_000_000_000)
            finish()
        }
    }
}'''

if old_start in t:
    t = t.replace(old_start, new_start, 1)
    print("StartupFilm asset fallback")
elif "common alternates" in t:
    print("StartupFilm already patched")
else:
    print("WARN: StartupFilm start() pattern not found")

# 2) LaunchFlow: also try Pad_2 if needed - keep PAd_2, film resolver handles it

# 3) StartupHub layout — smaller news, no overlap, mobile clipped
# Prefer already-patched sideW body; else replace original three-column body.

old_body = '''    var body: some View {
        ZStack {
            Color(red: 13/255, green: 17/255, blue: 26/255).ignoresSafeArea()
            VStack(spacing: 12) {
                header
                GeometryReader { geo in
                    let columns = geo.size.width > 980
                    if columns {
                        HStack(alignment: .top, spacing: 12) {
                            tutorialsCard.frame(maxWidth: 280)
                            projectCard.frame(maxWidth: .infinity)
                            newsCard.frame(maxWidth: 300)
                        }
                    } else {
                        ScrollView {
                            VStack(spacing: 12) {
                                tutorialsCard
                                projectCard
                                newsCard
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
'''

new_body = '''    var body: some View {
        ZStack {
            Color(red: 13/255, green: 17/255, blue: 26/255).ignoresSafeArea()
            VStack(spacing: 10) {
                header
                GeometryReader { geo in
                    let wide = geo.size.width > 980
                    // News stays narrower so it never covers the New Project card on Mac.
                    let newsW: CGFloat = min(200, max(160, geo.size.width * 0.16))
                    let tutorialW: CGFloat = min(220, max(170, geo.size.width * 0.18))
                    if wide {
                        HStack(alignment: .top, spacing: 10) {
                            if showTutorials {
                                tutorialsCard
                                    .frame(width: tutorialW)
                                    .frame(maxHeight: .infinity, alignment: .top)
                                    .clipped()
                            }
                            projectCard
                                .frame(maxWidth: .infinity)
                                .frame(maxHeight: .infinity, alignment: .top)
                                .layoutPriority(1)
                                .clipped()
                            if showNews {
                                newsCard
                                    .frame(width: newsW)
                                    .frame(maxHeight: .infinity, alignment: .top)
                                    .clipped()
                            }
                        }
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        .clipped()
                    } else {
                        ScrollView {
                            VStack(spacing: 10) {
                                if showTutorials { tutorialsCard }
                                projectCard
                                if showNews { newsCard }
                            }
                            .frame(maxWidth: .infinity, alignment: .top)
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
'''

if "@State private var showTutorials" not in t:
    t = t.replace(
        '''struct StartupHub: View {
    @Environment(CoachStore.self) private var store
    @State private var page = "New Project"
''',
        '''struct StartupHub: View {
    @Environment(CoachStore.self) private var store
    @State private var page = "New Project"
    @State private var showTutorials = true
    @State private var showNews = true
''',
        1,
    )
    print("showTutorials/showNews state")

if old_body in t:
    t = t.replace(old_body, new_body, 1)
    print("StartupHub layout (news narrower)")
elif "let newsW: CGFloat" in t:
    print("StartupHub already uses newsW")
elif "let sideW: CGFloat" in t:
    # Upgrade existing sideW patch to smaller news
    t = t.replace(
        "let sideW: CGFloat = min(240, max(200, geo.size.width * 0.22))",
        "let newsW: CGFloat = min(200, max(160, geo.size.width * 0.16))\n                    let tutorialW: CGFloat = min(220, max(170, geo.size.width * 0.18))",
        1,
    )
    t = t.replace(".frame(width: sideW)", ".frame(width: tutorialW)", 1)
    # second sideW is news
    t = t.replace(".frame(width: sideW)", ".frame(width: newsW)", 1)
    if ".layoutPriority(1)" not in t:
        t = t.replace(
            "projectCard\n                                .frame(maxWidth: .infinity)\n                                .frame(maxHeight: .infinity, alignment: .top)\n                                .clipped()",
            "projectCard\n                                .frame(maxWidth: .infinity)\n                                .frame(maxHeight: .infinity, alignment: .top)\n                                .layoutPriority(1)\n                                .clipped()",
            1,
        )
    print("upgraded sideW to newsW/tutorialW")
else:
    print("WARN: StartupHub body not matched")

# Header toggles if missing
if "showTutorials.toggle()" not in t:
    old_h = '''            Spacer()
        }
        .foregroundStyle(.white)
    }

    private var tutorialsCard'''
    new_h = '''            Spacer(minLength: 8)
            HardwareClick { showTutorials.toggle() } label: {
                Text("Tutorials")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(showTutorials ? .black : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(showTutorials ? Color(red: 242/255, green: 162/255, blue: 44/255) : Color.white.opacity(0.08), in: Capsule())
            }
            HardwareClick { showNews.toggle() } label: {
                Text("News")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(showNews ? .black : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(showNews ? Color(red: 50/255, green: 215/255, blue: 120/255) : Color.white.opacity(0.08), in: Capsule())
            }
        }
        .foregroundStyle(.white)
    }

    private var tutorialsCard'''
    if old_h in t:
        t = t.replace(old_h, new_h, 1)
        print("header toggles")

# Clip hub cards
if ".clipped()\n    }\n\n}" not in t:  # weak
    marker = '''    private func hubCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(red: 22/255, green: 28/255, blue: 38/255).opacity(0.7), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }'''
    repl = marker.replace(
        ".overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))\n    }",
        ".overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))\n            .clipped()\n    }",
    )
    if marker in t and ".clipped()\n    }" not in marker:
        t = t.replace(marker, repl, 1)
        print("hubCard clipped")

cv.write_text(t)
print("ContentView saved")

# ---------- CoachStore: SSL modules off when applying any project ----------
cs = Path("App 2/CoachStore.swift")
s = cs.read_text()
old_apply = '''        tracks = project.tracks.isEmpty ? CoachCatalog.blankTracks() : project.tracks
        if tracks.contains(where: { $0.id == selectedTrackId }) == false {
            selectedTrackId = tracks.first { $0.id != "trk-master" }?.id ?? tracks.first?.id ?? "trk-lead"
        }
        songBars = min(128, max(4, project.songBars))
'''
new_apply = '''        tracks = project.tracks.isEmpty ? CoachCatalog.blankTracks() : project.tracks
        // Existing saves may still have dyn/eq/insert on — force clean module buttons off.
        for i in tracks.indices {
            tracks[i].ssl.dynIn = false
            tracks[i].ssl.eqIn = false
            tracks[i].ssl.insertIn = false
            tracks[i].ssl.filterIn = false
        }
        if tracks.contains(where: { $0.id == selectedTrackId }) == false {
            selectedTrackId = tracks.first { $0.id != "trk-master" }?.id ?? tracks.first?.id ?? "trk-lead"
        }
        songBars = min(128, max(4, project.songBars))
'''
if old_apply in s:
    s = s.replace(old_apply, new_apply, 1)
    print("apply() normalizes SSL modules off")
elif "force clean module buttons off" in s:
    print("apply() already normalizes SSL")
else:
    print("WARN: apply() pattern not found")

cs.write_text(s)
print("done")
