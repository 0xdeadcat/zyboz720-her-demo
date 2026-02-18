// i2s_tx.v — I2S master transmitter for SSM2603 codec
// Generates BCLK, LRCLK (word select), SDATA
// 16-bit stereo, BCLK = MCLK/4 ≈ 3.125 MHz
// Sample rate = BCLK / 32 ≈ 48.828 kHz (LRCLK)

module i2s_tx (
    input  wire        mclk,          // 12.5 MHz master clock
    input  wire        rst,

    // Audio sample input (from FIFO)
    input  wire [15:0] sample_left,
    input  wire [15:0] sample_right,
    input  wire        sample_valid,
    output reg         sample_req,     // Request next sample

    // I2S outputs to codec
    output reg         i2s_bclk,       // Bit clock
    output reg         i2s_lrclk,      // Left/right word select
    output reg         i2s_sdata       // Serial data
);

    // BCLK divider: MCLK / 8 = 1.5625 MHz → sample rate = BCLK/32 ≈ 48.8 kHz
    reg [2:0] bclk_div;
    wire bclk_rising  = (bclk_div == 3'b011);
    wire bclk_falling = (bclk_div == 3'b111);

    // Bit counter: 0-31 per frame (16 bits left + 16 bits right)
    reg [4:0] bit_cnt;

    // Shift register
    reg [15:0] shift_reg;
    reg [15:0] left_hold, right_hold;

    always @(posedge mclk) begin
        if (rst) begin
            bclk_div <= 3'd0;
            bit_cnt <= 5'd0;
            i2s_bclk <= 1'b0;
            i2s_lrclk <= 1'b0;
            i2s_sdata <= 1'b0;
            sample_req <= 1'b0;
            shift_reg <= 16'd0;
            left_hold <= 16'd0;
            right_hold <= 16'd0;
        end else begin
            bclk_div <= bclk_div + 1'b1;
            sample_req <= 1'b0;

            if (bclk_rising) begin
                i2s_bclk <= 1'b1;

                // Sample data on rising edge of BCLK
                // (codec samples on rising BCLK)
            end

            if (bclk_falling) begin
                i2s_bclk <= 1'b0;

                // Update LRCLK and shift data on falling edge
                bit_cnt <= bit_cnt + 1'b1;

                case (bit_cnt)
                    5'd31: begin
                        // End of right channel, start of left
                        i2s_lrclk <= 1'b0;  // Low = left channel
                        // Latch new samples
                        if (sample_valid) begin
                            left_hold <= sample_left;
                            right_hold <= sample_right;
                        end
                        sample_req <= 1'b1;
                        shift_reg <= sample_valid ? sample_left : left_hold;
                    end

                    5'd15: begin
                        // End of left channel, start of right
                        i2s_lrclk <= 1'b1;  // High = right channel
                        shift_reg <= right_hold;
                    end

                    default: begin
                        // Shift out MSB first
                        shift_reg <= {shift_reg[14:0], 1'b0};
                    end
                endcase

                // I2S data is MSB first, one BCLK ahead of LRCLK transition
                i2s_sdata <= shift_reg[15];
            end
        end
    end

endmodule
