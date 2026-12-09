import SwiftUI

struct OnboardingView: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 6) {
                ForEach(1...6, id: \.self) { mark in
                    Capsule()
                        .fill(mark == store.step ? Color.coachAmber : (mark < store.step ? Color.coachMint : .white.opacity(0.15)))
                        .frame(width: mark == store.step ? 28 : 14, height: 6)
                }
                Spacer()
                Button("Skip demo") { store.skipDemo() }
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color.coachSky)
                    .buttonStyle(.plain)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch store.step {
                    case 1: welcome
                    case 2: identity
                    case 3: platforms
                    case 4: craft
                    case 5: stage
                    default: ready
                    }
                }
            }
            HStack(spacing: 10) {
                if store.step > 1 {
                    Button("Back") { store.step -= 1 }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                }
                Button(store.step < 6 ? "Continue" : "Enter studio") {
                    if store.step < 6 { store.step += 1 } else { store.finishOnboarding() }
                }
                .font(.system(size: 13, weight: .heavy, design: .monospaced))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    LinearGradient(colors: [.coachAmber, .coachSky], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 14)
                )
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .foregroundStyle(.white)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "mic.fill")
                .font(.system(size: 28))
                .foregroundStyle(Color.coachAmber)
                .frame(width: 64, height: 64)
                .background(Color.coachCard, in: RoundedRectangle(cornerRadius: 18))
            Text("ARTIST CAREER OS")
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color.coachAmber)
            Text("RM Music Coach")
                .font(.system(size: 28, weight: .heavy))
            Text("A booth, a 16-bar desk, a 90-day release season, and a 2026 DDEX packet. The meters and the drum engine run on one audio graph.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
            HardwareCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("48 KHZ BOOTH")
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Color.coachMint)
                    Text("Peak hold from −60 to 0 dBFS, channel faders, rotary pan, disk bundles.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
        }
    }

    private var identity: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 10) {
            Text("Artist identity").font(.title2.weight(.heavy))
            TextField("Stage name", text: $store.artistName).fieldBox()
            TextField("City", text: $store.city).fieldBox()
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(CoachCatalog.genres, id: \.self) { genre in
                    Button(genre) { store.genre = genre }
                        .font(.system(size: 12, weight: .bold))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(10)
                        .background(store.genre == genre ? Color.coachAmber : Color.coachInset, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(store.genre == genre ? .black : .white)
                        .buttonStyle(.plain)
                }
            }
            TextField("Primary goal", text: $store.goal).fieldBox()
        }
    }

    private var platforms: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Distribution priority").font(.title2.weight(.heavy))
            ForEach(CoachCatalog.platforms) { item in
                Button {
                    store.platform = item.id
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.subheadline.weight(.heavy))
                            Text(item.badge).font(.caption2.monospaced()).foregroundStyle(.white.opacity(0.55))
                        }
                        Spacer()
                        Text(store.platform == item.id ? "#1" : "SET")
                            .font(.system(size: 10, weight: .heavy, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(store.platform == item.id ? Color.coachAmber : .white.opacity(0.08), in: Capsule())
                            .foregroundStyle(store.platform == item.id ? .black : .white)
                    }
                    .padding(12)
                    .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(store.platform == item.id ? Color.coachAmber : .white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var craft: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 10) {
            Text("Craft diagnostic").font(.title2.weight(.heavy))
            slider("Breath", value: $store.assess.breath)
            slider("Pocket", value: $store.assess.pocket)
            slider("Lyricism", value: $store.assess.lyricism)
            slider("Structure", value: $store.assess.structure)
            slider("Gain staging", value: $store.assess.mix)
        }
    }

    private var stage: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 10) {
            Text("Cypher readiness").font(.title2.weight(.heavy))
            slider("Live crowd", value: $store.assess.stage, tint: .coachSky)
            Text("This sets the 90-day camera prompts and the EPK performance badge.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.65))
        }
    }

    private var ready: some View {
        VStack(spacing: 12) {
            Text("STUDIO CALIBRATED")
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color.coachMint)
            Text("Grade \(CoachFormat.grade(store.scores.overall)) · \(store.scores.overall)")
                .font(.title2.weight(.heavy))
            HStack {
                ScoreGauge(label: "Write", score: store.scores.writing, color: .coachSky)
                ScoreGauge(label: "Record", score: store.scores.recording, color: .coachRose)
                ScoreGauge(label: "Stage", score: store.scores.performance, color: .coachMint)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func slider(_ title: String, value: Binding<Int>, tint: Color = .coachAmber) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline.weight(.bold))
                Spacer()
                Text("\(value.wrappedValue)/10")
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .foregroundStyle(tint)
            }
            Slider(value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }), in: 1...10, step: 1)
                .tint(tint)
        }
        .padding(10)
        .background(Color.coachInset, in: RoundedRectangle(cornerRadius: 12))
    }
}
