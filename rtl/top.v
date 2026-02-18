`timescale 1ns / 1ps
// top.v — Top-level: Zynq BD wrapper + PL fractal demo logic
// Zybo Z7-20 chiptune demoscene fractal project
// Clocks: 100 MHz sys, 74.25 MHz pixel, 371.25 MHz TMDS, 12.5 MHz audio
//
// The Zynq PS7 is configured via block design (zynq_bd).
// This module instantiates the BD wrapper and all PL logic.

module top (
    // DDR pins (directly connected to PS7 via BD wrapper)
    inout  wire [14:0] DDR_addr,
    inout  wire  [2:0] DDR_ba,
    inout  wire        DDR_cas_n,
    inout  wire        DDR_ck_n,
    inout  wire        DDR_ck_p,
    inout  wire        DDR_cke,
    inout  wire        DDR_cs_n,
    inout  wire  [3:0] DDR_dm,
    inout  wire [31:0] DDR_dq,
    inout  wire  [3:0] DDR_dqs_n,
    inout  wire  [3:0] DDR_dqs_p,
    inout  wire        DDR_odt,
    inout  wire        DDR_ras_n,
    inout  wire        DDR_reset_n,
    inout  wire        DDR_we_n,

    // Fixed IO
    inout  wire        FIXED_IO_ddr_vrn,
    inout  wire        FIXED_IO_ddr_vrp,
    inout  wire [53:0] FIXED_IO_mio,
    inout  wire        FIXED_IO_ps_clk,
    inout  wire        FIXED_IO_ps_porb,
    inout  wire        FIXED_IO_ps_srstb,

    // HDMI TX
    output wire [2:0]  hdmi_tx_data_p,
    output wire [2:0]  hdmi_tx_data_n,
    output wire        hdmi_tx_clk_p,
    output wire        hdmi_tx_clk_n,

    // Audio codec (SSM2603) I2S
    output wire        ac_mclk,
    output wire        ac_bclk,
    output wire        ac_lrclk,
    output wire        ac_sdata,
    output wire        ac_muten,

    // Audio codec I2C (directly on PL pins via EMIO)
    inout  wire        ac_iic_scl,
    inout  wire        ac_iic_sda,

    // LEDs for debug
    output wire [3:0]  led
);

    // =========================================================================
    // Zynq Block Design Wrapper — provides FCLK, AXI, DDR, I2C
    // =========================================================================
    wire        fclk_clk0;       // 100 MHz
    wire        fclk_reset0_n;

    // AXI GP0 Master (PS → PL registers) — directly from BD
    wire [31:0] gp0_awaddr;
    wire [2:0]  gp0_awprot;
    wire        gp0_awvalid, gp0_awready;
    wire [31:0] gp0_wdata;
    wire [3:0]  gp0_wstrb;
    wire        gp0_wvalid, gp0_wready;
    wire [1:0]  gp0_bresp;
    wire        gp0_bvalid, gp0_bready;
    wire [31:0] gp0_araddr;
    wire [2:0]  gp0_arprot;
    wire        gp0_arvalid, gp0_arready;
    wire [31:0] gp0_rdata;
    wire [1:0]  gp0_rresp;
    wire        gp0_rvalid, gp0_rready;

    // AXI HP0 Slave (PL → PS DDR) — write channel from fractal engine
    wire [31:0] hp0_awaddr;
    wire [7:0]  hp0_awlen;
    wire [2:0]  hp0_awsize;
    wire [1:0]  hp0_awburst;
    wire        hp0_awvalid, hp0_awready;
    wire [63:0] hp0_wdata;
    wire [7:0]  hp0_wstrb;
    wire        hp0_wlast;
    wire        hp0_wvalid, hp0_wready;
    wire [1:0]  hp0_bresp;
    wire        hp0_bvalid, hp0_bready;
    // Read channel from scanout
    wire [31:0] hp0_araddr;
    wire [7:0]  hp0_arlen;
    wire [2:0]  hp0_arsize;
    wire [1:0]  hp0_arburst;
    wire        hp0_arvalid, hp0_arready;
    wire [63:0] hp0_rdata;
    wire        hp0_rlast;
    wire        hp0_rvalid, hp0_rready;

    zynq_bd_wrapper u_zynq_bd (
        // DDR
        .DDR_addr(DDR_addr),
        .DDR_ba(DDR_ba),
        .DDR_cas_n(DDR_cas_n),
        .DDR_ck_n(DDR_ck_n),
        .DDR_ck_p(DDR_ck_p),
        .DDR_cke(DDR_cke),
        .DDR_cs_n(DDR_cs_n),
        .DDR_dm(DDR_dm),
        .DDR_dq(DDR_dq),
        .DDR_dqs_n(DDR_dqs_n),
        .DDR_dqs_p(DDR_dqs_p),
        .DDR_odt(DDR_odt),
        .DDR_ras_n(DDR_ras_n),
        .DDR_reset_n(DDR_reset_n),
        .DDR_we_n(DDR_we_n),
        // Fixed IO
        .FIXED_IO_ddr_vrn(FIXED_IO_ddr_vrn),
        .FIXED_IO_ddr_vrp(FIXED_IO_ddr_vrp),
        .FIXED_IO_mio(FIXED_IO_mio),
        .FIXED_IO_ps_clk(FIXED_IO_ps_clk),
        .FIXED_IO_ps_porb(FIXED_IO_ps_porb),
        .FIXED_IO_ps_srstb(FIXED_IO_ps_srstb),
        // Clocks and resets
        .FCLK_CLK0(fclk_clk0),
        .FCLK_RESET0_N(fclk_reset0_n),
        // AXI GP0 Master → our register slave
        .M_AXI_GP0_awaddr(gp0_awaddr),
        .M_AXI_GP0_awprot(gp0_awprot),
        .M_AXI_GP0_awvalid(gp0_awvalid),
        .M_AXI_GP0_awready(gp0_awready),
        .M_AXI_GP0_wdata(gp0_wdata),
        .M_AXI_GP0_wstrb(gp0_wstrb),
        .M_AXI_GP0_wvalid(gp0_wvalid),
        .M_AXI_GP0_wready(gp0_wready),
        .M_AXI_GP0_bresp(gp0_bresp),
        .M_AXI_GP0_bvalid(gp0_bvalid),
        .M_AXI_GP0_bready(gp0_bready),
        .M_AXI_GP0_araddr(gp0_araddr),
        .M_AXI_GP0_arprot(gp0_arprot),
        .M_AXI_GP0_arvalid(gp0_arvalid),
        .M_AXI_GP0_arready(gp0_arready),
        .M_AXI_GP0_rdata(gp0_rdata),
        .M_AXI_GP0_rresp(gp0_rresp),
        .M_AXI_GP0_rvalid(gp0_rvalid),
        .M_AXI_GP0_rready(gp0_rready),
        // AXI HP0 Slave ← our fractal engine + scanout
        .S_AXI_HP0_awaddr(hp0_awaddr),
        .S_AXI_HP0_awlen(hp0_awlen),
        .S_AXI_HP0_awsize(hp0_awsize),
        .S_AXI_HP0_awburst(hp0_awburst),
        .S_AXI_HP0_awvalid(hp0_awvalid),
        .S_AXI_HP0_awready(hp0_awready),
        .S_AXI_HP0_wdata(hp0_wdata),
        .S_AXI_HP0_wstrb(hp0_wstrb),
        .S_AXI_HP0_wlast(hp0_wlast),
        .S_AXI_HP0_wvalid(hp0_wvalid),
        .S_AXI_HP0_wready(hp0_wready),
        .S_AXI_HP0_bresp(hp0_bresp),
        .S_AXI_HP0_bvalid(hp0_bvalid),
        .S_AXI_HP0_bready(hp0_bready),
        .S_AXI_HP0_araddr(hp0_araddr),
        .S_AXI_HP0_arlen(hp0_arlen),
        .S_AXI_HP0_arsize(hp0_arsize),
        .S_AXI_HP0_arburst(hp0_arburst),
        .S_AXI_HP0_arvalid(hp0_arvalid),
        .S_AXI_HP0_arready(hp0_arready),
        .S_AXI_HP0_rdata(hp0_rdata),
        .S_AXI_HP0_rlast(hp0_rlast),
        .S_AXI_HP0_rvalid(hp0_rvalid),
        .S_AXI_HP0_rready(hp0_rready),
        // EMIO I2C0 — to SSM2603 codec
        .IIC_0_scl_io(ac_iic_scl),
        .IIC_0_sda_io(ac_iic_sda)
    );

    // =========================================================================
    // Clock generation
    // =========================================================================
    wire clk_sys = fclk_clk0;   // 100 MHz from PS
    wire clk_pixel;              // 74.25 MHz
    wire clk_tmds;               // 371.25 MHz
    wire clk_audio;              // 12.5 MHz
    wire mmcm_locked;

    // MMCM: 100 MHz → 74.25 MHz pixel + 371.25 MHz TMDS
    wire mmcm_fb;
    MMCME2_BASE #(
        .CLKFBOUT_MULT_F(37.125),
        .DIVCLK_DIVIDE(5),
        .CLKIN1_PERIOD(10.0),
        .CLKOUT0_DIVIDE_F(10.0),
        .CLKOUT1_DIVIDE(2),
        .CLKOUT0_PHASE(0.0),
        .CLKOUT1_PHASE(0.0)
    ) u_mmcm (
        .CLKIN1(clk_sys),
        .RST(1'b0),
        .PWRDWN(1'b0),
        .CLKFBOUT(mmcm_fb),
        .CLKFBIN(mmcm_fb),
        .CLKOUT0(clk_pixel),
        .CLKOUT1(clk_tmds),
        .LOCKED(mmcm_locked)
    );

    // Audio MCLK: 100 MHz / 8 = 12.5 MHz
    reg [2:0] audio_div;
    always @(posedge clk_sys) audio_div <= audio_div + 1'b1;
    assign clk_audio = audio_div[2];
    assign ac_mclk = clk_audio;
    assign ac_muten = 1'b1;   // Active unmute — enable headphone output

    // =========================================================================
    // Reset synchronization — one per clock domain
    // =========================================================================
    wire rst_combined = mmcm_locked & fclk_reset0_n;

    reg [3:0] rst_sr = 4'b0;
    always @(posedge clk_sys) rst_sr <= {rst_sr[2:0], rst_combined};
    wire rst = ~rst_sr[3];

    reg [3:0] pixel_rst_sr = 4'b0;
    always @(posedge clk_pixel) pixel_rst_sr <= {pixel_rst_sr[2:0], rst_combined};
    wire pixel_rst = ~pixel_rst_sr[3];

    reg [3:0] audio_rst_sr = 4'b0;
    always @(posedge clk_audio) audio_rst_sr <= {audio_rst_sr[2:0], rst_combined};
    wire audio_rst = ~audio_rst_sr[3];

    // =========================================================================
    // AXI-Lite Register File
    // =========================================================================
    wire [31:0] reg_ctrl;
    wire [31:0] reg_status;
    wire [31:0] reg_center_re, reg_center_im, reg_zoom;
    wire [31:0] reg_max_iter;
    wire [31:0] reg_julia_cr, reg_julia_ci;
    wire [31:0] reg_palette_offset, reg_palette_sel;
    wire [31:0] reg_fb_base_0, reg_fb_base_1;
    wire [31:0] reg_audio_sample;
    wire        audio_wr_en;
    wire [31:0] reg_audio_status;
    wire [31:0] reg_beat_pulse;

    wire fractal_busy;
    reg  display_buf;

    assign reg_status = {30'd0, display_buf, fractal_busy};

    axi_lite_regs u_axi_regs (
        .s_axi_aclk(clk_sys),
        .s_axi_aresetn(~rst),
        .s_axi_awvalid(gp0_awvalid),
        .s_axi_awready(gp0_awready),
        .s_axi_awaddr(gp0_awaddr),
        .s_axi_wvalid(gp0_wvalid),
        .s_axi_wready(gp0_wready),
        .s_axi_wdata(gp0_wdata),
        .s_axi_wstrb(gp0_wstrb),
        .s_axi_bvalid(gp0_bvalid),
        .s_axi_bready(gp0_bready),
        .s_axi_bresp(gp0_bresp),
        .s_axi_arvalid(gp0_arvalid),
        .s_axi_arready(gp0_arready),
        .s_axi_araddr(gp0_araddr),
        .s_axi_rvalid(gp0_rvalid),
        .s_axi_rready(gp0_rready),
        .s_axi_rdata(gp0_rdata),
        .s_axi_rresp(gp0_rresp),
        .reg_ctrl(reg_ctrl),
        .reg_status(reg_status),
        .reg_center_re(reg_center_re),
        .reg_center_im(reg_center_im),
        .reg_zoom(reg_zoom),
        .reg_max_iter(reg_max_iter),
        .reg_julia_cr(reg_julia_cr),
        .reg_julia_ci(reg_julia_ci),
        .reg_palette_offset(reg_palette_offset),
        .reg_palette_sel(reg_palette_sel),
        .reg_fb_base_0(reg_fb_base_0),
        .reg_fb_base_1(reg_fb_base_1),
        .reg_audio_sample(reg_audio_sample),
        .audio_wr_en(audio_wr_en),
        .reg_audio_status(reg_audio_status),
        .reg_beat_pulse(reg_beat_pulse)
    );

    // =========================================================================
    // Buffer swap logic
    // =========================================================================
    wire [31:0] render_fb_base  = display_buf ? reg_fb_base_0 : reg_fb_base_1;
    wire [31:0] display_fb_base = display_buf ? reg_fb_base_1 : reg_fb_base_0;

    always @(posedge clk_sys) begin
        if (rst)
            display_buf <= 1'b0;
        else if (reg_ctrl[2])
            display_buf <= ~display_buf;
    end

    // =========================================================================
    // Fractal Engine → AXI HP0 write channel
    // =========================================================================
    fractal_engine u_fractal (
        .clk(clk_sys),
        .rst(rst),
        .start(reg_ctrl[0]),
        .mode(reg_ctrl[1]),
        .center_re(reg_center_re),
        .center_im(reg_center_im),
        .zoom(reg_zoom),
        .julia_cr(reg_julia_cr),
        .julia_ci(reg_julia_ci),
        .max_iter(reg_max_iter[7:0]),
        .fb_base(render_fb_base),
        .busy(fractal_busy),
        .m_axi_awvalid(hp0_awvalid),
        .m_axi_awready(hp0_awready),
        .m_axi_awaddr(hp0_awaddr),
        .m_axi_awlen(hp0_awlen),
        .m_axi_awsize(hp0_awsize),
        .m_axi_awburst(hp0_awburst),
        .m_axi_wvalid(hp0_wvalid),
        .m_axi_wready(hp0_wready),
        .m_axi_wdata(hp0_wdata),
        .m_axi_wstrb(hp0_wstrb),
        .m_axi_wlast(hp0_wlast),
        .m_axi_bvalid(hp0_bvalid),
        .m_axi_bready(hp0_bready)
    );

    // =========================================================================
    // Video Pipeline
    // =========================================================================
    wire [10:0] vt_pixel_x;
    wire  [9:0] vt_pixel_y;
    wire        vt_hsync, vt_vsync, vt_active, vt_frame_start;

    video_timing u_video_timing (
        .clk_pixel(clk_pixel),
        .rst(pixel_rst),
        .pixel_x(vt_pixel_x),
        .pixel_y(vt_pixel_y),
        .hsync(vt_hsync),
        .vsync(vt_vsync),
        .active(vt_active),
        .frame_start(vt_frame_start)
    );

    wire [7:0] vid_r, vid_g, vid_b;

    scanout u_scanout (
        .clk_pixel(clk_pixel),
        .clk_sys(clk_sys),
        .rst(rst),
        .pixel_x(vt_pixel_x),
        .pixel_y(vt_pixel_y),
        .active(vt_active),
        .frame_start(vt_frame_start),
        .fb_base(display_fb_base),
        .palette_offset(reg_palette_offset[7:0]),
        .palette_sel(reg_palette_sel[1:0]),
        .r(vid_r),
        .g(vid_g),
        .b(vid_b),
        // AXI HP0 read channel
        .m_axi_arvalid(hp0_arvalid),
        .m_axi_arready(hp0_arready),
        .m_axi_araddr(hp0_araddr),
        .m_axi_arlen(hp0_arlen),
        .m_axi_arsize(hp0_arsize),
        .m_axi_arburst(hp0_arburst),
        .m_axi_rvalid(hp0_rvalid),
        .m_axi_rready(hp0_rready),
        .m_axi_rdata(hp0_rdata),
        .m_axi_rlast(hp0_rlast)
    );

    // Pipeline hsync/vsync/active to match total video latency:
    //   3 cycles scanout (1 BRAM read + 2 color_mapper) +
    //   2 cycles scroll_overlay (1 font lookup reg + 1 output reg) = 5 total
    reg hsync_d1, hsync_d2, hsync_d3, hsync_d4, hsync_d5;
    reg vsync_d1, vsync_d2, vsync_d3, vsync_d4, vsync_d5;
    reg active_d1, active_d2, active_d3, active_d4, active_d5;
    // Delay pixel_x, pixel_y, frame_start by 3 for scroll overlay input alignment
    reg [10:0] px_d1, px_d2, px_d3;
    reg  [9:0] py_d1, py_d2, py_d3;
    reg        fs_d1, fs_d2, fs_d3;
    always @(posedge clk_pixel) begin
        hsync_d1  <= vt_hsync;   hsync_d2  <= hsync_d1;  hsync_d3  <= hsync_d2;
        hsync_d4  <= hsync_d3;   hsync_d5  <= hsync_d4;
        vsync_d1  <= vt_vsync;   vsync_d2  <= vsync_d1;  vsync_d3  <= vsync_d2;
        vsync_d4  <= vsync_d3;   vsync_d5  <= vsync_d4;
        active_d1 <= vt_active;  active_d2 <= active_d1;  active_d3 <= active_d2;
        active_d4 <= active_d3;  active_d5 <= active_d4;
        px_d1     <= vt_pixel_x; px_d2     <= px_d1;      px_d3     <= px_d2;
        py_d1     <= vt_pixel_y; py_d2     <= py_d1;      py_d3     <= py_d2;
        fs_d1     <= vt_frame_start; fs_d2 <= fs_d1;      fs_d3     <= fs_d2;
    end

    // Scroll overlay: demoscene credits scroller at bottom of screen
    // 2-cycle latency (font lookup reg + output reg)
    wire [7:0] ovl_r, ovl_g, ovl_b;

    scroll_overlay u_scroll (
        .clk_pixel(clk_pixel),
        .rst(pixel_rst),
        .pixel_x(px_d3),
        .pixel_y(py_d3),
        .frame_start(fs_d3),
        .vid_r(vid_r),
        .vid_g(vid_g),
        .vid_b(vid_b),
        .out_r(ovl_r),
        .out_g(ovl_g),
        .out_b(ovl_b)
    );

    hdmi_tx u_hdmi_tx (
        .clk_pixel(clk_pixel),
        .clk_tmds(clk_tmds),
        .rst(pixel_rst),
        .red(ovl_r),
        .green(ovl_g),
        .blue(ovl_b),
        .hsync(hsync_d5),
        .vsync(vsync_d5),
        .active(active_d5),
        .tmds_data_p(hdmi_tx_data_p),
        .tmds_data_n(hdmi_tx_data_n),
        .tmds_clk_p(hdmi_tx_clk_p),
        .tmds_clk_n(hdmi_tx_clk_n)
    );

    // =========================================================================
    // Audio Subsystem
    // =========================================================================
    wire        fifo_full;
    wire  [7:0] fifo_fill;
    wire [31:0] fifo_rd_data;
    wire        fifo_rd_empty;
    wire        audio_sample_req;

    assign reg_audio_status = {16'd0, fifo_fill, 7'd0, fifo_full};

    audio_fifo u_audio_fifo (
        .wr_clk(clk_sys),
        .wr_rst(rst),
        .wr_en(audio_wr_en & ~fifo_full),
        .wr_data(reg_audio_sample),
        .wr_full(fifo_full),
        .wr_fill_level(fifo_fill),
        .rd_clk(clk_audio),
        .rd_rst(audio_rst),
        .rd_en(audio_sample_req),
        .rd_data(fifo_rd_data),
        .rd_empty(fifo_rd_empty)
    );

    i2s_tx u_i2s_tx (
        .mclk(clk_audio),
        .rst(audio_rst),
        .sample_left(fifo_rd_data[15:0]),
        .sample_right(fifo_rd_data[31:16]),
        .sample_valid(~fifo_rd_empty),
        .sample_req(audio_sample_req),
        .i2s_bclk(ac_bclk),
        .i2s_lrclk(ac_lrclk),
        .i2s_sdata(ac_sdata)
    );

    // =========================================================================
    // Debug LEDs
    // =========================================================================
    assign led[0] = mmcm_locked;
    assign led[1] = fractal_busy;
    assign led[2] = ~fifo_rd_empty;
    assign led[3] = reg_beat_pulse[24];

endmodule
