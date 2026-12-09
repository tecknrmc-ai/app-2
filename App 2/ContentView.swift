import SwiftUI

struct ContentView: View {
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

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "globe")
                    .imageScale(.large)
                    .foregroundStyle(.tint)
                Text("Hello, world!")
            }
            .padding()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: showMenu) {
                        Image(systemName: "line.3.horizontal")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: showSettings) {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .toolbarBackground(WorkstationPalette.surface, for: .navigationBar)
        }
    }
}

#Preview {
    ContentView()
}
