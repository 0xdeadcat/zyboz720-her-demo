# chipdemo

Music-reactive Mandelbrot/Julia fractal demo on the Zybo Z7-20 FPGA. Plays a 4-channel MOD chiptune through the onboard SSM2603 codec while rendering fractals over HDMI 720p that react to the music in real time. Classic demoscene scrolltext at the bottom.

## What it does

- **Audio**: Plays "her 10" by estrayk ^ paradox (Amiga MOD format) through the headphone jack. 4-channel mixer with volume/period slides, arpeggio, and pattern loop effects.
- **Video**: 1280x720 HDMI output. Mandelbrot and Julia fractals rendered by 4 parallel fixed-point iterators on the FPGA. Color cycling at 60fps gives smooth visual motion even at ~4fps fractal render rate.
- **Reactivity**: Bass drives zoom, mids control color cycling speed, beats trigger Mandelbrot/Julia mode switches and palette changes.
- **Scrolltext**: 8x8 bitmap font, 2x scaled, smooth horizontal scroll across the bottom of the screen.

## Hardware

- Digilent Zybo Z7-20 (xc7z020clg400-1)
- HDMI monitor (720p)
- Headphones or speakers (3.5mm jack)
- Micro-USB cable (for JTAG programming)

## Quick start (prebuilt)

Flash the prebuilt QSPI image — no build tools needed:

1. Set JP5 jumper to **JTAG**
2. Connect USB, power on
3. Install [Vivado Lab Edition](https://www.xilinx.com/support/download.html) (free, for `program_flash` tool)
4. Flash:
   ```
   program_flash -f prebuilt/BOOT.bin -offset 0 -flash_type qspi-x1-single -fsbl prebuilt/fsbl.elf
   ```
5. Power off, set JP5 to **QSPI**, power on
6. Connect HDMI and headphones

The demo boots autonomously from QSPI on every power-up.

## Building from source

Requires Xilinx Vivado + SDK 2019.1.

### FPGA bitstream

```
vivado -mode batch -source tcl/build_all.tcl
```

This creates the Vivado project, builds the Zynq block design (PS7 + AXI GP0/HP0), synthesizes all RTL, runs implementation, and generates `output/chipdemo.bit`.

### Firmware

1. Launch Xilinx SDK
2. Create workspace, import HW platform from the exported HDF
3. Create bare-metal application project targeting `ps7_cortexa9_0`
4. Add all `fw/*.c` and `fw/*.h` files as sources
5. Add `fw/lscript.ld` as the linker script
6. Build with `-O2` optimization
7. Copy the `.elf` to `output/chipdemo_fw.elf`

### FSBL

```
xsct tcl/gen_fsbl.tcl
```

### QSPI boot image

```
cd prebuilt
bootgen -arch zynq -image boot.bif -o BOOT.bin -w on
```

**Important**: The application ELF must appear before data partitions in the BIF. The Zynq FSBL captures the execution handoff address from the first PS partition it encounters.

## Architecture

```
┌─────────────────────────────────────────────────────┐
│  PS (ARM Cortex-A9 @ 650 MHz)                       │
│  ┌──────────┐ ┌───────────┐ ┌──────────────┐       │
│  │MOD Player│→│Audio Anal. │→│Fractal Ctrl  │       │
│  │4-ch mixer│ │bass/mid/hi│ │zoom/pan/mode │       │
│  └────┬─────┘ │beat detect│ └──────┬───────┘       │
│       │       └───────────┘        │               │
│       ▼ AXI-Lite                   ▼ AXI-Lite      │
├───────┼────────────────────────────┼───────────────┤
│  PL (FPGA)                         │               │
│  ┌────┴─────┐  ┌──────────────────┴──────────┐    │
│  │Audio FIFO│  │Fractal Engine (4 iterators) │    │
│  │  + I2S TX│  │Q4.28 fixed-point, 64 iters  │    │
│  └──────────┘  └─────────────┬───────────────┘    │
│                              ▼                     │
│  ┌───────────────────────────────────────────┐    │
│  │Video Pipeline                              │    │
│  │ DDR3 FB → Scanout → Color Map → Scroll    │    │
│  │ (HP port)  (BRAM)   (4 palettes) Overlay  │    │
│  │                                    ↓       │    │
│  │                              TMDS → HDMI   │    │
│  └───────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────┘
```

## File structure

```
rtl/                    FPGA RTL (Verilog)
  top.v                 Top-level: clocking, reset, module instantiation
  fractal/              Fractal engine (4 parallel iterators, fixed-point math)
  video/                720p HDMI output (timing, TMDS, scanout, scrolltext)
  audio/                I2S transmitter + async FIFO
  axi/                  AXI-Lite register interface (PS↔PL bridge)
fw/                     ARM bare-metal firmware (C)
  main.c                Main loop: audio feed, analysis, fractal control
  mod_player.c/h        Amiga MOD format parser and 4-channel mixer
  audio_analysis.c/h    Real-time bass/mid/high/beat detection
  fractal_ctrl.c/h      Music-reactive fractal parameter control
  codec_init.c/h        SSM2603 I2C configuration
  platform.h            Register map, memory map, timer utilities
  lscript.ld            Linker script (code at 0x100000, MOD data at 0x10200000)
constraints/            Pin assignments for Zybo Z7-20
tcl/                    Vivado build + utility scripts
sim/                    Testbenches
prebuilt/               Ready-to-flash binaries
  BOOT.bin              QSPI boot image (FSBL + bitstream + firmware + music)
  boot.bif              Boot image recipe for bootgen
```

## Credits

- **Music**: "her 10" by estrayk ^ paradox
- **Code**: \_SiCk^0xdeadbeef
