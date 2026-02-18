// mod_player.c — ProTracker .MOD format parser, 4-channel mixer, effects
// Supports standard 4-channel M.K. format
// Effects: 0 (arpeggio), 1 (porta up), 2 (porta down), 3 (tone porta),
//          4 (vibrato), A (vol slide), B (pos jump), C (set vol),
//          D (pattern break), F (set speed/tempo)

#include "mod_player.h"
#include "platform.h"
#include <string.h>

// Amiga period table for finetune 0 (C-1 to B-3, 3 octaves × 12 notes)
static const uint16_t period_table[36] = {
    856, 808, 762, 720, 678, 640, 604, 570, 538, 508, 480, 453,  // Octave 1
    428, 404, 381, 360, 339, 320, 302, 285, 269, 254, 240, 226,  // Octave 2
    214, 202, 190, 180, 170, 160, 151, 143, 135, 127, 120, 113   // Octave 3
};

// Sine table for vibrato/tremolo (64 entries, 0-255)
static const int8_t sine_table[64] = {
      0,  12,  25,  37,  49,  60,  71,  81,  90,  98, 106, 112, 117, 122, 125, 126,
    127, 126, 125, 122, 117, 112, 106,  98,  90,  81,  71,  60,  49,  37,  25,  12,
      0, -12, -25, -37, -49, -60, -71, -81, -90, -98,-106,-112,-117,-122,-125,-126,
   -127,-126,-125,-122,-117,-112,-106, -98, -90, -81, -71, -60, -49, -37, -25, -12
};

static inline uint16_t read_be16(const uint8_t *p) {
    return ((uint16_t)p[0] << 8) | p[1];
}

int mod_init(mod_state_t *state, const uint8_t *mod_data, uint32_t mod_size) {
    if (!state || !mod_data || mod_size < 1084)
        return -1;

    memset(state, 0, sizeof(mod_state_t));

    // Copy title (bytes 0-19)
    memcpy(state->title, mod_data, 20);

    // Check for M.K. tag at offset 1080
    const char *tag = (const char *)(mod_data + 1080);
    if (!(tag[0] == 'M' && tag[1] == '.' && tag[2] == 'K' && tag[3] == '.') &&
        !(tag[0] == '4' && tag[1] == 'C' && tag[2] == 'H' && tag[3] == 'N') &&
        !(tag[0] == 'F' && tag[1] == 'L' && tag[2] == 'T' && tag[3] == '4')) {
        // Not a recognized 4-channel MOD
        return -1;
    }

    // Parse 31 sample headers (bytes 20-949, 30 bytes each)
    const uint8_t *p = mod_data + 20;
    for (int i = 0; i < 31; i++) {
        memcpy(state->samples[i].name, p, 22);
        state->samples[i].length = read_be16(p + 22);
        state->samples[i].finetune = p[24] & 0x0F;
        if (state->samples[i].finetune > 7)
            state->samples[i].finetune -= 16;  // Sign extend
        state->samples[i].volume = p[25];
        if (state->samples[i].volume > 64)
            state->samples[i].volume = 64;
        state->samples[i].loop_start = read_be16(p + 26);
        state->samples[i].loop_length = read_be16(p + 28);
        p += 30;
    }

    // Song length and order table (bytes 950-1079)
    state->song_length = mod_data[950];
    // mod_data[951] is restart position (often 127 or 0)
    memcpy(state->order, mod_data + 952, 128);

    // Find highest pattern number
    state->num_patterns = 0;
    for (int i = 0; i < 128; i++) {
        if (state->order[i] > state->num_patterns)
            state->num_patterns = state->order[i];
    }
    state->num_patterns++;  // 0-indexed → count

    // Pattern data starts at byte 1084
    // Each pattern = 64 rows × 4 channels × 4 bytes = 1024 bytes
    const uint8_t *pattern_base = mod_data + 1084;
    for (int i = 0; i < state->num_patterns; i++) {
        state->pattern_data[i] = pattern_base + (i * 1024);
    }

    // Sample data follows pattern data
    const uint8_t *sample_base = pattern_base + (state->num_patterns * 1024);
    for (int i = 0; i < 31; i++) {
        uint32_t len = state->samples[i].length * 2;  // Words → bytes
        if (len > 0 && (sample_base + len <= mod_data + mod_size)) {
            state->samples[i].data = (const int8_t *)sample_base;
            sample_base += len;
        } else {
            state->samples[i].data = NULL;
            state->samples[i].length = 0;
        }
    }

    // Initialize playback state
    state->speed = 6;
    state->tempo = 125;
    state->current_order = 0;
    state->current_row = 0;
    state->current_tick = 0;
    state->playing = 0;
    state->mix_pos = 0;
    state->mix_len = 0;

    // Calculate samples per tick: sample_rate * 5 / (2 * tempo)
    state->samples_per_tick = (AUDIO_SAMPLE_RATE * 5) / (2 * state->tempo);

    return 0;
}

// Convert Amiga period to playback increment (fixed-point 16.16)
static uint32_t period_to_increment(uint16_t period) {
    if (period == 0) return 0;
    // Amiga PAL clock = 3546895 Hz
    // increment = amiga_clock / (period * sample_rate) * 65536
    // Simplified: (3546895 * 65536) / (period * AUDIO_SAMPLE_RATE)
    // To avoid overflow: (3546895 / AUDIO_SAMPLE_RATE) * 65536 / period
    // ≈ 72.64 * 65536 / period ≈ 4760371 / period
    return 4760371U / period;
}

static void process_note(mod_state_t *state, int ch, const uint8_t *note_data) {
    mod_channel_t *c = &state->channels[ch];

    // Decode note: [0] = sample_hi:4 | period_hi:4
    //              [1] = period_lo:8
    //              [2] = sample_lo:4 | effect:4
    //              [3] = effect_param:8
    uint8_t sample_num = (note_data[0] & 0xF0) | ((note_data[2] >> 4) & 0x0F);
    uint16_t period = ((note_data[0] & 0x0F) << 8) | note_data[1];
    uint8_t effect = note_data[2] & 0x0F;
    uint8_t param = note_data[3];

    c->effect = effect;
    c->effect_param = param;

    // Set sample if specified
    if (sample_num > 0 && sample_num <= 31) {
        c->sample_num = sample_num - 1;
        mod_sample_t *s = &state->samples[c->sample_num];
        c->sample_data = s->data;
        c->sample_length = s->length * 2;
        c->loop_start = s->loop_start * 2;
        c->loop_length = s->loop_length * 2;
        c->volume = s->volume;
    }

    // Set period/note if specified (and not tone portamento)
    if (period > 0 && effect != 3 && effect != 5) {
        c->period = period;
        c->increment = period_to_increment(period);
        c->position = 0;  // Restart sample
        c->vibrato_pos = 0;
    }

    // Handle immediate effects
    switch (effect) {
        case 0x03:  // Tone portamento
            if (period > 0) c->target_period = period;
            if (param > 0) c->port_speed = param;
            break;

        case 0x04:  // Vibrato
            if (param & 0xF0) c->vibrato_speed = (param >> 4) & 0x0F;
            if (param & 0x0F) c->vibrato_depth = param & 0x0F;
            break;

        case 0x0B:  // Position jump
            state->current_order = param;
            if (state->current_order >= state->song_length)
                state->current_order = 0;
            state->current_row = 0;
            break;

        case 0x0C:  // Set volume
            c->volume = (param > 64) ? 64 : param;
            break;

        case 0x0D:  // Pattern break
            state->current_row = ((param >> 4) * 10) + (param & 0x0F);
            if (state->current_row > 63) state->current_row = 0;
            state->current_order++;
            if (state->current_order >= state->song_length)
                state->current_order = 0;
            break;

        case 0x0F:  // Set speed/tempo
            if (param > 0) {
                if (param < 32)
                    state->speed = param;
                else {
                    state->tempo = param;
                    state->samples_per_tick = (AUDIO_SAMPLE_RATE * 5) / (2 * state->tempo);
                }
            }
            break;
    }
}

static void process_tick_effects(mod_state_t *state) {
    for (int ch = 0; ch < 4; ch++) {
        mod_channel_t *c = &state->channels[ch];
        uint8_t param = c->effect_param;

        switch (c->effect) {
            case 0x00:  // Arpeggio
                if (param > 0) {
                    c->arpeggio_tick = (c->arpeggio_tick + 1) % 3;
                    uint16_t p = c->period;
                    if (c->arpeggio_tick == 1) {
                        // Find period for +x semitones
                        int idx = -1;
                        for (int i = 0; i < 36; i++) {
                            if (period_table[i] == p) { idx = i; break; }
                        }
                        if (idx >= 0 && idx + (param >> 4) < 36)
                            p = period_table[idx + (param >> 4)];
                    } else if (c->arpeggio_tick == 2) {
                        int idx = -1;
                        for (int i = 0; i < 36; i++) {
                            if (period_table[i] == p) { idx = i; break; }
                        }
                        if (idx >= 0 && idx + (param & 0x0F) < 36)
                            p = period_table[idx + (param & 0x0F)];
                    }
                    c->increment = period_to_increment(p);
                }
                break;

            case 0x01:  // Portamento up
                c->period -= param;
                if (c->period < 113) c->period = 113;
                c->increment = period_to_increment(c->period);
                break;

            case 0x02:  // Portamento down
                c->period += param;
                if (c->period > 856) c->period = 856;
                c->increment = period_to_increment(c->period);
                break;

            case 0x03:  // Tone portamento
            case 0x05:  // Tone porta + vol slide
                if (c->period < c->target_period) {
                    c->period += c->port_speed;
                    if (c->period > c->target_period)
                        c->period = c->target_period;
                } else if (c->period > c->target_period) {
                    c->period -= c->port_speed;
                    if (c->period < c->target_period)
                        c->period = c->target_period;
                }
                c->increment = period_to_increment(c->period);
                if (c->effect == 0x05) goto vol_slide;
                break;

            case 0x04:  // Vibrato
            case 0x06:  // Vibrato + vol slide
            {
                int delta = (sine_table[c->vibrato_pos & 63] * c->vibrato_depth) >> 7;
                uint16_t p = c->period + delta;
                if (p < 113) p = 113;
                if (p > 856) p = 856;
                c->increment = period_to_increment(p);
                c->vibrato_pos += c->vibrato_speed;
                if (c->effect == 0x06) goto vol_slide;
                break;
            }

            case 0x0A:  // Volume slide
            vol_slide:
                if (param & 0xF0) {
                    c->volume += (param >> 4);
                    if (c->volume > 64) c->volume = 64;
                } else {
                    int vol = (int)c->volume - (param & 0x0F);
                    c->volume = (vol < 0) ? 0 : vol;
                }
                break;
        }
    }
}

static void advance_row(mod_state_t *state) {
    uint8_t pattern = state->order[state->current_order];
    if (pattern >= state->num_patterns) pattern = 0;

    const uint8_t *row = state->pattern_data[pattern] + (state->current_row * 16);

    // Process all 4 channels
    for (int ch = 0; ch < 4; ch++) {
        process_note(state, ch, row + (ch * 4));
    }
}

// Mix one tick's worth of audio into the mix buffer
static void mix_tick(mod_state_t *state) {
    uint32_t len = state->samples_per_tick;
    if (len > 1024) len = 1024;

    for (uint32_t i = 0; i < len; i++) {
        int32_t left = 0, right = 0;

        for (int ch = 0; ch < 4; ch++) {
            mod_channel_t *c = &state->channels[ch];

            if (!c->sample_data || c->sample_length == 0 || c->increment == 0)
                continue;

            // Get sample value (8-bit signed)
            uint32_t pos = c->position >> 16;
            if (pos >= c->sample_length) {
                if (c->loop_length > 2) {
                    // Loop
                    c->position = (uint32_t)c->loop_start << 16;
                    pos = c->loop_start;
                } else {
                    c->increment = 0;  // Stop playback
                    continue;
                }
            }

            int32_t sample = c->sample_data[pos];
            sample = (sample * c->volume) >> 2;  // Scale by volume (0-64 → 0-16 shift)

            // ProTracker panning: ch 0,3 = left, ch 1,2 = right
            if (ch == 0 || ch == 3) {
                left += sample;
                right += sample >> 2;  // Slight bleed
            } else {
                right += sample;
                left += sample >> 2;
            }

            // Advance position
            c->position += c->increment;

            // Handle looping
            if ((c->position >> 16) >= c->sample_length) {
                if (c->loop_length > 2) {
                    c->position = (uint32_t)c->loop_start << 16;
                }
            }
        }

        // Clamp to 16-bit
        if (left > 32767) left = 32767;
        if (left < -32768) left = -32768;
        if (right > 32767) right = 32767;
        if (right < -32768) right = -32768;

        state->mix_buffer_l[i] = (int16_t)left;
        state->mix_buffer_r[i] = (int16_t)right;
    }

    state->mix_pos = 0;
    state->mix_len = len;
}

void mod_play(mod_state_t *state) {
    state->playing = 1;
    state->current_order = 0;
    state->current_row = 0;
    state->current_tick = 0;
    state->mix_pos = 0;
    state->mix_len = 0;

    // Process first row
    advance_row(state);
    mix_tick(state);
}

void mod_stop(mod_state_t *state) {
    state->playing = 0;
}

uint32_t mod_mix_sample(mod_state_t *state) {
    if (!state->playing)
        return 0;

    // If we've consumed the current tick's samples, advance
    if (state->mix_pos >= state->mix_len) {
        state->current_tick++;

        if (state->current_tick >= state->speed) {
            // New row
            state->current_tick = 0;
            state->current_row++;

            if (state->current_row >= MOD_PATTERN_ROWS) {
                state->current_row = 0;
                state->current_order++;
                if (state->current_order >= state->song_length)
                    state->current_order = 0;  // Loop song
            }

            advance_row(state);
        } else {
            // Between rows — process tick effects
            process_tick_effects(state);
        }

        mix_tick(state);
    }

    // Return current sample
    int16_t left  = state->mix_buffer_l[state->mix_pos];
    int16_t right = state->mix_buffer_r[state->mix_pos];
    state->mix_pos++;

    return ((uint32_t)(uint16_t)right << 16) | (uint16_t)left;
}

uint8_t mod_get_order(mod_state_t *state) {
    return state->current_order;
}

uint8_t mod_get_row(mod_state_t *state) {
    return state->current_row;
}
