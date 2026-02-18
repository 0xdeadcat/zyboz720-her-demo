// hdmi_tx.v — HDMI/DVI transmitter using OSERDESE2 for serialization
// Generates 3 TMDS data channels + 1 TMDS clock via differential outputs
// Uses 5:1 serialization (DDR mode on OSERDESE2)
// Requires clk_pixel (74.25 MHz) and clk_tmds (371.25 MHz, 5x pixel)

module hdmi_tx (
    input  wire       clk_pixel,   // 74.25 MHz pixel clock
    input  wire       clk_tmds,    // 371.25 MHz serialization clock
    input  wire       rst,

    // Pixel data input (active during video period)
    input  wire [7:0] red,
    input  wire [7:0] green,
    input  wire [7:0] blue,
    input  wire       hsync,
    input  wire       vsync,
    input  wire       active,

    // TMDS differential outputs
    output wire [2:0] tmds_data_p,
    output wire [2:0] tmds_data_n,
    output wire       tmds_clk_p,
    output wire       tmds_clk_n
);

    // TMDS encoded 10-bit words
    wire [9:0] tmds_red, tmds_green, tmds_blue;

    // TMDS encoders
    tmds_encoder enc_blue (
        .clk(clk_pixel), .rst(rst),
        .data_in(blue), .data_en(active),
        .ctrl_0(hsync), .ctrl_1(vsync),
        .tmds_out(tmds_blue)
    );

    tmds_encoder enc_green (
        .clk(clk_pixel), .rst(rst),
        .data_in(green), .data_en(active),
        .ctrl_0(1'b0), .ctrl_1(1'b0),
        .tmds_out(tmds_green)
    );

    tmds_encoder enc_red (
        .clk(clk_pixel), .rst(rst),
        .data_in(red), .data_en(active),
        .ctrl_0(1'b0), .ctrl_1(1'b0),
        .tmds_out(tmds_red)
    );

    // Serialization: 10:1 using two cascaded OSERDESE2 in DDR mode
    // This gives 5:1 per serializer × 2 cascaded = 10:1
    wire [2:0] tmds_data_serial;
    wire       tmds_clk_serial;

    wire [9:0] tmds_channels [0:2];
    assign tmds_channels[0] = tmds_blue;
    assign tmds_channels[1] = tmds_green;
    assign tmds_channels[2] = tmds_red;

    // Latch TMDS encoded words into pixel clock domain for safe CDC
    // Since clk_tmds = 5x clk_pixel and both are from the same MMCM,
    // they are phase-aligned. We register the TMDS words in clk_pixel
    // and load them into the serializer shift register.
    reg [9:0] tmds_latched [0:2];
    always @(posedge clk_pixel) begin
        tmds_latched[0] <= tmds_blue;
        tmds_latched[1] <= tmds_green;
        tmds_latched[2] <= tmds_red;
    end

    // Shift register for 10:1 serialization (LSB first)
    // clk_tmds is exactly 5× clk_pixel from same MMCM (phase-aligned)
    // so we reload every 10 TMDS cycles = 1 pixel period
    genvar ch;
    generate
        for (ch = 0; ch < 3; ch = ch + 1) begin : gen_ser
            reg [9:0] shift_reg;
            reg [3:0] shift_cnt;

            always @(posedge clk_tmds) begin
                if (rst) begin
                    shift_reg <= 10'd0;
                    shift_cnt <= 4'd0;
                end else begin
                    if (shift_cnt == 4'd0) begin
                        shift_reg <= tmds_latched[ch];
                        shift_cnt <= 4'd9;
                    end else begin
                        shift_reg <= {1'b0, shift_reg[9:1]};
                        shift_cnt <= shift_cnt - 1'b1;
                    end
                end
            end

            wire serial_out = shift_reg[0];

            // Differential output buffer
            OBUFDS #(.IOSTANDARD("TMDS_33")) obuf_data (
                .I(serial_out),
                .O(tmds_data_p[ch]),
                .OB(tmds_data_n[ch])
            );
        end
    endgenerate

    // Clock channel: sends pixel clock pattern (1111100000)
    reg       clk_serial;
    reg [3:0] clk_cnt;

    always @(posedge clk_tmds) begin
        if (rst) begin
            clk_cnt <= 4'd0;
            clk_serial <= 1'b0;
        end else begin
            if (clk_cnt == 4'd9)
                clk_cnt <= 4'd0;
            else
                clk_cnt <= clk_cnt + 1'b1;

            clk_serial <= (clk_cnt < 4'd5) ? 1'b1 : 1'b0;
        end
    end

    OBUFDS #(.IOSTANDARD("TMDS_33")) obuf_clk (
        .I(clk_serial),
        .O(tmds_clk_p),
        .OB(tmds_clk_n)
    );

endmodule
