import AVFoundation
import Accelerate
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SeasonView: View {
    @Environment(CoachStore.self) private var store
    @StateObject private var camera = BoothCamera()

    var body: some View {
        @Bindable var store = store
        ZStack {
            LinearGradient(
                colors: [Color.black, Color(red: 0.08, green: 0.07, blue: 0.05), Color.black],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 8) {
                Text("90-DAY SEASON")
                    .font(.caption.weight(.semibold))
                    .tracking(1.6)
                    .foregroundStyle(Color.coachAmber)
                Text("Page \(store.seasonIndex + 1) of \(CoachCatalog.pages.count)")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                TabView(selection: $store.seasonIndex) {
                    ForEach(CoachCatalog.pages.indices, id: \.self) { index in
                        seasonPage(CoachCatalog.pages[index])
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 4)
        }
        .onDisappear { camera.shutdown() }
    }

    private func seasonPage(_ page: SeasonPage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(page.days.uppercased())
                    .font(.caption.weight(.semibold))
                    .tracking(1.2)
                    .foregroundStyle(Color.coachSky)
                Text(page.title)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text(page.brief)
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
                pageBody(page)
                if let key = page.subKey, let grade = store.grades[key] {
                    Text("\(grade.letter) · \(grade.overall). \(grade.feedback)")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.coachMint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                quiz(page)
                if page.kind == .launch {
                    Button("Export 90-day package") { store.exportPackage() }
                        .buttonStyle(.borderedProminent)
                        .tint(.coachMint)
                }
                Button(store.seasonIndex < CoachCatalog.pages.count - 1 ? "Continue" : "Season complete") {
                    store.seasonIndex = min(CoachCatalog.pages.count - 1, store.seasonIndex + 1)
                }
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundStyle(.black)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 36)
        }
    }

    @ViewBuilder private func pageBody(_ page: SeasonPage) -> some View {
        @Bindable var store = store
        switch page.kind {
        case .branding:
            TextField("Label", text: $store.brand.labelName).fieldBox()
            TextField("Visual identity", text: $store.brand.visualIdentity).fieldBox()
        case .pro:
            ForEach(CoachCatalog.proChoices, id: \.self) { choice in
                Button(choice) { store.brand.proChoice = choice }
                    .buttonStyle(ChipStyle(on: store.brand.proChoice == choice, tint: .coachMint))
            }
        case .press:
            TextField("Headline", text: $store.brand.pressHeadline).fieldBox()
            TextField("Body", text: $store.brand.pressBody, axis: .vertical).lineLimit(3...6).fieldBox()
        case .video:
            cameraCard(page)
        case .audio:
            HStack {
                Button("Sync booth take") { store.syncSeasonTake(page) }
                    .buttonStyle(ChipStyle(on: true, tint: .coachMint))
                Button("Open studio") { store.open(.studio) }
                    .buttonStyle(ChipStyle(on: false, tint: .white))
            }
        case .marketing, .launch:
            EmptyView()
        }
    }

    private func cameraCard(_ page: SeasonPage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(page.subLabel ?? "Camera")
                    .font(.subheadline.weight(.heavy))
                Spacer()
                if camera.recording {
                    Text("REC \(camera.seconds)s")
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Color.coachRose)
                }
            }
            ZStack {
                Color.black
                if camera.running {
                    CameraPreview(session: camera.session)
                } else {
                    Text("Camera ready · \(page.targetSec)s")
                        .font(.caption.monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .frame(height: 160)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            HStack {
                Button(camera.recording ? "Submit" : "Record") {
                    if camera.recording {
                        camera.stop()
                    } else {
                        camera.start(target: page.targetSec) { seconds in
                            if let key = page.subKey {
                                store.grade(key: key, seconds: seconds, target: page.targetSec, label: "Camera freestyle")
                            }
                        }
                    }
                }
                .buttonStyle(ChipStyle(on: true, tint: .coachRose))
                Button("Simulate") {
                    if let key = page.subKey {
                        store.grade(key: key, seconds: page.targetSec, target: page.targetSec, label: "Camera freestyle")
                    }
                }
                .buttonStyle(ChipStyle(on: false, tint: .coachSky))
            }
        }
    }

    private func quiz(_ page: SeasonPage) -> some View {
        let picked = store.quiz[page.id]
        return VStack(alignment: .leading, spacing: 6) {
            Text("CHECKPOINT")
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color.coachAmber)
            Text(page.quiz.q).font(.subheadline.weight(.heavy))
            ForEach(page.quiz.opts.indices, id: \.self) { index in
                Button(page.quiz.opts[index]) { store.answer(page: page, choice: index) }
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(fill(picked: picked, index: index, answer: page.quiz.ans), in: RoundedRectangle(cornerRadius: 10))
                    .buttonStyle(.plain)
            }
        }
    }

    private func fill(picked: Int?, index: Int, answer: Int) -> Color {
        guard let picked else { return Color.coachInset }
        if index == answer { return Color.coachMint.opacity(0.25) }
        if picked == index { return Color.coachRose.opacity(0.25) }
        return Color.coachInset
    }
}

struct BrandsView: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Brands")
                .font(.largeTitle.weight(.bold))
            Text("Briefs you can pitch, money in escrow, and the page a scout sees.")
                .font(.body)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                ForEach([("briefs", "Briefs"), ("escrow", "Escrow"), ("epk", "EPK")], id: \.0) { item in
                    Button(item.1) { store.brandsTab = item.0 }
                        .buttonStyle(ChipStyle(on: store.brandsTab == item.0, tint: .coachAmber))
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if store.brandsTab == "briefs" {
                        ForEach(CoachCatalog.briefs) { brief in
                            HardwareCard {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(brief.brand).font(.subheadline.weight(.semibold)).foregroundStyle(Color.coachSky)
                                    Text(brief.title).font(.title3.weight(.semibold))
                                    Text(brief.budget).font(.body.weight(.semibold)).foregroundStyle(Color.coachMint)
                                    Text(brief.desc).font(.body).foregroundStyle(.white.opacity(0.82)).fixedSize(horizontal: false, vertical: true)
                                    Button("Pitch the booth take") { store.pitch(brief) }
                                        .buttonStyle(ChipStyle(on: true, tint: .coachAmber))
                                }
                            }
                        }
                    } else if store.brandsTab == "escrow" {
                        ForEach(store.deals) { deal in
                            HardwareCard(stroke: .coachMint.opacity(0.4)) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("\(deal.brand) — \(deal.title)").font(.subheadline.weight(.heavy))
                                    Text("$\(deal.amount)").foregroundStyle(Color.coachMint).font(.system(.body, design: .monospaced).weight(.heavy))
                                    Text(deal.status).font(.footnote).foregroundStyle(.white.opacity(0.7))
                                }
                            }
                        }
                    } else {
                        HardwareCard {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text("VERIFIED EPK").font(.caption.monospaced()).foregroundStyle(Color.coachMint)
                                        Text(store.artistName.isEmpty ? "Artist" : store.artistName).font(.title3.weight(.heavy))
                                    }
                                    Spacer()
                                    Button(store.epkScout ? "Scout" : "Artist") { store.epkScout.toggle() }
                                        .buttonStyle(ChipStyle(on: false, tint: .coachSky))
                                }
                                HStack {
                                    ScoreGauge(label: "Ready", score: store.scores.overall, color: .coachAmber)
                                    ScoreGauge(label: "Pocket", score: store.takes.first?.pocket ?? 91, color: .coachMint)
                                    ScoreGauge(label: "Streak", score: min(100, store.streak * 8), color: .coachSky)
                                }
                                Text(store.epkScout ? "A&R sees readiness, pocket, and streak. Fees stay at 0% until the escrow funds." : "Artist view. The scout card hides unfinished splits.")
                                    .font(.footnote)
                                    .foregroundStyle(.white.opacity(0.7))
                            }
                        }
                    }
                }
                .padding(.bottom, 16)
            }
        }
    }
}

struct ReleaseView: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: 16) {
            Text("Release")
                .font(.largeTitle.weight(.bold))
            Text("The packet that goes out, and the numbers that tell you if the song is holding.")
                .font(.body)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("DDEX 4.3.2") { store.releaseTab = "ddex" }
                    .buttonStyle(ChipStyle(on: store.releaseTab == "ddex", tint: .coachAmber))
                Button("Telemetry") { store.releaseTab = "telemetry" }
                    .buttonStyle(ChipStyle(on: store.releaseTab == "telemetry", tint: .coachAmber))
            }
            ScrollView {
                if store.releaseTab == "ddex" {
                    ddexForm
                } else {
                    telemetryForm
                }
            }
        }
    }

    private var ddexForm: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 8) {
            TextField("UPC", text: $store.ddex.upc).fieldBox()
            TextField("ISRC", text: $store.ddex.isrc).fieldBox()
            TextField("ISWC", text: $store.ddex.iswc).fieldBox()
            TextField("IPI", text: $store.ddex.ipi).fieldBox()
            ForEach(CoachCatalog.qcItems, id: \.0) { item in
                let on = store.qc.contains(item.0)
                Button {
                    if on { store.qc.removeAll { $0 == item.0 } } else { store.qc.append(item.0) }
                } label: {
                    Label(item.1, systemImage: on ? "checkmark.circle.fill" : "circle")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .foregroundStyle(on ? Color.coachMint : .white.opacity(0.7))
            }
            Text("CONTAINS AI")
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color.coachAmber)
            aiRow("Vocals", key: \.aiVocals)
            aiRow("Beat", key: \.aiBeat)
            aiRow("Artwork", key: \.aiArt)
            HStack {
                stamp("T-21", "DDEX", .coachMint)
                stamp("T-14", "Spotify", .coachAmber)
                stamp("T-10", "Apple", .coachSky)
                stamp("T-0", "Drop", .coachRose)
            }
            Button("Export ERN 4.3.2 XML") { store.exportDDEX() }
                .buttonStyle(ChipStyle(on: true, tint: .coachAmber))
        }
        .padding(.bottom, 16)
    }

    private func aiRow(_ title: String, key: WritableKeyPath<DDEXInfo, String>) -> some View {
        @Bindable var store = store
        return HStack {
            Text(title).font(.caption.weight(.bold))
            Spacer()
            ForEach(CoachCatalog.aiOptions, id: \.self) { option in
                Button(option) { store.ddex[keyPath: key] = option }
                    .buttonStyle(ChipStyle(on: store.ddex[keyPath: key] == option, tint: .coachAmber))
            }
        }
    }

    private func stamp(_ time: String, _ name: String, _ color: Color) -> some View {
        VStack {
            Text(time).foregroundStyle(color)
            Text(name)
        }
        .font(.system(size: 10, weight: .heavy, design: .monospaced))
        .frame(maxWidth: .infinity)
        .padding(8)
        .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 10))
    }

    private var telemetryForm: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("1,000 STREAM GATE")
                Spacer()
                Text("\(store.telemetry.streams) / 1000")
            }
            .font(.system(size: 11, weight: .heavy, design: .monospaced))
            .foregroundStyle(Color.coachSky)
            ProgressView(value: Double(store.telemetry.streams), total: 1000).tint(.coachAmber)
            slider("Save rate", value: $store.telemetry.saveRate, range: 2...30, tint: .coachMint)
            slider("30s skip", value: $store.telemetry.skipRate30s, range: 10...65, tint: .coachRose)
            slider("Completion", value: $store.telemetry.completionRate, range: 20...90, tint: .coachSky)
            Button("Push adaptive mission") { store.pushAdaptive() }
                .buttonStyle(ChipStyle(on: true, tint: .coachMint))
        }
        .padding(.bottom, 16)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, tint: Color) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: "%.1f%%", value.wrappedValue))
            }
            .font(.system(size: 11, weight: .heavy, design: .monospaced))
            Slider(value: value, in: range).tint(tint)
        }
    }
}

struct GearView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Gear")
                    .font(.largeTitle.weight(.bold))
                Text("Track on a Neve 1073. Mix on an SSL 4000E. Pick the mic that fits the vocal.")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(CoachCatalog.mics) { mic in
                    HardwareCard {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(mic.tag).font(.caption2.monospaced()).foregroundStyle(Color.coachRose)
                                    Text(mic.name).font(.headline.weight(.heavy))
                                }
                                Spacer()
                                Text(mic.price)
                                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                    .padding(6)
                                    .background(Color.black, in: RoundedRectangle(cornerRadius: 8))
                            }
                            Text(mic.desc).font(.body).foregroundStyle(.white.opacity(0.82)).fixedSize(horizontal: false, vertical: true)
                            HStack {
                                bar("Warmth", mic.warmth, .coachAmber)
                                bar("Air", mic.air, .coachSky)
                            }
                        }
                    }
                }
                HardwareCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("PREAMP VOICINGS").font(.caption.monospaced()).foregroundStyle(.white.opacity(0.45))
                        ForEach(CoachCatalog.preamps) { voice in
                            HStack {
                                Circle().fill(Color(hex: voice.hex)).frame(width: 8, height: 8)
                                Text(voice.name).font(.subheadline.weight(.bold))
                                Spacer()
                                Text(voice.chip).font(.system(size: 9, design: .monospaced)).foregroundStyle(.white.opacity(0.45))
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 16)
        }
    }

    private func bar(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(title) \(value)")
                .font(.system(size: 9, weight: .heavy, design: .monospaced))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.08))
                    Capsule().fill(color).frame(width: geo.size.width * CGFloat(value) / 100)
                }
            }
            .frame(height: 6)
        }
    }
}

struct ProjectDrawer: View {
    @Environment(CoachStore.self) private var store
    @State private var query = ""
    @State private var renaming: ProjectBundle?
    @State private var renameDraft = ""

    private var results: [ProjectBundle] {
        var seen = Set<String>()
        let unique = store.projects.filter { seen.insert($0.id).inserted }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.isEmpty == false else { return unique }
        return unique.filter { $0.title.localizedCaseInsensitiveContains(text) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Button {
                        store.showProjects = false
                    } label: {
                        Label("Back", systemImage: "chevron.left")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.white.opacity(0.45))
                    TextField("Search projects", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(12)
                .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.top, 12)
                Button { store.blankProject() } label: {
                    Label("New project", systemImage: "plus")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .padding(12)
                        .foregroundStyle(.black)
                        .background(Color.coachAmber, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(16)
                List {
                    ForEach(results) { project in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(project.title).font(.headline)
                            Text("\(project.bpm) BPM · \(project.key) \(project.scale)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.white.opacity(0.5))
                            HStack(spacing: 14) {
                                Button("Load") { store.loadProject(project) }
                                Button("Rename") {
                                    renameDraft = project.title
                                    renaming = project
                                }
                                Button("Duplicate") { store.duplicate(project) }
                                if store.projects.count > 1 {
                                    Button("Delete") { store.deleteProject(project) }
                                        .foregroundStyle(Color.coachRose)
                                }
                            }
                            .font(.caption.weight(.heavy))
                            .buttonStyle(.plain)
                        }
                        .listRowBackground(project.id == store.currentProjectId ? Color.coachAmber.opacity(0.12) : Color.coachCard)
                        .swipeActions(edge: .trailing) {
                            if store.projects.count > 1 {
                                Button("Delete", role: .destructive) { store.deleteProject(project) }
                            }
                            Button("Rename") {
                                renameDraft = project.title
                                renaming = project
                            }
                            .tint(Color.coachSky)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .alert("Rename project", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Project name", text: $renameDraft)
                Button("Save") {
                    if let renaming { store.renameProject(renaming.id, to: renameDraft) }
                    renaming = nil
                }
                Button("Cancel", role: .cancel) { renaming = nil }
            } message: {
                Text("The saved session keeps its audio and tracks.")
            }
            .background(Color.coachBG)
            .navigationTitle("Projects")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back") { store.showProjects = false }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            store.sanitizeProjects()
            store.refreshStats()
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack {
            Text(value).font(.system(.caption, design: .monospaced).weight(.heavy))
            Text(title).font(.caption2).foregroundStyle(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity)
    }
}

struct PlanSheet: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Studio tiers").font(.headline.weight(.heavy))
                Spacer()
                Button("Close") { store.showPlan = false }.buttonStyle(.plain)
            }
            ForEach(CoachCatalog.plans, id: \.0) { plan in
                Button {
                    store.plan = plan.0
                    store.showPlan = false
                } label: {
                    HStack {
                        Text(plan.1).font(.subheadline.weight(.heavy))
                        Spacer()
                        Text(plan.2).font(.system(.subheadline, design: .monospaced)).foregroundStyle(Color.coachMint)
                    }
                    .padding(12)
                    .background(store.plan == plan.0 ? Color.coachAmber.opacity(0.16) : Color.coachInset, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(store.plan == plan.0 ? Color.coachAmber : .clear))
                }
                .buttonStyle(.plain)
            }
            Text("Tiers stay on this device. Nothing is billed from this screen.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(20)
        .presentationDetents([.medium])
        .preferredColorScheme(.dark)
    }
}

struct XcodeSheet: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Booth source").font(.headline)
                Spacer()
                Button("Close") { store.showXcode = false }.buttonStyle(.plain)
            }
            HStack {
                ForEach(CoachCatalog.snippets, id: \.id) { snippet in
                    Button(snippet.title) { store.xcodeTab = snippet.id }
                        .buttonStyle(ChipStyle(on: store.xcodeTab == snippet.id, tint: .coachAmber))
                }
            }
            ScrollView {
                Text(CoachCatalog.snippets.first { $0.id == store.xcodeTab }?.code ?? "")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .padding(10)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 12))
            Button("Copy") {
                UIPasteboard.general.string = CoachCatalog.snippets.first { $0.id == store.xcodeTab }?.code
                store.flash("Copied")
            }
            .buttonStyle(ChipStyle(on: true, tint: .coachSky))
        }
        .padding(16)
        .preferredColorScheme(.dark)
    }
}

struct TunerSheet: View {
    @Environment(CoachStore.self) private var store
    private let keys = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    private let scales = ["Major", "Minor", "Chromatic"]

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Autotune").font(.headline.weight(.heavy))
                    Spacer()
                    Button("Done") { store.showTuner = false }
                        .buttonStyle(ChipStyle(on: true, tint: .coachAmber))
                }
                Toggle("Tune vocal track", isOn: Binding(get: { store.tuneOn }, set: { store.setVocalTune($0) }))
                    .tint(.coachRose)
                Text("Key")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 6) {
                    ForEach(keys, id: \.self) { key in
                        Button(key) { store.tuneKey = key }
                            .buttonStyle(ChipStyle(on: store.tuneKey == key, tint: .coachAmber))
                    }
                }
                Text("Scale")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                HStack {
                    ForEach(scales, id: \.self) { scale in
                        Button(scale) { store.tuneScale = scale }
                            .buttonStyle(ChipStyle(on: store.tuneScale == scale, tint: .coachSky))
                    }
                }
                labeledSlider("Strength \(Int(store.tuneStrength))%", value: $store.tuneStrength, range: 0...100)
                labeledSlider("Retune \(store.retuneMs) ms", value: Binding(get: { Double(store.retuneMs) }, set: { store.retuneMs = Int($0) }), range: 4...80)
                labeledSlider("Formant \(store.formant)", value: Binding(get: { Double(store.formant) }, set: { store.formant = Int($0) }), range: -12...12)
                Text(store.loadedPlugin.name)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(store.loadedPlugin.presets.indices, id: \.self) { index in
                        Button(store.loadedPlugin.presets[index]) { store.tunerPreset = index }
                            .buttonStyle(ChipStyle(on: store.tunerPreset == index, tint: .coachAmber))
                    }
                }
            }
            .padding(18)
        }
        .preferredColorScheme(.dark)
    }

    private func labeledSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .heavy, design: .monospaced))
            Slider(value: value, in: range)
                .tint(.coachRose)
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.preview.session = session
        view.preview.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.preview.session = session
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

final class BoothCamera: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    let session = AVCaptureSession()
    @Published var running = false
    @Published var recording = false
    @Published var seconds = 0
    private let movie = AVCaptureMovieFileOutput()
    private var started: Date?
    private var timer: Timer?
    private var onFinish: ((Int) -> Void)?
    private var configured = false

    func start(target: Int, done: @escaping (Int) -> Void) {
        onFinish = done
        AVCaptureDevice.requestAccess(for: .video) { [weak self] allowed in
            DispatchQueue.main.async {
                guard let self else { return }
                guard allowed, self.configure() else {
                    done(target)
                    return
                }
                if !self.session.isRunning {
                    DispatchQueue.global(qos: .userInitiated).async { self.session.startRunning() }
                }
                self.running = true
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("freestyle-\(UUID().uuidString).mov")
                self.started = Date()
                self.seconds = 0
                self.movie.startRecording(to: url, recordingDelegate: self)
                self.recording = true
                self.timer?.invalidate()
                self.timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                    guard let self, let started = self.started else { return }
                    self.seconds = max(1, Int(Date().timeIntervalSince(started)))
                }
            }
        }
    }

    func stop() {
        if movie.isRecording { movie.stopRecording() }
    }

    func shutdown() {
        timer?.invalidate()
        if movie.isRecording { movie.stopRecording() }
        if session.isRunning { session.stopRunning() }
        running = false
        recording = false
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        let elapsed = Int(Date().timeIntervalSince(started ?? Date()).rounded())
        DispatchQueue.main.async {
            self.recording = false
            self.timer?.invalidate()
            let seconds = max(5, elapsed)
            self.onFinish?(seconds)
            self.onFinish = nil
        }
    }

    private func configure() -> Bool {
        if configured { return true }
        session.beginConfiguration()
        session.sessionPreset = .vga640x480
        guard
            let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
            let cameraInput = try? AVCaptureDeviceInput(device: camera),
            session.canAddInput(cameraInput)
        else {
            session.commitConfiguration()
            return false
        }
        session.addInput(cameraInput)
        if let mic = AVCaptureDevice.default(for: .audio),
           let micInput = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(micInput) {
            session.addInput(micInput)
        }
        guard session.canAddOutput(movie) else {
            session.commitConfiguration()
            return false
        }
        session.addOutput(movie)
        session.commitConfiguration()
        configured = true
        return true
    }
}

struct BeatPadView: View {
    @Environment(CoachStore.self) private var store
    @State private var bankSlot: BankTarget?
    @State private var bank: PadBank = .kick
    @State private var openBanks: Set<PadBank> = [.kick]
    @State private var auditionID: String?
    @State private var auditionSample: PadSample?
    @State private var auditionUser: UserPadSound?
    @State private var auditionName: String?
    @State private var pressedPad: Int?
    @State private var showChannel = false
    @State private var showPadMenu = false
    @State private var showTempo = false
    @State private var showSampleEdit = false
    @State private var showMetro = false
    @State private var padHoldSlot: Int?
    private let colors = ["E68A3E", "D94343", "8E5CE6", "3B7DDD", "38A3D1", "3CC4A8", "44BD66", "E5B84B"]
    private let mixerSlots: [(label: String, colorHex: String, knobIndex: Int)] = [
        ("1", "E68A3E", 0), ("2", "D94343", 1), ("3", "8E5CE6", 2), ("4", "8E5CE6", 3), ("4", "3B7DDD", 3),
        ("5", "38A3D1", 4), ("5", "38A3D1", 4), ("6", "3CC4A8", 5), ("7", "44BD66", 6), ("8", "E5B84B", 7)
    ]

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            let slot = min(max(store.selectedPad, 0), max(store.padChannels.count - 1, 0))
            ZStack(alignment: .topLeading) {
                HStack(alignment: .top, spacing: 8) {
                    if showChannel, store.padChannels.indices.contains(slot) {
                        channelStrip(slot)
                            .frame(width: 132)
                            .frame(maxHeight: .infinity)
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    }
                    VStack(spacing: 8) {
                        hardwareBar
                        if store.padChannels.indices.contains(slot) {
                            HStack(alignment: .center, spacing: 10) {
                                padScreen(slot)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                mixerGrid
                                    .frame(width: wide ? 300 : 156)
                                    .frame(maxHeight: .infinity)
                            }
                            .frame(height: 134)
                        }
                        padDeck
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .layoutPriority(1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, wide ? 14 : 8)
                .padding(.vertical, 8)
                if showPadMenu {
                    padMenuDrop
                        .padding(.leading, wide ? 14 : 8)
                        .padding(.top, 58)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(PadChassisBackground().ignoresSafeArea())
        .animation(.easeInOut(duration: 0.2), value: showChannel)
        .animation(.easeInOut(duration: 0.18), value: showPadMenu)
        .onAppear { store.ensurePadTracks() }
        .sheet(isPresented: $showMetro) { MetroSheet { showMetro = false } }
        .confirmationDialog("Pad", isPresented: Binding(get: { padHoldSlot != nil }, set: { if $0 == false { padHoldSlot = nil } }), titleVisibility: .visible) {
            if let slot = padHoldSlot {
                Button("Sound Bank") {
                    bank = .kick
                    bankSlot = BankTarget(id: slot)
                }
                Button("Piano Map") { store.openPadPiano(slot) }
                Button(store.padQuantizeSlots.contains(slot) ? "Quantize Off" : "Quantize This Pad") {
                    store.setPadQuantize(slot: slot, division: store.padInputDivision, enabled: store.padQuantizeSlots.contains(slot) == false)
                }
                Button("1/8") { store.setPadQuantize(slot: slot, division: 8, enabled: true) }
                Button("1/16") { store.setPadQuantize(slot: slot, division: 16, enabled: true) }
                Button("1/32") { store.setPadQuantize(slot: slot, division: 32, enabled: true) }
            }
        }
        .sheet(item: $bankSlot) { target in
            bankSheet(target.id)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showTempo) {
            PadTempoSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSampleEdit) {
            PadSampleEditor(slot: min(max(store.selectedPad, 0), max(store.padChannels.count - 1, 0)))
                .environment(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private var hardwareBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 10) {
            PadTransportButton(icon: "line.3.horizontal", glow: RMC136CTheme.amberGlow, active: showPadMenu) {
                withAnimation(.easeInOut(duration: 0.18)) { showPadMenu.toggle() }
            }
            if store.padFull || store.padSession {
                PadTransportButton(icon: "xmark", glow: .white.opacity(0.35), active: false) {
                    store.closePadScreen()
                }
            }
            PadTransportButton(icon: "backward.end.fill", glow: RMC136CTheme.amberGlow, active: true) {
                store.skipToStart()
            }
            PadTransportButton(icon: store.playingBeatId == nil ? "play.fill" : "pause.fill", glow: RMC136CTheme.amberGlow, active: store.playingBeatId != nil) {
                store.togglePadClock()
            }
            PadTransportButton(icon: "stop.fill", glow: RMC136CTheme.amberGlow, active: true) {
                store.stopTransport(rewind: true)
            }
            PadTransportButton(icon: "exclamationmark.triangle.fill", glow: RMC136CTheme.amberGlow, active: store.clickOn) {
                store.toggleClick()
            }
            PadTransportButton(icon: "repeat", glow: RMC136CTheme.amberGlow, active: store.loopOn) {
                store.loopOn.toggle()
            }
            .contextMenu {
                Button("4 Bar Loop") { store.setLoopLength(4) }
                Button("8 Bar Loop") { store.setLoopLength(8) }
                Button(store.loopOn ? "Loop Off" : "Loop On") { store.loopOn.toggle() }
            }
            PadTransportButton(icon: "record.circle", glow: Color(hex: "EF4444"), active: store.isRecording) {
                store.toggleRecord()
            }
            PadTransportButton(icon: "metronome", glow: RMC136CTheme.amberGlow, active: store.clickOn) {
                showMetro = true
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("BAR")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(RMC136CTheme.amberGlow.opacity(0.55))
                Text(CoachFormat.barClock(store.playhead, bars: store.songBars))
                    .font(.system(size: 14, weight: .heavy, design: .monospaced))
                    .foregroundStyle(RMC136CTheme.amberGlow)
            }
            HStack(spacing: 6) {
                Button { store.nudgeTempo(-1) } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                VStack(spacing: 0) {
                    Text("\(store.bpm)")
                        .font(.system(size: 14, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("BPM")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .frame(minWidth: 36)
                Button { store.nudgeTempo(1) } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
            .background(RMC136CTheme.wellDark, in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
            .onLongPressGesture(minimumDuration: 0.4) { showTempo = true }
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { store.showSequencer.toggle() }
            } label: {
                Image(systemName: "square.grid.3x3.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(store.showSequencer ? .black : .white)
                    .frame(width: 32, height: 28)
                    .background(store.showSequencer ? RMC136CTheme.amberGlow : RMC136CTheme.wellDark, in: Capsule())
            }
            .buttonStyle(.plain)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { store.showPadArrangement.toggle() }
            } label: {
                Image(systemName: "timeline.selection")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(store.showPadArrangement ? .black : .white)
                    .frame(width: 32, height: 28)
                    .background(store.showPadArrangement ? RMC136CTheme.amberGlow : RMC136CTheme.wellDark, in: Capsule())
            }
            .buttonStyle(.plain)
            Button { store.openPianoScreen() } label: {
                Image(systemName: "pianokeys")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 28)
                    .background(RMC136CTheme.wellDark, in: Capsule())
            }
            .buttonStyle(.plain)
        }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(RMC136CTheme.railSurface)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(RMC136CTheme.brushedAluminum, lineWidth: 1))
        )
    }

    private var padMenuDrop: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                DawLogoTitle(compact: true)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { showPadMenu = false }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 28, height: 28)
                        .background(RMC136CTheme.amberGlow, in: Circle())
                }
                .buttonStyle(.plain)
            }
            padMenuRow("New Project", "plus") {
                showPadMenu = false
                if store.padSession { store.startPadMenu() } else { store.startNewFile() }
            }
            padMenuRow("Save Project", "square.and.arrow.down") {
                showPadMenu = false
                store.saveNow()
            }
            padMenuRow("Export Project", "square.and.arrow.up") {
                showPadMenu = false
                store.exportProject()
            }
            padMenuRow("Main Menu", "house") {
                showPadMenu = false
                store.returnToMainMenu()
            }
        }
        .padding(12)
        .frame(width: 250)
        .background(RMC136CTheme.chassisTop, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(RMC136CTheme.brushedAluminum, lineWidth: 1.2))
        .shadow(color: .black.opacity(0.55), radius: 12, y: 6)
    }

    private func padMenuRow(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .padding(.horizontal, 10)
                .background(RMC136CTheme.wellDark, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func padScreen(_ slot: Int) -> some View {
        let lane = store.padChannels[slot]
        return VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(RMC136CTheme.crtGlass)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(RMC136CTheme.amberGlow.opacity(0.35), lineWidth: 1))
                VStack(spacing: 3) {
                    HStack(alignment: .top, spacing: 8) {
                        DawLogoTitle(compact: true)
                        Spacer(minLength: 4)
                        Text("RMCTools")
                            .font(.system(size: 13, weight: .black, design: .serif))
                            .tracking(1.1)
                            .foregroundStyle(RMC136CTheme.amberGlow)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("CH \(slot + 1)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(RMC136CTheme.amberGlow)
                        Spacer()
                        Text(lane.name)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(RMC136CTheme.amberGlow)
                            .lineLimit(1)
                        Spacer()
                        Text(CoachFormat.barClock(store.playhead, bars: store.songBars))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(RMC136CTheme.amberGlow)
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { showChannel.toggle() }
                        } label: {
                            Text("CH")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .foregroundStyle(showChannel ? .black : RMC136CTheme.amberGlow)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(showChannel ? RMC136CTheme.amberGlow : Color.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Menu {
                            Button(store.padAutoQuantize ? "Auto Quantize Off" : "Auto Quantize On") {
                                store.padAutoQuantize.toggle()
                            }
                            Button("1/4") { store.padInputDivision = 4; store.padAutoQuantize = true }
                            Button("1/8") { store.padInputDivision = 8; store.padAutoQuantize = true }
                            Button("1/16") { store.padInputDivision = 16; store.padAutoQuantize = true }
                            Button("1/32") { store.padInputDivision = 32; store.padAutoQuantize = true }
                        } label: {
                            Text(store.padAutoQuantize ? "Q 1/\(store.padInputDivision)" : "Q")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .foregroundStyle(store.padAutoQuantize ? .black : RMC136CTheme.amberGlow)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(store.padAutoQuantize ? RMC136CTheme.amberGlow : Color.white.opacity(0.08), in: Capsule())
                        }
                        Button {
                            store.selectedPad = slot
                            showSampleEdit = true
                        } label: {
                            Text("EDIT")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(RMC136CTheme.amberGlow, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    HStack(alignment: .center, spacing: 8) {
                        Text(store.countIn > 0 ? "COUNT \(store.countInReadout)" : "BAR \(Int(max(0, store.playhead - 1)))")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(RMC136CTheme.amberGlow.opacity(0.8))
                        PadWaveformBars(samples: BeatPadView.waveforms[min(slot, BeatPadView.waveforms.count - 1)], color: RMC136CTheme.amberWave)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .shadow(color: RMC136CTheme.amberGlow.opacity(0.85), radius: 4)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(String(format: "GAIN: %.1fdB", store.padDecibels(slot)))
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(RMC136CTheme.amberGlow.opacity(0.85))
                            Text("COMP: 6:1")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(RMC136CTheme.amberGlow.opacity(0.85))
                            Text("FILT: LP")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(RMC136CTheme.amberGlow.opacity(0.85))
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                VStack(spacing: 4) {
                    ForEach(0..<10, id: \.self) { _ in
                        Rectangle().fill(Color.black.opacity(0.10)).frame(height: 1)
                        Spacer(minLength: 0)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .allowsHitTesting(false)
            }
            .overlay {
                LinearGradient(colors: [RMC136CTheme.amberGlow.opacity(0.16), Color.clear], startPoint: .top, endPoint: .center)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(RMC136CTheme.brushedAluminum)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.35), lineWidth: 1))
                .shadow(color: .black.opacity(0.65), radius: 8, y: 4)
        )
        .clipped()
    }

    private var mixerGrid: some View {
        let top = Array(mixerSlots.prefix(5))
        let bottom = Array(mixerSlots.suffix(5))
        return VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(Array(top.enumerated()), id: \.offset) { _, slot in
                    padKnob(slot)
                }
            }
            HStack(spacing: 0) {
                ForEach(Array(bottom.enumerated()), id: \.offset) { _, slot in
                    padKnob(slot)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(RMC136CTheme.wellDark)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(RMC136CTheme.brushedAluminum, lineWidth: 1.2))
        )
    }

    private func padKnob(_ slot: (label: String, colorHex: String, knobIndex: Int)) -> some View {
        let index = slot.knobIndex
        return PadKnobUnit(
            numberLabel: slot.label,
            ringColor: Color(hex: slot.colorHex),
            decibels: store.padDecibels(index)
        ) { next in
            store.selectedPad = index
            store.setPadDecibels(index, next)
        }
    }

    private var headerSection: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color(hex: "2B2118"), Color(hex: "14110E")], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 38, height: 38)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "E9C46A").opacity(0.6), lineWidth: 1))
                Image(systemName: "mic.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color(hex: "F4D58D"))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("RM Music Coach")
                    .font(.system(size: 16, weight: .bold))
                Text("Ready \(store.scores.overall)  ·  \(store.streak) day streak")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            if store.padFull || store.padSession {
                Button { store.closePadScreen() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 28, height: 28)
                        .background(Color(hex: "1D2126"), in: Circle())
                }
                .buttonStyle(.plain)
            }
            Text(store.plan.uppercased())
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(Color(hex: "F4D58D"))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color(hex: "241E14")).overlay(Capsule().stroke(Color(hex: "E9C46A").opacity(0.75), lineWidth: 1)))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            LinearGradient(colors: [Color(hex: "1E2227"), Color(hex: "121417")], startPoint: .top, endPoint: .bottom)
        )
    }

    private var transportSection: some View {
        HStack(spacing: 8) {
            PadTransportButton(icon: "backward.end.fill", glow: Color(hex: "4CC9F0"), active: false) { store.skipToStart() }
            PadTransportButton(icon: store.playingBeatId == nil ? "play.fill" : "pause.fill", glow: Color(hex: "4CC9F0"), active: store.playingBeatId != nil) {
                store.toggleArrangement()
            }
            PadTransportButton(icon: "stop.fill", glow: Color(hex: "4CC9F0"), active: false) { store.stopTransport(rewind: true) }
            PadTransportButton(icon: "metronome.fill", glow: Color(hex: "4CC9F0"), active: store.clickOn) { store.toggleClick() }
            PadTransportButton(icon: store.isRecording ? "stop.circle.fill" : "record.circle", glow: Color(hex: "E63946"), active: store.isRecording) {
                store.toggleRecord()
            }
            Spacer()
            HStack(spacing: 8) {
                Text("\(store.bpm)")
                    .font(.system(size: 17, weight: .bold, design: .monospaced))
                Text("BPM")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))
                Button { store.nudgeTempo(-1) } label: {
                    Image(systemName: "minus").font(.system(size: 12, weight: .bold)).frame(width: 26, height: 26)
                        .background(Color(hex: "1D2126")).clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                Button { store.nudgeTempo(1) } label: {
                    Image(systemName: "plus").font(.system(size: 12, weight: .bold)).frame(width: 26, height: 26)
                        .background(Color(hex: "1D2126")).clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(hex: "0E1013"), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.08), lineWidth: 1))
        }
        .padding(.horizontal, 12)
    }

    private static let waveforms: [[CGFloat]] = [
        [0.12, 0.85, 0.55, 0.92, 0.45, 0.78, 0.35, 0.62, 0.28, 0.44, 0.22, 0.30, 0.16, 0.12],
        [0.18, 0.48, 0.95, 0.72, 0.88, 0.64, 0.76, 0.52, 0.60, 0.42, 0.36, 0.25, 0.18, 0.10],
        [0.08, 0.32, 0.98, 0.60, 0.82, 0.48, 0.65, 0.36, 0.42, 0.26, 0.20, 0.14, 0.10, 0.06],
        [0.06, 0.92, 0.28, 0.64, 0.22, 0.45, 0.18, 0.30, 0.14, 0.20, 0.10, 0.12, 0.08, 0.05],
        [0.06, 0.24, 0.72, 0.94, 0.54, 0.84, 0.44, 0.66, 0.34, 0.46, 0.26, 0.22, 0.14, 0.08],
        [0.12, 0.60, 0.96, 0.78, 0.90, 0.70, 0.82, 0.60, 0.64, 0.48, 0.38, 0.28, 0.18, 0.12],
        [0.08, 0.38, 0.96, 0.56, 0.76, 0.42, 0.58, 0.32, 0.38, 0.24, 0.18, 0.12, 0.08, 0.06],
        [0.16, 0.54, 0.86, 0.62, 0.90, 0.58, 0.82, 0.50, 0.72, 0.42, 0.58, 0.32, 0.22, 0.12]
    ]

    private func channelStrip(_ slot: Int) -> some View {
        let lane = store.padChannels[slot]
        let tint = Color(hex: colors[slot])
        return TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let age = context.date.timeIntervalSince(lane.peakedAt)
            let level = lane.mute ? 0 : lane.peak * max(0, 1 - age / 0.45) * lane.volume
            let decibels = level <= 0.001 ? -60.0 : min(0, 20 * log10(level))
            let meter = MeterState(left: decibels, right: decibels, rms: decibels, holdL: decibels, holdR: decibels, clipL: decibels >= -1, clipR: decibels >= -1)
            CompactSideStrip(
                title: "CH \(slot + 1)",
                name: lane.name,
                tint: tint,
                db: store.padDecibels(slot),
                meter: meter,
                muted: lane.mute,
                pan: lane.pan * 64,
                onClose: { showChannel = false },
                onMute: { store.togglePadMute(slot) },
                onDb: { store.setPadDecibels(slot, $0) },
                onPan: { store.setPadPan(slot, $0 / 64) }
            )
        }
    }

    private var knobRow: some View {
        HStack(spacing: 6) {
            ForEach(0..<8, id: \.self) { slot in
                PadArcKnob(index: slot + 1, decibels: Binding(get: { store.padDecibels(slot) }, set: { store.setPadDecibels(slot, $0); store.selectedPad = slot }), color: Color(hex: colors[slot]))
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: "0D0F12")).overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.07), lineWidth: 1)))
    }

    private var padTabBar: some View {
        let tabs: [(CoachTab, String)] = [
            (.coach, "gauge.with.dots.needle.67percent"),
            (.studio, "mic"),
            (.brands, "square.grid.2x2.fill"),
            (.season, "calendar"),
            (.release, "checkmark.shield"),
            (.gear, "slider.horizontal.3")
        ]
        return HStack {
            ForEach(tabs, id: \.0) { tab, icon in
                let selected = tab == .brands ? (store.tab == .brands || store.padFull) : store.tab == tab
                Button { store.open(tab) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: icon)
                            .font(.system(size: 16, weight: .semibold))
                        Text(tab.label)
                            .font(.system(size: 10, weight: selected ? .bold : .medium))
                    }
                    .foregroundStyle(selected ? Color(hex: "F4D58D") : .white.opacity(0.45))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(Color(hex: "0B0D10"))
    }

    private var padDeck: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            let columns = landscape ? 4 : 2
            let rows = landscape ? 2 : 4
            let gap: CGFloat = 12
            let width = max(36, (max(geo.size.width, 1) - gap * CGFloat(columns - 1)) / CGFloat(columns))
            let height = max(36, (max(geo.size.height, 1) - gap * CGFloat(rows - 1)) / CGFloat(rows))
            VStack(spacing: gap) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<columns, id: \.self) { column in
                            let slot = row * columns + column
                            if store.padChannels.indices.contains(slot) {
                            StudioPad(
                                title: store.padChannels[slot].name,
                                number: slot + 1,
                                tint: UIColor(Color(hex: colors[slot])),
                                selected: store.selectedPad == slot,
                                muted: store.padChannels[slot].mute,
                                pressed: pressedPad == slot
                            ) { velocity in
                                pressedPad = slot
                                store.playPad(slot: slot, velocity: velocity)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                    if pressedPad == slot { pressedPad = nil }
                                }
                            } onHold: {
                                padHoldSlot = slot
                            }
                            .frame(width: width, height: height)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func bankSheet(_ slot: Int) -> some View {
        let lane = store.padChannels[slot]
        return NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                DawLogoTitle(compact: false)
                Text("Pad \(slot + 1)  ·  \(lane.name)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
                Text("Tap a sound to hear it. Use loads that sound onto the pad and closes the bank.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(PadBank.allCases) { item in
                            bankSection(item, slot: slot)
                        }
                    }
                }
            }
            .padding(16)
            .background(Color.coachBG)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { bankSlot = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use") { useAudition(slot) }
                        .disabled(auditionSample == nil && auditionUser == nil && auditionName == nil)
                }
            }
        }
        .onAppear {
            openBanks.insert(bank)
            auditionID = lane.fileName ?? "name:\(lane.name)"
        }
        .foregroundStyle(.white)
        .fileImporter(isPresented: Binding(get: { store.importingPadSound }, set: { store.importingPadSound = $0 }), allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                store.importUserPadSounds(urls)
            }
        }
    }

    private func bankSection(_ item: PadBank, slot: Int) -> some View {
        let open = openBanks.contains(item)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                if open { openBanks.remove(item) } else { openBanks.insert(item) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: open ? "chevron.down" : "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 16)
                    Text(item.rawValue)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                    Spacer()
                    Text("\(sectionCount(item))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(Color.white.opacity(open ? 0.1 : 0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            if open {
                if item == .user {
                    Button { store.importingPadSound = true } label: {
                        Label("Add", systemImage: "plus")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(12)
                            .foregroundStyle(.black)
                            .background(Color.coachAmber, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                if sectionCount(item) == 0 {
                    Text(item == .user ? "Add sounds from your library." : "No sounds in this section yet.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.horizontal, 4)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                        if item == .user {
                            ForEach(store.userPadSounds) { sound in
                                userSoundCell(sound, slot: slot)
                            }
                        }
                        ForEach(item.samples) { sample in
                            soundCell(sample.name, selected: auditionID == sample.storedName) {
                                hearSample(slot, sample)
                            }
                        }
                        ForEach(item.sounds, id: \.self) { sound in
                            soundCell(sound, selected: auditionID == "name:\(sound)") {
                                hearNamed(slot, sound)
                            }
                        }
                    }
                }
            }
        }
    }

    private func sectionCount(_ item: PadBank) -> Int {
        if item == .user { return store.userPadSounds.count }
        return item.samples.count + item.sounds.count
    }

    private func hearSample(_ slot: Int, _ sample: PadSample) {
        auditionID = sample.storedName
        auditionSample = sample
        auditionUser = nil
        auditionName = nil
        store.previewPad(slot: slot, fileName: sample.storedName)
    }

    private func hearNamed(_ slot: Int, _ name: String) {
        auditionID = "name:\(name)"
        auditionSample = nil
        auditionUser = nil
        auditionName = name
        store.previewPad(slot: slot, fileName: nil)
    }

    private func hearUser(_ slot: Int, _ sound: UserPadSound) {
        auditionID = sound.fileName
        auditionSample = nil
        auditionUser = sound
        auditionName = nil
        store.previewPad(slot: slot, fileName: sound.fileName)
    }

    private func useAudition(_ slot: Int) {
        if let sample = auditionSample {
            store.assignSample(slot, sample)
        } else if let sound = auditionUser {
            store.assignUserPad(slot, sound)
        } else if let name = auditionName {
            store.assignPad(slot, name: name)
        } else {
            return
        }
        bankSlot = nil
    }

    private func userSoundCell(_ sound: UserPadSound, slot: Int) -> some View {
        let selected = auditionID == sound.fileName
        return HStack(spacing: 0) {
            Button {
                hearUser(slot, sound)
            } label: {
                Text(sound.name)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .foregroundStyle(selected ? Color.black : .white)
            }
            .buttonStyle(.plain)
            Button {
                store.deleteUserPadSound(sound)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(selected ? Color.black : Color.coachRose)
                    .padding(12)
            }
            .buttonStyle(.plain)
        }
        .background(selected ? Color.coachAmber : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func soundCell(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .foregroundStyle(selected ? Color.black : .white)
                .background(selected ? Color.coachAmber : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

}

private struct PadProjectMenu: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            DawLogoTitle(compact: false)
                .padding(.bottom, 6)
            option("New Project", "plus") {
                dismiss()
                if store.padSession { store.startPadMenu() } else { store.startNewFile() }
            }
            option("Save Project", "square.and.arrow.down") {
                store.saveNow()
                dismiss()
            }
            option("Export Project", "square.and.arrow.up") {
                dismiss()
                DispatchQueue.main.async { store.exportProject() }
            }
            option("Main Menu", "house") {
                dismiss()
                store.returnToMainMenu()
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RMC136CTheme.chassisBottom.ignoresSafeArea())
    }

    private func option(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 14)
                .padding(.horizontal, 16)
                .background(RMC136CTheme.wellDark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(RMC136CTheme.amberGlow.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct PadTempoSheet: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var taps: [Date] = []

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text("\(store.bpm)")
                    .font(.system(size: 64, weight: .heavy, design: .monospaced))
                    .foregroundStyle(RMC136CTheme.amberGlow)
                Text("BPM")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
                TextField("BPM", text: $draft)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 28, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(12)
                    .background(RMC136CTheme.wellDark, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Button("Set BPM") {
                    let digits = draft.filter(\.isNumber)
                    if let value = Int(digits) { store.setBPM(value) }
                    draft = "\(store.bpm)"
                }
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .buttonStyle(.plain)
                Button("Tap Tempo") { tap() }
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(RMC136CTheme.amberGlow, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .buttonStyle(.plain)
                Text("Hold the BPM readout on the pad to open this. Tap a steady pulse, or type a number from 40 to 300.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                Spacer(minLength: 0)
            }
            .padding(22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(RMC136CTheme.chassisBottom.ignoresSafeArea())
            .navigationTitle("BPM")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { draft = "\(store.bpm)" }
        }
        .preferredColorScheme(.dark)
    }

    private func tap() {
        let now = Date()
        taps.append(now)
        taps = taps.filter { now.timeIntervalSince($0) < 2.5 }
        guard taps.count >= 2 else { return }
        let intervals = zip(taps, taps.dropFirst()).map { $1.timeIntervalSince($0) }
        let average = intervals.reduce(0, +) / Double(intervals.count)
        guard average > 0.05 else { return }
        store.setBPM(Int((60 / average).rounded()))
        draft = "\(store.bpm)"
    }
}

private enum PianoLook {
    static let chassis = Color(hex: "05070C")
    static let panel = Color(hex: "0C1019")
    static let elevated = Color(hex: "121826")
    static let oled = Color(hex: "03060B")
    static let control = Color(hex: "161D2C")
    static let line = Color.white.opacity(0.09)
    static let text = Color(hex: "F1F5F9")
    static let muted = Color(hex: "7E8CA4")
    static let rec = Color(hex: "FF3B5C")
}

private struct PianoBank: Identifiable {
    var id: Int
    var code: String
    var name: String
    var shortName: String
    var category: String
    var accent: String
    var filter: Double
    var reverb: Double
    var attack: Double
    var license: String = ""
    var credit: String = ""
    var bankFile: String? = nil
    static let catalog: [PianoBank] = [
        .init(id: 1, code: "01", name: "Real Grand Piano", shortName: "Real Grand", category: "Piano", accent: "38F2FF", filter: 1, reverb: 0.24, attack: 0.90),
        .init(id: 2, code: "02", name: "Trap Horns", shortName: "Trap Horns", category: "Brass", accent: "FF7A2F", filter: 0.88, reverb: 0.32, attack: 0.78),
        .init(id: 3, code: "03", name: "Orchestral Violins", shortName: "Violins", category: "Strings", accent: "C084FC", filter: 0.82, reverb: 0.48, attack: 0.42),
        .init(id: 4, code: "04", name: "Studio Trumpets", shortName: "Trumpets", category: "Brass", accent: "FACC15", filter: 0.92, reverb: 0.28, attack: 0.85),
        .init(id: 5, code: "05", name: "Dark Trap Keys", shortName: "Trap Keys", category: "Keys", accent: "818CF8", filter: 0.55, reverb: 0.52, attack: 0.70),
        .init(id: 6, code: "06", name: "Trap Synth Lead", shortName: "Synth Lead", category: "Synth", accent: "F43F5E", filter: 0.90, reverb: 0.30, attack: 0.95),
        .init(id: 7, code: "07", name: "Crystal DX7", shortName: "Crystal DX7", category: "Keys", accent: "2DD4BF", filter: 0.96, reverb: 0.42, attack: 0.92),
        .init(id: 8, code: "08", name: "Moog Sub 808", shortName: "Sub 808", category: "Bass", accent: "FB7185", filter: 0.45, reverb: 0.08, attack: 0.98),
        .init(id: 9, code: "09", name: "Upright Piano KW", shortName: "Upright KW", category: "Sound Bank", accent: "E8D5A3", filter: 1, reverb: 0.22, attack: 0.9, license: "CC0", credit: "Upright Piano KW by FreePats. CC0 1.0.", bankFile: "UprightPianoKW.sf2"),
        .init(id: 10, code: "10", name: "YDP Grand Piano", shortName: "YDP Grand", category: "Sound Bank", accent: "F5E6C8", filter: 1, reverb: 0.3, attack: 0.9, license: "CC-BY 3.0", credit: "YDP Grand Piano soundfont by FreePats (roberto@zenvoid.org), built from Zenph Studios Yamaha Disklavier Pro samples for the OLPC sound library (Dr. Mikhail Krishtal and team). CC-BY 3.0. https://creativecommons.org/licenses/by/3.0/", bankFile: "YDPGrandPiano.sf2")
    ]
    static let categories = ["All", "Sound Bank", "Piano", "Brass", "Strings", "Keys", "Synth", "Bass"]
}

private struct SoundLicenseCredits: View {
    @Environment(\.dismiss) private var dismiss
    private var credits: [PianoBank] { PianoBank.catalog.filter { $0.credit.isEmpty == false } }

    var body: some View {
        NavigationStack {
            List {
                Section("Piano sound bank") {
                    ForEach(credits) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name).font(.headline)
                            Text(item.license).font(.caption.bold())
                            Text(item.credit).font(.footnote)
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section("RMPad sound bank") {
                    Text("Synthesizer percussion one-shots by FreePats (roberto@zenvoid.org), made with Yoshimi and Geonkick. CC0 1.0.")
                        .font(.footnote)
                }
                Section("Not included in this app") {
                    Text("Vital, Surge XT, Dexed, Spitfire LABS, and Decent Sampler stay on the device as Audio Units. They are not bundled in the app.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Sound & License Credits")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct SidewaysPiano: View {
    var body: some View {
        GeometryReader { geo in
            if geo.size.height > geo.size.width {
                PortraitPianoPage()
            } else {
                PianoPage()
            }
        }
        .background(PianoLook.chassis.ignoresSafeArea())
    }
}

struct PortraitPianoPage: View {
    @Environment(CoachStore.self) private var store
    @State private var syncPulse = false
    @State private var showCredits = false
    @State private var showMetro = false
    @State private var showChannel = false
    @State private var showBanks = true
    private var patch: PianoBank { PianoBank.catalog.first { $0.name == store.pianoPatch } ?? PianoBank.catalog[0] }
    private var accent: Color { Color(hex: patch.accent) }
    private var midiCount: Int {
        store.tracks.filter { $0.id == "trk-piano" || $0.id.hasPrefix("trk-inst-") }.reduce(0) { $0 + $1.clips.reduce(0) { $0 + $1.notes.count } }
    }
    private var beatLED: Int {
        let musical = max(0, store.playhead - 1)
        return Int(musical * 4) % 4
    }
    private var playing: Bool { store.playingBeatId != nil || store.isRecording || store.countingIn }

    var body: some View {
        ZStack(alignment: .topLeading) {
            GeometryReader { geo in
                let keyHeight = min(156, max(118, geo.size.height * 0.2))
                HStack(alignment: .top, spacing: 8) {
                    if showChannel {
                        pianoStrip
                            .frame(width: 132)
                            .frame(maxHeight: .infinity)
                    }
                    VStack(spacing: 8) {
                        topBar
                            .padding(.leading, 86)
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 9) {
                                transportCard
                                oled.frame(height: 132)
                                soundbank
                                macros
                            }
                        }
                        .layoutPriority(1)
                        keyboard
                            .frame(maxWidth: .infinity)
                            .frame(height: keyHeight)
                    }
                }
            }
            pianoBackButton
                .padding(.leading, 8)
                .padding(.top, 4)
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PianoLook.chassis)
        .onAppear { store.ensurePianoTrack() }
        .sheet(isPresented: $showCredits) { SoundLicenseCredits() }
        .sheet(isPresented: $showMetro) { MetroSheet { showMetro = false } }
    }

    private var pianoBackButton: some View {
        Button { store.closePianoScreen() } label: {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                Text(store.padSession || store.pianoFromPad ? "RMPad" : "Back")
            }
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .foregroundStyle(.black)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.coachAmber, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { store.showPadArrangement.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: store.showPadArrangement ? "chevron.down" : "chevron.right")
                    Text("RMArrangement")
                }
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(store.showPadArrangement ? .black : PianoLook.text)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(store.showPadArrangement ? Color.coachAmber : PianoLook.elevated, in: Capsule())
                .overlay(Capsule().stroke(PianoLook.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
            Spacer()
            HStack(spacing: 5) {
                Circle().fill(accent).frame(width: 6, height: 6).shadow(color: accent, radius: 4)
                Text("AUDIO • PIANO")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(PianoLook.panel, in: Capsule())
            .overlay(Capsule().stroke(PianoLook.line, lineWidth: 1))
            Spacer()
            Text("\(midiCount) MIDI")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(accent.opacity(0.14), in: Capsule())
            Button { store.closePianoToArrangement() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PianoLook.text)
                    .frame(width: 28, height: 28)
                    .background(PianoLook.elevated, in: Circle())
                    .overlay(Circle().stroke(PianoLook.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var transportCard: some View {
        VStack(spacing: 9) {
            HStack {
                HStack(spacing: 5) {
                    Circle()
                        .fill(store.isRecording || store.countingIn ? PianoLook.rec : (playing ? accent : PianoLook.muted))
                        .frame(width: 6, height: 6)
                    Text(store.isRecording || store.countingIn ? "REC" : (playing ? "PLAY" : "IDLE"))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(store.isRecording || store.countingIn ? PianoLook.rec : PianoLook.muted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PianoLook.control, in: Capsule())
                .overlay(Capsule().stroke(PianoLook.line, lineWidth: 1))
                Spacer()
                HStack(spacing: 7) {
                    Text(CoachFormat.barClock(store.playhead, bars: store.songBars))
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(PianoLook.text)
                    HStack(spacing: 4) {
                        ForEach(0..<4, id: \.self) { beat in
                            Circle()
                                .fill(playing && beatLED == beat ? accent : Color.white.opacity(0.16))
                                .frame(width: 5, height: 5)
                        }
                    }
                }
                Spacer()
                HStack(spacing: 8) {
                    Button { store.nudgeTempo(-1) } label: { Image(systemName: "minus").font(.system(size: 10, weight: .bold)) }
                    VStack(spacing: 0) {
                        Text("\(store.bpm)").font(.system(size: 12, weight: .bold, design: .monospaced))
                        Text("BPM").font(.system(size: 7.5, weight: .bold, design: .monospaced)).foregroundStyle(PianoLook.muted)
                    }
                    Button { store.nudgeTempo(1) } label: { Image(systemName: "plus").font(.system(size: 10, weight: .bold)) }
                }
                .foregroundStyle(PianoLook.text)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(PianoLook.control, in: Capsule())
                .overlay(Capsule().stroke(PianoLook.line, lineWidth: 1))
            }
            HStack(spacing: 7) {
                box("backward.end.fill", on: false) { store.stopTransport(rewind: true) }
                box(store.playingBeatId == nil ? "play.fill" : "pause.fill", on: store.playingBeatId != nil && store.isRecording == false, tint: accent) {
                    store.toggleArrangement()
                }
                box("circle.fill", on: store.isRecording, tint: PianoLook.rec) { store.toggleRecord() }
                box("repeat", on: store.loopOn, tint: accent) { store.loopOn.toggle() }
                    .contextMenu {
                        Button("4 Bar Loop") { store.setLoopLength(4) }
                        Button("8 Bar Loop") { store.setLoopLength(8) }
                        Button(store.loopOn ? "Loop Off" : "Loop On") { store.loopOn.toggle() }
                    }
                box("metronome.fill", on: store.clickOn, tint: accent) { showMetro = true }
                octaveTransport
                Button { store.previewPianoPhrase() } label: {
                    Text("DEMO")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(PianoLook.muted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(PianoLook.control, in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(PianoLook.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            if store.countIn > 0 {
                Text("COUNT \(store.countInReadout)")
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(6)
                    .background(Color(hex: "FACC15"), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(10)
        .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(PianoLook.line, lineWidth: 1))
    }

    private var oled: some View {
        VStack(spacing: 6) {
            HStack(spacing: 7) {
                Text(patch.category.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(accent.opacity(0.14), in: Capsule())
                    .overlay(Capsule().stroke(accent.opacity(0.45), lineWidth: 0.9))
                Text("#\(patch.code)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(PianoLook.muted)
                Text(patch.name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PianoLook.text)
                    .lineLimit(1)
                Spacer()
                HStack(spacing: 4) {
                    Circle().fill(accent).frame(width: 5, height: 5)
                    Text("SYNCED").font(.system(size: 9, weight: .bold, design: .monospaced))
                }
                .foregroundStyle(accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(accent.opacity(syncPulse ? 0.35 : 0.14), in: Capsule())
                .overlay(Capsule().stroke(accent.opacity(0.45), lineWidth: 0.9))
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showChannel.toggle() }
                } label: {
                    Text("CH")
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .foregroundStyle(showChannel ? .black : accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(showChannel ? accent : accent.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            ZStack(alignment: .topTrailing) {
                PianoOLEDTrace(accent: accent, attack: patch.attack, live: store.pianoHeld > 0)
                Text(store.pianoHeld == 0 ? "IDLE • ADSR" : "LIVE • ADSR")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent.opacity(0.75))
                    .padding(7)
            }
            .background(PianoLook.oled)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(syncPulse ? 0.85 : 0.25), lineWidth: 1))
            HStack(spacing: 8) {
                Text(noteReadout)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                Text("V:\(store.pianoHeld)")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PianoLook.muted)
                Text("OCT C\(store.pianoOctave)–F\(store.pianoOctave + 1)")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PianoLook.muted)
                Spacer()
                meter("ATK", patch.attack)
                meter("FLT", store.pianoFilter)
                meter("SPC", store.pianoReverb)
            }
        }
        .padding(10)
        .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(PianoLook.line, lineWidth: 1))
    }

    private var noteReadout: String {
        guard let midi = store.pianoLastMidi, store.pianoHeld > 0 else { return "READY • — Hz" }
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let hz = 440 * pow(2, (Double(midi) - 69) / 12)
        return String(format: "%@%d • %.0f Hz", names[((midi % 12) + 12) % 12], midi / 12 - 1, hz)
    }

    private var pianoStrip: some View {
        let track = store.tracks.first { $0.id == "trk-piano" }
        return CompactSideStrip(
            title: "PIANO",
            name: track?.name ?? store.pianoPatch,
            tint: accent,
            db: track?.faderDb ?? 0,
            meter: store.stripMeters["trk-piano"] ?? MeterState(),
            muted: track?.mute == true,
            pan: track?.pan ?? 0,
            onClose: { showChannel = false },
            onMute: { store.toggleArrangementMute("trk-piano") },
            onDb: { store.setTrackDecibels("trk-piano", $0) },
            onPan: { value in store.updateTrack("trk-piano") { $0.pan = value } }
        )
    }

    private var soundbank: some View {
        let shown = PianoBank.catalog.filter { store.pianoCategory == "All" || $0.category == store.pianoCategory }
        return VStack(spacing: 8) {
            if showBanks == false {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showBanks = true }
                } label: {
                    Label("Sound Bank", systemImage: "music.note.list")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            if showBanks {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showBanks = false }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(PianoLook.text)
                        .frame(width: 26, height: 26)
                        .background(PianoLook.control, in: Circle())
                }
                .buttonStyle(.plain)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(PianoBank.categories, id: \.self) { name in
                            let on = store.pianoCategory == name
                            Button { store.pianoCategory = name } label: {
                                Text(name)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(on ? accent : PianoLook.muted)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(on ? accent.opacity(0.14) : PianoLook.control, in: Capsule())
                                    .overlay(Capsule().stroke(on ? accent : PianoLook.line, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Button { showCredits = true } label: {
                    Text("Credits")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(accent.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
                Button {
                    store.playPiano(midi: (store.pianoOctave + 1) * 12 + 12, velocity: 0.55)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 30, height: 26)
                        .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(accent.opacity(0.6), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(shown) { item in
                    let on = store.pianoPatch == item.name
                    Button {
                        store.pianoPatch = item.name
                        store.pianoFilter = item.filter
                        store.pianoReverb = item.reverb
                        syncPulse = true
                        store.playPiano(midi: (store.pianoOctave + 1) * 12 + 12, velocity: 0.5)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { syncPulse = false }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(item.license.isEmpty ? "#\(item.code)" : item.license)
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(on ? accent : PianoLook.muted)
                                    .lineLimit(1)
                                Spacer()
                                Circle().fill(Color(hex: item.accent)).frame(width: 6, height: 6)
                            }
                            Text(item.shortName)
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(PianoLook.text)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(8)
                        .frame(height: 54)
                        .background(on ? accent.opacity(0.12) : PianoLook.elevated, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? accent : PianoLook.line, lineWidth: on ? 1.3 : 0.8))
                    }
                    .buttonStyle(.plain)
                }
            }
            }
        }
        .padding(10)
        .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(PianoLook.line, lineWidth: 1))
    }

    private var macros: some View {
        VStack(spacing: 8) {
            HStack {
                HStack(spacing: 10) {
                    Button { store.nudgeOctave(-1) } label: {
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                    }
                    HStack(spacing: 4) {
                        Text("OCT").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(PianoLook.muted)
                        Text("C\(store.pianoOctave)").font(.system(size: 11, weight: .bold, design: .monospaced))
                    }
                    Button { store.nudgeOctave(1) } label: {
                        Image(systemName: "chevron.up").font(.system(size: 11, weight: .bold))
                    }
                }
                .foregroundStyle(PianoLook.text)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(PianoLook.control, in: Capsule())
                .overlay(Capsule().stroke(PianoLook.line, lineWidth: 1))
                Spacer()
                pill("SUS", store.pianoSustain) { store.pianoSustain.toggle() }
                pill("LBL", store.pianoLabels) { store.pianoLabels.toggle() }
            }
            HStack(spacing: 12) {
                slider("FILTER CUTOFF", value: store.pianoFilter) { store.pianoFilter = $0 }
                slider("REVERB SPACE", value: store.pianoReverb) { store.pianoReverb = $0 }
            }
        }
        .padding(10)
        .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(PianoLook.line, lineWidth: 1))
    }

    private var keyboard: some View {
        PianoKeyboard(octave: store.pianoOctave, span: 17, showLabels: store.pianoLabels) { midi, velocity in
            store.playPiano(midi: midi, velocity: velocity)
        } onRelease: { midi in
            store.releasePiano(midi: midi)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent.opacity(0.35), lineWidth: 1))
    }

    private var octaveTransport: some View {
        HStack(spacing: 0) {
            Button { store.nudgeOctave(-1) } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 30, height: 32)
            }
            .buttonStyle(.plain)
            Text("C\(store.pianoOctave)")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .frame(minWidth: 26)
            Button { store.nudgeOctave(1) } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 30, height: 32)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(PianoLook.text)
        .background(PianoLook.control, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(PianoLook.line, lineWidth: 1))
    }

    private func box(_ icon: String, on: Bool, tint: Color = PianoLook.text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(on ? tint : PianoLook.muted)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(on ? tint.opacity(0.14) : PianoLook.control, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(on ? tint : PianoLook.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func pill(_ title: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(on ? accent : PianoLook.muted)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(on ? accent.opacity(0.14) : PianoLook.control, in: Capsule())
                .overlay(Capsule().stroke(on ? accent : PianoLook.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func meter(_ label: String, _ value: Double) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                .foregroundStyle(PianoLook.muted)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12)).frame(width: 24, height: 3.5)
                Capsule().fill(accent).frame(width: max(2, 24 * value), height: 3.5)
            }
        }
    }

    private func slider(_ title: String, value: Double, set: @escaping (Double) -> Void) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(PianoLook.muted)
                Spacer()
                Text("\(Int(value * 100))%")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
            }
            Slider(value: Binding(get: { value }, set: set), in: 0...1)
                .tint(accent)
                .controlSize(.mini)
        }
    }
}

struct PianoPage: View {
    @Environment(CoachStore.self) private var store
    @State private var pitchWheel = 0.5
    @State private var modWheel = 0.14
    @State private var showCredits = false
    @State private var showMetro = false
    @State private var showChannel = false
    @State private var showBanks = true
    private var patch: PianoBank { PianoBank.catalog.first { $0.name == store.pianoPatch } ?? PianoBank.catalog[0] }
    private var accent: Color { Color(hex: patch.accent) }
    private var playing: Bool { store.playingBeatId != nil }
    private var beatLED: Int { Int(max(0, store.playhead - 1) * 4) % 4 }
    private var midiCount: Int {
        store.tracks.filter { $0.id == "trk-piano" || $0.id.hasPrefix("trk-inst-") }.reduce(0) { $0 + $1.clips.reduce(0) { $0 + $1.notes.count } }
    }
    private var laneOrigin: Double { floor(max(0, store.playhead - 1) / 4) * 4 + 1 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            HStack(alignment: .top, spacing: 8) {
            if showChannel {
                widePianoStrip
                    .frame(width: 132)
                    .frame(maxHeight: .infinity)
            }
            VStack(spacing: 7) {
                wideTransport
                    .padding(.leading, 86)
                HStack(spacing: 8) {
                    wideOLED.frame(maxWidth: .infinity)
                    wideBanks.frame(maxWidth: .infinity)
                    wideLane.frame(maxWidth: .infinity)
                }
                .frame(maxHeight: 132)
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        WideWheel(value: $pitchWheel, spring: true)
                        WideWheel(value: $modWheel, spring: false)
                    }
                    .padding(6)
                    .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(PianoLook.line, lineWidth: 1))
                    PianoKeyboard(octave: store.pianoOctave, span: 24, showLabels: store.pianoLabels) { midi, velocity in
                        store.playPiano(midi: midi, velocity: velocity)
                    } onRelease: { midi in
                        store.releasePiano(midi: midi)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.8), lineWidth: 1.2))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(1)
            }
            }
            pianoReturnButton
                .padding(.leading, 8)
                .padding(.top, 6)
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PianoLook.chassis)
        .onAppear { store.ensurePianoTrack() }
        .sheet(isPresented: $showCredits) { SoundLicenseCredits() }
        .sheet(isPresented: $showMetro) { MetroSheet { showMetro = false } }
    }

    private var pianoReturnButton: some View {
        Button { store.closePianoScreen() } label: {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                Text(store.padSession || store.pianoFromPad ? "RMPad" : "Back")
            }
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .foregroundStyle(.black)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.coachAmber, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var wideTransport: some View {
        ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { store.showPadArrangement.toggle() }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: store.showPadArrangement ? "chevron.down" : "chevron.right")
                    Text("Arr")
                }
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(store.showPadArrangement ? .black : PianoLook.text)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(store.showPadArrangement ? Color.coachAmber : PianoLook.elevated, in: Capsule())
            }
            .buttonStyle(.plain)
            Button { store.closePianoToArrangement() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            HStack(spacing: 7) {
                Circle().fill(accent).frame(width: 6, height: 6).shadow(color: accent, radius: 4)
                Text(patch.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Text("\(midiCount) MIDI")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(accent.opacity(0.14), in: Capsule())
            }
            .foregroundStyle(PianoLook.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(PianoLook.panel, in: Capsule())
            .overlay(Capsule().stroke(PianoLook.line, lineWidth: 1))
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                wideBtn("backward.end.fill", on: false) { store.stopTransport(rewind: true) }
                wideBtn(playing ? "pause.fill" : "play.fill", on: playing) { store.toggleArrangement() }
                wideBtn("circle.fill", on: store.isRecording, tint: PianoLook.rec) { store.toggleRecord() }
                wideBtn("repeat", on: store.loopOn) { store.loopOn.toggle() }
                    .contextMenu {
                        Button("4 Bar Loop") { store.setLoopLength(4) }
                        Button("8 Bar Loop") { store.setLoopLength(8) }
                        Button(store.loopOn ? "Loop Off" : "Loop On") { store.loopOn.toggle() }
                    }
                wideBtn("metronome.fill", on: store.clickOn) { showMetro = true }
                wideBtn("chevron.down", on: false) { store.nudgeOctave(-1) }
                wideBtn("chevron.up", on: false) { store.nudgeOctave(1) }
                Button { store.cycleQuantize() } label: {
                    Text("Q:\(store.quantizeLabel)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(store.quantizeDivision == nil ? PianoLook.muted : accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(PianoLook.control, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(store.quantizeDivision == nil ? PianoLook.line : accent.opacity(0.65), lineWidth: 1))
                }
                .buttonStyle(.plain)
                HStack(spacing: 6) {
                    Text(CoachFormat.barClock(store.playhead, bars: store.songBars))
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    HStack(spacing: 2.5) {
                        ForEach(0..<4, id: \.self) { beat in
                            Circle().fill(playing && beatLED == beat ? accent : Color.white.opacity(0.16)).frame(width: 4, height: 4)
                        }
                    }
                }
                .foregroundStyle(PianoLook.text)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(PianoLook.oled, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(PianoLook.line, lineWidth: 1))
                HStack(spacing: 6) {
                    Button { store.nudgeTempo(-1) } label: { Image(systemName: "minus").font(.system(size: 9, weight: .bold)) }
                    Text("\(store.bpm)").font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    Button { store.nudgeTempo(1) } label: { Image(systemName: "plus").font(.system(size: 9, weight: .bold)) }
                }
                .foregroundStyle(PianoLook.text)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(PianoLook.control, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(PianoLook.line, lineWidth: 1))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(PianoLook.line, lineWidth: 1))
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                Button { store.nudgeOctave(-1) } label: { Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)) }
                Text("C\(store.pianoOctave)-C\(store.pianoOctave + 2)")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                Button { store.nudgeOctave(1) } label: { Image(systemName: "chevron.up").font(.system(size: 9, weight: .bold)) }
                widePill("SUS", store.pianoSustain) { store.pianoSustain.toggle() }
                widePill("LBL", store.pianoLabels) { store.pianoLabels.toggle() }
            }
            .foregroundStyle(PianoLook.text)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(PianoLook.line, lineWidth: 1))
        }
        }
    }

    private var wideOLED: some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Text(patch.category.uppercased())
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(accent.opacity(0.14), in: Capsule())
                Text("#\(patch.code)").font(.system(size: 9.5, weight: .bold, design: .monospaced)).foregroundStyle(PianoLook.muted)
                Text(patch.name).font(.system(size: 11, weight: .bold)).lineLimit(1)
                Spacer(minLength: 2)
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showChannel.toggle() }
                } label: {
                    Text("CH")
                        .font(.system(size: 8, weight: .heavy, design: .monospaced))
                        .foregroundStyle(showChannel ? .black : accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(showChannel ? accent : accent.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
                Text("SYNCED").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(accent)
            }
            .foregroundStyle(PianoLook.text)
            PianoOLEDTrace(accent: accent, attack: patch.attack, live: store.pianoHeld > 0)
                .background(PianoLook.oled)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .topTrailing) {
                    Text(store.pianoHeld == 0 ? "IDLE • ADSR" : "LIVE • ADSR")
                        .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(PianoLook.muted)
                        .padding(6)
                }
            HStack {
                Text(store.pianoHeld > 0 ? "LIVE" : "READY • — Hz")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                Spacer()
                Text("FLT \(Int(store.pianoFilter * 100))%").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(PianoLook.muted)
                Text("SPC \(Int(store.pianoReverb * 100))%").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(PianoLook.muted)
            }
        }
        .padding(8)
        .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(PianoLook.line, lineWidth: 1))
    }

    private var widePianoStrip: some View {
        let track = store.tracks.first { $0.id == "trk-piano" }
        return CompactSideStrip(
            title: "PIANO",
            name: track?.name ?? store.pianoPatch,
            tint: accent,
            db: track?.faderDb ?? 0,
            meter: store.stripMeters["trk-piano"] ?? MeterState(),
            muted: track?.mute == true,
            pan: track?.pan ?? 0,
            onClose: { showChannel = false },
            onMute: { store.toggleArrangementMute("trk-piano") },
            onDb: { store.setTrackDecibels("trk-piano", $0) },
            onPan: { value in store.updateTrack("trk-piano") { $0.pan = value } }
        )
    }

    private var wideBanks: some View {
        let shown = PianoBank.catalog.filter { store.pianoCategory == "All" || $0.category == store.pianoCategory }
        return VStack(spacing: 6) {
            HStack(spacing: 4) {
                Text("BANK")
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .foregroundStyle(PianoLook.muted)
                Spacer(minLength: 0)
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showBanks.toggle() }
                } label: {
                    Image(systemName: showBanks ? "xmark" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(PianoLook.text)
                        .frame(width: 22, height: 22)
                        .background(PianoLook.control, in: Circle())
                }
                .buttonStyle(.plain)
            }
            if showBanks {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(PianoBank.categories, id: \.self) { name in
                        let on = store.pianoCategory == name
                        Button { store.pianoCategory = name } label: {
                            Text(name)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(on ? .black : PianoLook.muted)
                                .padding(.horizontal, 7.5)
                                .padding(.vertical, 3.5)
                                .background(on ? PianoLook.text : PianoLook.control, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Button { showCredits = true } label: {
                        Text("Credits")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 3.5)
                            .background(PianoLook.text, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                ForEach(shown) { item in
                    let on = store.pianoPatch == item.name
                    Button {
                        store.pianoPatch = item.name
                        store.pianoFilter = item.filter
                        store.pianoReverb = item.reverb
                        store.playPiano(midi: (store.pianoOctave + 1) * 12 + 12, velocity: 0.5)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.license.isEmpty ? "#\(item.code)" : item.license)
                                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                Circle().fill(Color(hex: item.accent)).frame(width: 5.5, height: 5.5)
                            }
                            Text(item.shortName).font(.system(size: 8.5, weight: .bold)).lineLimit(2)
                        }
                        .foregroundStyle(on ? PianoLook.text : PianoLook.muted)
                        .padding(6)
                        .frame(height: 52, alignment: .leading)
                        .background(on ? accent.opacity(0.22) : PianoLook.elevated, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? accent : PianoLook.line, lineWidth: on ? 1.2 : 0.8))
                    }
                    .buttonStyle(.plain)
                }
            }
            }
        }
        .padding(8)
        .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(PianoLook.line, lineWidth: 1))
    }

    private var wideLane: some View {
        VStack(spacing: 5) {
            wideSlider("FILTER CUTOFF", store.pianoFilter) { store.pianoFilter = $0 }
            wideSlider("REVERB MIX", store.pianoReverb) { store.pianoReverb = $0 }
            HStack {
                Text("4-BAR MIDI  ·  \(store.quantizeLabel)  ·  \(store.bpm) BPM")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(PianoLook.muted)
                Spacer()
                Button("Clear") { store.clearPianoLane() }
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(PianoLook.muted)
            }
            GeometryReader { geo in
                let barW = geo.size.width / 4
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 7).fill(PianoLook.oled)
                    ForEach(0..<4, id: \.self) { bar in
                        Text("\(Int(laneOrigin) - 1 + bar)")
                            .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(PianoLook.muted)
                            .frame(width: barW, alignment: .leading)
                            .offset(x: CGFloat(bar) * barW, y: 2)
                    }
                    PianoLaneHits(origin: laneOrigin, span: 4)
                        .padding(.top, 12)
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: 1.5, height: geo.size.height)
                        .offset(x: CGFloat(store.playhead - laneOrigin) * barW)
                }
            }
        }
        .padding(8)
        .background(PianoLook.panel, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(PianoLook.line, lineWidth: 1))
    }

    private func wideBtn(_ icon: String, on: Bool, tint: Color = PianoLook.text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(on ? tint : PianoLook.muted)
                .frame(width: 24, height: 24)
                .background(on ? tint.opacity(0.16) : PianoLook.control, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(on ? tint : PianoLook.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func widePill(_ title: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(on ? accent : PianoLook.muted)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(on ? accent.opacity(0.14) : PianoLook.control, in: Capsule())
                .overlay(Capsule().stroke(on ? accent : PianoLook.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func wideSlider(_ title: String, _ value: Double, set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(PianoLook.muted).frame(width: 86, alignment: .leading)
            Slider(value: Binding(get: { value }, set: set), in: 0...1).tint(accent)
            Text("\(Int(value * 100))%").font(.system(size: 8.5, weight: .bold, design: .monospaced)).foregroundStyle(accent).frame(width: 32, alignment: .trailing)
        }
    }
}

private struct WideWheel: View {
    @Binding var value: Double
    var spring: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(PianoLook.oled).overlay(RoundedRectangle(cornerRadius: 6).stroke(PianoLook.line, lineWidth: 1))
                RoundedRectangle(cornerRadius: 3)
                    .fill(PianoLook.control)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(hex: "38F2FF"), lineWidth: 1.2))
                    .frame(width: geo.size.width - 6, height: 11)
                    .position(x: geo.size.width / 2, y: max(8, min(geo.size.height - 8, (1 - value) * geo.size.height)))
            }
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                value = 1 - min(1, max(0, drag.location.y / max(1, geo.size.height)))
            }.onEnded { _ in
                if spring { value = 0.5 }
            })
        }
        .frame(width: 24)
    }
}

private struct PianoOLEDTrace: View {
    var accent: Color
    var attack: Double
    var live: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { ctx, size in
                draw(ctx, size, time: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize, time: Double) {
        for row in 1..<4 {
            let y = size.height * CGFloat(row) / 4
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            ctx.stroke(path, with: .color(accent.opacity(0.08)), lineWidth: 0.7)
        }
        let base = size.height - 6
        let top = size.height * 0.45
        let atkX = size.width * (0.62 + (1 - attack) * 0.08)
        let susY = base - (base - top) * 0.58
        var adsr = Path()
        adsr.move(to: CGPoint(x: size.width * 0.60, y: base))
        adsr.addLine(to: CGPoint(x: atkX, y: top))
        adsr.addLine(to: CGPoint(x: atkX + 18, y: susY))
        adsr.addLine(to: CGPoint(x: size.width * 0.86, y: susY))
        adsr.addLine(to: CGPoint(x: size.width * 0.96, y: base))
        ctx.stroke(adsr, with: .color(accent.opacity(0.45)), lineWidth: 1.3)
        var wave = Path()
        let mid = size.height * 0.52
        let count = 64
        for index in 0..<count {
            let x = size.width * CGFloat(index) / CGFloat(count - 1)
            let norm = Double(index) / Double(count - 1)
            let amp = live ? sin(norm * .pi * 8 - time * 10) * 18 : sin(norm * .pi * 3.2 - time * 2.2) * sin(norm * .pi) * 15
            let y = mid + CGFloat(amp)
            if index == 0 { wave.move(to: CGPoint(x: x, y: y)) } else { wave.addLine(to: CGPoint(x: x, y: y)) }
        }
        ctx.stroke(wave, with: .color(accent.opacity(0.30)), lineWidth: 5.5)
        ctx.stroke(wave, with: .color(accent), lineWidth: 2)
    }
}

private struct PianoKeyboard: UIViewRepresentable {
    var octave: Int
    var span: Int
    var showLabels: Bool
    var onPress: (Int, Float) -> Void
    var onRelease: (Int) -> Void

    func makeUIView(context: Context) -> PianoKeybed {
        let view = PianoKeybed()
        view.onPress = onPress
        view.onRelease = onRelease
        return view
    }

    func updateUIView(_ uiView: PianoKeybed, context: Context) {
        uiView.octave = octave
        uiView.span = span
        uiView.showLabels = showLabels
        uiView.onPress = onPress
        uiView.onRelease = onRelease
        uiView.setNeedsDisplay()
    }
}

private final class PianoKeybed: UIView {
    var octave = 4
    var span = 17
    var showLabels = true
    var onPress: ((Int, Float) -> Void)?
    var onRelease: ((Int) -> Void)?
    private var touchNotes: [ObjectIdentifier: Int] = [:]
    private var heldNotes = Set<Int>()
    private var whites: [Int] { [0, 2, 4, 5, 7, 9, 11, 12, 14, 16, 17, 19, 21, 23, 24].filter { $0 <= span } }
    private var blacks: [(semi: Int, after: Int)] {
        [(1, 0), (3, 1), (6, 3), (8, 4), (10, 5), (13, 7), (15, 8), (18, 10), (20, 11), (22, 12)].filter { $0.semi <= span }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = UIColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 1)
        layer.cornerRadius = 16
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ rect: CGRect) {
        let width = rect.width / CGFloat(max(whites.count, 1))
        let base = (octave + 1) * 12
        for index in whites.indices {
            let midi = base + whites[index]
            let down = heldNotes.contains(midi)
            let drop: CGFloat = down ? 8 : 0
            let frame = CGRect(x: CGFloat(index) * width + 1, y: 8 + drop, width: width - 2, height: rect.height - 16 - drop)
            let path = UIBezierPath(roundedRect: frame, cornerRadius: 6)
            (down ? UIColor(white: 0.76, alpha: 1) : UIColor.white).setFill()
            path.fill()
            if down {
                UIColor(white: 0.58, alpha: 1).setStroke()
                path.lineWidth = 1
                path.stroke()
            }
            let note = ["C", "D", "E", "F", "G", "A", "B"][index % 7]
            let label = NSString(string: showLabels ? (note == "C" ? "C\(midi / 12 - 1)" : note) : (note == "C" ? "C\(midi / 12 - 1)" : ""))
            label.draw(at: CGPoint(x: frame.midX - 10, y: frame.maxY - 22), withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 10, weight: .bold), .foregroundColor: down ? UIColor.black : UIColor.darkGray])
        }
        let blackWidth = width * 0.62
        for key in blacks {
            let midi = base + key.semi
            let down = heldNotes.contains(midi)
            let drop: CGFloat = down ? 5 : 0
            let x = CGFloat(key.after + 1) * width - blackWidth / 2
            let frame = CGRect(x: x, y: 8 + drop, width: blackWidth, height: max(12, rect.height * 0.58 - drop))
            (down ? UIColor(white: 0.34, alpha: 1) : UIColor(white: 0.08, alpha: 1)).setFill()
            let path = UIBezierPath(roundedRect: frame, cornerRadius: 4)
            path.fill()
            if down {
                UIColor(white: 0.55, alpha: 1).setStroke()
                path.lineWidth = 1
                path.stroke()
            }
        }
    }

    private func midi(at point: CGPoint) -> Int? {
        let width = bounds.width / CGFloat(whites.count)
        let base = (octave + 1) * 12
        if point.y < bounds.height * 0.62 {
            let blackWidth = width * 0.62
            for key in blacks {
                let x = CGFloat(key.after + 1) * width - blackWidth / 2
                let frame = CGRect(x: x, y: 8, width: blackWidth, height: bounds.height * 0.58)
                if frame.contains(point) { return base + key.semi }
            }
        }
        let index = min(whites.count - 1, max(0, Int(point.x / width)))
        return base + whites[index]
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let midi = midi(at: touch.location(in: self)) else { continue }
            let y = touch.location(in: self).y / max(1, bounds.height)
            touchNotes[ObjectIdentifier(touch)] = midi
            heldNotes.insert(midi)
            onPress?(midi, max(0.35, min(1, Float(y))))
        }
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            let next = midi(at: touch.location(in: self))
            let previous = touchNotes[id]
            guard next != previous else { continue }
            if let previous {
                touchNotes[id] = nil
                if touchNotes.values.contains(previous) == false { heldNotes.remove(previous) }
                onRelease?(previous)
            }
            touchNotes[id] = next
            if let next {
                heldNotes.insert(next)
                let y = touch.location(in: self).y / max(1, bounds.height)
                onPress?(next, max(0.35, min(1, Float(y))))
            }
        }
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        end(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        end(touches)
    }

    private func end(_ touches: Set<UITouch>) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            if let midi = touchNotes[id] {
                touchNotes[id] = nil
                if touchNotes.values.contains(midi) == false { heldNotes.remove(midi) }
                onRelease?(midi)
            }
        }
        setNeedsDisplay()
    }
}

/// Full RMPad step page. The grid is one canvas, so the playhead does not rebuild a cell for every step.
struct PadStepSequencer: View {
    @Environment(CoachStore.self) private var store
    @State private var barDraft = "8"
    private let colors = ["E68A3E", "D94343", "8E5CE6", "3B7DDD", "38A3D1", "3CC4A8", "44BD66", "E5B84B"]

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            timingBar
            SeqGridBoard(colors: colors)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: "07080A").ignoresSafeArea())
        .onAppear {
            store.ensureSeqGrid()
            barDraft = "\(store.seqBars)"
        }
    }

    private var toolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    store.showSequencer = false
                } label: {
                    Label("Pads", systemImage: "square.grid.2x2.fill")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color(hex: "FACC15"), in: Capsule())
                }
                .buttonStyle(.plain)
                SeqPlayButton()
                Button { store.stopTransport(rewind: true) } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 32)
                        .background(Color(hex: "1C1F26"), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                SeqBarReadout()
                HStack(spacing: 4) {
                    Button { store.nudgeTempo(-1) } label: {
                        Image(systemName: "minus").font(.system(size: 11, weight: .bold)).frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    VStack(spacing: 0) {
                        Text("\(store.bpm)")
                            .font(.system(size: 14, weight: .heavy, design: .monospaced))
                        Text("BPM")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .frame(minWidth: 36)
                    Button { store.nudgeTempo(1) } label: {
                        Image(systemName: "plus").font(.system(size: 11, weight: .bold)).frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(Color(hex: "1C1F26"), in: Capsule())
                Text("\(store.seqBars) BAR LOOP")
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color(hex: "FACC15"))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color(hex: "14161A"))
    }

    private var timingBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Text("STEP")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                ForEach([1, 2, 4, 8], id: \.self) { division in
                    let title = division == 1 ? "1/4" : division == 2 ? "1/8" : division == 4 ? "1/16" : "1/32"
                    Button(title) { store.setSeqDivision(division) }
                        .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        .foregroundStyle(store.seqStepsPerBeat == division ? .black : .white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(store.seqStepsPerBeat == division ? Color(hex: "22C55E") : Color(hex: "1C1F26"), in: Capsule())
                        .buttonStyle(.plain)
                }
                Text("BARS")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                Button("-") {
                    store.setSeqBars(store.seqBars - 1)
                    barDraft = "\(store.seqBars)"
                }
                .font(.system(size: 14, weight: .heavy, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color(hex: "14161A"), in: Circle())
                .buttonStyle(.plain)
                TextField("8", text: $barDraft)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 14, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color(hex: "FACC15"))
                    .frame(width: 48, height: 28)
                    .background(Color(hex: "14161A"), in: RoundedRectangle(cornerRadius: 8))
                    .onSubmit { commitBars() }
                Button("+") {
                    store.setSeqBars(store.seqBars + 1)
                    barDraft = "\(store.seqBars)"
                }
                .font(.system(size: 14, weight: .heavy, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color(hex: "14161A"), in: Circle())
                .buttonStyle(.plain)
                Button("Set") { commitBars() }
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color(hex: "22C55E"), in: Capsule())
                    .buttonStyle(.plain)
                ForEach([4, 8, 16, 32], id: \.self) { count in
                    Button("\(count)") { store.setSeqBars(count); barDraft = "\(count)" }
                        .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        .foregroundStyle(store.seqBars == count ? .black : .white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(store.seqBars == count ? Color(hex: "FACC15") : Color(hex: "14161A"), in: Capsule())
                        .buttonStyle(.plain)
                }
                Button(store.isRecording ? "Recording" : "Record") { store.toggleRecord() }
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(store.isRecording ? .black : Color(hex: "EF4444"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(store.isRecording ? Color(hex: "EF4444") : Color(hex: "1C1F26"), in: Capsule())
                    .buttonStyle(.plain)
                Button("Send to timeline") { store.sendSequenceToTimeline() }
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(hex: "FACC15"), in: Capsule())
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color(hex: "1C1F26"))
    }

    private func commitBars() {
        let digits = barDraft.filter(\.isNumber)
        store.setSeqBars(Int(digits) ?? store.seqBars)
        barDraft = "\(store.seqBars)"
    }
}

/// Draws every pad row in one pass. The playhead is a separate view so transport ticks do not rebuild the cells.
private struct SeqGridBoard: View {
    @Environment(CoachStore.self) private var store
    var colors: [String]

    var body: some View {
        let grid = store.seqGrid
        let steps = max(1, store.seqStepCount)
        let perBeat = max(1, store.seqStepsPerBeat)
        let names = (0..<8).map { slot in
            store.padChannels.indices.contains(slot) ? store.padChannels[slot].name : "Pad \(slot + 1)"
        }
        GeometryReader { geo in
            let header: CGFloat = 22
            let rowH = max(1, (geo.size.height - header) / 8)
            let cell = max(22, min(36, rowH - 4))
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: header)
                    ForEach(0..<8, id: \.self) { slot in
                        Text(names[slot])
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(hex: colors[slot]))
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .frame(height: rowH, alignment: .leading)
                            .background(Color(hex: colors[slot]).opacity(0.16))
                    }
                }
                .frame(width: 112, height: geo.size.height)
                ScrollView(.horizontal, showsIndicators: true) {
                    ZStack(alignment: .topLeading) {
                        Canvas { context, _ in
                            let perBar = 4 * perBeat
                            for slot in 0..<8 {
                                let tint = Color(hex: colors[slot])
                                let row = grid.indices.contains(slot) ? grid[slot] : []
                                for step in 0..<steps {
                                    let on = row.indices.contains(step) && row[step].on
                                    let rect = CGRect(
                                        x: CGFloat(step) * cell + 2,
                                        y: header + CGFloat(slot) * rowH + 2,
                                        width: cell - 4,
                                        height: max(4, rowH - 4)
                                    )
                                    context.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(on ? tint : Color.white.opacity(0.07)))
                                }
                            }
                            for step in stride(from: 0, to: steps, by: perBar) {
                                let x = CGFloat(step) * cell
                                context.draw(
                                    Text("\(step / perBar + 1)").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: "FACC15")),
                                    at: CGPoint(x: x + 4, y: 11),
                                    anchor: .leading
                                )
                                var line = Path()
                                line.move(to: CGPoint(x: x, y: header))
                                line.addLine(to: CGPoint(x: x, y: header + rowH * 8))
                                context.stroke(line, with: .color(Color(hex: "FACC15").opacity(0.35)), lineWidth: 1)
                            }
                        }
                        .frame(width: CGFloat(steps) * cell, height: geo.size.height)
                        .contentShape(Rectangle())
                        .gesture(
                            SpatialTapGesture()
                                .onEnded { value in
                                    let step = Int(value.location.x / cell)
                                    let slot = Int((value.location.y - header) / rowH)
                                    guard slot >= 0, slot < 8, step >= 0, step < steps else { return }
                                    store.toggleSeq(slot: slot, step: step)
                                }
                        )
                        SeqPlayheadMark(header: header, cell: cell, height: rowH * 8)
                    }
                }
            }
        }
    }
}

private struct SeqPlayButton: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        Button { store.togglePadClock() } label: {
            Image(systemName: store.playingBeatId == nil ? "play.fill" : "pause.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 36, height: 32)
                .background(Color(hex: "22C55E"), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}

private struct SeqBarReadout: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("BAR")
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.45))
            Text(CoachFormat.barClock(store.playhead, bars: store.songBars))
                .font(.system(size: 13, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color(hex: "FACC15"))
        }
    }
}

private struct SeqPlayheadMark: View {
    var header: CGFloat
    var cell: CGFloat
    var height: CGFloat
    @Environment(CoachStore.self) private var store

    var body: some View {
        let moving = store.playingBeatId != nil || store.isRecording
        Rectangle()
            .fill(Color.white.opacity(moving ? 0.28 : 0.08))
            .frame(width: max(2, cell - 4), height: height)
            .offset(x: CGFloat(store.seqPlayheadStep) * cell + 2, y: header)
            .allowsHitTesting(false)
    }
}

struct SidewaysPad: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        if store.showSequencer {
            PadStepSequencer()
        } else {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let portrait = geo.size.height > geo.size.width
                BeatPadView()
                    .frame(
                        width: portrait ? geo.size.height : geo.size.width,
                        height: portrait ? geo.size.width : geo.size.height
                    )
                    .rotationEffect(.degrees(portrait ? 90 : 0))
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            if store.showSequencer == false, store.showPadArrangement {
                PadArrangementStrip()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .background(Color(hex: "07080A").ignoresSafeArea())
        .animation(.easeInOut(duration: 0.2), value: store.showPadArrangement)
        }
    }
}

private struct BankTarget: Identifiable {
    var id: Int
}

private enum RMC136CTheme {
    static let chassisTop = Color(hex: "121318")
    static let chassisBottom = Color(hex: "0D0D14")
    static let railSurface = Color(hex: "1E2026")
    static let wellDark = Color(hex: "14161B")
    static let brushedAluminum = LinearGradient(
        colors: [
            Color(hex: "B3B7C0"),
            Color(hex: "8A8F99"),
            Color(hex: "6E737D"),
            Color(hex: "959AA4"),
            Color(hex: "5E626B")
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let crtGlass = LinearGradient(
        colors: [
            Color(hex: "26190D"),
            Color(hex: "181008"),
            Color(hex: "0F0A05")
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    static let amberGlow = Color(hex: "FFB347")
    static let amberWave = Color(hex: "E67E22")
    static let blackPadSurface = LinearGradient(
        colors: [
            Color(hex: "22242A"),
            Color(hex: "15161B"),
            Color(hex: "0F1014"),
            Color(hex: "131419")
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    static let blackPadPressed = LinearGradient(
        colors: [
            Color(hex: "111216"),
            Color(hex: "181A20")
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

private struct PadChassisBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [RMC136CTheme.chassisTop, RMC136CTheme.chassisBottom], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 3) {
                ForEach(0..<90, id: \.self) { index in
                    Rectangle()
                        .fill(Color.white.opacity(index % 2 == 0 ? 0.018 : 0.006))
                        .frame(height: 1)
                }
            }
        }
    }
}

private struct DawLogoTitle: View {
    var compact: Bool

    var body: some View {
        HStack(spacing: compact ? 6 : 10) {
            TimelineView(.animation(minimumInterval: 0.45)) { context in
                let on = Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
                Circle()
                    .fill(Color.red.opacity(on ? 1 : 0.22))
                    .frame(width: compact ? 8 : 12, height: compact ? 8 : 12)
                    .shadow(color: Color.red.opacity(on ? 0.95 : 0), radius: on ? 6 : 0)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("RMC136C")
                    .font(.system(size: compact ? 14 : 28, weight: .black, design: .serif))
                    .tracking(compact ? 1.4 : 2.4)
                Text("PRO AUDIO DAW")
                    .font(.system(size: compact ? 7 : 12, weight: .heavy, design: .rounded))
                    .tracking(compact ? 1.2 : 2.2)
            }
            .foregroundStyle(RMC136CTheme.amberGlow)
        }
    }
}

private struct PadSampleEditor: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var slot: Int

    var body: some View {
        let lane = store.padChannels.indices.contains(slot) ? store.padChannels[slot] : nil
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text(lane?.name ?? "Pad")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text("The lines mark the slice that plays on the pad.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.62))
                SliceWave(url: lane?.fileName.flatMap { store.resolvedPadURL($0) }, start: lane?.trimStart ?? 0, end: lane?.trimEnd ?? 1)
                    .frame(height: 140)
                trimSlider("START", value: lane?.trimStart ?? 0, range: 0...0.98) { next in
                    store.setPadTrim(slot, start: next, end: lane?.trimEnd ?? 1)
                }
                trimSlider("END", value: lane?.trimEnd ?? 1, range: 0.02...1) { next in
                    store.setPadTrim(slot, start: lane?.trimStart ?? 0, end: next)
                }
                Button {
                    store.playPad(slot: slot, velocity: 0.9, capture: false)
                } label: {
                    Text("Preview")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.coachAmber, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(hex: "121318"))
            .navigationTitle("Edit Sound")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func trimSlider(_ title: String, value: Double, range: ClosedRange<Double>, set: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color.coachAmber)
                Spacer()
                Text("\(Int((value * 100).rounded()))%")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
            }
            Slider(value: Binding(get: { value }, set: set), in: range)
                .tint(Color.coachAmber)
        }
    }
}

struct SliceWave: View {
    var url: URL?
    var start: Double
    var end: Double
    @State private var peaks: [CGFloat] = SliceWave.readPeaks(nil)

    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                let mid = size.height / 2
                let count = max(peaks.count, 1)
                let step = size.width / CGFloat(count)
                var path = Path()
                for index in peaks.indices {
                    let x = CGFloat(index) * step
                    let amp = peaks[index] * (size.height * 0.46)
                    path.move(to: CGPoint(x: x, y: mid - amp))
                    path.addLine(to: CGPoint(x: x, y: mid + amp))
                }
                context.stroke(path, with: .color(Color(hex: "F5C16C")), lineWidth: 1)
                let x1 = size.width * CGFloat(start)
                let x2 = size.width * CGFloat(end)
                var startLine = Path()
                startLine.move(to: CGPoint(x: x1, y: 0))
                startLine.addLine(to: CGPoint(x: x1, y: size.height))
                var endLine = Path()
                endLine.move(to: CGPoint(x: x2, y: 0))
                endLine.addLine(to: CGPoint(x: x2, y: size.height))
                context.stroke(startLine, with: .color(.white), lineWidth: 2)
                context.stroke(endLine, with: .color(Color.coachRose), lineWidth: 2)
            }
            .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
        }
        .onAppear { if peaks.isEmpty { peaks = Self.readPeaks(url) } }
        .task(id: url?.path) { peaks = Self.readPeaks(url) }
    }

    static func readPeaks(_ url: URL?) -> [CGFloat] {
        let fallback = (0..<96).map { index -> CGFloat in
            let t = CGFloat(index) / 96
            return 0.25 + 0.55 * abs(sin(t * .pi * 8)) * (1 - t * 0.35)
        }
        guard let url, let file = try? AVAudioFile(forReading: url) else { return fallback }
        let frames = Int(file.length)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(min(frames, 1_200_000))) else {
            return fallback
        }
        let count = min(frames, Int(buffer.frameCapacity))
        do { try file.read(into: buffer, frameCount: AVAudioFrameCount(count)) } catch { return fallback }
        let buckets = 96
        let chunk = max(1, count / buckets)
        var samples = [Float](repeating: 0, count: count)
        if let channel = buffer.floatChannelData?[0] {
            for index in 0..<count { samples[index] = channel[index] }
        } else if let channel = buffer.int16ChannelData?[0] {
            for index in 0..<count { samples[index] = Float(channel[index]) / 32768 }
        } else if let channel = buffer.int32ChannelData?[0] {
            for index in 0..<count { samples[index] = Float(channel[index]) / Float(Int32.max) }
        } else {
            return fallback
        }
        var result = [CGFloat]()
        result.reserveCapacity(buckets)
        var loudest: Float = 0.001
        for bucket in 0..<buckets {
            var peak: Float = 0
            let begin = bucket * chunk
            let stop = min(count, begin + chunk)
            if begin >= count { break }
            for index in begin..<stop { peak = max(peak, abs(samples[index])) }
            loudest = max(loudest, peak)
            result.append(CGFloat(peak))
        }
        if result.isEmpty { return fallback }
        return result.map { min(1, $0 / CGFloat(loudest)) }
    }
}

private struct PadKnobUnit: View {
    var numberLabel: String
    var ringColor: Color
    var decibels: Double
    var onChange: (Double) -> Void
    @State private var origin: Double?

    private var value: Double {
        let span = CoachFormat.gainCeilingDb - CoachFormat.gainFloorDb
        return min(1, max(0, (decibels - CoachFormat.gainFloorDb) / span))
    }

    private func pointerAngle(_ db: Double) -> Double {
        if db >= 0 { return min(126, db / CoachFormat.gainCeilingDb * 126) }
        return max(-126, db / abs(CoachFormat.gainFloorDb) * 126)
    }

    var body: some View {
        VStack(spacing: 2) {
            Text(numberLabel)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(ringColor)
            ZStack {
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(.white.opacity(0.14), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                    .rotationEffect(.degrees(90))
                Circle()
                    .trim(from: 0.15, to: 0.15 + (0.70 * value))
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .shadow(color: ringColor.opacity(0.75), radius: 3)
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "2A2F37"), Color(hex: "0D0F12")], center: .topLeading, startRadius: 1, endRadius: 14))
                    .padding(4.5)
                Rectangle()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: 1.5, height: 5)
                    .offset(y: -6)
                    .rotationEffect(.degrees(pointerAngle(decibels)))
            }
            .frame(width: 28, height: 28)
            Text(decibels > 0.05 ? String(format: "+%.1f", decibels) : String(format: "%.1f", decibels))
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.75))
        }
        .frame(maxWidth: .infinity)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    if origin == nil { origin = decibels }
                    let next = min(CoachFormat.gainCeilingDb, max(CoachFormat.gainFloorDb, (origin ?? decibels) - Double(drag.translation.height) * 0.45))
                    onChange(next)
                }
                .onEnded { _ in origin = nil }
        )
    }
}

private struct PadWaveformBars: View {
    var samples: [CGFloat]
    var color: Color

    var body: some View {
        GeometryReader { geo in
            let midY = geo.size.height / 2
            ZStack {
                Rectangle()
                    .fill(color.opacity(0.35))
                    .frame(height: 1)
                    .position(x: geo.size.width / 2, y: midY)
                HStack(spacing: 2) {
                    ForEach(samples.indices, id: \.self) { index in
                        let amp = max(0.08, samples[index])
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(LinearGradient(colors: [color.opacity(0.55), color], startPoint: .top, endPoint: .bottom))
                                .frame(width: 2.2, height: amp * geo.size.height * 0.46)
                            Rectangle()
                                .fill(LinearGradient(colors: [color, color.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                                .frame(width: 2.2, height: amp * geo.size.height * 0.42)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

private struct StudioPad: UIViewRepresentable {
    var title: String
    var number: Int
    var tint: UIColor
    var selected: Bool
    var muted: Bool
    var pressed: Bool
    var onPress: (Float) -> Void
    var onHold: () -> Void

    func makeUIView(context: Context) -> StudioPadView {
        let view = StudioPadView()
        view.onPress = onPress
        view.onHold = onHold
        return view
    }

    func updateUIView(_ uiView: StudioPadView, context: Context) {
        uiView.onPress = onPress
        uiView.onHold = onHold
        uiView.tintColor = tint
        uiView.setTitle(title, number: number, selected: selected, muted: muted, pressed: pressed)
    }
}

private final class PadWaveformDraw: UIView {
    var samples: [CGFloat] = []
    var color: UIColor = .white

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), samples.isEmpty == false else { return }
        let mid = rect.midY
        context.setStrokeColor(color.withAlphaComponent(0.35).cgColor)
        context.setLineWidth(1)
        context.move(to: CGPoint(x: 0, y: mid))
        context.addLine(to: CGPoint(x: rect.maxX, y: mid))
        context.strokePath()
        let bar: CGFloat = 2
        let gap: CGFloat = 2
        let total = CGFloat(samples.count) * bar + CGFloat(samples.count - 1) * gap
        var x = max(0, (rect.width - total) / 2)
        for sample in samples {
            let height = max(3, sample * rect.height)
            let path = UIBezierPath(roundedRect: CGRect(x: x, y: mid - height / 2, width: bar, height: height), cornerRadius: 1)
            color.setFill()
            path.fill()
            x += bar + gap
        }
    }
}

private final class StudioPadView: UIView {
    var onPress: ((Float) -> Void)?
    var onHold: (() -> Void)?
    private let titleLabel = UILabel()
    private let numberLabel = UILabel()
    private let wave = PadWaveformDraw()
    private let haptic = UIImpactFeedbackGenerator(style: .heavy)
    private let surface = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        clipsToBounds = true
        layer.cornerRadius = 14
        layer.borderWidth = 1.4
        layer.borderColor = UIColor(red: 0.70, green: 0.72, blue: 0.75, alpha: 0.55).cgColor
        surface.colors = StudioPadView.idleColors
        surface.startPoint = CGPoint(x: 0.5, y: 0)
        surface.endPoint = CGPoint(x: 0.5, y: 1)
        surface.cornerRadius = 14
        layer.insertSublayer(surface, at: 0)
        backgroundColor = .clear
        titleLabel.font = .systemFont(ofSize: 13, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.lineBreakMode = .byTruncatingTail
        numberLabel.font = .monospacedSystemFont(ofSize: 11, weight: .semibold)
        numberLabel.textColor = UIColor.white.withAlphaComponent(0.55)
        wave.isUserInteractionEnabled = false
        wave.backgroundColor = .clear
        for item in [numberLabel, wave, titleLabel] {
            item.translatesAutoresizingMaskIntoConstraints = false
            addSubview(item)
        }
        NSLayoutConstraint.activate([
            numberLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            numberLabel.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            wave.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            wave.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            wave.centerYAnchor.constraint(equalTo: centerYAnchor),
            wave.heightAnchor.constraint(equalToConstant: 30),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        ])
        haptic.prepare()
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.minimumPressDuration = 0.45
        addGestureRecognizer(hold)
    }

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        onHold?()
        haptic.impactOccurred(intensity: 0.9)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setTitle(_ title: String, number: Int, selected: Bool, muted: Bool, pressed: Bool) {
        titleLabel.text = title
        numberLabel.text = muted ? "\(number) M" : "\(number)"
        let glow = tintColor ?? .white
        let shapes: [[CGFloat]] = [
            [0.12, 0.85, 0.55, 0.92, 0.45, 0.78, 0.35, 0.62, 0.28, 0.44, 0.22, 0.30, 0.16, 0.12],
            [0.18, 0.48, 0.95, 0.72, 0.88, 0.64, 0.76, 0.52, 0.60, 0.42, 0.36, 0.25, 0.18, 0.10],
            [0.08, 0.32, 0.98, 0.60, 0.82, 0.48, 0.65, 0.36, 0.42, 0.26, 0.20, 0.14, 0.10, 0.06],
            [0.06, 0.92, 0.28, 0.64, 0.22, 0.45, 0.18, 0.30, 0.14, 0.20, 0.10, 0.12, 0.08, 0.05],
            [0.06, 0.24, 0.72, 0.94, 0.54, 0.84, 0.44, 0.66, 0.34, 0.46, 0.26, 0.22, 0.14, 0.08],
            [0.12, 0.60, 0.96, 0.78, 0.90, 0.70, 0.82, 0.60, 0.64, 0.48, 0.38, 0.28, 0.18, 0.12],
            [0.08, 0.38, 0.96, 0.56, 0.76, 0.42, 0.58, 0.32, 0.38, 0.24, 0.18, 0.12, 0.08, 0.06],
            [0.16, 0.54, 0.86, 0.62, 0.90, 0.58, 0.82, 0.50, 0.72, 0.42, 0.58, 0.32, 0.22, 0.12]
        ]
        wave.samples = shapes[max(0, min(shapes.count - 1, number - 1))]
        wave.color = glow
        wave.setNeedsDisplay()
        surface.colors = pressed ? StudioPadView.pressedColors : StudioPadView.idleColors
        let metal = UIColor(red: 0.70, green: 0.72, blue: 0.75, alpha: 1)
        layer.borderColor = (pressed || selected ? glow : metal).withAlphaComponent(pressed || selected ? 0.95 : 0.45).cgColor
        layer.borderWidth = pressed || selected ? 2 : 1.2
        transform = pressed ? CGAffineTransform(scaleX: 0.985, y: 0.985) : .identity
        alpha = muted ? 0.45 : 1
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        surface.frame = bounds
    }

    private static let idleColors: [CGColor] = [
        UIColor(red: 0.133, green: 0.141, blue: 0.165, alpha: 1).cgColor,
        UIColor(red: 0.082, green: 0.086, blue: 0.106, alpha: 1).cgColor,
        UIColor(red: 0.059, green: 0.063, blue: 0.078, alpha: 1).cgColor,
        UIColor(red: 0.075, green: 0.078, blue: 0.098, alpha: 1).cgColor
    ]
    private static let pressedColors: [CGColor] = [
        UIColor(red: 0.067, green: 0.071, blue: 0.086, alpha: 1).cgColor,
        UIColor(red: 0.094, green: 0.102, blue: 0.125, alpha: 1).cgColor
    ]

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let y = 1 - Float(touch.location(in: self).y / max(1, bounds.height))
        onPress?(max(0.35, min(1, y)))
        haptic.impactOccurred()
    }
}

private struct PadTransportButton: View {
    var icon: String
    var glow: Color
    var active: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "2A2E36"), RMC136CTheme.wellDark], center: .center, startRadius: 2, endRadius: 20))
                    .frame(width: 36, height: 36)
                    .overlay(Circle().stroke(active ? glow : glow.opacity(0.45), lineWidth: 1.5))
                    .shadow(color: glow.opacity(active ? 0.75 : 0.25), radius: active ? 6 : 3)
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(active ? glow : .white.opacity(0.85))
            }
        }
        .buttonStyle(.plain)
    }
}

private struct PadSpectrum: View {
    var level: Double
    private let bars: [(CGFloat, String)] = [
        (0.3, "4CC9F0"), (0.6, "4CC9F0"), (0.85, "9B5DE5"), (0.5, "9B5DE5"), (0.95, "E63946"),
        (0.7, "E86A33"), (0.8, "E9C46A"), (0.6, "52B788"), (0.9, "2EC4B6"), (0.55, "3A86FF"),
        (0.75, "4CC9F0"), (0.4, "9B5DE5"), (0.65, "52B788"), (0.35, "E9C46A"), (0.25, "4CC9F0")
    ]

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(bars.indices, id: \.self) { index in
                Capsule()
                    .fill(Color(hex: bars[index].1))
                    .frame(width: 2.5, height: max(CGFloat(4), bars[index].0 * 66 * (0.35 + CGFloat(level))))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CompactSideStrip: View {
    var title: String
    var name: String
    var tint: Color
    var db: Double
    var meter: MeterState
    var muted: Bool
    var pan: Double = 0
    var onClose: () -> Void
    var onMute: () -> Void
    var onDb: (Double) -> Void
    var onPan: ((Double) -> Void)? = nil

    var body: some View {
        GeometryReader { geo in
            let panSpace: CGFloat = onPan == nil ? 0 : 78
            let travel = max(88, geo.size.height - 118 - panSpace)
            VStack(spacing: 8) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(tint)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                Text(name)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                StudioFader(db: db, color: tint, meter: meter, travelOverride: travel, onChange: onDb)
                    .frame(maxWidth: .infinity)
                Button(muted ? "MUTED" : "MUTE", action: onMute)
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundStyle(muted ? .black : .white.opacity(0.7))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(muted ? tint : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                    .buttonStyle(.plain)
                if let onPan {
                    PanKnob(pan: pan, color: tint, onChange: onPan)
                }
            }
            .padding(10)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: "14161B"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(tint.opacity(0.45), lineWidth: 1))
    }
}

private struct PadPanSlider: View {
    @Binding var value: Double
    var accent: Color

    var body: some View {
        GeometryReader { geo in
            let thumb = CGFloat((value + 1) / 2) * (geo.size.width - 18) + 9
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: "07080A")).frame(height: 5)
                Capsule().fill(accent).frame(width: thumb, height: 5)
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(hex: "E2E6EC"), Color(hex: "8D95A0")], startPoint: .top, endPoint: .bottom))
                    .frame(width: 18, height: 14)
                    .overlay(Rectangle().fill(Color.black).frame(width: 1.5, height: 8))
                    .position(x: thumb, y: geo.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let next = min(1, max(0, drag.location.x / geo.size.width))
                value = next * 2 - 1
            })
        }
        .frame(height: 18)
    }
}

private struct PadMetalButton: View {
    var label: String
    var on: Bool
    var active: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(on ? active : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(LinearGradient(colors: [Color(hex: "343942"), Color(hex: "1C1F24")], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(on ? active : .white.opacity(0.15), lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
    }
}

private struct PadVerticalFader: View {
    @Binding var value: Double
    var accent: Color

    var body: some View {
        GeometryReader { geo in
            let thumbY = CGFloat(1 - value) * (geo.size.height - 26) + 13
            ZStack {
                Capsule().fill(Color(hex: "050607")).frame(width: 4, height: geo.size.height - 10)
                RoundedRectangle(cornerRadius: 4)
                    .fill(LinearGradient(colors: [Color(hex: "D8DEE6"), Color(hex: "6E7682"), Color(hex: "B8C0CC")], startPoint: .top, endPoint: .bottom))
                    .frame(width: 30, height: 22)
                    .overlay(Rectangle().fill(accent).frame(height: 2.5))
                    .position(x: geo.size.width / 2, y: thumbY)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                value = 1 - min(1, max(0, drag.location.y / geo.size.height))
            })
        }
    }
}

private struct PadArcKnob: View {
    var index: Int
    @Binding var decibels: Double
    var color: Color
    @State private var origin: Double?

    private var fill: Double {
        let span = CoachFormat.gainCeilingDb - CoachFormat.gainFloorDb
        return min(1, max(0, (decibels - CoachFormat.gainFloorDb) / span))
    }

    private var pointer: Double {
        if decibels >= 0 { return min(126, decibels / CoachFormat.gainCeilingDb * 126) }
        return max(-126, decibels / abs(CoachFormat.gainFloorDb) * 126)
    }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(.white.opacity(0.12), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(90))
                Circle()
                    .trim(from: 0.15, to: 0.15 + 0.70 * fill)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(90))
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "2D323A"), Color(hex: "121418")], center: .topLeading, startRadius: 2, endRadius: 16))
                    .padding(5)
                Rectangle()
                    .fill(.white)
                    .frame(width: 1.5, height: 6)
                    .offset(y: -7)
                    .rotationEffect(.degrees(pointer))
            }
            .frame(width: 34, height: 34)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if origin == nil { origin = decibels }
                        decibels = min(CoachFormat.gainCeilingDb, max(CoachFormat.gainFloorDb, (origin ?? decibels) - Double(drag.translation.height) * 0.35))
                    }
                    .onEnded { _ in origin = nil }
            )
            Text(decibels > 0.05 ? String(format: "+%.1f", decibels) : String(format: "%.1f", decibels))
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Pad \(index) \(String(format: "%.1f", decibels)) decibels")
    }
}
