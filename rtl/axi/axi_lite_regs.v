// axi_lite_regs.v — AXI4-Lite slave with register map for fractal demo
// Directly connects PS (ARM) to PL control/status registers

module axi_lite_regs #(
    parameter C_BASEADDR = 32'h43C0_0000,
    parameter C_HIGHADDR = 32'h43C0_FFFF
) (
    // AXI4-Lite slave interface
    input  wire        s_axi_aclk,
    input  wire        s_axi_aresetn,

    // Write address channel
    input  wire        s_axi_awvalid,
    output reg         s_axi_awready,
    input  wire [31:0] s_axi_awaddr,

    // Write data channel
    input  wire        s_axi_wvalid,
    output reg         s_axi_wready,
    input  wire [31:0] s_axi_wdata,
    input  wire  [3:0] s_axi_wstrb,

    // Write response channel
    output reg         s_axi_bvalid,
    input  wire        s_axi_bready,
    output wire  [1:0] s_axi_bresp,

    // Read address channel
    input  wire        s_axi_arvalid,
    output reg         s_axi_arready,
    input  wire [31:0] s_axi_araddr,

    // Read data channel
    output reg         s_axi_rvalid,
    input  wire        s_axi_rready,
    output reg  [31:0] s_axi_rdata,
    output wire  [1:0] s_axi_rresp,

    // Register outputs to PL
    output reg  [31:0] reg_ctrl,          // 0x00
    input  wire [31:0] reg_status,        // 0x04 (read-only)
    output reg  [31:0] reg_center_re,     // 0x08
    output reg  [31:0] reg_center_im,     // 0x0C
    output reg  [31:0] reg_zoom,          // 0x10
    output reg  [31:0] reg_max_iter,      // 0x14
    output reg  [31:0] reg_julia_cr,      // 0x18
    output reg  [31:0] reg_julia_ci,      // 0x1C
    output reg  [31:0] reg_palette_offset,// 0x20
    output reg  [31:0] reg_palette_sel,   // 0x24
    output reg  [31:0] reg_fb_base_0,     // 0x28
    output reg  [31:0] reg_fb_base_1,     // 0x2C
    output reg  [31:0] reg_audio_sample,  // 0x30
    output reg         audio_wr_en,       // Pulse when audio sample written
    input  wire [31:0] reg_audio_status,  // 0x34 (read-only)
    output reg  [31:0] reg_beat_pulse     // 0x38
);

    assign s_axi_bresp = 2'b00;  // OKAY
    assign s_axi_rresp = 2'b00;  // OKAY

    // Address decoding
    wire [5:0] wr_addr = s_axi_awaddr[7:2];  // Word-aligned offset
    wire [5:0] rd_addr = s_axi_araddr[7:2];

    // Write FSM
    localparam WR_IDLE  = 2'd0;
    localparam WR_DATA  = 2'd1;
    localparam WR_RESP  = 2'd2;

    reg [1:0] wr_state;
    reg [5:0] wr_addr_latched;

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            wr_state <= WR_IDLE;
            s_axi_awready <= 1'b0;
            s_axi_wready <= 1'b0;
            s_axi_bvalid <= 1'b0;
            audio_wr_en <= 1'b0;

            // Default register values
            reg_ctrl <= 32'd0;
            reg_center_re <= 32'hF0000000;  // -1.0 in Q4.28 (Mandelbrot center)
            reg_center_im <= 32'h00000000;  // 0.0
            reg_zoom <= 32'h00400000;       // ~0.015625 (reasonable initial zoom)
            reg_max_iter <= 32'd64;
            reg_julia_cr <= 32'hF4CCCCCD;   // -0.7 in Q4.28
            reg_julia_ci <= 32'h04666666;   // 0.27015 in Q4.28
            reg_palette_offset <= 32'd0;
            reg_palette_sel <= 32'd0;
            reg_fb_base_0 <= 32'h1000_0000; // 256 MB offset
            reg_fb_base_1 <= 32'h1010_0000; // +1 MB
            reg_audio_sample <= 32'd0;
            reg_beat_pulse <= 32'd0;
        end else begin
            audio_wr_en <= 1'b0;

            // Auto-clear start and swap bits (single-cycle pulses)
            if (reg_ctrl[0]) reg_ctrl[0] <= 1'b0;
            if (reg_ctrl[2]) reg_ctrl[2] <= 1'b0;

            case (wr_state)
                WR_IDLE: begin
                    if (s_axi_awvalid && s_axi_wvalid) begin
                        // Both address and data available simultaneously
                        s_axi_awready <= 1'b1;
                        s_axi_wready <= 1'b1;
                        wr_addr_latched <= wr_addr;

                        // Write register
                        case (wr_addr)
                            6'd0:  reg_ctrl <= s_axi_wdata;
                            6'd2:  reg_center_re <= s_axi_wdata;
                            6'd3:  reg_center_im <= s_axi_wdata;
                            6'd4:  reg_zoom <= s_axi_wdata;
                            6'd5:  reg_max_iter <= s_axi_wdata;
                            6'd6:  reg_julia_cr <= s_axi_wdata;
                            6'd7:  reg_julia_ci <= s_axi_wdata;
                            6'd8:  reg_palette_offset <= s_axi_wdata;
                            6'd9:  reg_palette_sel <= s_axi_wdata;
                            6'd10: reg_fb_base_0 <= s_axi_wdata;
                            6'd11: reg_fb_base_1 <= s_axi_wdata;
                            6'd12: begin
                                reg_audio_sample <= s_axi_wdata;
                                audio_wr_en <= 1'b1;
                            end
                            6'd14: reg_beat_pulse <= s_axi_wdata;
                        endcase

                        wr_state <= WR_RESP;
                    end else if (s_axi_awvalid) begin
                        s_axi_awready <= 1'b1;
                        wr_addr_latched <= wr_addr;
                        wr_state <= WR_DATA;
                    end
                end

                WR_DATA: begin
                    s_axi_awready <= 1'b0;
                    if (s_axi_wvalid) begin
                        s_axi_wready <= 1'b1;

                        case (wr_addr_latched)
                            6'd0:  reg_ctrl <= s_axi_wdata;
                            6'd2:  reg_center_re <= s_axi_wdata;
                            6'd3:  reg_center_im <= s_axi_wdata;
                            6'd4:  reg_zoom <= s_axi_wdata;
                            6'd5:  reg_max_iter <= s_axi_wdata;
                            6'd6:  reg_julia_cr <= s_axi_wdata;
                            6'd7:  reg_julia_ci <= s_axi_wdata;
                            6'd8:  reg_palette_offset <= s_axi_wdata;
                            6'd9:  reg_palette_sel <= s_axi_wdata;
                            6'd10: reg_fb_base_0 <= s_axi_wdata;
                            6'd11: reg_fb_base_1 <= s_axi_wdata;
                            6'd12: begin
                                reg_audio_sample <= s_axi_wdata;
                                audio_wr_en <= 1'b1;
                            end
                            6'd14: reg_beat_pulse <= s_axi_wdata;
                        endcase

                        wr_state <= WR_RESP;
                    end
                end

                WR_RESP: begin
                    s_axi_awready <= 1'b0;
                    s_axi_wready <= 1'b0;
                    if (!s_axi_bvalid) begin
                        // First cycle: assert BVALID
                        s_axi_bvalid <= 1'b1;
                    end else if (s_axi_bready) begin
                        // BVALID already high + BREADY: handshake done
                        s_axi_bvalid <= 1'b0;
                        wr_state <= WR_IDLE;
                    end
                end

                default: wr_state <= WR_IDLE;
            endcase
        end
    end

    // Read FSM
    localparam RD_IDLE = 1'd0;
    localparam RD_DATA = 1'd1;

    reg rd_state;

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            rd_state <= RD_IDLE;
            s_axi_arready <= 1'b0;
            s_axi_rvalid <= 1'b0;
            s_axi_rdata <= 32'd0;
        end else begin
            case (rd_state)
                RD_IDLE: begin
                    if (s_axi_arvalid) begin
                        s_axi_arready <= 1'b1;

                        case (rd_addr)
                            6'd0:  s_axi_rdata <= reg_ctrl;
                            6'd1:  s_axi_rdata <= reg_status;
                            6'd2:  s_axi_rdata <= reg_center_re;
                            6'd3:  s_axi_rdata <= reg_center_im;
                            6'd4:  s_axi_rdata <= reg_zoom;
                            6'd5:  s_axi_rdata <= reg_max_iter;
                            6'd6:  s_axi_rdata <= reg_julia_cr;
                            6'd7:  s_axi_rdata <= reg_julia_ci;
                            6'd8:  s_axi_rdata <= reg_palette_offset;
                            6'd9:  s_axi_rdata <= reg_palette_sel;
                            6'd10: s_axi_rdata <= reg_fb_base_0;
                            6'd11: s_axi_rdata <= reg_fb_base_1;
                            6'd12: s_axi_rdata <= reg_audio_sample;
                            6'd13: s_axi_rdata <= reg_audio_status;
                            6'd14: s_axi_rdata <= reg_beat_pulse;
                            default: s_axi_rdata <= 32'hDEADBEEF;
                        endcase

                        rd_state <= RD_DATA;
                    end
                end

                RD_DATA: begin
                    s_axi_arready <= 1'b0;
                    if (!s_axi_rvalid) begin
                        // First cycle: assert RVALID with data
                        s_axi_rvalid <= 1'b1;
                    end else if (s_axi_rready) begin
                        // RVALID already high + RREADY: handshake done
                        s_axi_rvalid <= 1'b0;
                        rd_state <= RD_IDLE;
                    end
                end

                default: rd_state <= RD_IDLE;
            endcase
        end
    end

endmodule
