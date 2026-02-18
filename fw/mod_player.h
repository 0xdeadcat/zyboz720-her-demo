// mod_player.h — ProTracker .MOD format player
#ifndef MOD_PLAYER_H
#define MOD_PLAYER_H

#include <stdint.h>

// Maximum module parameters
#define MOD_MAX_PATTERNS    128
#define MOD_MAX_SAMPLES     31
#define MOD_MAX_CHANNELS    4
#define MOD_PATTERN_ROWS    64

// Sample descriptor
typedef struct {
    char     name[22];
    uint16_t length;       // In words (multiply by 2 for bytes)
    int8_t   finetune;     // -8 to +7
    uint8_t  volume;       // 0-64
    uint16_t loop_start;   // In words
    uint16_t loop_length;  // In words (>1 means loop active)
    const int8_t *data;    // Pointer to sample data in memory
} mod_sample_t;

// Channel state
typedef struct {
    const int8_t *sample_data;
    uint32_t sample_length;    // In bytes
    uint32_t loop_start;       // In bytes
    uint32_t loop_length;      // In bytes
    uint32_t position;         // Fixed-point 16.16
    uint32_t increment;        // Fixed-point 16.16 (playback speed)
    uint16_t period;           // Amiga period value
    uint8_t  volume;           // 0-64
    uint8_t  sample_num;       // Current sample number

    // Effect state
    uint8_t  effect;
    uint8_t  effect_param;
    uint16_t target_period;    // For portamento
    uint8_t  vibrato_speed;
    uint8_t  vibrato_depth;
    uint8_t  vibrato_pos;
    uint8_t  tremolo_speed;
    uint8_t  tremolo_depth;
    uint8_t  tremolo_pos;
    uint8_t  arpeggio_tick;
    uint16_t port_speed;
} mod_channel_t;

// Module state
typedef struct {
    // Module data
    char     title[20];
    uint8_t  num_patterns;
    uint8_t  song_length;      // Number of positions in order table
    uint8_t  order[128];       // Pattern order table
    const uint8_t *pattern_data[MOD_MAX_PATTERNS];
    mod_sample_t samples[MOD_MAX_SAMPLES];

    // Playback state
    mod_channel_t channels[MOD_MAX_CHANNELS];
    uint8_t  current_order;
    uint8_t  current_row;
    uint8_t  current_tick;
    uint8_t  speed;            // Ticks per row (default 6)
    uint8_t  tempo;            // BPM (default 125)
    uint32_t samples_per_tick; // Audio samples per tick

    // Mixing
    int16_t  mix_buffer_l[1024];
    int16_t  mix_buffer_r[1024];
    uint32_t mix_pos;
    uint32_t mix_len;

    uint8_t  playing;
} mod_state_t;

// Initialize MOD player and parse module file
// mod_data: pointer to .MOD file data in memory
// Returns 0 on success, -1 on error
int mod_init(mod_state_t *state, const uint8_t *mod_data, uint32_t mod_size);

// Generate the next audio sample (16-bit stereo)
// Returns interleaved L/R sample as {right[31:16], left[15:0]}
uint32_t mod_mix_sample(mod_state_t *state);

// Start/stop playback
void mod_play(mod_state_t *state);
void mod_stop(mod_state_t *state);

// Get current playback position info
uint8_t mod_get_order(mod_state_t *state);
uint8_t mod_get_row(mod_state_t *state);

#endif // MOD_PLAYER_H
