## build_bd.tcl — Create Zynq PS7 block design for Zybo Z7-20
## Exports: FCLK_CLK0, FCLK_RESET0_N, M_AXI_GP0 (AXI4-Lite), S_AXI_HP0 (AXI3)

proc build_block_design {} {
    create_bd_design "zynq_bd"

    # ==================================================================
    # Zynq PS7
    # ==================================================================
    set ps7 [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 ps7]

    set_property -dict [list \
        CONFIG.PCW_USE_M_AXI_GP0           {1} \
        CONFIG.PCW_USE_S_AXI_HP0           {1} \
        CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {100} \
        CONFIG.PCW_EN_CLK0_PORT            {1} \
        CONFIG.PCW_EN_RST0_PORT            {1} \
        CONFIG.PCW_USE_FABRIC_INTERRUPT     {0} \
        CONFIG.PCW_QSPI_PERIPHERAL_ENABLE  {1} \
        CONFIG.PCW_QSPI_GRP_SINGLE_SS_ENABLE {1} \
        CONFIG.PCW_UART1_PERIPHERAL_ENABLE {1} \
        CONFIG.PCW_UART1_UART1_IO          {MIO 48 .. 49} \
        CONFIG.PCW_I2C0_PERIPHERAL_ENABLE  {1} \
        CONFIG.PCW_I2C0_I2C0_IO            {EMIO} \
        CONFIG.PCW_S_AXI_HP0_DATA_WIDTH    {64} \
        CONFIG.PCW_UIPARAM_DDR_MEMORY_TYPE {DDR 3} \
        CONFIG.PCW_UIPARAM_DDR_PARTNO      {MT41K256M16 RE-125} \
        CONFIG.PCW_UIPARAM_DDR_DEVICE_CAPACITY {4096 MBits} \
        CONFIG.PCW_UIPARAM_DDR_BUS_WIDTH   {32 Bit} \
        CONFIG.PCW_UIPARAM_DDR_FREQ_MHZ    {525} \
    ] $ps7

    # Manually create DDR and FIXED_IO external ports
    create_bd_intf_port -mode Master -vlnv xilinx.com:interface:ddrx_rtl:1.0 DDR
    connect_bd_intf_net [get_bd_intf_pins ps7/DDR] [get_bd_intf_ports DDR]

    create_bd_intf_port -mode Master -vlnv xilinx.com:display_processing_system7:fixedio_rtl:1.0 FIXED_IO
    connect_bd_intf_net [get_bd_intf_pins ps7/FIXED_IO] [get_bd_intf_ports FIXED_IO]

    # EMIO I2C0 — connects to SSM2603 codec on PL pins N18/N17
    create_bd_intf_port -mode Master -vlnv xilinx.com:interface:iic_rtl:1.0 IIC_0
    connect_bd_intf_net [get_bd_intf_pins ps7/IIC_0] [get_bd_intf_ports IIC_0]

    # ==================================================================
    # AXI Interconnect for GP0 (PS master → PL slave)
    # ==================================================================
    set gp0_ic [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 gp0_ic]
    set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {1}] $gp0_ic

    # ==================================================================
    # AXI Protocol Converter for HP0 (AXI4 from PL → AXI3 to PS7)
    # ==================================================================
    set hp0_pc [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_protocol_converter:2.1 hp0_pc]
    set_property -dict [list \
        CONFIG.SI_PROTOCOL {AXI4} \
        CONFIG.MI_PROTOCOL {AXI3} \
    ] $hp0_pc

    # ==================================================================
    # Proc Sys Reset
    # ==================================================================
    set rst0 [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst0]

    # ==================================================================
    # Wiring — clocks
    # ==================================================================
    set fclk [get_bd_pins ps7/FCLK_CLK0]

    connect_bd_net $fclk \
        [get_bd_pins ps7/M_AXI_GP0_ACLK] \
        [get_bd_pins ps7/S_AXI_HP0_ACLK] \
        [get_bd_pins gp0_ic/ACLK] \
        [get_bd_pins gp0_ic/S00_ACLK] \
        [get_bd_pins gp0_ic/M00_ACLK] \
        [get_bd_pins hp0_pc/aclk] \
        [get_bd_pins rst0/slowest_sync_clk]

    # ==================================================================
    # Wiring — resets
    # ==================================================================
    connect_bd_net [get_bd_pins ps7/FCLK_RESET0_N] \
        [get_bd_pins rst0/ext_reset_in]

    set ic_rstn [get_bd_pins rst0/interconnect_aresetn]

    connect_bd_net $ic_rstn \
        [get_bd_pins gp0_ic/ARESETN] \
        [get_bd_pins gp0_ic/S00_ARESETN] \
        [get_bd_pins gp0_ic/M00_ARESETN] \
        [get_bd_pins hp0_pc/aresetn]

    # ==================================================================
    # AXI GP0: PS7 master → interconnect → external port (AXI4-Lite)
    # ==================================================================
    connect_bd_intf_net [get_bd_intf_pins ps7/M_AXI_GP0] \
        [get_bd_intf_pins gp0_ic/S00_AXI]

    set m_gp0 [create_bd_intf_port -mode Master \
        -vlnv xilinx.com:interface:aximm_rtl:1.0 M_AXI_GP0]
    set_property -dict [list \
        CONFIG.PROTOCOL {AXI4LITE} \
        CONFIG.ADDR_WIDTH {32} \
        CONFIG.DATA_WIDTH {32} \
    ] $m_gp0
    connect_bd_intf_net [get_bd_intf_pins gp0_ic/M00_AXI] $m_gp0

    # ==================================================================
    # AXI HP0: external port (AXI4) → protocol converter → PS7 (AXI3)
    # ==================================================================
    set s_hp0 [create_bd_intf_port -mode Slave \
        -vlnv xilinx.com:interface:aximm_rtl:1.0 S_AXI_HP0]
    set_property -dict [list \
        CONFIG.PROTOCOL {AXI4} \
        CONFIG.ADDR_WIDTH {32} \
        CONFIG.DATA_WIDTH {64} \
        CONFIG.ID_WIDTH {1} \
        CONFIG.MAX_BURST_LENGTH {256} \
        CONFIG.NUM_READ_OUTSTANDING {8} \
        CONFIG.NUM_WRITE_OUTSTANDING {8} \
    ] $s_hp0

    connect_bd_intf_net $s_hp0 [get_bd_intf_pins hp0_pc/S_AXI]
    connect_bd_intf_net [get_bd_intf_pins hp0_pc/M_AXI] \
        [get_bd_intf_pins ps7/S_AXI_HP0]

    # ==================================================================
    # External clock and reset outputs
    # ==================================================================
    create_bd_port -dir O -type clk FCLK_CLK0
    connect_bd_net $fclk [get_bd_ports FCLK_CLK0]

    create_bd_port -dir O -type rst FCLK_RESET0_N
    connect_bd_net [get_bd_pins ps7/FCLK_RESET0_N] [get_bd_ports FCLK_RESET0_N]

    # ==================================================================
    # Address map
    # ==================================================================
    create_bd_addr_seg -range 64K -offset 0x43C00000 \
        [get_bd_addr_spaces ps7/Data] \
        [get_bd_addr_segs M_AXI_GP0/Reg] SEG_regs

    create_bd_addr_seg -range 1G -offset 0x00000000 \
        [get_bd_addr_spaces S_AXI_HP0] \
        [get_bd_addr_segs ps7/S_AXI_HP0/HP0_DDR_LOWOCM] SEG_ddr

    # ==================================================================
    # Validate, save, generate
    # ==================================================================
    validate_bd_design
    save_bd_design

    generate_target all [get_files zynq_bd.bd]
    make_wrapper -files [get_files zynq_bd.bd] -top
}
