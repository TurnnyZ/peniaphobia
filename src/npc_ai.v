`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: npc_ai
// Description: Pipelined 5-Phase Patrol & Police Wanted-Chase AI for 8 Map NPCs
//              on 1920x1440 map (shares 4 city_map instances, meets 100 MHz):
//              - #0 Slum Punk     (home 96,480   | patrol X 40..220   | peaceful)
//              - #1 Slum Scrapper (home 224,832  | patrol Y 736..1152 | peaceful)
//              - #2 Slum Drifter  (home 480,672  | patrol Y 480..960  | peaceful)
//              - #3 City Citizen  (home 720,512  | patrol Y 256..704  | peaceful)
//              - #4 City Broker   (home 1232,656 | patrol X 800..1600 | peaceful)
//              - #5 City Mafia    (home 1792,896 | patrol Y 864..928  | Yakuza-only Alley)
//              - #6 City Cop 1    (home 720,960  | patrol Y 608..1152 | chases Wanted >= 1)
//              - #7 City Cop 2    (home 1232,480 | patrol Y 224..640  | chases Wanted >= 1)
//              Non-police NPCs NEVER aggro or chase first.
//              Police aggro clears immediately when player leaves vision radius.
//////////////////////////////////////////////////////////////////////////////////

module npc_ai (
    input  wire        clk,
    input  wire        rst,
    input  wire        move_tick,       // 1-cycle registered 60 Hz pulse
    input  wire        freeze,          // 1 when game_state != S_EXPLORE
    input  wire        grace_active,    // 1 during 3s invulnerability after flee/faint
    input  wire        city_unlocked,
    input  wire [10:0] player_x,
    input  wire [10:0] player_y,
    input  wire [6:0]  cleanliness,     // < 30 adds +16px cop detection radius
    input  wire [9:0]  npc_alive_mask,
    input  wire [2:0]  wanted_level,    // 0: no chase; 1..5: cop detection & speed
    input  wire        heist_alert_pulse, // 1-clk pulse on failed building heist
    input  wire        is_night,        // +16px cop detection at night
    input  wire        is_thief,        // Thief base stealth (-16px cop vision)
    input  wire [2:0]  super_class,     // 1=Phantom (-28px vision), 5=Con Artist (slows NPCs)
    output wire [109:0] npc_x_flat,
    output wire [109:0] npc_y_flat,
    output reg  [9:0]  npc_aggro_mask,
    output reg         near_npc,
    output reg  [3:0]  near_npc_idx,
    output reg         npc_caught,
    output reg  [3:0]  caught_npc_idx
);

    reg [10:0] npc_x      [0:9];
    reg [10:0] npc_y      [0:9];
    reg [1:0]  npc_frac   [0:9];
    reg        patrol_dir [0:9];

    assign npc_x_flat = {npc_x[9], npc_x[8], npc_x[7], npc_x[6], npc_x[5],
                         npc_x[4], npc_x[3], npc_x[2], npc_x[1], npc_x[0]};
    assign npc_y_flat = {npc_y[9], npc_y[8], npc_y[7], npc_y[6], npc_y[5],
                         npc_y[4], npc_y[3], npc_y[2], npc_y[1], npc_y[0]};

    // Time-multiplexed 10-NPC x 5-phase pipeline scheduler (50 clocks / frame)
    reg       ai_busy  = 1'b0;
    reg [3:0] ai_idx   = 4'd0;
    reg [2:0] ai_phase = 3'd0;
    reg [9:0] alert_frames = 10'd0;

    // Selected NPC constants
    reg [10:0] home_x, home_y, pat_min, pat_max;
    reg        is_h_patrol;
    reg [2:0]  chase_q2;

    always @(*) begin
        case (ai_idx)
            4'd0:    begin home_x = 11'd96;   home_y = 11'd480; pat_min = 11'd40;  pat_max = 11'd220;  is_h_patrol = 1'b1; chase_q2 = 3'd2; end
            4'd1:    begin home_x = 11'd224;  home_y = 11'd832; pat_min = 11'd736; pat_max = 11'd1152; is_h_patrol = 1'b0; chase_q2 = 3'd2; end
            4'd2:    begin home_x = 11'd480;  home_y = 11'd672; pat_min = 11'd480; pat_max = 11'd960;  is_h_patrol = 1'b0; chase_q2 = 3'd2; end
            4'd3:    begin home_x = 11'd1152; home_y = 11'd112;  pat_min = 11'd768;  pat_max = 11'd1664; is_h_patrol = 1'b1; chase_q2 = 3'd2; end
            4'd4:    begin home_x = 11'd1232; home_y = 11'd656;  pat_min = 11'd800;  pat_max = 11'd1600; is_h_patrol = 1'b1; chase_q2 = 3'd2; end
            4'd5:    begin home_x = 11'd1792; home_y = 11'd896;  pat_min = 11'd864;  pat_max = 11'd928;  is_h_patrol = 1'b0; chase_q2 = 3'd2; end
            4'd6:    begin home_x = 11'd720;  home_y = 11'd960;  pat_min = 11'd608;  pat_max = 11'd1152; is_h_patrol = 1'b0; chase_q2 = 3'd5; end
            4'd7:    begin home_x = 11'd1232; home_y = 11'd256;  pat_min = 11'd96;   pat_max = 11'd640;  is_h_patrol = 1'b0; chase_q2 = 3'd5; end
            4'd8:    begin home_x = 11'd1056; home_y = 11'd656;  pat_min = 11'd800;  pat_max = 11'd1312; is_h_patrol = 1'b1; chase_q2 = 3'd4; end
            default: begin home_x = 11'd1344; home_y = 11'd1168; pat_min = 11'd1056; pat_max = 11'd1760; is_h_patrol = 1'b1; chase_q2 = 3'd4; end
        endcase
    end

    // Pipeline stage registers
    reg [10:0] p_x, p_y, p_home_x, p_home_y, p_pat_min, p_pat_max, p_eff_aggro;
    reg [10:0] p_dx, p_dy, p_pxc, p_pyc, p_nxc, p_nyc;
    reg [1:0]  p_frc, p_next_frac;
    reg        p_dir, p_is_h, p_alive, p_aggro;
    reg [2:0]  p_chase_q2;
    reg [10:0] p_cand_x, p_cand_y, p_res_x, p_res_y;
    reg        p_x_blk, p_y_blk;

    wire [10:0] px_c = player_x + 11'd12;
    wire [10:0] py_c = player_y + 11'd16;
    wire [10:0] cur_x = npc_x[ai_idx];
    wire [10:0] cur_y = npc_y[ai_idx];
    wire [10:0] nx_c  = cur_x + 11'd12;
    wire [10:0] ny_c  = cur_y + 11'd16;

    // Precompute Cop Vision radius in Phase 0 so Phase 1 meets 100 MHz easily
    reg [10:0] cop_base_vis;
    always @(*) begin
        case (wanted_level)
            3'd0:    cop_base_vis = 11'd0;
            3'd1:    cop_base_vis = 11'd72;
            3'd2:    cop_base_vis = 11'd104;
            3'd3:    cop_base_vis = 11'd124;
            3'd4:    cop_base_vis = 11'd152;
            default: cop_base_vis = (px_c >= 11'd620) ? 11'd240 : 11'd168;
        endcase
    end

    wire [10:0] stealth_red = (super_class == 3'd1) ? 11'd28 : is_thief ? 11'd16 : 11'd0;
    wire [10:0] cop_vis_min = (cop_base_vis > stealth_red + 11'd36) ? (cop_base_vis - stealth_red) : 11'd36;
    wire [10:0] eff_aggro   = cop_vis_min + ((cleanliness < 7'd30) ? 11'd16 : 11'd0) + (is_night ? 11'd16 : 11'd0);

    // Phase 1 combinational calculations (from Phase 0 pipeline registers)
    // Cops (#6,#7) chase if Wanted >= 1 & (heist alert active OR within cop vision);
    // City Gangsters (#8,#9) always chase within 112px once city is unlocked.
    wire cop_aggro_p1  = ((ai_idx == 4'd6) || (ai_idx == 4'd7)) && p_alive && !grace_active &&
                         (wanted_level > 3'd0) &&
                         ((alert_frames > 10'd0) || ((p_dx <= p_eff_aggro) && (p_dy <= p_eff_aggro)));
    wire gang_aggro_p1 = (ai_idx >= 4'd8) && p_alive && !grace_active && city_unlocked &&
                         (p_dx <= 11'd112) && (p_dy <= 11'd112);
    wire next_aggro_p1 = cop_aggro_p1 || gang_aggro_p1;

    wire [3:0]  chase_sum    = {1'b0, p_chase_q2} + ((wanted_level >= 3'd4) ? 4'd1 : 4'd0);
    wire [2:0]  eff_chase_q2 = (chase_sum > 4'd7) ? 3'd7 : chase_sum[2:0];
    wire [2:0]  active_q2    = next_aggro_p1 ? eff_chase_q2 : 3'd2;
    wire [3:0]  spd_sum      = {2'b00, p_frc} + {1'b0, active_q2};
    wire [10:0] step_px      = {9'd0, spd_sum[3:2]};
    wire [1:0]  next_frac_p1 = spd_sum[1:0];

    reg mv_l, mv_r, mv_u, mv_d;
    always @(*) begin
        mv_l = 1'b0; mv_r = 1'b0; mv_u = 1'b0; mv_d = 1'b0;
        if (p_alive) begin
            if (next_aggro_p1) begin
                if (p_pxc + 11'd2 < p_nxc)      mv_l = 1'b1;
                else if (p_pxc > p_nxc + 11'd2) mv_r = 1'b1;
                if (p_pyc + 11'd2 < p_nyc)      mv_u = 1'b1;
                else if (p_pyc > p_nyc + 11'd2) mv_d = 1'b1;
            end else if (p_is_h) begin
                if (p_y > p_home_y + 11'd2)      mv_u = 1'b1;
                else if (p_y + 11'd2 < p_home_y) mv_d = 1'b1;
                else if (!p_dir)                 mv_r = 1'b1;
                else                             mv_l = 1'b1;
            end else begin
                if (p_x > p_home_x + 11'd2)      mv_l = 1'b1;
                else if (p_x + 11'd2 < p_home_x) mv_r = 1'b1;
                else if (!p_dir)                 mv_d = 1'b1;
                else                             mv_u = 1'b1;
            end
        end
    end

    wire [10:0] cand_x_p1 = mv_l ? ((p_x > 11'd8 + step_px) ? (p_x - step_px) : 11'd8) :
                            mv_r ? ((p_x + step_px < 11'd1888) ? (p_x + step_px) : 11'd1888) : p_x;
    wire [10:0] cand_y_p1 = mv_u ? ((p_y > 11'd64 + step_px) ? (p_y - step_px) : 11'd64) :
                            mv_d ? ((p_y + step_px < 11'd1372) ? (p_y + step_px) : 11'd1372) : p_y;

    // Shared 4 city_map instances for Phase 2 (X check) & Phase 3 (Y check)
    wire is_y_chk = (ai_phase == 3'd3);
    wire [10:0] chk_x_base = is_y_chk ? p_res_x : p_cand_x;
    wire [10:0] chk_y_base = is_y_chk ? p_cand_y : p_y;
    wire [10:0] chk_l = chk_x_base + 11'd4,  chk_r = chk_x_base + 11'd19;
    wire [10:0] chk_t = chk_y_base + 11'd12, chk_b = chk_y_base + 11'd30;

    wire ns0, ns1, ns2, ns3;
    wire is_yakuza_npc = (ai_idx == 4'd5);
    city_map nm_0 (.tile_x(chk_l[10:5]), .tile_y(chk_t[10:5]), .city_unlocked(city_unlocked), .is_yakuza(is_yakuza_npc), .tile_type(), .is_solid(ns0));
    city_map nm_1 (.tile_x(chk_r[10:5]), .tile_y(chk_t[10:5]), .city_unlocked(city_unlocked), .is_yakuza(is_yakuza_npc), .tile_type(), .is_solid(ns1));
    city_map nm_2 (.tile_x(chk_l[10:5]), .tile_y(chk_b[10:5]), .city_unlocked(city_unlocked), .is_yakuza(is_yakuza_npc), .tile_type(), .is_solid(ns2));
    city_map nm_3 (.tile_x(chk_r[10:5]), .tile_y(chk_b[10:5]), .city_unlocked(city_unlocked), .is_yakuza(is_yakuza_npc), .tile_type(), .is_solid(ns3));
    wire chk_blocked = ns0 | ns1 | ns2 | ns3;

    // Sequential 5-Phase Pipeline
    always @(posedge clk) begin
        if (rst) begin
            ai_busy        <= 1'b0;
            ai_idx         <= 4'd0;
            ai_phase       <= 3'd0;
            alert_frames   <= 10'd0;
            npc_aggro_mask <= 10'd0;
            npc_x[0] <= 11'd96;   npc_y[0] <= 11'd480; npc_frac[0] <= 2'd0; patrol_dir[0] <= 1'b0;
            npc_x[1] <= 11'd224;  npc_y[1] <= 11'd832; npc_frac[1] <= 2'd0; patrol_dir[1] <= 1'b0;
            npc_x[2] <= 11'd480;  npc_y[2] <= 11'd672; npc_frac[2] <= 2'd0; patrol_dir[2] <= 1'b0;
            npc_x[3] <= 11'd1152; npc_y[3] <= 11'd112;  npc_frac[3] <= 2'd0; patrol_dir[3] <= 1'b0;
            npc_x[4] <= 11'd1232; npc_y[4] <= 11'd656;  npc_frac[4] <= 2'd0; patrol_dir[4] <= 1'b0;
            npc_x[5] <= 11'd1792; npc_y[5] <= 11'd896;  npc_frac[5] <= 2'd0; patrol_dir[5] <= 1'b0;
            npc_x[6] <= 11'd720;  npc_y[6] <= 11'd960;  npc_frac[6] <= 2'd0; patrol_dir[6] <= 1'b0;
            npc_x[7] <= 11'd1232; npc_y[7] <= 11'd256;  npc_frac[7] <= 2'd0; patrol_dir[7] <= 1'b0;
            npc_x[8] <= 11'd1056; npc_y[8] <= 11'd656;  npc_frac[8] <= 2'd0; patrol_dir[8] <= 1'b0;
            npc_x[9] <= 11'd1344; npc_y[9] <= 11'd1168; npc_frac[9] <= 2'd0; patrol_dir[9] <= 1'b0;
        end else begin
            if (grace_active || (wanted_level == 3'd0))
                alert_frames <= 10'd0;
            else if (heist_alert_pulse)
                alert_frames <= 10'd720;
            else if (!freeze && move_tick && alert_frames > 10'd0)
                alert_frames <= alert_frames - 10'd1;

            if (freeze || grace_active) begin
                ai_busy        <= 1'b0;
                ai_idx         <= 4'd0;
                ai_phase       <= 3'd0;
                npc_aggro_mask <= 10'd0;
            end else begin
                if (!ai_busy) begin
                    if (move_tick) begin
                        ai_busy  <= 1'b1;
                        ai_idx   <= 4'd0;
                        ai_phase <= 3'd0;
                    end
                end else begin
                case (ai_phase)
                    3'd0: begin
                        p_x        <= cur_x;
                        p_y        <= cur_y;
                        p_frc      <= npc_frac[ai_idx];
                        p_dir      <= patrol_dir[ai_idx];
                        p_home_x   <= home_x;
                        p_home_y   <= home_y;
                        p_pat_min  <= pat_min;
                        p_pat_max  <= pat_max;
                        p_is_h     <= is_h_patrol;
                        p_chase_q2 <= chase_q2;
                        p_alive    <= npc_alive_mask[ai_idx];
                        p_eff_aggro <= eff_aggro;
                        p_pxc      <= px_c;
                        p_pyc      <= py_c;
                        p_nxc      <= nx_c;
                        p_nyc      <= ny_c;
                        p_dx       <= (px_c >= nx_c) ? (px_c - nx_c) : (nx_c - px_c);
                        p_dy       <= (py_c >= ny_c) ? (py_c - ny_c) : (ny_c - py_c);
                        ai_phase   <= 3'd1;
                    end
                    3'd1: begin
                        p_aggro     <= next_aggro_p1;
                        p_next_frac <= next_frac_p1;
                        p_cand_x    <= cand_x_p1;
                        p_cand_y    <= cand_y_p1;
                        ai_phase    <= 3'd2;
                    end
                    3'd2: begin
                        p_x_blk  <= chk_blocked;
                        p_res_x  <= chk_blocked ? p_x : p_cand_x;
                        ai_phase <= 3'd3;
                    end
                    3'd3: begin
                        p_y_blk  <= chk_blocked;
                        p_res_y  <= chk_blocked ? p_y : p_cand_y;
                        ai_phase <= 3'd4;
                    end
                    default: begin // 3'd4: commit
                        if (!p_alive) begin
                            npc_x[ai_idx]          <= p_home_x;
                            npc_y[ai_idx]          <= p_home_y;
                            npc_frac[ai_idx]       <= 2'd0;
                            npc_aggro_mask[ai_idx] <= 1'b0;
                            patrol_dir[ai_idx]     <= 1'b0;
                        end else begin
                            npc_aggro_mask[ai_idx] <= p_aggro;
                            npc_x[ai_idx]          <= p_res_x;
                            npc_y[ai_idx]          <= p_res_y;
                            npc_frac[ai_idx]       <= p_next_frac;

                            if (!p_aggro) begin
                                if (p_is_h) begin
                                    if (p_y <= p_home_y + 11'd2 && p_y + 11'd2 >= p_home_y) begin
                                        if (!p_dir && (p_res_x >= p_pat_max || p_x_blk))
                                            patrol_dir[ai_idx] <= 1'b1;
                                        else if (p_dir && (p_res_x <= p_pat_min || p_x_blk))
                                            patrol_dir[ai_idx] <= 1'b0;
                                    end
                                end else begin
                                    if (p_x <= p_home_x + 11'd2 && p_x + 11'd2 >= p_home_x) begin
                                        if (!p_dir && (p_res_y >= p_pat_max || p_y_blk))
                                            patrol_dir[ai_idx] <= 1'b1;
                                        else if (p_dir && (p_res_y <= p_pat_min || p_y_blk))
                                            patrol_dir[ai_idx] <= 1'b0;
                                    end
                                end
                            end
                        end

                        ai_phase <= 3'd0;
                        if (ai_idx == 4'd9) begin
                            ai_busy <= 1'b0;
                            ai_idx  <= 4'd0;
                        end else begin
                            ai_idx <= ai_idx + 4'd1;
                        end
                    end
                endcase
                end
            end
        end
    end

    // Parallel Proximity (<= 40 px) and Police/Gangster Catch (<= 22 px) outputs
    wire [9:0] near_vec;
    wire [9:0] caught_vec;
    genvar g;
    generate
        for (g = 0; g < 10; g = g + 1) begin : gen_npc_det
            wire [10:0] gxc = npc_x[g] + 11'd12;
            wire [10:0] gyc = npc_y[g] + 11'd16;
            wire [10:0] gdx = (px_c >= gxc) ? (px_c - gxc) : (gxc - px_c);
            wire [10:0] gdy = (py_c >= gyc) ? (py_c - gyc) : (gyc - py_c);
            assign near_vec[g]   = npc_alive_mask[g] && (gdx <= 11'd40) && (gdy <= 11'd40);
            assign caught_vec[g] = !freeze && !grace_active && (g >= 6) && npc_alive_mask[g] &&
                                   npc_aggro_mask[g] && (gdx <= 11'd22) && (gdy <= 11'd22);
        end
    endgenerate

    reg [3:0] near_idx_c, caught_idx_c;
    always @(*) begin
        if      (near_vec[0]) near_idx_c = 4'd0;
        else if (near_vec[1]) near_idx_c = 4'd1;
        else if (near_vec[2]) near_idx_c = 4'd2;
        else if (near_vec[3]) near_idx_c = 4'd3;
        else if (near_vec[4]) near_idx_c = 4'd4;
        else if (near_vec[5]) near_idx_c = 4'd5;
        else if (near_vec[6]) near_idx_c = 4'd6;
        else if (near_vec[7]) near_idx_c = 4'd7;
        else if (near_vec[8]) near_idx_c = 4'd8;
        else if (near_vec[9]) near_idx_c = 4'd9;
        else                  near_idx_c = 4'd0;

        if      (caught_vec[6]) caught_idx_c = 4'd6;
        else if (caught_vec[7]) caught_idx_c = 4'd7;
        else if (caught_vec[8]) caught_idx_c = 4'd8;
        else if (caught_vec[9]) caught_idx_c = 4'd9;
        else                    caught_idx_c = 4'd6;
    end

    always @(posedge clk) begin
        if (rst) begin
            near_npc       <= 1'b0;
            near_npc_idx   <= 4'd0;
            npc_caught     <= 1'b0;
            caught_npc_idx <= 4'd6;
        end else begin
            near_npc       <= |near_vec;
            near_npc_idx   <= near_idx_c;
            npc_caught     <= |caught_vec;
            caught_npc_idx <= caught_idx_c;
        end
    end

endmodule
