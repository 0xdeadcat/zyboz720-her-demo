// main.c — Zybo Z7-20 Chiptune Demoscene Fractal Demo
// Main loop: init hardware → parse MOD → play + render + analyze cycle
//
// Flow:
// 1. Initialize SSM2603 codec via I2C
// 2. Parse .MOD file from DDR3
// 3. Start playback + initial fractal render
// 4. Main loop:
//    a. Feed audio samples to FIFO (keep it topped up)
//    b. Analyze audio for bass/mid/high/beat
//    c. Update fractal parameters based on music
//    d. Trigger fractal re-render when engine is idle
//    e. Update palette offset for color cycling

#include "platform.h"
#include "codec_init.h"
#include "mod_player.h"
#include "audio_analysis.h"
#include "fractal_ctrl.h"
#include <string.h>
#include "xil_cache.h"

// Global state
static mod_state_t       mod_state;
static audio_analysis_t  audio_state;
static fractal_ctrl_t    fractal_state;

// Palette cycling timer (for 60fps-ish updates independent of fractal render)
static uint64_t palette_timer = 0;
#define PALETTE_UPDATE_INTERVAL  (TIMER_FREQ / 60)  // ~60 Hz

void main(void) {
    // Enable global timer
    REG_WR(TIMER_CTRL, 0x01);

    // Wait for PL clocks to stabilize and SSM2603 to PLL-lock onto MCLK.
    // On QSPI boot the FSBL jumps here almost immediately after PL programming.
    // Use a simple volatile loop — NOT timer-based delay — because the global
    // timer state inherited from FSBL can cause delay_ms() to hang.
    for (volatile int i = 0; i < 100000000; i++);  // ~500ms at 650 MHz

    // ================================================================
    // Phase 1: Initialize audio codec
    // ================================================================
    codec_init();
    for (volatile int i = 0; i < 20000000; i++);  // ~100ms settle

    // ================================================================
    // Phase 2: Parse .MOD file
    // ================================================================
    Xil_DCacheInvalidateRange((INTPTR)MOD_BASE, MOD_MAX_SIZE);

    const uint8_t *mod_data = (const uint8_t *)MOD_BASE;

    // Check if MOD data is present (look for non-zero header)
    int mod_loaded = 0;
    if (mod_data[0] != 0 || mod_data[1] != 0) {
        if (mod_init(&mod_state, mod_data, MOD_MAX_SIZE) == 0) {
            mod_loaded = 1;
        }
    }

    // ================================================================
    // Phase 3: Initialize subsystems
    // ================================================================
    audio_analysis_init(&audio_state);
    fractal_ctrl_init(&fractal_state);

    // Set initial framebuffer addresses
    REG_WR(REG_FB_BASE_0, FB0_BASE);
    REG_WR(REG_FB_BASE_1, FB1_BASE);

    // Clear framebuffers (flush cache so PL scanout sees zeros via HP port)
    memset((void *)FB0_BASE, 0, FB_SIZE);
    memset((void *)FB1_BASE, 0, FB_SIZE);
    Xil_DCacheFlush();

    // Start initial fractal render
    fractal_ctrl_apply(&fractal_state);
    fractal_ctrl_render(&fractal_state);

    // Start MOD playback
    if (mod_loaded) {
        mod_play(&mod_state);
    }

    palette_timer = get_timer();

    // ================================================================
    // Phase 4: Main loop
    // ================================================================
    while (1) {
        // ============================================================
        // Audio: keep FIFO topped up (bounded to avoid stalling main loop)
        // ============================================================
        uint32_t audio_status = REG_RD(REG_AUDIO_STATUS);
        int fifo_writes = 0;

        while (!(audio_status & AUDIO_FIFO_FULL) &&
               AUDIO_FIFO_FILL(audio_status) < 200 &&
               fifo_writes < 32) {

            uint32_t sample;
            if (mod_loaded) {
                sample = mod_mix_sample(&mod_state);
            } else {
                // No MOD loaded — generate a simple test tone (440 Hz)
                static uint32_t phase = 0;
                // Symmetric triangle wave: p cycles 0..65535
                int16_t val;
                uint16_t p = (uint16_t)(phase & 0xFFFF);
                if (p < 0x8000u)
                    val = (int16_t)((int32_t)p - 0x4000);  // -16384 to +16383
                else
                    val = (int16_t)(0xBFFF - (int32_t)p);   // +16383 to -16384
                val >>= 2;  // Scale to ~quarter volume (-4096 to +4095)
                phase += 591;  // ~440 Hz at ~48828 Hz sample rate
                sample = ((uint32_t)(uint16_t)val << 16) | (uint16_t)val;
            }

            REG_WR(REG_AUDIO_SAMPLE, sample);
            fifo_writes++;

            // Feed mono mix to audio analyzer
            int16_t left  = (int16_t)(sample & 0xFFFF);
            int16_t right = (int16_t)(sample >> 16);
            int16_t mono  = (left >> 1) + (right >> 1);
            audio_analysis_feed(&audio_state, mono);

            audio_status = REG_RD(REG_AUDIO_STATUS);
        }

        // ============================================================
        // Update beat/analysis register for PL (visual feedback LEDs)
        // ============================================================
        uint32_t levels = audio_analysis_get_levels(&audio_state);
        REG_WR(REG_BEAT_PULSE, levels);

        // ============================================================
        // Palette cycling at ~60fps
        // ============================================================
        uint64_t now = get_timer();
        if ((now - palette_timer) >= PALETTE_UPDATE_INTERVAL) {
            palette_timer = now;

            // Update palette offset (color cycling creates constant visual motion)
            fractal_ctrl_update(&fractal_state, levels);

            // Always update palette offset for smooth cycling
            REG_WR(REG_PALETTE_OFFSET, fractal_state.palette_offset);
            REG_WR(REG_PALETTE_SEL, fractal_state.palette_sel);
        }

        // ============================================================
        // Fractal render management
        // ============================================================
        if (!fractal_ctrl_busy()) {
            // Previous render complete — swap buffers and start new render
            REG_WR(REG_CTRL, CTRL_SWAP_BUF);

            // Apply updated fractal parameters
            fractal_ctrl_apply(&fractal_state);

            // Trigger new render
            fractal_ctrl_render(&fractal_state);
        }
    }
}
