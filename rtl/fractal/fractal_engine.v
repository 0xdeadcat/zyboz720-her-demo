// fractal_engine.v — Orchestrates 4 parallel iterators + DDR3 framebuffer write
// Scans all 1280x720 pixels, dispatches to 4 iterators round-robin,
// writes 8-bit iteration counts to DDR3 via AXI HP port

module fractal_engine (
    input  wire        clk,
    input  wire        rst,

    // Control interface (from AXI registers)
    input  wire        start,           // Pulse to begin rendering
    input  wire        mode,            // 0=Mandelbrot, 1=Julia
    input  wire signed [31:0] center_re,
    input  wire signed [31:0] center_im,
    input  wire signed [31:0] zoom,
    input  wire signed [31:0] julia_cr,
    input  wire signed [31:0] julia_ci,
    input  wire  [7:0] max_iter,
    input  wire [31:0] fb_base,         // Framebuffer base address

    // Status
    output reg         busy,

    // AXI HP write interface (simplified — 64-bit burst writes)
    output reg         m_axi_awvalid,
    input  wire        m_axi_awready,
    output reg  [31:0] m_axi_awaddr,
    output reg   [7:0] m_axi_awlen,    // Burst length - 1
    output wire  [2:0] m_axi_awsize,
    output wire  [1:0] m_axi_awburst,

    output reg         m_axi_wvalid,
    input  wire        m_axi_wready,
    output reg  [63:0] m_axi_wdata,
    output wire  [7:0] m_axi_wstrb,
    output reg         m_axi_wlast,

    input  wire        m_axi_bvalid,
    output wire        m_axi_bready
);

    assign m_axi_awsize  = 3'b011;   // 8 bytes per beat
    assign m_axi_awburst = 2'b01;    // INCR burst
    assign m_axi_wstrb   = 8'hFF;    // All bytes valid
    assign m_axi_bready  = 1'b1;     // Always accept responses

    // Pixel position counter
    reg [10:0] px_x;
    reg  [9:0] px_y;
    wire last_pixel = (px_x == 11'd1279) && (px_y == 10'd719);

    // Iterator control
    reg  [3:0] iter_start;
    wire [3:0] iter_done;
    wire [7:0] iter_count [0:3];
    reg  [2:0] dispatch_idx;  // 3 bits to properly compare against 4

    // Result collection
    reg  [7:0] write_buf [0:7];  // Collect 8 bytes before burst write
    reg  [2:0] buf_idx;
    reg [31:0] write_addr;
    reg        all_dispatched;

    // Per-iterator pixel assignments
    reg [10:0] iter_px [0:3];
    reg  [9:0] iter_py [0:3];
    reg  [3:0] iter_active;

    // State machine
    localparam S_IDLE     = 3'd0;
    localparam S_DISPATCH = 3'd1;
    localparam S_WAIT     = 3'd2;
    localparam S_COLLECT  = 3'd3;
    localparam S_WRITE    = 3'd4;
    localparam S_WHAND    = 3'd5;
    localparam S_WRESP    = 3'd6;
    localparam S_DONE     = 3'd7;

    reg [2:0] state;

    // Track how many pixels are pending
    reg [2:0] pending_count;

    // Generate 4 iterators
    genvar gi;
    generate
        for (gi = 0; gi < 4; gi = gi + 1) begin : gen_iter
            fractal_iterator u_iter (
                .clk(clk),
                .rst(rst),
                .start(iter_start[gi]),
                .mode(mode),
                .pixel_x(iter_px[gi]),
                .pixel_y(iter_py[gi]),
                .center_re(center_re),
                .center_im(center_im),
                .zoom(zoom),
                .julia_cr(julia_cr),
                .julia_ci(julia_ci),
                .max_iter(max_iter),
                .done(iter_done[gi]),
                .iter_count(iter_count[gi])
            );
        end
    endgenerate

    // Pixel advance
    task advance_pixel;
        begin
            if (px_x == 11'd1279) begin
                px_x <= 11'd0;
                if (px_y == 10'd719)
                    all_dispatched <= 1'b1;
                else
                    px_y <= px_y + 1'b1;
            end else begin
                px_x <= px_x + 1'b1;
            end
        end
    endtask

    integer i;

    always @(posedge clk) begin
        if (rst) begin
            state <= S_IDLE;
            busy <= 1'b0;
            iter_start <= 4'b0;
            m_axi_awvalid <= 1'b0;
            m_axi_wvalid <= 1'b0;
            m_axi_wlast <= 1'b0;
            iter_active <= 4'b0;
        end else begin
            // Clear start pulses
            iter_start <= 4'b0;

            case (state)
                S_IDLE: begin
                    if (start) begin
                        busy <= 1'b1;
                        px_x <= 11'd0;
                        px_y <= 10'd0;
                        buf_idx <= 3'd0;
                        write_addr <= fb_base;
                        all_dispatched <= 1'b0;
                        dispatch_idx <= 3'd0;
                        iter_active <= 4'b0;
                        pending_count <= 3'd0;
                        state <= S_DISPATCH;
                    end
                end

                S_DISPATCH: begin
                    if (!all_dispatched && dispatch_idx < 3'd4) begin
                        // Dispatch pixel to iterator
                        iter_px[dispatch_idx[1:0]] <= px_x;
                        iter_py[dispatch_idx[1:0]] <= px_y;
                        iter_start[dispatch_idx[1:0]] <= 1'b1;
                        iter_active[dispatch_idx[1:0]] <= 1'b1;
                        pending_count <= pending_count + 1'b1;
                        advance_pixel;
                        dispatch_idx <= dispatch_idx + 1'b1;
                    end

                    if (dispatch_idx >= 3'd4 || all_dispatched) begin
                        state <= S_WAIT;
                    end
                end

                S_WAIT: begin
                    // Wait for all active iterators to complete
                    if ((iter_active & ~iter_done) == 4'b0 && iter_active != 4'b0) begin
                        state <= S_COLLECT;
                        dispatch_idx <= 3'd0;
                    end
                end

                S_COLLECT: begin
                    // Collect results sequentially into write buffer
                    case (pending_count)
                        3'd1: begin
                            write_buf[buf_idx] <= iter_count[0];
                            buf_idx <= buf_idx + 3'd1;
                        end
                        3'd2: begin
                            write_buf[buf_idx]        <= iter_count[0];
                            write_buf[buf_idx + 3'd1] <= iter_count[1];
                            buf_idx <= buf_idx + 3'd2;
                        end
                        3'd3: begin
                            write_buf[buf_idx]        <= iter_count[0];
                            write_buf[buf_idx + 3'd1] <= iter_count[1];
                            write_buf[buf_idx + 3'd2] <= iter_count[2];
                            buf_idx <= buf_idx + 3'd3;
                        end
                        3'd4: begin
                            write_buf[buf_idx]        <= iter_count[0];
                            write_buf[buf_idx + 3'd1] <= iter_count[1];
                            write_buf[buf_idx + 3'd2] <= iter_count[2];
                            write_buf[buf_idx + 3'd3] <= iter_count[3];
                            buf_idx <= buf_idx + 3'd4;
                        end
                        default: ;
                    endcase

                    iter_active <= 4'b0;
                    pending_count <= 3'd0;

                    // Check if write buffer will be full (8 bytes) after collection
                    // buf_idx hasn't updated yet (NBA), so use current + pending
                    // 4-bit arithmetic to properly detect >= 8
                    if ({1'b0, buf_idx} + {1'b0, pending_count} >= 4'd8 || all_dispatched) begin
                        state <= S_WRITE;
                    end else begin
                        dispatch_idx <= 3'd0;
                        state <= S_DISPATCH;
                    end
                end

                S_WRITE: begin
                    // Assert AXI write channels, then wait for handshake
                    m_axi_awvalid <= 1'b1;
                    m_axi_awaddr <= write_addr;
                    m_axi_awlen <= 8'd0;  // Single beat

                    m_axi_wvalid <= 1'b1;
                    m_axi_wdata <= {write_buf[7], write_buf[6], write_buf[5], write_buf[4],
                                    write_buf[3], write_buf[2], write_buf[1], write_buf[0]};
                    m_axi_wlast <= 1'b1;
                    state <= S_WHAND;
                end

                S_WHAND: begin
                    // Wait for AW and W channel acceptance
                    if (m_axi_awready)
                        m_axi_awvalid <= 1'b0;
                    if (m_axi_wready) begin
                        m_axi_wvalid <= 1'b0;
                        m_axi_wlast <= 1'b0;
                    end
                    // Both channels accepted — advance
                    if ((!m_axi_awvalid || m_axi_awready) &&
                        (!m_axi_wvalid || m_axi_wready)) begin
                        write_addr <= write_addr + 32'd8;
                        buf_idx <= 3'd0;
                        for (i = 0; i < 8; i = i + 1)
                            write_buf[i] <= 8'd0;
                        if (all_dispatched)
                            state <= S_WRESP;
                        else begin
                            dispatch_idx <= 3'd0;
                            state <= S_DISPATCH;
                        end
                    end
                end

                S_WRESP: begin
                    // Wait for final write response before signaling done
                    if (m_axi_bvalid)
                        state <= S_DONE;
                end

                S_DONE: begin
                    busy <= 1'b0;
                    state <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
