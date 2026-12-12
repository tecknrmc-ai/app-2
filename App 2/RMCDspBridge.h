#pragma once

#ifdef __cplusplus
extern "C" {
#endif

void rmc_dsp_set_peak(int slot, float left, float right);
float rmc_dsp_peak_l(int slot);
float rmc_dsp_peak_r(int slot);
void rmc_dsp_set_gr(int slot, float db);
float rmc_dsp_gr(int slot);
void rmc_dsp_set_playhead(float beats);
float rmc_dsp_playhead(void);
void rmc_dsp_set_envelope(int slot, float value);
float rmc_dsp_envelope(int slot);
float rmc_dsp_smooth(int slot, float target, float coeff);
float rmc_dsp_sidechain(float kickPeak, float amount);

#ifdef __cplusplus
}
#endif
