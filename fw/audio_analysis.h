// audio_analysis.h — Band energy analysis and beat detection
#ifndef AUDIO_ANALYSIS_H
#define AUDIO_ANALYSIS_H

#include <stdint.h>

// Analysis state
typedef struct {
    // IIR filter states (Q15 fixed-point)
    int32_t bass_lp_z1, bass_lp_z2;   // Low-pass at 200 Hz
    int32_t bass_hp_z1, bass_hp_z2;   // High-pass at 20 Hz
    int32_t mid_lp_z1, mid_lp_z2;     // Low-pass at 2000 Hz
    int32_t mid_hp_z1, mid_hp_z2;     // High-pass at 200 Hz
    int32_t high_lp_z1, high_lp_z2;   // Low-pass at 8000 Hz
    int32_t high_hp_z1, high_hp_z2;   // High-pass at 2000 Hz

    // RMS energy accumulators
    uint32_t bass_energy_acc;
    uint32_t mid_energy_acc;
    uint32_t high_energy_acc;
    uint32_t sample_count;

    // Smoothed energy levels (0-255)
    uint8_t bass_level;
    uint8_t mid_level;
    uint8_t high_level;

    // Beat detection
    uint32_t bass_avg;        // Rolling average of bass energy
    uint8_t  beat_active;     // Beat detected flag
    uint8_t  beat_cooldown;   // Minimum time between beats
    uint32_t beat_decay;      // Decaying beat intensity
} audio_analysis_t;

// Initialize analysis state
void audio_analysis_init(audio_analysis_t *a);

// Feed a mono sample (average of L+R) into the analyzer
// Call this for every audio sample
void audio_analysis_feed(audio_analysis_t *a, int16_t sample);

// Get packed analysis result for PL register
// [7:0]=bass, [15:8]=mid, [23:16]=high, [31:24]=beat
uint32_t audio_analysis_get_levels(audio_analysis_t *a);

#endif // AUDIO_ANALYSIS_H
