// tmds_encoder.v — TMDS 8b/10b encoder (DVI/HDMI)
// Implements the TMDS encoding algorithm per DVI 1.0 specification
// One instance per color channel (R, G, B)

module tmds_encoder (
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] data_in,    // 8-bit pixel data
    input  wire       data_en,    // Data enable (active video)
    input  wire       ctrl_0,     // Control bit 0 (hsync for blue, 0 for others)
    input  wire       ctrl_1,     // Control bit 1 (vsync for blue, 0 for others)
    output reg  [9:0] tmds_out    // 10-bit TMDS encoded output
);

    // Count number of 1s in input data
    wire [3:0] n_ones = data_in[0] + data_in[1] + data_in[2] + data_in[3] +
                        data_in[4] + data_in[5] + data_in[6] + data_in[7];

    // Stage 1: Minimize transitions (XOR or XNOR)
    wire use_xnor = (n_ones > 4'd4) || (n_ones == 4'd4 && data_in[0] == 1'b0);

    wire [8:0] q_m;
    assign q_m[0] = data_in[0];
    assign q_m[1] = use_xnor ? ~(q_m[0] ^ data_in[1]) : (q_m[0] ^ data_in[1]);
    assign q_m[2] = use_xnor ? ~(q_m[1] ^ data_in[2]) : (q_m[1] ^ data_in[2]);
    assign q_m[3] = use_xnor ? ~(q_m[2] ^ data_in[3]) : (q_m[2] ^ data_in[3]);
    assign q_m[4] = use_xnor ? ~(q_m[3] ^ data_in[4]) : (q_m[3] ^ data_in[4]);
    assign q_m[5] = use_xnor ? ~(q_m[4] ^ data_in[5]) : (q_m[4] ^ data_in[5]);
    assign q_m[6] = use_xnor ? ~(q_m[5] ^ data_in[6]) : (q_m[5] ^ data_in[6]);
    assign q_m[7] = use_xnor ? ~(q_m[6] ^ data_in[7]) : (q_m[6] ^ data_in[7]);
    assign q_m[8] = use_xnor ? 1'b0 : 1'b1;

    // Count 1s and 0s in q_m[7:0]
    wire [3:0] n1_qm = q_m[0] + q_m[1] + q_m[2] + q_m[3] +
                        q_m[4] + q_m[5] + q_m[6] + q_m[7];
    wire [3:0] n0_qm = 4'd8 - n1_qm;

    // DC balance counter (disparity)
    reg signed [4:0] cnt;

    always @(posedge clk) begin
        if (rst) begin
            tmds_out <= 10'b1101010100;  // Control period default
            cnt <= 5'sd0;
        end else begin
            if (data_en) begin
                // Data period
                if (cnt == 5'sd0 || n1_qm == n0_qm) begin
                    // No disparity or balanced
                    tmds_out[9] <= ~q_m[8];
                    tmds_out[8] <= q_m[8];
                    tmds_out[7:0] <= q_m[8] ? q_m[7:0] : ~q_m[7:0];
                    if (q_m[8] == 1'b0)
                        cnt <= cnt + (n0_qm - n1_qm);
                    else
                        cnt <= cnt + (n1_qm - n0_qm);
                end else begin
                    if ((cnt > 5'sd0 && n1_qm > n0_qm) ||
                        (cnt < 5'sd0 && n0_qm > n1_qm)) begin
                        // Too many 1s or 0s, invert
                        tmds_out[9] <= 1'b1;
                        tmds_out[8] <= q_m[8];
                        tmds_out[7:0] <= ~q_m[7:0];
                        cnt <= cnt + {q_m[8], 1'b0} + (n0_qm - n1_qm);
                    end else begin
                        // Don't invert
                        tmds_out[9] <= 1'b0;
                        tmds_out[8] <= q_m[8];
                        tmds_out[7:0] <= q_m[7:0];
                        cnt <= cnt - {~q_m[8], 1'b0} + (n1_qm - n0_qm);
                    end
                end
            end else begin
                // Control period — send control tokens
                cnt <= 5'sd0;
                case ({ctrl_1, ctrl_0})
                    2'b00: tmds_out <= 10'b1101010100;
                    2'b01: tmds_out <= 10'b0010101011;
                    2'b10: tmds_out <= 10'b0101010100;
                    2'b11: tmds_out <= 10'b1010101011;
                endcase
            end
        end
    end

endmodule
