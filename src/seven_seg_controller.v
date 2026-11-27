`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: seven_seg_controller
// Description: Multiplexed 8-digit 7-segment display for Nexys A7-100T:
//              - Digits [3:0] : Money ($0000 to $9999) with blanked leading zeros
//              - Digits [7:4] : Smart Mode:
//                  * SW[2]==1   -> Level & Stat Points ("L2.P2" or "12. 4")
//                  * In Battle  -> Enemy HP ("E110" / "E 25")
//                  * Default    -> Playtime Speedrun Clock ("MM.SS")
//////////////////////////////////////////////////////////////////////////////////

module seven_seg_controller (
    input  wire        clk,          // 100 MHz
    input  wire        rst,
    input  wire [13:0] money,        // 0 to 9999
    input  wire        sw_mode,      // SW[2]: 1 = show Level & Stat Points
    input  wire        in_battle,    // 1 = show Enemy HP
    input  wire [6:0]  play_min,     // 0 to 99
    input  wire [5:0]  play_sec,     // 0 to 59
    input  wire [6:0]  level,        // 1 to 99
    input  wire [5:0]  stat_pts,     // 0 to 63
    input  wire [7:0]  enemy_hp,     // 0 to 220 (supports Final Boss)
    output reg  [7:0]  an,           // Active low digit enable (AN7..AN0)
    output reg  [6:0]  seg,          // Active low cathodes: {CG, CF, CE, CD, CC, CB, CA}
    output reg         dp            // Decimal point (active low: 0 = lit)
);

    // -------------------------------------------------------------------------
    // 1. Binary to BCD for Money (Double Dabble) & Small Decimal Helpers
    // -------------------------------------------------------------------------
    reg [3:0] money_bcd_0, money_bcd_1, money_bcd_2, money_bcd_3;
    integer i;
    reg [15:0] bcd_temp;

    always @(*) begin
        bcd_temp = 16'd0;
        for (i = 13; i >= 0; i = i - 1) begin
            if (bcd_temp[3:0]   >= 5) bcd_temp[3:0]   = bcd_temp[3:0]   + 4'd3;
            if (bcd_temp[7:4]   >= 5) bcd_temp[7:4]   = bcd_temp[7:4]   + 4'd3;
            if (bcd_temp[11:8]  >= 5) bcd_temp[11:8]  = bcd_temp[11:8]  + 4'd3;
            if (bcd_temp[15:12] >= 5) bcd_temp[15:12] = bcd_temp[15:12] + 4'd3;
            bcd_temp = {bcd_temp[14:0], money[i]};
        end
        money_bcd_0 = bcd_temp[3:0];
        money_bcd_1 = bcd_temp[7:4];
        money_bcd_2 = bcd_temp[11:8];
        money_bcd_3 = bcd_temp[15:12];
    end

    function [3:0] dec_tens;
        input [6:0] v;
        begin
            if      (v >= 7'd90) dec_tens = 4'd9;
            else if (v >= 7'd80) dec_tens = 4'd8;
            else if (v >= 7'd70) dec_tens = 4'd7;
            else if (v >= 7'd60) dec_tens = 4'd6;
            else if (v >= 7'd50) dec_tens = 4'd5;
            else if (v >= 7'd40) dec_tens = 4'd4;
            else if (v >= 7'd30) dec_tens = 4'd3;
            else if (v >= 7'd20) dec_tens = 4'd2;
            else if (v >= 7'd10) dec_tens = 4'd1;
            else                 dec_tens = 4'd0;
        end
    endfunction

    wire [3:0] min_t = dec_tens(play_min);
    wire [3:0] min_o = play_min - (min_t * 4'd10);
    wire [3:0] sec_t = dec_tens({1'b0, play_sec});
    wire [3:0] sec_o = play_sec - (sec_t * 4'd10);

    wire [3:0] lvl_t = dec_tens(level);
    wire [3:0] lvl_o = level - (lvl_t * 4'd10);
    wire [3:0] pts_t = dec_tens({1'b0, stat_pts});
    wire [3:0] pts_o = stat_pts - (pts_t * 4'd10);

    wire [3:0] ehp_h   = (enemy_hp >= 8'd200) ? 4'd2 : (enemy_hp >= 8'd100) ? 4'd1 : 4'd0;
    wire [6:0] ehp_rem = (enemy_hp >= 8'd200) ? (enemy_hp - 8'd200) :
                         (enemy_hp >= 8'd100) ? (enemy_hp - 8'd100) : enemy_hp[6:0];
    wire [3:0] ehp_t   = dec_tens(ehp_rem);
    wire [3:0] ehp_o   = ehp_rem - (ehp_t * 4'd10);

    // -------------------------------------------------------------------------
    // 2. 8-Digit Refresh Counter (100 MHz / 2^17 = ~762 Hz)
    // -------------------------------------------------------------------------
    reg [19:0] refresh_counter = 20'd0;
    always @(posedge clk) begin
        if (rst)
            refresh_counter <= 20'd0;
        else
            refresh_counter <= refresh_counter + 1'b1;
    end

    wire [2:0] active_digit = refresh_counter[19:17];

    // -------------------------------------------------------------------------
    // 3. Segment Patterns (Active Low: 0 = ON, 1 = OFF)
    // -------------------------------------------------------------------------
    function [6:0] get_digit_seg;
        input [3:0] hex;
        begin
            case (hex)
                4'h0: get_digit_seg = 7'b1000000; // '0'
                4'h1: get_digit_seg = 7'b1111001; // '1'
                4'h2: get_digit_seg = 7'b0100100; // '2'
                4'h3: get_digit_seg = 7'b0110000; // '3'
                4'h4: get_digit_seg = 7'b0011001; // '4'
                4'h5: get_digit_seg = 7'b0010010; // '5'
                4'h6: get_digit_seg = 7'b0000010; // '6'
                4'h7: get_digit_seg = 7'b1111000; // '7'
                4'h8: get_digit_seg = 7'b0000000; // '8'
                4'h9: get_digit_seg = 7'b0010000; // '9'
                default: get_digit_seg = 7'b1111111;
            endcase
        end
    endfunction

    localparam [6:0] SEG_BLANK = 7'b1111111,
                     SEG_L     = 7'b1000111, // 'L'
                     SEG_P     = 7'b0001100, // 'P'
                     SEG_E     = 7'b0000110; // 'E'

    wire compact_lv_pts = (level < 7'd10) && (stat_pts < 6'd10);

    // -------------------------------------------------------------------------
    // 4. 8-Digit Multiplexer
    // -------------------------------------------------------------------------
    always @(*) begin
        dp = 1'b1; // Off by default
        case (active_digit)
            // Right 4 digits: Money
            3'd0: begin
                an  = 8'b11111110;
                seg = get_digit_seg(money_bcd_0);
            end
            3'd1: begin
                an  = 8'b11111101;
                seg = (money_bcd_3 == 0 && money_bcd_2 == 0 && money_bcd_1 == 0) ?
                      SEG_BLANK : get_digit_seg(money_bcd_1);
            end
            3'd2: begin
                an  = 8'b11111011;
                seg = (money_bcd_3 == 0 && money_bcd_2 == 0) ?
                      SEG_BLANK : get_digit_seg(money_bcd_2);
            end
            3'd3: begin
                an  = 8'b11110111;
                seg = (money_bcd_3 == 0) ? SEG_BLANK : get_digit_seg(money_bcd_3);
            end

            // Left 4 digits: Smart Mode
            3'd4: begin
                an = 8'b11101111;
                if (sw_mode)         seg = get_digit_seg(pts_o);
                else if (in_battle)  seg = get_digit_seg(ehp_o);
                else                 seg = get_digit_seg(sec_o);
            end
            3'd5: begin
                an = 8'b11011111;
                if (sw_mode)         seg = compact_lv_pts ? SEG_P : ((pts_t == 0) ? SEG_BLANK : get_digit_seg(pts_t));
                else if (in_battle)  seg = (ehp_h == 0 && ehp_t == 0) ? SEG_BLANK : get_digit_seg(ehp_t);
                else                 seg = get_digit_seg(sec_t);
            end
            3'd6: begin
                an = 8'b10111111;
                if (sw_mode) begin
                    seg = get_digit_seg(lvl_o);
                    dp  = 1'b0; // Separator dot: L2.P2 or 12. 4
                end else if (in_battle) begin
                    seg = (ehp_h == 0) ? SEG_BLANK : get_digit_seg(ehp_h);
                end else begin
                    seg = get_digit_seg(min_o);
                    dp  = 1'b0; // Clock dot: MM.SS
                end
            end
            3'd7: begin
                an = 8'b01111111;
                if (sw_mode)         seg = compact_lv_pts ? SEG_L : ((lvl_t == 0) ? SEG_BLANK : get_digit_seg(lvl_t));
                else if (in_battle)  seg = SEG_E;
                else                 seg = get_digit_seg(min_t);
            end
        endcase
    end

endmodule
