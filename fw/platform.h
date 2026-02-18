// platform.h — Register base addresses and helper macros
// Zybo Z7-20 Chiptune Demoscene Fractal Project

#ifndef PLATFORM_H
#define PLATFORM_H

#include <stdint.h>

// AXI-Lite register base (mapped via Zynq PS AXI GP0)
#define FRACTAL_BASE    0x43C00000

// Register offsets
#define REG_CTRL            (FRACTAL_BASE + 0x00)
#define REG_STATUS          (FRACTAL_BASE + 0x04)
#define REG_CENTER_RE       (FRACTAL_BASE + 0x08)
#define REG_CENTER_IM       (FRACTAL_BASE + 0x0C)
#define REG_ZOOM            (FRACTAL_BASE + 0x10)
#define REG_MAX_ITER        (FRACTAL_BASE + 0x14)
#define REG_JULIA_CR        (FRACTAL_BASE + 0x18)
#define REG_JULIA_CI        (FRACTAL_BASE + 0x1C)
#define REG_PALETTE_OFFSET  (FRACTAL_BASE + 0x20)
#define REG_PALETTE_SEL     (FRACTAL_BASE + 0x24)
#define REG_FB_BASE_0       (FRACTAL_BASE + 0x28)
#define REG_FB_BASE_1       (FRACTAL_BASE + 0x2C)
#define REG_AUDIO_SAMPLE    (FRACTAL_BASE + 0x30)
#define REG_AUDIO_STATUS    (FRACTAL_BASE + 0x34)
#define REG_BEAT_PULSE      (FRACTAL_BASE + 0x38)

// CTRL register bits
#define CTRL_START_RENDER   (1 << 0)
#define CTRL_MODE_JULIA     (1 << 1)
#define CTRL_SWAP_BUF       (1 << 2)

// STATUS register bits
#define STATUS_BUSY         (1 << 0)
#define STATUS_DISP_BUF     (1 << 1)

// Audio status bits
#define AUDIO_FIFO_FULL     (1 << 0)
#define AUDIO_FIFO_FILL(x)  (((x) >> 8) & 0xFF)

// Register read/write macros
#define REG_WR(addr, val)   (*(volatile uint32_t *)(addr) = (val))
#define REG_RD(addr)        (*(volatile uint32_t *)(addr))

// Q4.28 fixed-point helpers
#define Q428_ONE            0x10000000   // 1.0
#define Q428_HALF           0x08000000   // 0.5
#define Q428_TWO            0x20000000   // 2.0
#define Q428_FOUR           0x40000000   // 4.0
#define Q428_NEG_ONE        0xF0000000   // -1.0
#define Q428_NEG_TWO        0xE0000000   // -2.0

// Convert float to Q4.28 (compile-time only, for constants)
#define FLOAT_TO_Q428(f)    ((int32_t)((f) * (1 << 28)))

// Convert Q4.28 to float (for debug printing)
#define Q428_TO_FLOAT(q)    ((float)(q) / (float)(1 << 28))

// Framebuffer addresses in DDR3
#define FB0_BASE            0x10000000   // 256 MB offset
#define FB1_BASE            0x10100000   // 257 MB offset
#define FB_SIZE             (1280 * 720) // 921600 bytes

// MOD file location in DDR3 (loaded via JTAG)
#define MOD_BASE            0x10200000   // 258 MB offset
#define MOD_MAX_SIZE        (1 * 1024 * 1024) // 1 MB max

// Audio sample rate (approximate)
#define AUDIO_SAMPLE_RATE   48828  // 12.5 MHz / 256

// I2C controller base (Zynq PS I2C0)
#define I2C0_BASE           0xE0004000
#define I2C_CR              (I2C0_BASE + 0x00)
#define I2C_SR              (I2C0_BASE + 0x04)
#define I2C_ADDR            (I2C0_BASE + 0x08)
#define I2C_DATA            (I2C0_BASE + 0x0C)
#define I2C_ISR             (I2C0_BASE + 0x10)
#define I2C_TXFER_SIZE      (I2C0_BASE + 0x14)
#define I2C_SLV_PAUSE       (I2C0_BASE + 0x18)
#define I2C_TIMEOUT         (I2C0_BASE + 0x1C)

// SSM2603 I2C address
#define SSM2603_I2C_ADDR    0x1A

// Timer (for delay functions)
#define GLOBAL_TIMER_BASE   0xF8F00200
#define TIMER_COUNT_L       (GLOBAL_TIMER_BASE + 0x00)
#define TIMER_COUNT_H       (GLOBAL_TIMER_BASE + 0x04)
#define TIMER_CTRL          (GLOBAL_TIMER_BASE + 0x08)

static inline uint64_t get_timer(void) {
    uint32_t lo = REG_RD(TIMER_COUNT_L);
    uint32_t hi = REG_RD(TIMER_COUNT_H);
    return ((uint64_t)hi << 32) | lo;
}

// CPU runs at 650 MHz (Zynq-7020), timer at half = 325 MHz
#define TIMER_FREQ          325000000ULL

static inline void delay_us(uint32_t us) {
    uint64_t target = get_timer() + (uint64_t)us * (TIMER_FREQ / 1000000);
    while (get_timer() < target);
}

static inline void delay_ms(uint32_t ms) {
    delay_us(ms * 1000);
}

#endif // PLATFORM_H
