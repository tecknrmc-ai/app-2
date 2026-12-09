import SwiftUI

struct CoachHomeView: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.artistName.isEmpty ? "Your studio" : store.artistName)
                        .font(.largeTitle.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(store.genre) · \(store.city.isEmpty ? "Los Angeles" : store.city)")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.72))
                }
                HStack(spacing: 10) {
                    Button {
                        store.sanitizeProjects()
                        store.showProjects = true
                    } label: {
                        Label("Projects", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                    Button {
                        store.open(.studio)
                        store.arrangementFull = true
                    } label: {
                        Label("Arrange", systemImage: "waveform")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.white)
                    .foregroundStyle(.black)
                }
                HStack(spacing: 8) {
                    homeStat("Ready", store.scores.overall)
                    homeStat("Write", store.scores.writing)
                    homeStat("Record", store.scores.recording)
                    homeStat("Stage", store.scores.performance)
                }

                HStack(spacing: 10) {
                    jump("90 days", "Page \(store.seasonIndex + 1) of 9", .season)
                    jump("Release", "DDEX packet", .release)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Today")
                        .font(.title2.weight(.bold))
                    ForEach(store.missions) { mission in
                        let done = store.doneMissions.contains(mission.id)
                        Button {
                            store.complete(mission)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(done ? Color.coachMint : .white.opacity(0.35))
                                Text(mission.title)
                                    .font(.body)
                                    .multilineTextAlignment(.leading)
                                    .foregroundStyle(.white)
                                Spacer(minLength: 8)
                                Text("+\(mission.xp)")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.7))
                            }
                            .padding(14)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                beatVault
            }
            .padding(.bottom, 12)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func homeStat(_ title: String, _ score: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(score)")
                .font(.title3.weight(.semibold).monospacedDigit())
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func jump(_ kicker: String, _ title: String, _ tab: CoachTab) -> some View {
        Button {
            store.open(tab)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(kicker)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Text(title)
                    .font(.body.weight(.semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var beatVault: some View {
        VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Songs")
                        .font(.title2.weight(.bold))
                    Spacer()
                    Button {
                        store.importing = true
                    } label: {
                        Label("Import", systemImage: "folder")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.coachAmber, in: Capsule())
                    .buttonStyle(.plain)
                }
                ForEach(store.allBeats) { beat in
                    beatRow(beat)
                }
            }
    }

    private func beatRow(_ beat: BeatItem) -> some View {
        let playing = store.playingBeatId == beat.id
        let tier = store.licenses[beat.id] ?? "mp3"
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    store.togglePlay(beat)
                } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .frame(width: 32, height: 32)
                        .background(playing ? Color.coachRose : .white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 2) {
                    Text(beat.name).font(.subheadline.weight(.heavy)).lineLimit(1)
                    Text("\(beat.producer) · \(beat.bpm) BPM · \(beat.key)")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(1)
                }
                Spacer()
                Button("LOAD") {
                    store.selectBeat(beat)
                    store.open(.studio)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color.coachSky, in: Capsule())
                .buttonStyle(.plain)
            }
            HStack {
                ForEach([("mp3", beat.leases.mp3), ("wav", beat.leases.wav), ("exclusive", beat.leases.exclusive)], id: \.0) { item in
                    Button(item.0 == "exclusive" ? "EXCL $\(item.1)" : "\(item.0.uppercased()) $\(item.1)") {
                        store.setLicense(beat.id, item.0)
                    }
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(tier == item.0 ? Color.coachAmber : .white.opacity(0.06), in: Capsule())
                    .foregroundStyle(tier == item.0 ? .black : .white.opacity(0.7))
                    .buttonStyle(.plain)
                }
                Spacer()
                Button("Split") { store.lockSplit(producer: beat.producer) }
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color.coachMint)
                    .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(store.selectedBeatId == beat.id ? Color.coachSky.opacity(0.08) : Color.coachInset, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(store.selectedBeatId == beat.id ? Color.coachSky.opacity(0.5) : .white.opacity(0.06)))
    }
}
