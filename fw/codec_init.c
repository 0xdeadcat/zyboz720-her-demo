// codec_init.c — SSM2603 audio codec I2C configuration
// Configures the SSM2603 on Zybo Z7 for:
// - I2S slave mode (FPGA provides MCLK, BCLK, LRCLK)
// - 16-bit audio, 48 kHz sample rate
// - DAC enabled, headphone output active
// - Line-in muted, mic muted

#include "codec_init.h"
#include "platform.h"

// SSM2603 register addresses (7-bit register address)
#define SSM_LINVOL    0x00  // Left line input volume
#define SSM_RINVOL    0x01  // Right line input volume
#define SSM_LHPVOL    0x02  // Left headphone volume
#define SSM_RHPVOL    0x03  // Right headphone volume
#define SSM_APATH     0x04  // Analog audio path control
#define SSM_DPATH     0x05  // Digital audio path control
#define SSM_POWER     0x06  // Power down control
#define SSM_IFACE     0x07  // Digital audio interface format
#define SSM_SRATE     0x08  // Sample rate control
#define SSM_ACTIVE    0x09  // Active control
#define SSM_RESET     0x0F  // Reset register

// Zynq I2C0 Control Register bits (UG585)
// [15:14] = Divisor A
// [13:8]  = Divisor B
// [6]     = CLR_FIFO
// [5]     = SLVMON
// [4]     = HOLD
// [3]     = ACK_EN
// [2]     = NEA (1=7-bit address)
// [1]     = MS  (1=master)
// [0]     = RW  (0=write, 1=read)

#define I2C_CR_DIVA(a)   ((a) << 14)
#define I2C_CR_DIVB(b)   ((b) << 8)
#define I2C_CR_CLR_FIFO  (1 << 6)
#define I2C_CR_HOLD      (1 << 4)
#define I2C_CR_ACK_EN    (1 << 3)
#define I2C_CR_NEA       (1 << 2)
#define I2C_CR_MS        (1 << 1)
#define I2C_CR_RW        (1 << 0)

// I2C Status Register bits
#define I2C_SR_BA        (1 << 8)  // Bus active

// I2C ISR bits
#define I2C_ISR_COMP     (1 << 0)  // Transfer complete

static void i2c_init(void) {
    // Reset I2C controller
    REG_WR(I2C_CR, 0x00);
    delay_us(100);

    // Configure: master mode, 7-bit addr, ACK enable, clear FIFO
    // Div A=1, Div B=14 → SCL ~152 kHz at 100 MHz input
    uint32_t cr = I2C_CR_DIVA(1) | I2C_CR_DIVB(14) |
                  I2C_CR_CLR_FIFO | I2C_CR_ACK_EN | I2C_CR_NEA | I2C_CR_MS;
    REG_WR(I2C_CR, cr);
    delay_us(100);

    // Clear the CLR_FIFO bit (it's self-clearing on some controllers, but be safe)
    cr &= ~I2C_CR_CLR_FIFO;
    REG_WR(I2C_CR, cr);
}

static void i2c_write_reg(uint8_t dev_addr, uint8_t reg_addr, uint16_t data) {
    // SSM2603 uses 7-bit register address + 9-bit data
    // I2C format: [dev_addr W] [reg_addr(6:0) | data(8)] [data(7:0)]
    uint8_t byte1 = (reg_addr << 1) | ((data >> 8) & 0x01);
    uint8_t byte2 = data & 0xFF;

    // Clear FIFO
    uint32_t cr = REG_RD(I2C_CR);
    REG_WR(I2C_CR, cr | I2C_CR_CLR_FIFO);
    REG_WR(I2C_CR, cr & ~I2C_CR_CLR_FIFO);

    // Ensure master write mode (MS=1, RW=0)
    cr = REG_RD(I2C_CR);
    cr |= I2C_CR_MS;
    cr &= ~I2C_CR_RW;     // Write direction
    cr &= ~I2C_CR_HOLD;   // Auto-stop after transfer
    REG_WR(I2C_CR, cr);

    // Write data to TX FIFO BEFORE setting address
    REG_WR(I2C_DATA, byte1);
    REG_WR(I2C_DATA, byte2);

    // Clear any pending interrupts
    REG_WR(I2C_ISR, REG_RD(I2C_ISR));

    // Write slave address — this starts the transfer
    REG_WR(I2C_ADDR, dev_addr);

    // Wait for transfer complete (or timeout)
    int timeout = 10000;
    while (timeout > 0) {
        if (REG_RD(I2C_ISR) & I2C_ISR_COMP)
            break;
        delay_us(1);
        timeout--;
    }
    // Clear completion flag
    REG_WR(I2C_ISR, I2C_ISR_COMP);
    delay_us(100);
}

static void ssm2603_write(uint8_t reg, uint16_t val) {
    i2c_write_reg(SSM2603_I2C_ADDR, reg, val);
}

void codec_init(void) {
    i2c_init();

    // Reset codec
    ssm2603_write(SSM_RESET, 0x000);
    delay_ms(50);

    // Power down everything first (all bits = power down)
    ssm2603_write(SSM_POWER, 0x067);  // Power down: osc, clkout, line-in, mic
    delay_ms(10);

    // Left line input: mute
    ssm2603_write(SSM_LINVOL, 0x180);  // Mute + no load

    // Right line input: mute
    ssm2603_write(SSM_RINVOL, 0x180);  // Mute + no load

    // Headphone volume: 0dB, simultaneous L+R update
    ssm2603_write(SSM_LHPVOL, 0x179);  // 0dB + LRHPBOTH (update both channels)
    ssm2603_write(SSM_RHPVOL, 0x179);  // 0dB + RLHPBOTH (update both channels)

    // Analog audio path: DAC selected, no bypass, no sidetone, line-in muted
    ssm2603_write(SSM_APATH, 0x012);   // DAC select, mute mic

    // Digital audio path: no de-emphasis, no soft mute, clear DC offset
    ssm2603_write(SSM_DPATH, 0x000);

    // Digital audio interface: I2S format, 16-bit, slave mode
    ssm2603_write(SSM_IFACE, 0x002);   // I2S, 16-bit, slave

    // Sample rate: normal mode, USB mode (256fs), 48 kHz
    // MCLK = 12.5 MHz, with USB mode the codec accepts non-standard MCLK
    ssm2603_write(SSM_SRATE, 0x001);   // USB mode, normal speed

    // Power up: DAC, output, oscillator (keep line-in and mic powered down)
    ssm2603_write(SSM_POWER, 0x060);   // Power down only clkout and osc (not needed in slave)
    delay_ms(50);

    // Activate digital core
    ssm2603_write(SSM_ACTIVE, 0x001);
    delay_ms(10);

    // Enable output (remove power down on output)
    ssm2603_write(SSM_POWER, 0x020);   // Only clkout powered down
    delay_ms(100);
}
