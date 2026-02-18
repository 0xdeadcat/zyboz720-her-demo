// audio_analysis.c — Band energy analysis and beat detection
// Simple IIR band-pass filters (no FFT needed)
//   Bass: 20-200 Hz
//   Mid: 200-2000 Hz
//   High: 2000-8000 Hz
// RMS energy per band, exponential moving average smoothing
// Beat detection: bass energy spike > 1.5× rolling average

#include "audio_analysis.h"
#include "platform.h"

// IIR filter coefficients (Q15 fixed-point)
// Simple 1st-order IIR: y[n] = alpha * x[n] + (1 - alpha) * y[n-1]
// alpha = 2*pi*fc / (sample_rate + 2*pi*fc)

// For sample rate ~48828 Hz:
// LP 200 Hz:  alpha ≈ 0.0256 → Q15 = 839
// LP 2000 Hz: alpha ≈ 0.2045 → Q15 = 6702
// LP 8000 Hz: alpha ≈ 0.5067 → Q15 = 16601
// HP coefficients: same alpha, different structure

#define LP_200_ALPHA   839
#define LP_2000_ALPHA  6702
#define LP_8000_ALPHA  16601
#define Q15_ONE        32768

// Analysis window size (samples before computing energy)
#define WINDOW_SIZE    512

// Energy smoothing factor (exponential moving average)
#define SMOOTH_ALPHA   48  // out of 256 (≈ 19% new, 81% old) — ~50ms time constant

// Beat detection threshold: 1.25× average (stored as 5/4)
#define BEAT_THRESHOLD_NUM  5
#define BEAT_THRESHOLD_DEN  4
#define BEAT_COOLDOWN_MS    70   // Minimum time between beats
#define BEAT_COOLDOWN_SAMPLES ((AUDIO_SAMPLE_RATE * BEAT_COOLDOWN_MS) / 1000)

void audio_analysis_init(audio_analysis_t *a) {
    a->bass_lp_z1 = 0; a->bass_lp_z2 = 0;
    a->bass_hp_z1 = 0; a->bass_hp_z2 = 0;
    a->mid_lp_z1 = 0;  a->mid_lp_z2 = 0;
    a->mid_hp_z1 = 0;  a->mid_hp_z2 = 0;
    a->high_lp_z1 = 0; a->high_lp_z2 = 0;
    a->high_hp_z1 = 0; a->high_hp_z2 = 0;

    a->bass_energy_acc = 0;
    a->mid_energy_acc = 0;
    a->high_energy_acc = 0;
    a->sample_count = 0;

    a->bass_level = 0;
    a->mid_level = 0;
    a->high_level = 0;

    a->bass_avg = 0;
    a->beat_active = 0;
    a->beat_cooldown = 0;
    a->beat_decay = 0;
}

// Simple 1st-order low-pass IIR filter
static inline int32_t iir_lowpass(int32_t input, int32_t *z1, int32_t alpha) {
    // y = alpha * x + (1-alpha) * y_prev
    int32_t out = (alpha * input + (Q15_ONE - alpha) * (*z1)) >> 15;
    *z1 = out;
    return out;
}

// High-pass = input - low-pass(input)
static inline int32_t iir_highpass(int32_t input, int32_t *z1, int32_t alpha) {
    int32_t lp = iir_lowpass(input, z1, alpha);
    return input - lp;
}

void audio_analysis_feed(audio_analysis_t *a, int16_t sample) {
    int32_t s = (int32_t)sample;

    // Band-pass filtering
    // Bass (20-200 Hz): HP at 20 Hz then LP at 200 Hz
    // Using very low alpha for 20 Hz HP (≈ 0.0026 → Q15 ≈ 84)
    int32_t bass = iir_highpass(s, &a->bass_hp_z1, 84);
    bass = iir_lowpass(bass, &a->bass_lp_z1, LP_200_ALPHA);

    // Mid (200-2000 Hz)
    int32_t mid = iir_highpass(s, &a->mid_hp_z1, LP_200_ALPHA);
    mid = iir_lowpass(mid, &a->mid_lp_z1, LP_2000_ALPHA);

    // High (2000-8000 Hz)
    int32_t high = iir_highpass(s, &a->high_hp_z1, LP_2000_ALPHA);
    high = iir_lowpass(high, &a->high_lp_z1, LP_8000_ALPHA);

    // Accumulate squared energy (for RMS)
    a->bass_energy_acc += (uint32_t)((bass * bass) >> 16);
    a->mid_energy_acc += (uint32_t)((mid * mid) >> 16);
    a->high_energy_acc += (uint32_t)((high * high) >> 16);
    a->sample_count++;

    // Beat cooldown decrement
    if (a->beat_cooldown > 0)
        a->beat_cooldown--;

    // Beat decay
    if (a->beat_decay > 0)
        a->beat_decay -= (a->beat_decay >> 4) + 1;

    // Process window when enough samples accumulated
    if (a->sample_count >= WINDOW_SIZE) {
        // Compute RMS-like energy (just use average of squared values)
        uint32_t bass_rms = a->bass_energy_acc / WINDOW_SIZE;
        uint32_t mid_rms = a->mid_energy_acc / WINDOW_SIZE;
        uint32_t high_rms = a->high_energy_acc / WINDOW_SIZE;

        // Scale to 0-255 range (heuristic scaling, 4× more sensitive)
        uint32_t bass_scaled = bass_rms >> 2;
        uint32_t mid_scaled = mid_rms >> 2;
        uint32_t high_scaled = high_rms >> 2;
        if (bass_scaled > 255) bass_scaled = 255;
        if (mid_scaled > 255) mid_scaled = 255;
        if (high_scaled > 255) high_scaled = 255;

        // Exponential moving average smoothing
        a->bass_level = (uint8_t)(((256 - SMOOTH_ALPHA) * a->bass_level +
                                    SMOOTH_ALPHA * bass_scaled) >> 8);
        a->mid_level  = (uint8_t)(((256 - SMOOTH_ALPHA) * a->mid_level +
                                    SMOOTH_ALPHA * mid_scaled) >> 8);
        a->high_level = (uint8_t)(((256 - SMOOTH_ALPHA) * a->high_level +
                                    SMOOTH_ALPHA * high_scaled) >> 8);

        // Beat detection on bass band
        // Rolling average of bass energy
        a->bass_avg = ((a->bass_avg * 15) + bass_rms) >> 4;

        if (bass_rms > (a->bass_avg * BEAT_THRESHOLD_NUM / BEAT_THRESHOLD_DEN) &&
            a->beat_cooldown == 0 &&
            bass_rms > 100) {  // Minimum energy threshold
            a->beat_active = 1;
            a->beat_cooldown = BEAT_COOLDOWN_SAMPLES / WINDOW_SIZE;
            a->beat_decay = 255;
        } else {
            a->beat_active = 0;
        }

        // Reset accumulators
        a->bass_energy_acc = 0;
        a->mid_energy_acc = 0;
        a->high_energy_acc = 0;
        a->sample_count = 0;
    }
}

uint32_t audio_analysis_get_levels(audio_analysis_t *a) {
    uint8_t beat = (uint8_t)(a->beat_decay > 255 ? 255 : a->beat_decay);
    return ((uint32_t)beat << 24) |
           ((uint32_t)a->high_level << 16) |
           ((uint32_t)a->mid_level << 8) |
           (uint32_t)a->bass_level;
}
