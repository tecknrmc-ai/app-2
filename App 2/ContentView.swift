import AVFoundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
<<<<<<< Updated upstream
    @AppStorage("rmc136c.viewVersion") private var viewVersion = ""
    @StateObject private var workstation = WorkstationState()
    @State private var showingSettings = false
    @State private var showingStartupMenu = false

    var body: some View {
        Group {
            if viewVersion.isEmpty {
                VersionSelectionView(selectVersion: { viewVersion = $0 })
            } else if viewVersion == "workstation" {
                WorkstationView(
                    state: workstation,
                    showSettings: { showingSettings = true },
                    showMenu: { showingStartupMenu = true }
                )
            } else {
                ClassicView(
                    showSettings: { showingSettings = true },
                    showMenu: { showingStartupMenu = true }
                )
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingSettings) {
            VersionSettingsView(selectedVersion: $viewVersion)
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showingStartupMenu) {
            StartupMenuView(selectedVersion: $viewVersion)
                .presentationDetents([.medium])
        }
    }
}

private struct VersionSelectionView: View {
    var selectVersion: (String) -> Void

    var body: some View {
        ZStack {
            WorkstationPalette.background.ignoresSafeArea()
            VStack(spacing: 24) {
                Image(systemName: "waveform.path")
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(WorkstationPalette.amber)
                Text("Choose your view")
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                Text("Select a visual layout. Your project and audio-engine choice are independent of this setting.")
                    .font(.subheadline)
                    .foregroundStyle(WorkstationPalette.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 430)
                Button {
                    selectVersion("workstation")
                } label: {
                    versionCard(
                        title: "RMC136C Workstation",
                        detail: "Studio, arrangement, pads, piano and sound banks",
                        symbol: "slider.horizontal.3",
                        tint: WorkstationPalette.amber
                    )
                }
                .buttonStyle(.plain)
                Button {
                    selectVersion("classic")
                } label: {
                    versionCard(
                        title: "Classic View",
                        detail: "Keep the existing app view",
                        symbol: "rectangle.on.rectangle",
                        tint: WorkstationPalette.cyan
                    )
                }
                .buttonStyle(.plain)
                Text("You can change this later in Settings or from the startup menu.")
                    .font(.caption)
                    .foregroundStyle(WorkstationPalette.muted)
            }
            .padding(24)
        }
    }

    private func versionCard(title: String, detail: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(tint)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(.white)
                Text(detail).font(.caption).foregroundStyle(WorkstationPalette.muted)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(WorkstationPalette.muted)
        }
        .padding(16)
        .frame(maxWidth: 480)
        .background(WorkstationPalette.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(tint.opacity(0.35), lineWidth: 1))
    }
}

private struct VersionSettingsView: View {
    @Binding var selectedVersion: String

    var body: some View {
        NavigationStack {
            Form {
                Section("Interface") {
                    Picker("View version", selection: $selectedVersion) {
                        Text("Classic View").tag("classic")
                        Text("RMC136C Workstation").tag("workstation")
                    }
                    .accessibilityIdentifier("viewVersionPicker")
                }
                Section {
                    Text("Changing the view does not change the selected audio engine.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(WorkstationPalette.amber)
    }
}

private struct StartupMenuView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selectedVersion: String

    var body: some View {
        NavigationStack {
            List {
                Section("Projects") {
                    Button {
                        presentVersionSelection()
                    } label: {
                        Label("New Project", systemImage: "folder.badge.plus")
                    }
                    Button {
                        presentVersionSelection()
                    } label: {
                        Label("New RMPad Project", systemImage: "music.note.list")
                    }
                }
                Section {
                    NavigationLink {
                        VersionSettingsView(selectedVersion: $selectedVersion)
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
                Section {
                    Button {
                        presentVersionSelection()
                    } label: {
                        Label("View version", systemImage: "rectangle.2.swap")
                            .fontWeight(.semibold)
                    }
                }
            }
            .navigationTitle("RMC136C")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func presentVersionSelection() {
        selectedVersion = ""
        dismiss()
    }
}

private struct ClassicView: View {
    var showSettings: () -> Void
    var showMenu: () -> Void
    @State private var store = CoachStore()

    var body: some View {
        @Bindable var store = store
        ZStack {
            Color.black.ignoresSafeArea()
            if !store.sessionOpen {
                LaunchFlow()
            } else if store.padSession {
                PadMenuSession()
            } else if store.padFull {
                SidewaysPad()
            } else if store.pianoFull {
                VStack(spacing: 0) {
                    SidewaysPiano()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                    if store.showPadArrangement {
                        PadArrangementStrip()
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .animation(.easeInOut(duration: 0.2), value: store.showPadArrangement)
            } else if store.arrangementFull {
                StudioDeck(wide: true, fullArrangement: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .background(Color.coachBG.ignoresSafeArea())
            } else if store.dawLandscape {
                StudioDeck(wide: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .background(Color.coachBG.ignoresSafeArea())
            } else {
                framed { PhoneShell() }
            }
            if let toast = store.toast {
                VStack {
                    Text(toast)
                        .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.coachAmber, in: Capsule())
                        .padding(.top, 18)
                    Spacer()
                }
                .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            Menu {
                Button(action: showMenu) {
                    Label("Switch View / Menu", systemImage: "rectangle.2.swap")
                }
                Button(action: showSettings) {
                    Label("View Settings", systemImage: "gearshape")
                }
            } label: {
                Image(systemName: "rectangle.2.swap")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(7)
                    .background(Color.black.opacity(0.55), in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
            }
            .padding(.top, 8)
            .padding(.trailing, 8)
        }
        .environment(store)
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $store.importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                store.importBeats(urls)
            }
        }
        .fileImporter(isPresented: $store.importingStems, allowedContentTypes: [.audio, .movie], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                store.importStems(urls)
            }
        }
        .fullScreenCover(isPresented: $store.showProjects) {
            ProjectDrawer()
                .environment(store)
        }
        .alert("Save project", isPresented: $store.savePrompt) {
            TextField("Project name", text: $store.saveDraft)
            Button("Save") { store.commitNamedSave() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Name this session. The audio already on the strips stays with it.")
        }
        .sheet(isPresented: $store.showPlan) {
            PlanSheet()
                .environment(store)
        }
        .sheet(isPresented: $store.showXcode) {
            XcodeSheet()
                .environment(store)
        }
        .sheet(isPresented: $store.showTuner) {
            TunerSheet()
                .environment(store)
        }
        .sheet(item: $store.shareItem) { item in
            ActivityView(url: item.url)
                .environment(store)
                .presentationDetents([.medium, .large])
        }
    }

    private func framed<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.coachBG.ignoresSafeArea())
    }
}

struct PhoneShell: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            if store.tab != .brands {
                header
            }
            Group {
                switch store.tab {
                case .coach: CoachHomeView()
                case .studio: StudioDeck(wide: false)
                case .season: SeasonView()
                case .brands: SidewaysPad()
                case .release: ReleaseView()
                case .gear: GearView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, store.tab == .studio || store.tab == .brands ? 0 : 14)
            tabBar
        }
        .foregroundStyle(.white)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "mic.fill")
                .foregroundStyle(Color.coachAmber)
                .frame(width: 32, height: 32)
                .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text("RM Music Coach")
                    .font(.headline.weight(.semibold))
                Text("Ready \(store.scores.overall)  ·  \(store.streak) day streak")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
            }
            Spacer()
            if store.playingBeatId != nil {
                Button { store.stopTransport(rewind: false) } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundStyle(Color.coachRose)
                }
                .buttonStyle(.plain)
            }
            Button(store.plan.uppercased()) { store.showPlan = true }
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color.coachAmber)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color.coachInset, in: Capsule())
                .overlay(Capsule().stroke(Color.coachAmber.opacity(0.45)))
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.coachCard)
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(CoachTab.allCases) { tab in
                Button {
                    store.open(tab)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 15, weight: .semibold))
                        Text(tab.label)
                            .font(.caption2.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(store.tab == tab ? Color.coachAmber : .white.opacity(0.38))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(Color.coachCard)
