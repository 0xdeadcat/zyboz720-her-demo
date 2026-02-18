// fractal_ctrl.c — Fractal visualization control
// Auto-zoom into interesting Mandelbrot coordinates
// Julia morphing along Mandelbrot boundary
// Music-reactive parameter mapping:
//   - Bass energy → zoom speed
//   - Mid energy → palette rotation speed
//   - High energy → max iteration count
//   - Beat detection → Julia C parameter jump / mode switch

#include "fractal_ctrl.h"
#include "platform.h"

// Interesting Mandelbrot zoom targets
// These are coordinates along the Mandelbrot boundary that look great when zoomed
static const struct {
    int32_t re;   // Q4.28
    int32_t im;   // Q4.28
} zoom_targets[] = {
    { FLOAT_TO_Q428(-0.7436439),  FLOAT_TO_Q428(0.1318259) },   // Seahorse valley
    { FLOAT_TO_Q428(-0.1011),     FLOAT_TO_Q428(0.9563) },       // Spiral
    { FLOAT_TO_Q428(-1.25066),    FLOAT_TO_Q428(0.02012) },      // Elephant valley
    { FLOAT_TO_Q428(-0.748),      FLOAT_TO_Q428(0.1) },          // Another spiral
    { FLOAT_TO_Q428(-0.235125),   FLOAT_TO_Q428(0.827215) },     // Dendrite
    { FLOAT_TO_Q428(-1.7497591),  FLOAT_TO_Q428(0.0) },          // Deep bulb tip
};
#define NUM_TARGETS (sizeof(zoom_targets) / sizeof(zoom_targets[0]))

// Julia C parameter path points along Mandelbrot boundary
// These trace the cardioid: c = (e^(it)/2 - e^(2it)/4)
// Pre-computed at intervals for smooth morphing
static const struct {
    int32_t cr;
    int32_t ci;
} julia_path[] = {
    { FLOAT_TO_Q428(-0.70176),  FLOAT_TO_Q428(0.3842) },
    { FLOAT_TO_Q428(-0.835),    FLOAT_TO_Q428(0.2321) },
    { FLOAT_TO_Q428(-0.8),      FLOAT_TO_Q428(0.156) },
    { FLOAT_TO_Q428(-0.7269),   FLOAT_TO_Q428(0.1889) },
    { FLOAT_TO_Q428(0.285),     FLOAT_TO_Q428(0.01) },
    { FLOAT_TO_Q428(0.285),     FLOAT_TO_Q428(0.535) },
    { FLOAT_TO_Q428(-0.4),      FLOAT_TO_Q428(0.6) },
    { FLOAT_TO_Q428(0.355),     FLOAT_TO_Q428(0.355) },
    { FLOAT_TO_Q428(-0.54),     FLOAT_TO_Q428(0.54) },
    { FLOAT_TO_Q428(-0.12256),  FLOAT_TO_Q428(0.74486) },
    { FLOAT_TO_Q428(-0.194),    FLOAT_TO_Q428(0.6557) },
    { FLOAT_TO_Q428(-0.12),     FLOAT_TO_Q428(-0.77) },
};
#define NUM_JULIA_POINTS (sizeof(julia_path) / sizeof(julia_path[0]))

// Simple Q4.28 multiply (using 64-bit intermediary)
static inline int32_t q428_mul(int32_t a, int32_t b) {
    int64_t product = (int64_t)a * (int64_t)b;
    return (int32_t)(product >> 28);
}

void fractal_ctrl_init(fractal_ctrl_t *fc) {
    // Start with Mandelbrot overview
    fc->center_re = FLOAT_TO_Q428(-0.5);
    fc->center_im = FLOAT_TO_Q428(0.0);
    fc->zoom = FLOAT_TO_Q428(0.003);      // ~3.0/1280 per pixel → full set visible
    fc->max_iter = 64;
    fc->mode = 0;  // Mandelbrot

    fc->julia_cr = FLOAT_TO_Q428(-0.7);
    fc->julia_ci = FLOAT_TO_Q428(0.27015);
    fc->palette_offset = 0;
    fc->palette_sel = 0;

    // Animation
    fc->zoom_speed = FLOAT_TO_Q428(0.98);  // Zoom in 2% per frame
    fc->julia_angle = 0;
    fc->julia_speed = FLOAT_TO_Q428(0.02);
    fc->frame_count = 0;

    fc->target_re = zoom_targets[0].re;
    fc->target_im = zoom_targets[0].im;

    fc->bass_level = 0;
    fc->mid_level = 0;
    fc->high_level = 0;
    fc->beat = 0;

    // Set framebuffer addresses
    REG_WR(REG_FB_BASE_0, FB0_BASE);
    REG_WR(REG_FB_BASE_1, FB1_BASE);
}

void fractal_ctrl_update(fractal_ctrl_t *fc, uint32_t audio_levels) {
    fc->bass_level = audio_levels & 0xFF;
    fc->mid_level  = (audio_levels >> 8) & 0xFF;
    fc->high_level = (audio_levels >> 16) & 0xFF;
    fc->beat       = (audio_levels >> 24) & 0xFF;

    fc->frame_count++;

    // ================================================================
    // Zoom control: continuously zoom toward target
    // Bass energy modulates zoom speed
    // ================================================================
    int32_t base_zoom_speed = FLOAT_TO_Q428(0.985);
    int32_t bass_boost = ((int32_t)fc->bass_level * FLOAT_TO_Q428(0.01)) >> 8;
    int32_t effective_zoom_speed = base_zoom_speed - bass_boost;

    // Clamp zoom speed
    if (effective_zoom_speed < FLOAT_TO_Q428(0.92))
        effective_zoom_speed = FLOAT_TO_Q428(0.92);

    // Flash zoom punch on strong beat
    if (fc->beat > 128)
        effective_zoom_speed = q428_mul(effective_zoom_speed, FLOAT_TO_Q428(0.93));

    // Smoothly move center toward target (lerp)
    int32_t dx = fc->target_re - fc->center_re;
    int32_t dy = fc->target_im - fc->center_im;
    fc->center_re += dx >> 5;  // Move 1/32 of the way each frame
    fc->center_im += dy >> 5;

    // Apply zoom
    fc->zoom = q428_mul(fc->zoom, effective_zoom_speed);

    // Zoom limit: reset when zoomed too deep (zoom < ~1e-6)
    if (fc->zoom < FLOAT_TO_Q428(0.0000001) || fc->zoom <= 0) {
        // Pick next zoom target
        uint32_t target_idx = (fc->frame_count / 300) % NUM_TARGETS;
        fc->target_re = zoom_targets[target_idx].re;
        fc->target_im = zoom_targets[target_idx].im;
        fc->zoom = FLOAT_TO_Q428(0.003);
        fc->center_re = FLOAT_TO_Q428(-0.5);
        fc->center_im = FLOAT_TO_Q428(0.0);
    }

    // ================================================================
    // Max iteration: increase with zoom depth for more detail
    // High-frequency energy adds extra iterations
    // ================================================================
    // Base iterations scale with zoom: more zoom → more iterations
    int32_t zoom_depth = FLOAT_TO_Q428(0.003);
    uint8_t base_iter = 32;
    if (fc->zoom < zoom_depth) {
        // Rough log2 estimate of zoom depth
        int32_t z = fc->zoom;
        uint8_t extra = 0;
        while (z < (zoom_depth >> 1) && extra < 192) {
            z <<= 1;
            extra += 8;
        }
        base_iter += extra;
    }
    base_iter += fc->high_level >> 3;  // High energy adds up to 31 more
    if (base_iter > 255) base_iter = 255;
    if (base_iter < 32) base_iter = 32;
    fc->max_iter = base_iter;

    // ================================================================
    // Palette rotation: speed tied to mid-frequency energy
    // ================================================================
    uint8_t palette_speed = 1 + (fc->mid_level * 11 >> 8);  // 1-12 per frame
    fc->palette_offset += palette_speed;

    // ================================================================
    // Mode switching and Julia morphing on beat
    // ================================================================
    if (fc->beat > 128) {
        // Strong beat: potentially switch mode or change Julia params
        if (fc->frame_count % 360 < 180) {
            // Mandelbrot phase
            fc->mode = 0;
        } else {
            // Julia phase
            fc->mode = 1;
            // Pick new Julia C from path
            uint32_t julia_idx = (fc->frame_count / 50) % NUM_JULIA_POINTS;
            // Smooth interpolation toward target (snappier 1/4 lerp)
            int32_t target_cr = julia_path[julia_idx].cr;
            int32_t target_ci = julia_path[julia_idx].ci;
            fc->julia_cr += (target_cr - fc->julia_cr) >> 2;
            fc->julia_ci += (target_ci - fc->julia_ci) >> 2;
        }
    }

    // Palette selection: cycle on lighter beats
    if (fc->beat > 180) {
        fc->palette_sel = (fc->palette_sel + 1) & 0x03;
    }
}

void fractal_ctrl_apply(fractal_ctrl_t *fc) {
    REG_WR(REG_CENTER_RE, (uint32_t)fc->center_re);
    REG_WR(REG_CENTER_IM, (uint32_t)fc->center_im);
    REG_WR(REG_ZOOM, (uint32_t)fc->zoom);
    REG_WR(REG_MAX_ITER, fc->max_iter);
    REG_WR(REG_JULIA_CR, (uint32_t)fc->julia_cr);
    REG_WR(REG_JULIA_CI, (uint32_t)fc->julia_ci);
    REG_WR(REG_PALETTE_OFFSET, fc->palette_offset);
    REG_WR(REG_PALETTE_SEL, fc->palette_sel);
}

void fractal_ctrl_render(fractal_ctrl_t *fc) {
    uint32_t ctrl = CTRL_START_RENDER;
    if (fc->mode)
        ctrl |= CTRL_MODE_JULIA;
    REG_WR(REG_CTRL, ctrl);
}

int fractal_ctrl_busy(void) {
    return REG_RD(REG_STATUS) & STATUS_BUSY;
}
