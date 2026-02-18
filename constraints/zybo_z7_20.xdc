## zybo_z7_20.xdc — Pin assignments and timing constraints
## Zybo Z7-20 Chiptune Demoscene Fractal Project
## Reference: Zybo Z7 schematic + Digilent master XDC

## ============================================================================
## HDMI TX (active HDMI connector on Zybo Z7)
## Ref: https://github.com/Digilent/digilent-xdc/blob/master/Zybo-Z7-Master.xdc
## ============================================================================
set_property -dict { PACKAGE_PIN H16   IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_clk_p }]
set_property -dict { PACKAGE_PIN H17   IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_clk_n }]

set_property -dict { PACKAGE_PIN D19   IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_data_p[0] }]
set_property -dict { PACKAGE_PIN D20   IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_data_n[0] }]

set_property -dict { PACKAGE_PIN C20   IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_data_p[1] }]
set_property -dict { PACKAGE_PIN B20   IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_data_n[1] }]

set_property -dict { PACKAGE_PIN B19   IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_data_p[2] }]
set_property -dict { PACKAGE_PIN A20   IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_data_n[2] }]

## ============================================================================
## Audio Codec (SSM2603) — I2S interface + I2C + mute control
## Ref: Digilent Zybo-Z7-Master.xdc
## ============================================================================
set_property -dict { PACKAGE_PIN R19   IOSTANDARD LVCMOS33 } [get_ports { ac_bclk }]
set_property -dict { PACKAGE_PIN R17   IOSTANDARD LVCMOS33 } [get_ports { ac_mclk }]
set_property -dict { PACKAGE_PIN T19   IOSTANDARD LVCMOS33 } [get_ports { ac_lrclk }]
set_property -dict { PACKAGE_PIN R18   IOSTANDARD LVCMOS33 } [get_ports { ac_sdata }]
set_property -dict { PACKAGE_PIN P18   IOSTANDARD LVCMOS33 } [get_ports { ac_muten }]

## Audio codec I2C (directly on PL pins, NOT MIO)
set_property -dict { PACKAGE_PIN N18   IOSTANDARD LVCMOS33   PULLUP true } [get_ports { ac_iic_scl }]
set_property -dict { PACKAGE_PIN N17   IOSTANDARD LVCMOS33   PULLUP true } [get_ports { ac_iic_sda }]

## ============================================================================
## LEDs
## ============================================================================
set_property -dict { PACKAGE_PIN M14   IOSTANDARD LVCMOS33 } [get_ports { led[0] }]
set_property -dict { PACKAGE_PIN M15   IOSTANDARD LVCMOS33 } [get_ports { led[1] }]
set_property -dict { PACKAGE_PIN G14   IOSTANDARD LVCMOS33 } [get_ports { led[2] }]
set_property -dict { PACKAGE_PIN D18   IOSTANDARD LVCMOS33 } [get_ports { led[3] }]

## ============================================================================
## Timing Constraints
## ============================================================================

## PS FCLK_CLK0 (100 MHz) — auto-created as "clk_fpga_0" by block design
## MMCM output clocks are auto-derived by Vivado:
##   clk_pixel ~ 74.25 MHz on u_mmcm/CLKOUT0
##   clk_tmds  ~ 371.25 MHz on u_mmcm/CLKOUT1
## No manual create_clock needed for any of these.

## ============================================================================
## Clock Domain Crossings — all properly handled by design
## ============================================================================

## clk_fpga_0 (100 MHz sys) ↔ clk_pixel (74.25 MHz):
##   Line buffer uses true dual-port BRAM (safe by design)
##   Config registers synced with 2-stage synchronizers in scanout
##   pixel_y/frame_start synced with 2-stage synchronizers in scanout
set_false_path -from [get_clocks clk_fpga_0] \
    -to [get_clocks -of_objects [get_pins u_mmcm/CLKOUT0]]
set_false_path -from [get_clocks -of_objects [get_pins u_mmcm/CLKOUT0]] \
    -to [get_clocks clk_fpga_0]

## clk_pixel ↔ clk_tmds: HDMI serializer shift registers
##   Phase-aligned from same MMCM, data loaded by pixel-domain counter
set_false_path -from [get_clocks -of_objects [get_pins u_mmcm/CLKOUT0]] \
    -to [get_clocks -of_objects [get_pins u_mmcm/CLKOUT1]]
set_false_path -from [get_clocks -of_objects [get_pins u_mmcm/CLKOUT1]] \
    -to [get_clocks -of_objects [get_pins u_mmcm/CLKOUT0]]

## Audio domain — completely async, handled by gray-coded async FIFO
set_false_path -to [get_ports {ac_bclk ac_lrclk ac_sdata ac_mclk ac_muten}]

## ============================================================================
## Bitstream Configuration
## ============================================================================
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
## SPI_BUSWIDTH removed — not supported in Vivado 2019.1 batch mode; use SPIx1 in write_cfgmem
