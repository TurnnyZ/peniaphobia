`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: audio_engine
// Description: 8-bit chiptune PWM synthesizer for Nexys A7-100T onboard audio
//              (AUD_PWM = A11, AUD_SD = D12):
//              - Priority 1-clock SFX triggers (levelup > alarm > crit > coin > hit > miss)
//              - Police siren when chased (aggro_active)
//              - Quiet 8-step retro BGM for Explore, Battle, and Boss themes
//              - 8-bit PWM volume attenuation (no hardware dividers)
//////////////////////////////////////////////////////////////////////////////////

module audio_engine (
    input  wire clk,
    input  wire rst,
    input  wire mute_sw,
    input  wire in_battle,
    input  wire is_boss,
    input  wire aggro_active,
    input  wire sfx_coin,
    input  wire sfx_hit,
    input  wire sfx_crit,
    input  wire sfx_miss,
    input  wire sfx_levelup,
    input  wire sfx_alarm,
    output wire aud_pwm,
    output wire aud_sd
);

    assign aud_sd = ~mute_sw;

    // 100 MHz half-period constants (0 = rest / silence)
    localparam [17:0] N_REST = 18'd0,
                      N_C4   = 18'd191110,
                      N_D4   = 18'd170265,
                      N_E4   = 18'd151686,
                      N_F4   = 18'd143173,
                      N_G4   = 18'd127551,
                      N_A4   = 18'd113636,
                      N_C5   = 18'd95556,
                      N_D5   = 18'd85131,
                      N_E5   = 18'd75843,
                      N_F5   = 18'd71586,
                      N_G5   = 18'd63776,
                      N_A5   = 18'd56818,
                      N_B5   = 18'd50619,
                      N_C6   = 18'd47778,
                      N_E6   = 18'd37921;

    localparam [2:0] SFX_NONE    = 3'd0,
                     SFX_MISS    = 3'd1,
                     SFX_HIT     = 3'd2,
                     SFX_COIN    = 3'd3,
                     SFX_CRIT    = 3'd4,
                     SFX_ALARM   = 3'd5,
                     SFX_LEVELUP = 3'd6;

    // SFX step durations (in 100 MHz clocks)
    localparam [23:0] DUR_SHORT = 24'd5_500_000,   // ~55 ms per SFX note
                      DUR_MED   = 24'd8_000_000;   // ~80 ms per SFX note

    reg        sfx_active = 1'b0;
    reg [2:0]  sfx_type   = SFX_NONE;
    reg [2:0]  sfx_step   = 3'd0;
    reg [23:0] sfx_cnt    = 24'd0;

    // Determine incoming SFX priority
    wire [2:0] req_sfx = sfx_levelup ? SFX_LEVELUP :
                         sfx_alarm   ? SFX_ALARM   :
                         sfx_crit    ? SFX_CRIT    :
                         sfx_coin    ? SFX_COIN    :
                         sfx_hit     ? SFX_HIT     :
                         sfx_miss    ? SFX_MISS    : SFX_NONE;
    wire [2:0] eff_req_sfx = (in_battle && req_sfx == SFX_ALARM) ? SFX_NONE : req_sfx;

    always @(posedge clk) begin
        if (rst) begin
            sfx_active <= 1'b0;
            sfx_type   <= SFX_NONE;
            sfx_step   <= 3'd0;
            sfx_cnt    <= 24'd0;
        end else if (eff_req_sfx != SFX_NONE && (!sfx_active || eff_req_sfx >= sfx_type)) begin
            sfx_active <= 1'b1;
            sfx_type   <= eff_req_sfx;
            sfx_step   <= 3'd0;
            sfx_cnt    <= (eff_req_sfx == SFX_LEVELUP || eff_req_sfx == SFX_ALARM) ? DUR_MED : DUR_SHORT;
        end else if (sfx_active) begin
            if (in_battle && sfx_type == SFX_ALARM) begin
                sfx_active <= 1'b0;
                sfx_type   <= SFX_NONE;
            end else if (sfx_cnt == 24'd0) begin
                case (sfx_type)
                    SFX_COIN, SFX_HIT, SFX_MISS: begin
                        if (sfx_step >= 3'd1) begin
                            sfx_active <= 1'b0;
                            sfx_type   <= SFX_NONE;
                        end else begin
                            sfx_step <= sfx_step + 3'd1;
                            sfx_cnt  <= DUR_SHORT;
                        end
                    end
                    SFX_CRIT: begin
                        if (sfx_step >= 3'd2) begin
                            sfx_active <= 1'b0;
                            sfx_type   <= SFX_NONE;
                        end else begin
                            sfx_step <= sfx_step + 3'd1;
                            sfx_cnt  <= DUR_SHORT;
                        end
                    end
                    SFX_LEVELUP, SFX_ALARM: begin
                        if (sfx_step >= 3'd3) begin
                            sfx_active <= 1'b0;
                            sfx_type   <= SFX_NONE;
                        end else begin
                            sfx_step <= sfx_step + 3'd1;
                            sfx_cnt  <= DUR_MED;
                        end
                    end
                    default: begin
                        sfx_active <= 1'b0;
                        sfx_type   <= SFX_NONE;
                    end
                endcase
            end else begin
                sfx_cnt <= sfx_cnt - 24'd1;
            end
        end
    end

    // BGM / Siren step clock (~4 Hz Siren, ~4-6 Hz BGM)
    reg [24:0] bgm_div  = 25'd0;
    reg [2:0]  bgm_step = 3'd0;
    wire [24:0] bgm_period = (!in_battle && aggro_active) ? 25'd12_500_000 : // 8 Hz toggle (4 Hz 2-tone siren)
                             (in_battle && is_boss)       ? 25'd14_000_000 :
                             in_battle                    ? 25'd18_000_000 :
                                                            25'd24_000_000;

    always @(posedge clk) begin
        if (rst) begin
            bgm_div  <= 25'd0;
            bgm_step <= 3'd0;
        end else if (bgm_div >= bgm_period) begin
            bgm_div  <= 25'd0;
            bgm_step <= bgm_step + 3'd1;
        end else begin
            bgm_div <= bgm_div + 25'd1;
        end
    end

    // Target half-period and volume selection
    reg [17:0] half_period;
    reg [7:0]  vol_thresh;

    always @(*) begin
        half_period = N_REST;
        vol_thresh  = 8'd0;

        if (sfx_active) begin
            vol_thresh = 8'd96;
            case (sfx_type)
                SFX_COIN:    half_period = (sfx_step == 3'd0) ? N_B5 : N_E6;
                SFX_HIT:     half_period = (sfx_step == 3'd0) ? N_G4 : N_C4;
                SFX_MISS:    half_period = (sfx_step == 3'd0) ? N_D4 : N_C4;
                SFX_CRIT:    half_period = (sfx_step == 3'd0) ? N_E5 : (sfx_step == 3'd1) ? N_G5 : N_C6;
                SFX_ALARM:   half_period = (sfx_step[0] == 1'b0) ? N_A5 : N_E5;
                SFX_LEVELUP: half_period = (sfx_step == 3'd0) ? N_C5 :
                                           (sfx_step == 3'd1) ? N_E5 :
                                           (sfx_step == 3'd2) ? N_G5 : N_C6;
                default:     half_period = N_REST;
            endcase
        end else if (!in_battle && aggro_active) begin
            vol_thresh  = 8'd48;
            half_period = bgm_step[0] ? N_F5 : N_A5;
        end else if (in_battle && is_boss) begin
            vol_thresh = 8'd30;
            case (bgm_step)
                3'd0: half_period = N_E4;
                3'd1: half_period = N_G4;
                3'd2: half_period = N_A4;
                3'd3: half_period = N_C5;
                3'd4: half_period = N_E4;
                3'd5: half_period = N_A4;
                3'd6: half_period = N_G4;
                3'd7: half_period = N_D4;
            endcase
        end else if (in_battle) begin
            vol_thresh = 8'd26;
            case (bgm_step)
                3'd0: half_period = N_C4;
                3'd1: half_period = N_E4;
                3'd2: half_period = N_G4;
                3'd3: half_period = N_E4;
                3'd4: half_period = N_D4;
                3'd5: half_period = N_F4;
                3'd6: half_period = N_A4;
                3'd7: half_period = N_G4;
            endcase
        end else begin
            // Quiet explore groove with rests
            vol_thresh = 8'd18;
            case (bgm_step)
                3'd0: half_period = N_C4;
                3'd1: half_period = N_REST;
                3'd2: half_period = N_G4;
                3'd3: half_period = N_REST;
                3'd4: half_period = N_A4;
                3'd5: half_period = N_REST;
                3'd6: half_period = N_E4;
                3'd7: half_period = N_REST;
            endcase
        end
    end

    // Square-wave tone oscillator
    reg [17:0] tone_cnt = 18'd0;
    reg        tone_sq  = 1'b0;

    always @(posedge clk) begin
        if (rst || half_period == N_REST) begin
            tone_cnt <= 18'd0;
            tone_sq  <= 1'b0;
        end else if (tone_cnt >= half_period) begin
            tone_cnt <= 18'd0;
            tone_sq  <= ~tone_sq;
        end else begin
            tone_cnt <= tone_cnt + 18'd1;
        end
    end

    // High-frequency 8-bit PWM carrier (~390 kHz) to attenuate amplitude cleanly
    reg [7:0] pwm_cnt = 8'd0;
    always @(posedge clk) begin
        if (rst) pwm_cnt <= 8'd0;
        else     pwm_cnt <= pwm_cnt + 8'd1;
    end

    assign aud_pwm = (!mute_sw && tone_sq && (half_period != N_REST)) ? (pwm_cnt < vol_thresh) : 1'b0;

endmodule
