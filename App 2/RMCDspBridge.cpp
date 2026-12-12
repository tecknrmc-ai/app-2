#include "RMCDspBridge.h"
#include <atomic>
#include <cmath>

namespace {
constexpr int kSlots = 32;
std::atomic<float> peaksL[kSlots];
std::atomic<float> peaksR[kSlots];
std::atomic<float> gainReduction[kSlots];
std::atomic<float> envelopes[kSlots];
std::atomic<float> smoothed[kSlots];
std::atomic<float> playheadBeats{0.f};
std::atomic<float> duckEnv{0.f};

int clampSlot(int slot) {
    if (slot < 0) return 0;
    if (slot >= kSlots) return kSlots - 1;
    return slot;
}
}

extern "C" void rmc_dsp_set_peak(int slot, float left, float right) {
    const int i = clampSlot(slot);
    peaksL[i].store(left, std::memory_order_relaxed);
    peaksR[i].store(right, std::memory_order_relaxed);
}

extern "C" float rmc_dsp_peak_l(int slot) {
    return peaksL[clampSlot(slot)].load(std::memory_order_relaxed);
}

extern "C" float rmc_dsp_peak_r(int slot) {
    return peaksR[clampSlot(slot)].load(std::memory_order_relaxed);
}

extern "C" void rmc_dsp_set_gr(int slot, float db) {
    gainReduction[clampSlot(slot)].store(db, std::memory_order_relaxed);
}

extern "C" float rmc_dsp_gr(int slot) {
    return gainReduction[clampSlot(slot)].load(std::memory_order_relaxed);
}

extern "C" void rmc_dsp_set_playhead(float beats) {
    playheadBeats.store(beats, std::memory_order_relaxed);
}

extern "C" float rmc_dsp_playhead(void) {
    return playheadBeats.load(std::memory_order_relaxed);
}

extern "C" void rmc_dsp_set_envelope(int slot, float value) {
    envelopes[clampSlot(slot)].store(value, std::memory_order_relaxed);
}

extern "C" float rmc_dsp_envelope(int slot) {
    return envelopes[clampSlot(slot)].load(std::memory_order_relaxed);
}

extern "C" float rmc_dsp_smooth(int slot, float target, float coeff) {
    const int i = clampSlot(slot);
    const float current = smoothed[i].load(std::memory_order_relaxed);
    const float next = current + (target - current) * std::fmin(1.f, std::fmax(0.001f, coeff));
    smoothed[i].store(next, std::memory_order_relaxed);
    return next;
}

extern "C" float rmc_dsp_sidechain(float kickPeak, float amount) {
    const float env = duckEnv.load(std::memory_order_relaxed);
    const float attack = kickPeak > env ? 0.45f : 0.08f;
    const float next = env + (kickPeak - env) * attack;
    duckEnv.store(next, std::memory_order_relaxed);
    const float duck = std::fmin(1.f, std::fmax(0.f, next * amount));
    return 1.f - duck * 0.72f;
}
