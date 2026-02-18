// fractal_ctrl.h — Fractal visualization control
#ifndef FRACTAL_CTRL_H
#define FRACTAL_CTRL_H

#include <stdint.h>

// Fractal control state
typedef struct {
    // Current fractal parameters (Q4.28)
    int32_t center_re;
    int32_t center_im;
    int32_t zoom;         // Pixel step size (smaller = more zoomed)
    int32_t julia_cr;
    int32_t julia_ci;
    uint8_t max_iter;
    uint8_t palette_offset;
    uint8_t palette_sel;
    uint8_t mode;         // 0=Mandelbrot, 1=Julia

    // Animation state
    int32_t zoom_speed;   // Zoom rate (multiplier per frame)
    int32_t julia_angle;  // Angle for Julia C parameter path (Q4.28)
    int32_t julia_speed;  // Angular speed
    uint32_t frame_count;

    // Target coordinates for zoom path
    int32_t target_re;
    int32_t target_im;

    // Music reactivity weights
    uint8_t bass_level;
    uint8_t mid_level;
    uint8_t high_level;
    uint8_t beat;
} fractal_ctrl_t;

// Initialize fractal control state
void fractal_ctrl_init(fractal_ctrl_t *fc);

// Update fractal parameters based on music analysis
// Call once per frame (~60 Hz ideally, or per render cycle ~4 Hz)
void fractal_ctrl_update(fractal_ctrl_t *fc, uint32_t audio_levels);

// Write current parameters to hardware registers
void fractal_ctrl_apply(fractal_ctrl_t *fc);

// Trigger a new fractal render
void fractal_ctrl_render(fractal_ctrl_t *fc);

// Check if render is complete
int fractal_ctrl_busy(void);

#endif // FRACTAL_CTRL_H
