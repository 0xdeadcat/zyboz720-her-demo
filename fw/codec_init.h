// codec_init.h — SSM2603 I2C register configuration
#ifndef CODEC_INIT_H
#define CODEC_INIT_H

// Initialize SSM2603 codec via I2C
// Configures for I2S slave mode, 16-bit, 48 kHz
void codec_init(void);

#endif // CODEC_INIT_H
