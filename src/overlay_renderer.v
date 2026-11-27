`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: overlay_renderer
// Description: Dedicated HUD/Overlay renderer for Peniaphobia's screens & modals:
//              - Minimap Radar (1920x1440 scaled, 8 Trash/Dumpsters, 8 NPCs, Company)
//              - S_SHOP (4x2 items + Night Black Market $500 VIP PASS + EXIT + ROB!)
//              - S_EVO (2-card Tier 1 Lv.5 $50 & Tier 2 Lv.15 $300 + [B] ? Class Info)
//              - S_LOCKPICK (3-Pin Lockpick w/ Phantom Perfect center indicator)
//              - S_DIFF_SEL (Easy 3 / Normal 2 / Hardcore 1 Lives)
//              - S_NPC_MENU (Fight / Beg / Steal)
//              - S_COMPANY (Corrupt Tycoon Collect +$80 & Clear Wanted $15)
//              - S_TITLE, S_TUTORIAL, S_GAMEOVER, S_VICTORY
//////////////////////////////////////////////////////////////////////////////////

module overlay_renderer (
    input  wire        clk,
    input  wire        rom_tick,
    input  wire [9:0]  pixel_x,
    input  wire [9:0]  pixel_y,
    input  wire [3:0]  game_state,
    input  wire        is_night,
    input  wire        hardcore_mode,
    input  wire [13:0] money,
    input  wire [6:0]  level,
    input  wire [1:0]  lives,
    // Shop
    input  wire        shop_is_gear,
    input  wire [3:0]  shop_sel,
    input  wire [3:0]  inv_bread,
    input  wire [3:0]  inv_soap,
    input  wire [3:0]  inv_smoke,
    input  wire [3:0]  inv_energy,
    input  wire [3:0]  inv_syringe,
    input  wire        has_vip_pass,
    input  wire [1:0]  eq_weapon,
    input  wire [1:0]  eq_armor,
    input  wire [1:0]  eq_boots,
    input  wire [2:0]  wanted_level,
    input  wire [6:0]  store_cd,
    // Evolution
    input  wire [1:0]  evo_sel,
    input  wire        evo_info_open,
    input  wire [1:0]  player_class,
    input  wire [2:0]  super_class,
    // NPC / Company menus
    input  wire [3:0]  active_npc_idx,
    input  wire [6:0]  company_cd,
    // Lockpick / Steal
    input  wire        lp_is_steal,
    input  wire [1:0]  lp_stage,
    input  wire [7:0]  lp_target,
    input  wire [7:0]  lp_cursor,
    input  wire [8:0]  lp_timer,
    input  wire [7:0]  lp_half,
    // Victory
    input  wire [6:0]  win_min,
    input  wire [5:0]  win_sec,
    input  wire [1:0]  victory_rank,
    // Minimap
    input  wire        minimap_en,
    input  wire        city_unlocked,
    input  wire [10:0] player_x,
    input  wire [10:0] player_y,
    input  wire [7:0]  trash_ready_mask,
    input  wire [9:0]  npc_alive_mask,
    input  wire [109:0] npc_x_flat,
    input  wire [109:0] npc_y_flat,
    input  wire [9:0]  npc_aggro_mask,
    input  wire [1:0]  anim_tick,
    // Output
    output reg         ov_active,
    output reg  [11:0] ov_rgb
);

    localparam [3:0] S_EXPLORE   = 4'd0,
                     S_SHOP      = 4'd5,
                     S_EVO       = 4'd6,
                     S_LOCKPICK  = 4'd7,
                     S_VICTORY   = 4'd8,
                     S_TITLE     = 4'd9,
                     S_TUTORIAL  = 4'd10,
                     S_GAMEOVER  = 4'd11,
                     S_DIFF_SEL  = 4'd12,
                     S_NPC_MENU  = 4'd13,
                     S_INTRO     = 4'd14,
                     S_COMPANY   = 4'd15;

    localparam [5:0] CH_A     = 6'd10, CH_B     = 6'd11, CH_C     = 6'd12, CH_D     = 6'd13,
                     CH_E     = 6'd14, CH_F     = 6'd15, CH_G     = 6'd16, CH_H     = 6'd17,
                     CH_I     = 6'd18, CH_J     = 6'd19, CH_K     = 6'd20, CH_L     = 6'd21,
                     CH_M     = 6'd22, CH_N     = 6'd23, CH_O     = 6'd24, CH_P     = 6'd25,
                     CH_Q     = 6'd26, CH_R     = 6'd27, CH_S     = 6'd28, CH_T     = 6'd29,
                     CH_U     = 6'd30, CH_V     = 6'd31, CH_W     = 6'd32, CH_X     = 6'd33,
                     CH_Y     = 6'd34, CH_Z     = 6'd35,
                     CH_PLUS  = 6'd36, CH_DLR   = 6'd37, CH_EXCL  = 6'd38,
                     CH_LBRK  = 6'd39, CH_RBRK  = 6'd40, CH_LT    = 6'd41, CH_GT    = 6'd42,
                     CH_SLASH = 6'd43, CH_COLON = 6'd44, CH_MINUS = 6'd45, CH_STAR  = 6'd46,
                     CH_PCT   = 6'd47, CH_DOT   = 6'd48, CH_QMARK = 6'd49, CH_SPACE = 6'd63;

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

    function [6:0] scale_mm;
        input [10:0] c;
        begin
            scale_mm = {1'b0, c[10:5]} + {3'd0, c[10:7]} + {5'd0, c[10:9]};
        end
    endfunction

    // Numeric formatting wires
    wire [3:0] wm_t = dec_tens(win_min),          wm_o = win_min - (wm_t * 4'd10);
    wire [3:0] ws_t = dec_tens({1'b0, win_sec}),  ws_o = win_sec - (ws_t * 4'd10);
    wire [3:0] lv_t = dec_tens(level),            lv_o = level - (lv_t * 4'd10);
    wire [3:0] sc_t = dec_tens(store_cd),         sc_o = store_cd - (sc_t * 4'd10);

    wire [3:0] cc_h   = (company_cd >= 7'd100) ? 4'd1 : 4'd0;
    wire [6:0] cc_rem = (company_cd >= 7'd100) ? (company_cd - 7'd100) : company_cd;
    wire [3:0] cc_t   = dec_tens(cc_rem), cc_o = cc_rem - (cc_t * 4'd10);

    reg [3:0] mon_th, mon_h, mon_t, mon_o;
    reg [15:0] mon_bcd;
    integer mb_i;
    always @(*) begin
        mon_bcd = 16'd0;
        for (mb_i = 13; mb_i >= 0; mb_i = mb_i - 1) begin
            if (mon_bcd[3:0]   >= 5) mon_bcd[3:0]   = mon_bcd[3:0]   + 4'd3;
            if (mon_bcd[7:4]   >= 5) mon_bcd[7:4]   = mon_bcd[7:4]   + 4'd3;
            if (mon_bcd[11:8]  >= 5) mon_bcd[11:8]  = mon_bcd[11:8]  + 4'd3;
            if (mon_bcd[15:12] >= 5) mon_bcd[15:12] = mon_bcd[15:12] + 4'd3;
            mon_bcd = {mon_bcd[14:0], money[mb_i]};
        end
        mon_o = mon_bcd[3:0]; mon_t = mon_bcd[7:4]; mon_h = mon_bcd[11:8]; mon_th = mon_bcd[15:12];
    end

    // Font ROM instance
    reg  [5:0] font_char;
    reg  [2:0] font_row, font_col;
    wire [4:0] font_row_bits;
    pixel_font ov_font_inst (.clk(clk), .en(rom_tick), .char_code(font_char), .row(font_row), .row_bits(font_row_bits));
    wire font_on = (font_col <= 3'd4) ? font_row_bits[3'd4 - font_col] : 1'b0;

    // -------------------------------------------------------------------------
    // 1. Minimap Coordinates (Top-Right x: 548..629, y: 36..97 => 80x60 map)
    // -------------------------------------------------------------------------
    wire in_minimap_box = minimap_en && (game_state == S_EXPLORE) &&
                          (pixel_x >= 10'd548) && (pixel_x <= 10'd629) &&
                          (pixel_y >= 10'd36)  && (pixel_y <= 10'd97);
    wire [6:0] mx = pixel_x - 10'd549; // 0..79
    wire [5:0] my = pixel_y - 10'd37;  // 0..59

    wire [6:0] m_px = scale_mm(player_x);
    wire [6:0] m_py = scale_mm(player_y);

    wire [6:0] m_nx [0:9];
    wire [6:0] m_ny [0:9];
    genvar mi;
    generate
        for (mi = 0; mi < 10; mi = mi + 1) begin : gen_mm_npc
            assign m_nx[mi] = scale_mm(npc_x_flat[mi*11 +: 11]);
            assign m_ny[mi] = scale_mm(npc_y_flat[mi*11 +: 11]);
        end
    endgenerate

    wire hit_mm_p = (mx + 7'd1 >= m_px && mx <= m_px + 7'd1) && ({1'b0, my} + 7'd1 >= m_py && {1'b0, my} <= m_py + 7'd1);

    reg hit_mm_npc, hit_mm_agg, hit_mm_cop, hit_mm_maf, hit_mm_gang;
    integer nk;
    always @(*) begin
        hit_mm_npc = 1'b0; hit_mm_agg = 1'b0; hit_mm_cop = 1'b0; hit_mm_maf = 1'b0; hit_mm_gang = 1'b0;
        for (nk = 0; nk < 10; nk = nk + 1) begin
            if (npc_alive_mask[nk] &&
                (mx + 7'd1 >= m_nx[nk] && mx <= m_nx[nk] + 7'd1) &&
                ({1'b0, my} + 7'd1 >= m_ny[nk] && {1'b0, my} <= m_ny[nk] + 7'd1)) begin
                hit_mm_npc = 1'b1;
                if (npc_aggro_mask[nk]) hit_mm_agg  = 1'b1;
                if (nk == 6 || nk == 7) hit_mm_cop  = 1'b1;
                if (nk >= 8)            hit_mm_gang = 1'b1;
                if (nk == 5)            hit_mm_maf  = 1'b1;
            end
        end
    end

    wire hit_mm_tr0 = trash_ready_mask[0] && (mx >= 7'd4  && mx <= 7'd6)  && (my >= 6'd12 && my <= 6'd14);
    wire hit_mm_tr1 = trash_ready_mask[1] && (mx >= 7'd8  && mx <= 7'd10) && (my >= 6'd38 && my <= 6'd40);
    wire hit_mm_tr2 = trash_ready_mask[2] && (mx >= 7'd18 && mx <= 7'd20) && (my >= 6'd17 && my <= 6'd19);
    wire hit_mm_tr3 = trash_ready_mask[3] && (mx >= 7'd18 && mx <= 7'd20) && (my >= 6'd40 && my <= 6'd42);
    wire hit_mm_tr4 = trash_ready_mask[4] && (mx >= 7'd26 && mx <= 7'd28) && (my >= 6'd9  && my <= 6'd11);
    wire hit_mm_tr5 = trash_ready_mask[5] && (mx >= 7'd26 && mx <= 7'd28) && (my >= 6'd42 && my <= 6'd44);
    wire hit_mm_tr6 = trash_ready_mask[6] && (mx >= 7'd64 && mx <= 7'd66) && (my >= 6'd6  && my <= 6'd8);
    wire hit_mm_tr7 = trash_ready_mask[7] && (mx >= 7'd62 && mx <= 7'd64) && (my >= 6'd49 && my <= 6'd51);
    wire hit_mm_tr  = hit_mm_tr0 || hit_mm_tr1 || hit_mm_tr2 || hit_mm_tr3 ||
                      hit_mm_tr4 || hit_mm_tr5 || hit_mm_tr6 || hit_mm_tr7;

    wire hit_mm_shw  = (mx >= 7'd9  && mx <= 7'd11) && (my >= 6'd13 && my <= 6'd15);
    wire hit_mm_hsp  = (mx >= 7'd37 && mx <= 7'd39) && (my >= 6'd16 && my <= 6'd18);
    wire hit_mm_fnt  = (mx >= 7'd35 && mx <= 7'd41) && (my >= 6'd20 && my <= 6'd24);
    wire hit_mm_gear = (mx >= 7'd65 && mx <= 7'd67) && (my >= 6'd9  && my <= 6'd11);
    wire hit_mm_str  = (mx >= 7'd35 && mx <= 7'd37) && (my >= 6'd45 && my <= 6'd47);
    wire hit_mm_mns  = (mx >= 7'd42 && mx <= 7'd44) && (my >= 6'd29 && my <= 6'd31);
    wire hit_mm_cmp  = ((mx >= 7'd56 && mx <= 7'd58) && (my >= 6'd16 && my <= 6'd18)) ||
                       ((mx >= 7'd46 && mx <= 7'd48) && (my >= 6'd9  && my <= 6'd11)) ||
                       ((mx >= 7'd58 && mx <= 7'd60) && (my >= 6'd23 && my <= 6'd25)) ||
                       ((mx >= 7'd59 && mx <= 7'd61) && (my >= 6'd51 && my <= 6'd53));
    wire hit_mm_hse  = ((mx >= 7'd35 && mx <= 7'd37) && (my >= 6'd31 && my <= 6'd33)) ||
                       ((mx >= 7'd56 && mx <= 7'd58) && (my >= 6'd31 && my <= 6'd33)) ||
                       ((mx >= 7'd56 && mx <= 7'd58) && (my >= 6'd45 && my <= 6'd47)) ||
                       ((mx >= 7'd43 && mx <= 7'd45) && (my >= 6'd51 && my <= 6'd53)) ||
                       ((mx >= 7'd74 && mx <= 7'd76) && (my >= 6'd51 && my <= 6'd53));
    wire hit_mm_ofc  = (mx >= 7'd73 && mx <= 7'd75) && (my >= 6'd16 && my <= 6'd18);

    // -------------------------------------------------------------------------
    // 2. Dual Shop Grid Coordinates (S_SHOP: 3x2 cards + Desc + VIP PASS/EXIT/ROB)
    // -------------------------------------------------------------------------
    wire in_shop_win  = (game_state == S_SHOP) && (pixel_x >= 10'd68 && pixel_x <= 10'd571 && pixel_y >= 10'd48 && pixel_y <= 10'd439);
    wire in_shop_hdr  = (game_state == S_SHOP) && (pixel_x >= 10'd249 && pixel_x <= 10'd390 && pixel_y >= 10'd60 && pixel_y <= 10'd73);
    wire in_shop_dbox = (game_state == S_SHOP) && (pixel_x >= 10'd80  && pixel_x <= 10'd559 && pixel_y >= 10'd296 && pixel_y <= 10'd325);
    wire in_shop_desc = (game_state == S_SHOP) && (pixel_x >= 10'd122 && pixel_x <= 10'd517 && pixel_y >= 10'd304 && pixel_y <= 10'd317);
    wire in_shop_ftr  = (game_state == S_SHOP) && (pixel_x >= 10'd171 && pixel_x <= 10'd468 && pixel_y >= 10'd404 && pixel_y <= 10'd417);
    wire in_shop_brb  = (game_state == S_SHOP) && !shop_is_gear && (pixel_x >= 10'd84  && pixel_x <= 10'd235 && pixel_y >= 10'd338 && pixel_y <= 10'd386);
    wire in_shop_exit = (game_state == S_SHOP) && (pixel_x >= 10'd250 && pixel_x <= 10'd389 && pixel_y >= 10'd338 && pixel_y <= 10'd386);
    wire in_shop_rob  = (game_state == S_SHOP) && !shop_is_gear && (super_class == 3'd2) && (pixel_x >= 10'd404 && pixel_x <= 10'd552 && pixel_y >= 10'd338 && pixel_y <= 10'd386);
    wire in_shop_br_t = (game_state == S_SHOP) && !shop_is_gear && (pixel_x >= 10'd94  && pixel_x <= 10'd225 && pixel_y >= 10'd346 && pixel_y <= 10'd378);
    wire in_shop_ex_t = (game_state == S_SHOP) && (pixel_x >= 10'd297 && pixel_x <= 10'd342 && pixel_y >= 10'd356 && pixel_y <= 10'd369);
    wire in_shop_rb_t = (game_state == S_SHOP) && !shop_is_gear && (super_class == 3'd2) && (pixel_x >= 10'd416 && pixel_x <= 10'd540 && pixel_y >= 10'd356 && pixel_y <= 10'd369);

    reg        in_shop_card;
    reg [2:0]  sc_idx;
    reg [9:0]  sc_lx, sc_ly;
    always @(*) begin
        in_shop_card = 1'b0; sc_idx = 3'd0; sc_lx = 10'd0; sc_ly = 10'd0;
        if (game_state == S_SHOP) begin
            if (pixel_y >= 10'd88 && pixel_y <= 10'd181) begin
                sc_ly = pixel_y - 10'd88;
                if      (pixel_x >= 10'd80  && pixel_x <= 10'd229) begin in_shop_card=1'b1; sc_idx=3'd0; sc_lx=pixel_x-10'd80;  end
                else if (pixel_x >= 10'd245 && pixel_x <= 10'd394) begin in_shop_card=1'b1; sc_idx=3'd1; sc_lx=pixel_x-10'd245; end
                else if (pixel_x >= 10'd410 && pixel_x <= 10'd559) begin in_shop_card=1'b1; sc_idx=3'd2; sc_lx=pixel_x-10'd410; end
            end else if (pixel_y >= 10'd193 && pixel_y <= 10'd286) begin
                sc_ly = pixel_y - 10'd193;
                if      (pixel_x >= 10'd80  && pixel_x <= 10'd229) begin in_shop_card=1'b1; sc_idx=3'd3; sc_lx=pixel_x-10'd80;  end
                else if (pixel_x >= 10'd245 && pixel_x <= 10'd394) begin in_shop_card=1'b1; sc_idx=3'd4; sc_lx=pixel_x-10'd245; end
                else if (pixel_x >= 10'd410 && pixel_x <= 10'd559) begin in_shop_card=1'b1; sc_idx=3'd5; sc_lx=pixel_x-10'd410; end
            end
        end
    end

    // -------------------------------------------------------------------------
    // 3. Class Evolution Cards (S_EVO: 2 wide cards for both Tier 1 & Tier 2 + [B] ? Info)
    // -------------------------------------------------------------------------
    wire is_evo_t2  = (player_class != 2'd0);
    wire in_evo_win = (game_state == S_EVO) && (pixel_x >= 10'd76 && pixel_x <= 10'd563 && pixel_y >= 10'd80 && pixel_y <= 10'd399);
    wire in_evo_hdr = (game_state == S_EVO) && (pixel_x >= 10'd225 && pixel_x <= 10'd414 && pixel_y >= 10'd96 && pixel_y <= 10'd109);
    wire in_evo_ftr = (game_state == S_EVO) && (pixel_x >= 10'd147 && pixel_x <= 10'd492 && pixel_y >= 10'd356 && pixel_y <= 10'd369);

    reg        in_evo_card;
    reg [1:0]  ec_idx;
    reg [9:0]  ec_lx, ec_ly;
    always @(*) begin
        in_evo_card = 1'b0; ec_idx = 2'd0; ec_lx = 10'd0; ec_ly = 10'd0;
        if (game_state == S_EVO && !evo_info_open && pixel_y >= 10'd136 && pixel_y <= 10'd335) begin
            ec_ly = pixel_y - 10'd136;
            if      (pixel_x >= 10'd106 && pixel_x <= 10'd305) begin in_evo_card=1'b1; ec_idx=2'd0; ec_lx=pixel_x-10'd106; end
            else if (pixel_x >= 10'd334 && pixel_x <= 10'd533) begin in_evo_card=1'b1; ec_idx=2'd1; ec_lx=pixel_x-10'd334; end
        end
    end

    // Selected candidate ID for [B] ? Class Info popup:
    // 0=THIEF, 1=THUG, 2=PHANTOM, 3=SHOPLIFTER, 4=YAKUZA, 5=TYCOON
    wire [2:0] evo_info_id = !is_evo_t2            ? (evo_sel[0] ? 3'd1 : 3'd0) :
                             (player_class == 2'd1) ? (evo_sel[0] ? 3'd3 : 3'd2) :
                                                      (evo_sel[0] ? 3'd5 : 3'd4);
    wire in_evi_box = (game_state == S_EVO) && evo_info_open && (pixel_x >= 10'd96 && pixel_x <= 10'd543 && pixel_y >= 10'd130 && pixel_y <= 10'd341);
    wire in_evi_t0  = in_evi_box && (pixel_x >= 10'd176 && pixel_x <= 10'd461 && pixel_y >= 10'd144 && pixel_y <= 10'd157);
    wire in_evi_t1  = in_evi_box && (pixel_x >= 10'd140 && pixel_x <= 10'd497 && pixel_y >= 10'd184 && pixel_y <= 10'd197);
    wire in_evi_t2  = in_evi_box && (pixel_x >= 10'd140 && pixel_x <= 10'd497 && pixel_y >= 10'd216 && pixel_y <= 10'd229);
    wire in_evi_t3  = in_evi_box && (pixel_x >= 10'd140 && pixel_x <= 10'd497 && pixel_y >= 10'd258 && pixel_y <= 10'd271);
    wire in_evi_t4  = in_evi_box && (pixel_x >= 10'd140 && pixel_x <= 10'd497 && pixel_y >= 10'd290 && pixel_y <= 10'd303);

    // -------------------------------------------------------------------------
    // 4. Lockpick, Victory, Title, Tutorial, GameOver, Difficulty, NPC, Company
    // -------------------------------------------------------------------------
    wire in_lp_win = (game_state == S_LOCKPICK) && (pixel_x >= 10'd170 && pixel_x <= 10'd469 && pixel_y >= 10'd140 && pixel_y <= 10'd329);
    wire in_lp_hdr = (game_state == S_LOCKPICK) && (pixel_x >= 10'd249 && pixel_x <= 10'd390 && pixel_y >= 10'd156 && pixel_y <= 10'd169);

    wire [9:0] lp_cur_x    = 10'd220 + {2'd0, lp_cursor};
    wire [9:0] lp_cur_dist = (pixel_x >= lp_cur_x) ? (pixel_x - lp_cur_x) : (lp_cur_x - pixel_x);
    wire [9:0] lp_bar_x    = pixel_x - 10'd220;
    wire [9:0] lp_bar_dist = (lp_bar_x >= {2'd0, lp_target}) ? (lp_bar_x - {2'd0, lp_target}) : ({2'd0, lp_target} - lp_bar_x);

    wire in_vic_win  = (game_state == S_VICTORY) && (pixel_x >= 10'd40 && pixel_x <= 10'd599 && pixel_y >= 10'd36 && pixel_y <= 10'd443);
    wire in_vic_hdr  = (game_state == S_VICTORY) && (pixel_x >= 10'd140 && pixel_x <= 10'd499 && pixel_y >= 10'd66 && pixel_y <= 10'd93);
    wire in_vic_sub  = (game_state == S_VICTORY) && (pixel_x >= 10'd158 && pixel_x <= 10'd481 && pixel_y >= 10'd114 && pixel_y <= 10'd127);
    wire in_vic_rank = (game_state == S_VICTORY) && (pixel_x >= 10'd268 && pixel_x <= 10'd351 && pixel_y >= 10'd170 && pixel_y <= 10'd183);
    wire in_vic_time = (game_state == S_VICTORY) && (pixel_x >= 10'd268 && pixel_x <= 10'd387 && pixel_y >= 10'd206 && pixel_y <= 10'd219);
    wire in_vic_mon  = (game_state == S_VICTORY) && (pixel_x >= 10'd268 && pixel_x <= 10'd399 && pixel_y >= 10'd242 && pixel_y <= 10'd255);
    wire in_vic_lvl  = (game_state == S_VICTORY) && (pixel_x >= 10'd268 && pixel_x <= 10'd339 && pixel_y >= 10'd278 && pixel_y <= 10'd291);
    wire in_vic_hc   = (game_state == S_VICTORY) && hardcore_mode && (pixel_x >= 10'd268 && pixel_x <= 10'd375 && pixel_y >= 10'd314 && pixel_y <= 10'd327);
    wire in_vic_ftr  = (game_state == S_VICTORY) && (pixel_x >= 10'd152 && pixel_x <= 10'd487 && pixel_y >= 10'd386 && pixel_y <= 10'd399);
    wire in_vic_spr  = (game_state == S_VICTORY) && (pixel_x >= 10'd92 && pixel_x <= 10'd187 && pixel_y >= 10'd174 && pixel_y <= 10'd301);
    wire in_vic_pod  = (game_state == S_VICTORY) && (pixel_x >= 10'd80 && pixel_x <= 10'd199 && pixel_y >= 10'd302 && pixel_y <= 10'd346);

    // S_INTRO: Prologue screen + animated Beggar & Prime Minister showcase
    wire in_int_box  = (game_state == S_INTRO) && (pixel_x >= 10'd40 && pixel_x <= 10'd599 && pixel_y >= 10'd36 && pixel_y <= 10'd443);
    wire in_int_hdr  = (game_state == S_INTRO) && (pixel_x >= 10'd176 && pixel_x <= 10'd463 && pixel_y >= 10'd62 && pixel_y <= 10'd75);
    wire in_int_l0   = (game_state == S_INTRO) && (pixel_x >= 10'd158 && pixel_x <= 10'd481 && pixel_y >= 10'd252 && pixel_y <= 10'd265);
    wire in_int_l1   = (game_state == S_INTRO) && (pixel_x >= 10'd122 && pixel_x <= 10'd517 && pixel_y >= 10'd282 && pixel_y <= 10'd295);
    wire in_int_l2   = (game_state == S_INTRO) && (pixel_x >= 10'd134 && pixel_x <= 10'd505 && pixel_y >= 10'd312 && pixel_y <= 10'd325);
    wire in_int_l3   = (game_state == S_INTRO) && (pixel_x >= 10'd152 && pixel_x <= 10'd487 && pixel_y >= 10'd342 && pixel_y <= 10'd355);
    wire in_int_arr  = (game_state == S_INTRO) && (pixel_x >= 10'd296 && pixel_x <= 10'd343 && pixel_y >= 10'd154 && pixel_y <= 10'd167);
    wire in_int_ftr  = (game_state == S_INTRO) && (pixel_x >= 10'd206 && pixel_x <= 10'd433 && pixel_y >= 10'd394 && pixel_y <= 10'd407);
    wire in_int_sp0  = (game_state == S_INTRO) && (pixel_x >= 10'd144 && pixel_x <= 10'd239 && pixel_y >= 10'd96 && pixel_y <= 10'd223);
    wire in_int_sp1  = (game_state == S_INTRO) && (pixel_x >= 10'd400 && pixel_x <= 10'd495 && pixel_y >= 10'd96 && pixel_y <= 10'd223);

    wire [9:0] ov_spr_dx = in_vic_spr ? (pixel_x - 10'd92)  :
                           in_int_sp0 ? (pixel_x - 10'd144) : (pixel_x - 10'd400);
    wire [9:0] ov_spr_dy = in_vic_spr ? (pixel_y - 10'd174) : (pixel_y - 10'd96);
    wire       ov_spr_active = in_vic_spr || in_int_sp0 || in_int_sp1;
    wire       ov_spr_opaque;
    wire [11:0] ov_spr_rgb;
    player_sprite ov_spr_inst (
        .clk(clk), .en(rom_tick),
        .class_id(in_int_sp0 ? 4'd0 : 4'd13),
        .sx(ov_spr_active ? ov_spr_dx[6:2] : 5'd0),
        .sy(ov_spr_active ? ov_spr_dy[6:2] : 5'd0),
        .face_left(in_int_sp1),
        .walk_frame(in_vic_spr ? {1'b0, anim_tick[0]} : in_int_sp0 ? {1'b0, anim_tick[0]} : {1'b0, ~anim_tick[0]}),
        .opaque(ov_spr_opaque),
        .rgb(ov_spr_rgb)
    );

    wire in_ttl_box  = (game_state == S_TITLE) && (pixel_x >= 10'd40 && pixel_x <= 10'd599 && pixel_y >= 10'd36 && pixel_y <= 10'd443);
    wire in_ttl_hdr  = (game_state == S_TITLE) && (pixel_x >= 10'd190 && pixel_x <= 10'd449 && pixel_y >= 10'd96 && pixel_y <= 10'd123);
    wire in_ttl_sub  = (game_state == S_TITLE) && (pixel_x >= 10'd219 && pixel_x <= 10'd420 && pixel_y >= 10'd140 && pixel_y <= 10'd153);
    wire in_ttl_btn0 = (game_state == S_TITLE) && (pixel_x >= 10'd200 && pixel_x <= 10'd439 && pixel_y >= 10'd210 && pixel_y <= 10'd265);
    wire in_ttl_btn1 = (game_state == S_TITLE) && (pixel_x >= 10'd200 && pixel_x <= 10'd439 && pixel_y >= 10'd286 && pixel_y <= 10'd341);
    wire in_ttl_bt0  = (game_state == S_TITLE) && (pixel_x >= 10'd261 && pixel_x <= 10'd378 && pixel_y >= 10'd231 && pixel_y <= 10'd244);
    wire in_ttl_bt1  = (game_state == S_TITLE) && (pixel_x >= 10'd273 && pixel_x <= 10'd366 && pixel_y >= 10'd307 && pixel_y <= 10'd320);
    wire in_ttl_ftr  = (game_state == S_TITLE) && (pixel_x >= 10'd201 && pixel_x <= 10'd438 && pixel_y >= 10'd392 && pixel_y <= 10'd405);

    wire in_dif_box  = (game_state == S_DIFF_SEL) && (pixel_x >= 10'd40 && pixel_x <= 10'd599 && pixel_y >= 10'd36 && pixel_y <= 10'd443);
    wire in_dif_hdr  = (game_state == S_DIFF_SEL) && (pixel_x >= 10'd255 && pixel_x <= 10'd384 && pixel_y >= 10'd78 && pixel_y <= 10'd91);
    wire in_dif_ftr  = (game_state == S_DIFF_SEL) && (pixel_x >= 10'd171 && pixel_x <= 10'd468 && pixel_y >= 10'd380 && pixel_y <= 10'd393);
    reg        in_dif_card;
    reg [1:0]  df_idx;
    reg [9:0]  df_lx, df_ly;
    always @(*) begin
        in_dif_card = 1'b0; df_idx = 2'd0; df_lx = 10'd0; df_ly = 10'd0;
        if (game_state == S_DIFF_SEL && pixel_y >= 10'd140 && pixel_y <= 10'd330) begin
            df_ly = pixel_y - 10'd140;
            if      (pixel_x >= 10'd80  && pixel_x <= 10'd219) begin in_dif_card=1'b1; df_idx=2'd0; df_lx=pixel_x-10'd80;  end
            else if (pixel_x >= 10'd250 && pixel_x <= 10'd389) begin in_dif_card=1'b1; df_idx=2'd1; df_lx=pixel_x-10'd250; end
            else if (pixel_x >= 10'd420 && pixel_x <= 10'd559) begin in_dif_card=1'b1; df_idx=2'd2; df_lx=pixel_x-10'd420; end
        end
    end

    wire in_tut_box  = (game_state == S_TUTORIAL) && (pixel_x >= 10'd40 && pixel_x <= 10'd599 && pixel_y >= 10'd36 && pixel_y <= 10'd443);
    wire in_tut_hdr  = (game_state == S_TUTORIAL) && (pixel_x >= 10'd255 && pixel_x <= 10'd384 && pixel_y >= 10'd62 && pixel_y <= 10'd75);
    wire in_tut_r0   = (game_state == S_TUTORIAL) && (pixel_x >= 10'd152 && pixel_x <= 10'd485 && pixel_y >= 10'd116 && pixel_y <= 10'd129);
    wire in_tut_r1   = (game_state == S_TUTORIAL) && (pixel_x >= 10'd152 && pixel_x <= 10'd485 && pixel_y >= 10'd162 && pixel_y <= 10'd175);
    wire in_tut_r2   = (game_state == S_TUTORIAL) && (pixel_x >= 10'd152 && pixel_x <= 10'd485 && pixel_y >= 10'd208 && pixel_y <= 10'd221);
    wire in_tut_r3   = (game_state == S_TUTORIAL) && (pixel_x >= 10'd164 && pixel_x <= 10'd473 && pixel_y >= 10'd254 && pixel_y <= 10'd267);
    wire in_tut_r4   = (game_state == S_TUTORIAL) && (pixel_x >= 10'd152 && pixel_x <= 10'd485 && pixel_y >= 10'd300 && pixel_y <= 10'd313);
    wire in_tut_ftr  = (game_state == S_TUTORIAL) && (pixel_x >= 10'd207 && pixel_x <= 10'd432 && pixel_y >= 10'd388 && pixel_y <= 10'd401);

    wire in_go_box   = (game_state == S_GAMEOVER) && (pixel_x >= 10'd40 && pixel_x <= 10'd599 && pixel_y >= 10'd36 && pixel_y <= 10'd443);
    wire in_go_hdr   = (game_state == S_GAMEOVER) && (pixel_x >= 10'd214 && pixel_x <= 10'd425 && pixel_y >= 10'd92 && pixel_y <= 10'd119);
    wire in_go_sub   = (game_state == S_GAMEOVER) && (pixel_x >= 10'd237 && pixel_x <= 10'd402 && pixel_y >= 10'd140 && pixel_y <= 10'd153);
    wire in_go_btn0  = (game_state == S_GAMEOVER) && (lives > 2'd0) && (pixel_x >= 10'd190 && pixel_x <= 10'd449 && pixel_y >= 10'd202 && pixel_y <= 10'd255);
    wire in_go_btn1  = (game_state == S_GAMEOVER) && (pixel_x >= 10'd190 && pixel_x <= 10'd449 && pixel_y >= 10'd278 && pixel_y <= 10'd331);
    wire in_go_bt0   = (game_state == S_GAMEOVER) && (lives > 2'd0) && (pixel_x >= 10'd237 && pixel_x <= 10'd402 && pixel_y >= 10'd222 && pixel_y <= 10'd235);
    wire in_go_bt1   = (game_state == S_GAMEOVER) && (pixel_x >= 10'd273 && pixel_x <= 10'd366 && pixel_y >= 10'd298 && pixel_y <= 10'd311);
    wire in_go_ftr   = (game_state == S_GAMEOVER) && (pixel_x >= 10'd201 && pixel_x <= 10'd438 && pixel_y >= 10'd388 && pixel_y <= 10'd401);

    // 4c. Shared 3-Button Modal Layout for S_NPC_MENU (incl. Boss Confirm) & S_COMPANY
    wire is_mod3       = (game_state == S_NPC_MENU) || (game_state == S_COMPANY);
    wire is_boss_conf  = (game_state == S_NPC_MENU) && (active_npc_idx == 4'd15);
    wire in_m3_win     = is_mod3 && (pixel_x >= 10'd140 && pixel_x <= 10'd499 && pixel_y >= 10'd90  && pixel_y <= 10'd389);
    wire in_m3_hdr     = is_mod3 && (pixel_x >= 10'd230 && pixel_x <= 10'd409 && pixel_y >= 10'd108 && pixel_y <= 10'd121);
    wire in_m3_sub     = is_mod3 && (pixel_x >= 10'd230 && pixel_x <= 10'd409 && pixel_y >= 10'd132 && pixel_y <= 10'd145);
    wire in_m3_b0      = is_mod3 && (pixel_x >= 10'd180 && pixel_x <= 10'd459 && pixel_y >= 10'd164 && pixel_y <= 10'd209);
    wire in_m3_b1      = is_mod3 && (pixel_x >= 10'd180 && pixel_x <= 10'd459 && pixel_y >= 10'd220 && pixel_y <= 10'd265);
    wire in_m3_b2      = is_mod3 && !is_boss_conf && (pixel_x >= 10'd180 && pixel_x <= 10'd459 && pixel_y >= 10'd276 && pixel_y <= 10'd321);
    wire in_m3_t0      = is_mod3 && (pixel_x >= 10'd216 && pixel_x <= 10'd423 && pixel_y >= 10'd180 && pixel_y <= 10'd193);
    wire in_m3_t1      = is_mod3 && (pixel_x >= 10'd216 && pixel_x <= 10'd423 && pixel_y >= 10'd236 && pixel_y <= 10'd249);
    wire in_m3_t2      = is_mod3 && !is_boss_conf && (pixel_x >= 10'd216 && pixel_x <= 10'd423 && pixel_y >= 10'd292 && pixel_y <= 10'd305);
    wire in_m3_ftr     = is_mod3 && (pixel_x >= 10'd207 && pixel_x <= 10'd432 && pixel_y >= 10'd352 && pixel_y <= 10'd365);

    // -------------------------------------------------------------------------
    // 5. Text Character Decoder
    // -------------------------------------------------------------------------
    reg [9:0] tx_off, ty_off;
    integer   ci;
    reg [5:0] card_price_h, card_price_t, card_price_o;

    always @(*) begin
        font_char = CH_SPACE; font_row = 3'd0; font_col = 3'd7;
        tx_off = 10'd0; ty_off = 10'd0;
        card_price_h = 6'd0; card_price_t = 6'd0; card_price_o = 6'd0;

        if (in_shop_hdr) begin
            tx_off = pixel_x - 10'd249; ty_off = pixel_y - 10'd60; font_row = ty_off[3:1];
            for (ci = 0; ci < 12; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (shop_is_gear) begin
                    case (ci) 0:font_char=CH_G;1:font_char=CH_E;2:font_char=CH_A;3:font_char=CH_R;5:font_char=CH_A;6:font_char=CH_R;7:font_char=CH_M;8:font_char=CH_O;9:font_char=CH_R;10:font_char=CH_Y;default:font_char=CH_SPACE; endcase
                end else if (is_night) begin
                    case (ci) 0:font_char=CH_B;1:font_char=CH_L;2:font_char=CH_A;3:font_char=CH_C;4:font_char=CH_K;6:font_char=CH_M;7:font_char=CH_A;8:font_char=CH_R;9:font_char=CH_K;10:font_char=CH_E;11:font_char=CH_T;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 1:font_char=CH_C;2:font_char=CH_I;3:font_char=CH_T;4:font_char=CH_Y;6:font_char=CH_S;7:font_char=CH_T;8:font_char=CH_O;9:font_char=CH_R;10:font_char=CH_E;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_shop_card) begin
            if (sc_ly >= 10'd12 && sc_ly <= 10'd25 && sc_lx >= 10'd34 && sc_lx <= 10'd115) begin
                tx_off = sc_lx - 10'd34; ty_off = sc_ly - 10'd12; font_row = ty_off[3:1];
                for (ci = 0; ci < 7; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    if (shop_is_gear) begin
                        case (sc_idx)
                            3'd0: case (ci) 0:font_char=CH_W;1:font_char=CH_P;2:font_char=CH_N;4:font_char=CH_T;5:font_char=6'd1;default:font_char=CH_SPACE; endcase
                            3'd1: case (ci) 0:font_char=CH_A;1:font_char=CH_R;2:font_char=CH_M;4:font_char=CH_T;5:font_char=6'd1;default:font_char=CH_SPACE; endcase
                            3'd2: case (ci) 0:font_char=CH_B;1:font_char=CH_O;2:font_char=CH_O;3:font_char=CH_T;5:font_char=CH_T;6:font_char=6'd1;default:font_char=CH_SPACE; endcase
                            3'd3: case (ci) 0:font_char=CH_W;1:font_char=CH_P;2:font_char=CH_N;4:font_char=CH_T;5:font_char=6'd2;default:font_char=CH_SPACE; endcase
                            3'd4: case (ci) 0:font_char=CH_A;1:font_char=CH_R;2:font_char=CH_M;4:font_char=CH_T;5:font_char=6'd2;default:font_char=CH_SPACE; endcase
                            default: case (ci) 0:font_char=CH_B;1:font_char=CH_O;2:font_char=CH_O;3:font_char=CH_T;5:font_char=CH_T;6:font_char=6'd2;default:font_char=CH_SPACE; endcase
                        endcase
                    end else begin
                        case (sc_idx)
                            3'd0: case (ci) 1:font_char=CH_B;2:font_char=CH_R;3:font_char=CH_E;4:font_char=CH_A;5:font_char=CH_D;default:font_char=CH_SPACE; endcase
                            3'd1: case (ci) 1:font_char=CH_S;2:font_char=CH_O;3:font_char=CH_A;4:font_char=CH_P;default:font_char=CH_SPACE; endcase
                            3'd2: case (ci) 1:font_char=CH_S;2:font_char=CH_M;3:font_char=CH_O;4:font_char=CH_K;5:font_char=CH_E;default:font_char=CH_SPACE; endcase
                            3'd3: case (ci) 0:font_char=CH_E;1:font_char=CH_N;2:font_char=CH_E;3:font_char=CH_R;4:font_char=CH_G;5:font_char=CH_Y;default:font_char=CH_SPACE; endcase
                            3'd4: case (ci) 0:font_char=CH_S;1:font_char=CH_Y;2:font_char=CH_R;3:font_char=CH_I;4:font_char=CH_N;5:font_char=CH_G;6:font_char=CH_E;default:font_char=CH_SPACE; endcase
                            default: case (ci) 1:font_char=CH_C;2:font_char=CH_L;3:font_char=CH_R;5:font_char=CH_STAR;default:font_char=CH_SPACE; endcase
                        endcase
                    end
                end
            end else if (sc_ly >= 10'd38 && sc_ly <= 10'd51 && sc_lx >= 10'd52 && sc_lx <= 10'd97) begin
                tx_off = sc_lx - 10'd52; ty_off = sc_ly - 10'd38; font_row = ty_off[3:1];
                if (shop_is_gear) begin
                    case (sc_idx)
                        3'd0: begin card_price_h = 6'd0;                   card_price_t = is_night ? 6'd2 : 6'd3; card_price_o = is_night ? 6'd4 : 6'd0; end
                        3'd1: begin card_price_h = 6'd0;                   card_price_t = is_night ? 6'd2 : 6'd3; card_price_o = is_night ? 6'd8 : 6'd5; end
                        3'd2: begin card_price_h = 6'd0;                   card_price_t = is_night ? 6'd2 : 6'd3; card_price_o = is_night ? 6'd4 : 6'd0; end
                        3'd3: begin card_price_h = is_night ? 6'd0 : 6'd1; card_price_t = is_night ? 6'd8 : 6'd1; card_price_o = is_night ? 6'd8 : 6'd0; end
                        3'd4: begin card_price_h = is_night ? 6'd0 : 6'd1; card_price_t = is_night ? 6'd9 : 6'd2; card_price_o = is_night ? 6'd6 : 6'd0; end
                        default: begin card_price_h = is_night ? 6'd0 : 6'd1; card_price_t = is_night ? 6'd8 : 6'd0; card_price_o = is_night ? 6'd4 : 6'd5; end
                    endcase
                end else begin
                    case (sc_idx)
                        3'd0: begin card_price_h = 6'd0; card_price_t = 6'd0;                   card_price_o = is_night ? 6'd6 : 6'd8; end
                        3'd1: begin card_price_h = 6'd0; card_price_t = is_night ? 6'd0 : 6'd1; card_price_o = is_night ? 6'd8 : 6'd0; end
                        3'd2: begin card_price_h = 6'd0; card_price_t = is_night ? 6'd0 : 6'd1; card_price_o = is_night ? 6'd9 : 6'd2; end
                        3'd3: begin card_price_h = 6'd0; card_price_t = 6'd1;                   card_price_o = is_night ? 6'd1 : 6'd5; end
                        3'd4: begin card_price_h = 6'd0; card_price_t = is_night ? 6'd5 : 6'd7; card_price_o = is_night ? 6'd0 : 6'd5; end
                        default: begin card_price_h = 6'd0; card_price_t = is_night ? 6'd1 : 6'd2; card_price_o = is_night ? 6'd5 : 6'd0; end
                    endcase
                end
                for (ci = 0; ci < 4; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    case (ci)
                        0: font_char = CH_DLR;
                        1: font_char = (card_price_h != 6'd0) ? card_price_h : (card_price_t != 6'd0) ? card_price_t : card_price_o;
                        2: font_char = (card_price_h != 6'd0) ? card_price_t : (card_price_t != 6'd0) ? card_price_o : CH_SPACE;
                        3: font_char = (card_price_h != 6'd0) ? card_price_o : CH_SPACE;
                        default: font_char = CH_SPACE;
                    endcase
                end
            end else if (sc_ly >= 10'd64 && sc_ly <= 10'd77 && sc_lx >= 10'd46 && sc_lx <= 10'd103) begin
                tx_off = sc_lx - 10'd46; ty_off = sc_ly - 10'd64; font_row = ty_off[3:1];
                for (ci = 0; ci < 5; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    if (shop_is_gear) begin
                        if ((sc_idx == 3'd0 && eq_weapon >= 2'd1) || (sc_idx == 3'd1 && eq_armor >= 2'd1) ||
                            (sc_idx == 3'd2 && eq_boots  >= 2'd1) || (sc_idx == 3'd3 && eq_weapon == 2'd2) ||
                            (sc_idx == 3'd4 && eq_armor  == 2'd2) || (sc_idx == 3'd5 && eq_boots  == 2'd2))
                            case (ci) 0:font_char=CH_O;1:font_char=CH_W;2:font_char=CH_N;3:font_char=CH_E;4:font_char=CH_D;default:font_char=CH_SPACE; endcase
                        else
                            case (ci) 1:font_char=CH_B;2:font_char=CH_U;3:font_char=CH_Y;default:font_char=CH_SPACE; endcase
                    end else if (sc_idx <= 3'd4) begin
                        case (ci)
                            0:font_char=CH_O; 1:font_char=CH_W; 2:font_char=CH_N; 3:font_char=CH_COLON;
                            4:font_char=(sc_idx==3'd0)?{2'd0,inv_bread}:(sc_idx==3'd1)?{2'd0,inv_soap}:(sc_idx==3'd2)?{2'd0,inv_smoke}:(sc_idx==3'd3)?{2'd0,inv_energy}:{2'd0,inv_syringe};
                            default:font_char=CH_SPACE;
                        endcase
                    end else begin
                        if (wanted_level > 3'd0) begin case (ci) 0:font_char=CH_C;1:font_char=CH_L;2:font_char=CH_R;4:font_char=CH_STAR;default:font_char=CH_SPACE; endcase end
                        else                     begin case (ci) 0:font_char=CH_C;1:font_char=CH_L;2:font_char=CH_E;3:font_char=CH_A;4:font_char=CH_R;default:font_char=CH_SPACE; endcase end
                    end
                end
            end
        end else if (in_shop_desc) begin
            tx_off = pixel_x - 10'd122; ty_off = pixel_y - 10'd304; font_row = ty_off[3:1];
            for (ci = 0; ci < 33; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (shop_is_gear) begin
                    case (shop_sel)
                        4'd0: case (ci) 6:font_char=CH_W;7:font_char=CH_P;8:font_char=CH_N; 10:font_char=CH_T;11:font_char=6'd1;12:font_char=CH_COLON; 14:font_char=CH_PLUS;15:font_char=6'd3; 17:font_char=CH_A;18:font_char=CH_T;19:font_char=CH_K; 21:font_char=CH_B;22:font_char=CH_O;23:font_char=CH_N;24:font_char=CH_U;25:font_char=CH_S; default:font_char=CH_SPACE; endcase
                        4'd1: case (ci) 6:font_char=CH_A;7:font_char=CH_R;8:font_char=CH_M; 10:font_char=CH_T;11:font_char=6'd1;12:font_char=CH_COLON; 14:font_char=CH_PLUS;15:font_char=6'd2; 17:font_char=CH_D;18:font_char=CH_E;19:font_char=CH_F; 21:font_char=CH_B;22:font_char=CH_O;23:font_char=CH_N;24:font_char=CH_U;25:font_char=CH_S; default:font_char=CH_SPACE; endcase
                        4'd2: case (ci) 1:font_char=CH_B;2:font_char=CH_O;3:font_char=CH_O;4:font_char=CH_T;5:font_char=CH_S; 7:font_char=CH_T;8:font_char=6'd1;9:font_char=CH_COLON; 11:font_char=CH_PLUS;12:font_char=6'd2; 14:font_char=CH_S;15:font_char=CH_P;16:font_char=CH_D; 18:font_char=CH_A;19:font_char=CH_N;20:font_char=CH_D; 22:font_char=CH_F;23:font_char=CH_A;24:font_char=CH_S;25:font_char=CH_T; 27:font_char=CH_W;28:font_char=CH_A;29:font_char=CH_L;30:font_char=CH_K; default:font_char=CH_SPACE; endcase
                        4'd3: case (ci) 3:font_char=CH_W;4:font_char=CH_P;5:font_char=CH_N; 7:font_char=CH_T;8:font_char=6'd2;9:font_char=CH_COLON; 11:font_char=CH_PLUS;12:font_char=6'd7; 14:font_char=CH_A;15:font_char=CH_T;16:font_char=CH_K; 18:font_char=CH_H;19:font_char=CH_E;20:font_char=CH_R;21:font_char=CH_O; 23:font_char=CH_W;24:font_char=CH_E;25:font_char=CH_A;26:font_char=CH_P;27:font_char=CH_O;28:font_char=CH_N; default:font_char=CH_SPACE; endcase
                        4'd4: case (ci) 4:font_char=CH_A;5:font_char=CH_R;6:font_char=CH_M; 8:font_char=CH_T;9:font_char=6'd2;10:font_char=CH_COLON; 12:font_char=CH_PLUS;13:font_char=6'd5; 15:font_char=CH_D;16:font_char=CH_E;17:font_char=CH_F; 19:font_char=CH_PLUS;20:font_char=6'd1;21:font_char=6'd0; 23:font_char=CH_M;24:font_char=CH_A;25:font_char=CH_X; 27:font_char=CH_H;28:font_char=CH_P; default:font_char=CH_SPACE; endcase
                        4'd5: case (ci) 2:font_char=CH_B;3:font_char=CH_O;4:font_char=CH_O;5:font_char=CH_T;6:font_char=CH_S; 8:font_char=CH_T;9:font_char=6'd2;10:font_char=CH_COLON; 12:font_char=CH_PLUS;13:font_char=6'd4; 15:font_char=CH_S;16:font_char=CH_P;17:font_char=CH_D; 19:font_char=CH_PLUS;20:font_char=6'd2;21:font_char=CH_X; 23:font_char=CH_W;24:font_char=CH_A;25:font_char=CH_L;26:font_char=CH_K; 28:font_char=CH_S;29:font_char=CH_P;30:font_char=CH_D; default:font_char=CH_SPACE; endcase
                        default: case (ci) 8:font_char=CH_E;9:font_char=CH_X;10:font_char=CH_I;11:font_char=CH_T; 13:font_char=CH_G;14:font_char=CH_E;15:font_char=CH_A;16:font_char=CH_R; 18:font_char=CH_A;19:font_char=CH_R;20:font_char=CH_M;21:font_char=CH_O;22:font_char=CH_R;23:font_char=CH_Y; default:font_char=CH_SPACE; endcase
                    endcase
                end else begin
                    case (shop_sel)
                        4'd0: case (ci) 2:font_char=CH_B;3:font_char=CH_R;4:font_char=CH_E;5:font_char=CH_A;6:font_char=CH_D;7:font_char=CH_COLON; 9:font_char=CH_H;10:font_char=CH_E;11:font_char=CH_A;12:font_char=CH_L; 14:font_char=CH_PLUS;15:font_char=6'd1;16:font_char=6'd5; 18:font_char=CH_H;19:font_char=CH_P; 21:font_char=CH_I;22:font_char=CH_N; 24:font_char=CH_B;25:font_char=CH_A;26:font_char=CH_T;27:font_char=CH_T;28:font_char=CH_L;29:font_char=CH_E; default:font_char=CH_SPACE; endcase
                        4'd1: case (ci) 2:font_char=CH_S;3:font_char=CH_O;4:font_char=CH_A;5:font_char=CH_P;6:font_char=CH_COLON; 8:font_char=CH_PLUS;9:font_char=6'd4;10:font_char=6'd0; 12:font_char=CH_C;13:font_char=CH_L;14:font_char=CH_N; 16:font_char=CH_A;17:font_char=CH_N;18:font_char=CH_D; 20:font_char=CH_C;21:font_char=CH_U;22:font_char=CH_R;23:font_char=CH_E; 25:font_char=CH_P;26:font_char=CH_O;27:font_char=CH_I;28:font_char=CH_S;29:font_char=CH_O;30:font_char=CH_N; default:font_char=CH_SPACE; endcase
                        4'd2: case (ci) 2:font_char=CH_S;3:font_char=CH_M;4:font_char=CH_O;5:font_char=CH_K;6:font_char=CH_E;7:font_char=CH_COLON; 9:font_char=6'd1;10:font_char=6'd0;11:font_char=6'd0;12:font_char=CH_PCT; 14:font_char=CH_F;15:font_char=CH_L;16:font_char=CH_E;17:font_char=CH_E; 19:font_char=CH_E;20:font_char=CH_X;21:font_char=CH_C;22:font_char=CH_E;23:font_char=CH_P;24:font_char=CH_T; 26:font_char=CH_B;27:font_char=CH_O;28:font_char=CH_S;29:font_char=CH_S; default:font_char=CH_SPACE; endcase
                        4'd3: case (ci) 2:font_char=CH_E;3:font_char=CH_N;4:font_char=CH_E;5:font_char=CH_R;6:font_char=CH_G;7:font_char=CH_Y;8:font_char=CH_COLON; 10:font_char=CH_PLUS;11:font_char=6'd5; 13:font_char=CH_S;14:font_char=CH_P; 16:font_char=CH_PLUS;17:font_char=6'd5;18:font_char=6'd0;19:font_char=CH_PCT; 21:font_char=CH_C;22:font_char=CH_R;23:font_char=CH_I;24:font_char=CH_T; 26:font_char=CH_N;27:font_char=CH_E;28:font_char=CH_X;29:font_char=CH_T; default:font_char=CH_SPACE; endcase
                        4'd4: case (ci) 3:font_char=CH_S;4:font_char=CH_Y;5:font_char=CH_R;6:font_char=CH_I;7:font_char=CH_N;8:font_char=CH_G;9:font_char=CH_E;10:font_char=CH_COLON; 12:font_char=CH_F;13:font_char=CH_U;14:font_char=CH_L;15:font_char=CH_L; 17:font_char=CH_H;18:font_char=CH_P; 20:font_char=CH_H;21:font_char=CH_E;22:font_char=CH_A;23:font_char=CH_L; 25:font_char=6'd5;26:font_char=CH_T; 28:font_char=CH_C;29:font_char=CH_D; default:font_char=CH_SPACE; endcase
                        4'd5: case (ci) 1:font_char=CH_B;2:font_char=CH_R;3:font_char=CH_I;4:font_char=CH_B;5:font_char=CH_E; 7:font_char=CH_C;8:font_char=CH_O;9:font_char=CH_P;10:font_char=CH_S;11:font_char=CH_COLON; 13:font_char=CH_C;14:font_char=CH_L;15:font_char=CH_E;16:font_char=CH_A;17:font_char=CH_R; 19:font_char=CH_W;20:font_char=CH_A;21:font_char=CH_N;22:font_char=CH_T;23:font_char=CH_E;24:font_char=CH_D; 26:font_char=CH_T;27:font_char=CH_O; 29:font_char=6'd0;30:font_char=CH_STAR; default:font_char=CH_SPACE; endcase
                        4'd6: case (ci) 1:font_char=CH_N;2:font_char=CH_I;3:font_char=CH_G;4:font_char=CH_H;5:font_char=CH_T; 7:font_char=CH_B;8:font_char=CH_L;9:font_char=CH_A;10:font_char=CH_C;11:font_char=CH_K; 13:font_char=CH_M;14:font_char=CH_K;15:font_char=CH_T;16:font_char=CH_COLON; 18:font_char=CH_B;19:font_char=CH_O;20:font_char=CH_S;21:font_char=CH_S; 23:font_char=CH_V;24:font_char=CH_I;25:font_char=CH_P; 27:font_char=CH_P;28:font_char=CH_A;29:font_char=CH_S;30:font_char=CH_S; default:font_char=CH_SPACE; endcase
                        4'd8: case (ci) 1:font_char=CH_S;2:font_char=CH_H;3:font_char=CH_O;4:font_char=CH_P;5:font_char=CH_L;6:font_char=CH_I;7:font_char=CH_F;8:font_char=CH_T;9:font_char=CH_E;10:font_char=CH_R;11:font_char=CH_COLON; 13:font_char=CH_R;14:font_char=CH_O;15:font_char=CH_B; 17:font_char=CH_S;18:font_char=CH_T;19:font_char=CH_O;20:font_char=CH_R;21:font_char=CH_E; 23:font_char=CH_F;24:font_char=CH_O;25:font_char=CH_R; 27:font_char=CH_L;28:font_char=CH_O;29:font_char=CH_O;30:font_char=CH_T; default:font_char=CH_SPACE; endcase
                        default: case (ci) 9:font_char=CH_E;10:font_char=CH_X;11:font_char=CH_I;12:font_char=CH_T; 14:font_char=CH_C;15:font_char=CH_I;16:font_char=CH_T;17:font_char=CH_Y; 19:font_char=CH_S;20:font_char=CH_T;21:font_char=CH_O;22:font_char=CH_R;23:font_char=CH_E; default:font_char=CH_SPACE; endcase
                    endcase
                end
            end
        end else if (in_shop_br_t) begin
            if (pixel_y <= 10'd360) begin
                tx_off = pixel_x - 10'd94; ty_off = pixel_y - 10'd346; font_row = ty_off[3:1];
                for (ci = 0; ci < 11; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    case (ci) 1:font_char=CH_P;2:font_char=CH_A;3:font_char=CH_S;4:font_char=CH_S;6:font_char=CH_DLR;7:font_char=6'd5;8:font_char=6'd0;9:font_char=6'd0;default:font_char=CH_SPACE; endcase
                end
            end else if (pixel_y >= 10'd364) begin
                tx_off = pixel_x - 10'd94; ty_off = pixel_y - 10'd364; font_row = ty_off[3:1];
                for (ci = 0; ci < 11; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    if (has_vip_pass)
                        case (ci) 3:font_char=CH_O;4:font_char=CH_W;5:font_char=CH_N;6:font_char=CH_E;7:font_char=CH_D;default:font_char=CH_SPACE; endcase
                    else if (is_night)
                        case (ci) 1:font_char=CH_B;2:font_char=CH_L;3:font_char=CH_A;4:font_char=CH_C;5:font_char=CH_K;7:font_char=CH_M;8:font_char=CH_K;9:font_char=CH_T;default:font_char=CH_SPACE; endcase
                    else
                        case (ci) 0:font_char=CH_N;1:font_char=CH_I;2:font_char=CH_G;3:font_char=CH_H;4:font_char=CH_T;6:font_char=CH_O;7:font_char=CH_N;8:font_char=CH_L;9:font_char=CH_Y;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_shop_ex_t) begin
            tx_off = pixel_x - 10'd297; ty_off = pixel_y - 10'd356; font_row = ty_off[3:1];
            for (ci = 0; ci < 4; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_E;1:font_char=CH_X;2:font_char=CH_I;3:font_char=CH_T;default:font_char=CH_SPACE; endcase
            end
        end else if (in_shop_rb_t) begin
            tx_off = pixel_x - 10'd416; ty_off = pixel_y - 10'd356; font_row = ty_off[3:1];
            for (ci = 0; ci < 9; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (store_cd > 7'd0) begin
                    case (ci) 2:font_char=CH_C;3:font_char=CH_D;4:font_char=CH_COLON;5:font_char={2'd0,sc_t};6:font_char={2'd0,sc_o};7:font_char=CH_S;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 0:font_char=CH_R;1:font_char=CH_O;2:font_char=CH_B;4:font_char=CH_S;5:font_char=CH_T;6:font_char=CH_O;7:font_char=CH_R;8:font_char=CH_E;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_shop_ftr) begin
            tx_off = pixel_x - 10'd171; ty_off = pixel_y - 10'd404; font_row = ty_off[3:1];
            for (ci = 0; ci < 25; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci)
                    0:font_char=CH_D;1:font_char=CH_P;2:font_char=CH_A;3:font_char=CH_D;4:font_char=CH_COLON;
                    5:font_char=CH_M;6:font_char=CH_O;7:font_char=CH_V;8:font_char=CH_E;
                    10:font_char=CH_LBRK;11:font_char=CH_A;12:font_char=CH_RBRK;13:font_char=CH_B;14:font_char=CH_U;15:font_char=CH_Y;
                    17:font_char=CH_LBRK;18:font_char=CH_B;19:font_char=CH_RBRK;20:font_char=CH_E;21:font_char=CH_X;22:font_char=CH_I;23:font_char=CH_T;
                    default:font_char=CH_SPACE;
                endcase
            end
        end else if (in_evo_hdr) begin
            tx_off = pixel_x - 10'd225; ty_off = pixel_y - 10'd96; font_row = ty_off[3:1];
            for (ci = 0; ci < 16; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (!is_evo_t2) begin
                    case (ci) 0:font_char=CH_C;1:font_char=CH_H;2:font_char=CH_O;3:font_char=CH_O;4:font_char=CH_S;5:font_char=CH_E;
                              7:font_char=CH_C;8:font_char=CH_L;9:font_char=CH_A;10:font_char=CH_S;11:font_char=CH_S;
                              13:font_char=CH_DLR;14:font_char=6'd5;15:font_char=6'd0;default:font_char=CH_SPACE; endcase
                end else if (super_class == 3'd0) begin
                    case (ci) 0:font_char=CH_S;1:font_char=CH_U;2:font_char=CH_P;3:font_char=CH_E;4:font_char=CH_R;
                              6:font_char=CH_C;7:font_char=CH_L;8:font_char=CH_A;9:font_char=CH_S;10:font_char=CH_S;
                              12:font_char=CH_DLR;13:font_char=6'd2;14:font_char=6'd0;15:font_char=6'd0;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 2:font_char=CH_E;3:font_char=CH_V;4:font_char=CH_O;6:font_char=CH_U;7:font_char=CH_P;8:font_char=CH_G;9:font_char=CH_R;10:font_char=CH_A;11:font_char=CH_D;12:font_char=CH_E;13:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_evi_t0) begin
            tx_off = pixel_x - 10'd176; ty_off = pixel_y - 10'd144; font_row = ty_off[3:1];
            for (ci = 0; ci < 24; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (ci == 0)      font_char = CH_QMARK;
                else if (ci == 20) font_char = CH_I; else if (ci == 21) font_char = CH_N; else if (ci == 22) font_char = CH_F; else if (ci == 23) font_char = CH_O;
                else case (evo_info_id)
                    3'd0: case (ci) 3:font_char=CH_T;4:font_char=CH_H;5:font_char=CH_I;6:font_char=CH_E;7:font_char=CH_F;9:font_char=CH_L;10:font_char=CH_V;11:font_char=6'd5;13:font_char=CH_DLR;14:font_char=6'd5;15:font_char=6'd0;default:font_char=CH_SPACE; endcase
                    3'd1: case (ci) 3:font_char=CH_T;4:font_char=CH_H;5:font_char=CH_U;6:font_char=CH_G;9:font_char=CH_L;10:font_char=CH_V;11:font_char=6'd5;13:font_char=CH_DLR;14:font_char=6'd5;15:font_char=6'd0;default:font_char=CH_SPACE; endcase
                    3'd2: case (ci) 1:font_char=CH_P;2:font_char=CH_H;3:font_char=CH_A;4:font_char=CH_N;5:font_char=CH_T;6:font_char=CH_O;7:font_char=CH_M;9:font_char=CH_L;10:font_char=CH_V;11:font_char=6'd1;12:font_char=6'd2;14:font_char=CH_DLR;15:font_char=6'd2;16:font_char=6'd0;17:font_char=6'd0;default:font_char=CH_SPACE; endcase
                    3'd3: case (ci) 1:font_char=CH_S;2:font_char=CH_H;3:font_char=CH_O;4:font_char=CH_P;5:font_char=CH_L;6:font_char=CH_I;7:font_char=CH_F;8:font_char=CH_T;10:font_char=CH_L;11:font_char=CH_V;12:font_char=6'd1;13:font_char=6'd2;15:font_char=CH_DLR;16:font_char=6'd2;17:font_char=6'd0;18:font_char=6'd0;default:font_char=CH_SPACE; endcase
                    3'd4: case (ci) 2:font_char=CH_Y;3:font_char=CH_A;4:font_char=CH_K;5:font_char=CH_U;6:font_char=CH_Z;7:font_char=CH_A;9:font_char=CH_L;10:font_char=CH_V;11:font_char=6'd1;12:font_char=6'd2;14:font_char=CH_DLR;15:font_char=6'd2;16:font_char=6'd0;17:font_char=6'd0;default:font_char=CH_SPACE; endcase
                    default: case (ci) 2:font_char=CH_T;3:font_char=CH_Y;4:font_char=CH_C;5:font_char=CH_O;6:font_char=CH_O;7:font_char=CH_N;9:font_char=CH_L;10:font_char=CH_V;11:font_char=6'd1;12:font_char=6'd2;14:font_char=CH_DLR;15:font_char=6'd2;16:font_char=6'd0;17:font_char=6'd0;default:font_char=CH_SPACE; endcase
                endcase
            end
        end else if (in_evi_t1) begin
            tx_off = pixel_x - 10'd140; ty_off = pixel_y - 10'd184; font_row = ty_off[3:1];
            for (ci = 0; ci < 30; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (evo_info_id)
                    3'd0: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_S;7:font_char=CH_T;8:font_char=CH_E;9:font_char=CH_A;10:font_char=CH_L;12:font_char=CH_F;13:font_char=CH_R;14:font_char=CH_O;15:font_char=CH_M;17:font_char=CH_N;18:font_char=CH_P;19:font_char=CH_C;default:font_char=CH_SPACE; endcase
                    3'd1: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=6'd8;9:font_char=CH_M;10:font_char=CH_A;11:font_char=CH_X;12:font_char=CH_H;13:font_char=CH_P;15:font_char=CH_PLUS;16:font_char=6'd2;18:font_char=CH_A;19:font_char=CH_T;20:font_char=CH_K;default:font_char=CH_SPACE; endcase
                    3'd2: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_R;7:font_char=CH_O;8:font_char=CH_B;10:font_char=CH_B;11:font_char=CH_I;12:font_char=CH_G;14:font_char=CH_M;15:font_char=CH_A;16:font_char=CH_N;17:font_char=CH_S;18:font_char=CH_I;19:font_char=CH_O;20:font_char=CH_N;default:font_char=CH_SPACE; endcase
                    3'd3: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_R;7:font_char=CH_O;8:font_char=CH_B;10:font_char=CH_S;11:font_char=CH_T;12:font_char=CH_O;13:font_char=CH_R;14:font_char=CH_E;16:font_char=CH_I;17:font_char=CH_T;18:font_char=CH_E;19:font_char=CH_M;20:font_char=CH_S;default:font_char=CH_SPACE; endcase
                    3'd4: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_E;7:font_char=CH_N;8:font_char=CH_T;9:font_char=CH_E;10:font_char=CH_R;12:font_char=CH_M;13:font_char=CH_A;14:font_char=CH_F;15:font_char=CH_I;16:font_char=CH_A;18:font_char=CH_A;19:font_char=CH_L;20:font_char=CH_L;21:font_char=CH_E;22:font_char=CH_Y;default:font_char=CH_SPACE; endcase
                    default: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd1;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=6'd5;8:font_char=CH_PCT;10:font_char=CH_W;11:font_char=CH_A;12:font_char=CH_L;13:font_char=CH_L;14:font_char=CH_E;15:font_char=CH_T;17:font_char=CH_E;18:font_char=CH_V;19:font_char=CH_E;20:font_char=CH_R;21:font_char=CH_Y;23:font_char=6'd1;24:font_char=CH_M;25:font_char=CH_I;26:font_char=CH_N;default:font_char=CH_SPACE; endcase
                endcase
            end
        end else if (in_evi_t2) begin
            tx_off = pixel_x - 10'd140; ty_off = pixel_y - 10'd216; font_row = ty_off[3:1];
            for (ci = 0; ci < 30; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (evo_info_id)
                    3'd0: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=6'd2;9:font_char=CH_S;10:font_char=CH_P;11:font_char=CH_D;13:font_char=CH_PLUS;14:font_char=6'd1;16:font_char=CH_L;17:font_char=CH_U;18:font_char=CH_K;20:font_char=CH_S;21:font_char=CH_T;22:font_char=CH_L;23:font_char=CH_T;24:font_char=CH_H;default:font_char=CH_SPACE; endcase
                    3'd1: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=6'd1;9:font_char=CH_D;10:font_char=CH_E;11:font_char=CH_F;13:font_char=CH_PLUS;14:font_char=CH_W;15:font_char=CH_I;16:font_char=CH_D;17:font_char=CH_E;18:font_char=CH_R;20:font_char=CH_B;21:font_char=CH_L;22:font_char=CH_O;23:font_char=CH_C;24:font_char=CH_K;default:font_char=CH_SPACE; endcase
                    3'd2: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=CH_PLUS;7:font_char=6'd5;8:font_char=6'd0;9:font_char=CH_PCT;11:font_char=CH_P;12:font_char=CH_E;13:font_char=CH_R;14:font_char=CH_F;16:font_char=CH_PLUS;17:font_char=CH_S;18:font_char=CH_T;19:font_char=CH_E;20:font_char=CH_A;21:font_char=CH_L;22:font_char=CH_T;23:font_char=CH_H;default:font_char=CH_SPACE; endcase
                    3'd3: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=CH_F;7:font_char=CH_A;8:font_char=CH_S;9:font_char=CH_T;10:font_char=CH_E;11:font_char=CH_S;12:font_char=CH_T;14:font_char=CH_R;15:font_char=CH_U;16:font_char=CH_N;18:font_char=CH_PLUS;19:font_char=6'd2;21:font_char=CH_S;22:font_char=CH_P;23:font_char=CH_D;default:font_char=CH_SPACE; endcase
                    3'd4: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=6'd1;7:font_char=6'd0;8:font_char=CH_PCT;10:font_char=CH_Y;11:font_char=CH_I;12:font_char=CH_E;13:font_char=CH_L;14:font_char=CH_D;16:font_char=CH_PLUS;17:font_char=CH_H;18:font_char=CH_P;19:font_char=CH_SLASH;20:font_char=CH_A;21:font_char=CH_T;22:font_char=CH_K;default:font_char=CH_SPACE; endcase
                    default: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=6'd2;4:font_char=CH_COLON;6:font_char=CH_C;7:font_char=CH_O;8:font_char=CH_R;9:font_char=CH_P;11:font_char=CH_PLUS;12:font_char=CH_DLR;13:font_char=6'd8;14:font_char=6'd0;16:font_char=CH_DLR;17:font_char=6'd1;18:font_char=6'd5;20:font_char=CH_C;21:font_char=CH_L;22:font_char=CH_R;23:font_char=CH_STAR;default:font_char=CH_SPACE; endcase
                endcase
            end
        end else if (in_evi_t3) begin
            tx_off = pixel_x - 10'd140; ty_off = pixel_y - 10'd258; font_row = ty_off[3:1];
            for (ci = 0; ci < 30; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (evo_info_id)
                    3'd0: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_S;5:font_char=CH_N;6:font_char=CH_A;7:font_char=CH_T;8:font_char=CH_C;9:font_char=CH_H;11:font_char=6'd3;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=CH_S;17:font_char=CH_T;18:font_char=CH_E;19:font_char=CH_A;20:font_char=CH_L;22:font_char=CH_DLR;23:font_char=CH_PLUS;24:font_char=CH_D;25:font_char=CH_M;26:font_char=CH_G;default:font_char=CH_SPACE; endcase
                    3'd1: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_S;5:font_char=CH_M;6:font_char=CH_A;7:font_char=CH_S;8:font_char=CH_H;11:font_char=6'd3;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=6'd1;17:font_char=CH_DOT;18:font_char=6'd5;19:font_char=CH_X;21:font_char=CH_PLUS;23:font_char=CH_S;24:font_char=CH_T;25:font_char=CH_U;26:font_char=CH_N;default:font_char=CH_SPACE; endcase
                    3'd2: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_S;5:font_char=CH_H;6:font_char=CH_A;7:font_char=CH_D;8:font_char=CH_O;9:font_char=CH_W;11:font_char=6'd3;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=6'd2;17:font_char=CH_DOT;18:font_char=6'd5;19:font_char=CH_X;21:font_char=CH_T;22:font_char=6'd1;24:font_char=CH_D;25:font_char=CH_M;26:font_char=CH_G;default:font_char=CH_SPACE; endcase
                    3'd3: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_S;5:font_char=CH_T;6:font_char=CH_E;7:font_char=CH_A;8:font_char=CH_L;9:font_char=CH_EXCL;11:font_char=6'd3;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=CH_A;17:font_char=CH_T;18:font_char=CH_K;19:font_char=CH_PLUS;20:font_char=CH_S;21:font_char=CH_P;22:font_char=CH_D;24:font_char=CH_PLUS;25:font_char=CH_DLR;default:font_char=CH_SPACE; endcase
                    3'd4: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_S;5:font_char=CH_E;6:font_char=CH_I;7:font_char=CH_K;8:font_char=CH_E;9:font_char=CH_N;11:font_char=6'd4;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=6'd1;17:font_char=CH_DOT;18:font_char=6'd7;19:font_char=6'd5;20:font_char=CH_X;22:font_char=6'd5;23:font_char=6'd0;24:font_char=CH_PCT;25:font_char=CH_C;26:font_char=CH_R;27:font_char=CH_T;default:font_char=CH_SPACE; endcase
                    default: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;4:font_char=CH_DLR;5:font_char=CH_T;6:font_char=CH_H;7:font_char=CH_R;8:font_char=CH_O;9:font_char=CH_W;11:font_char=6'd5;12:font_char=CH_S;13:font_char=CH_P;14:font_char=CH_COLON;16:font_char=6'd1;17:font_char=CH_DOT;18:font_char=6'd5;19:font_char=CH_X;21:font_char=CH_PLUS;22:font_char=6'd2;23:font_char=CH_T;25:font_char=CH_S;26:font_char=CH_T;27:font_char=CH_U;28:font_char=CH_N;default:font_char=CH_SPACE; endcase
                endcase
            end
        end else if (in_evi_t4) begin
            tx_off = pixel_x - 10'd140; ty_off = pixel_y - 10'd290; font_row = ty_off[3:1];
            for (ci = 0; ci < 30; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (evo_info_id)
                    3'd2: case (ci) 2:font_char=CH_T;3:font_char=CH_U;4:font_char=CH_R;5:font_char=CH_N;7:font_char=6'd2;8:font_char=CH_PLUS;10:font_char=6'd1;11:font_char=CH_DOT;12:font_char=6'd5;13:font_char=CH_X;15:font_char=CH_D;16:font_char=CH_M;17:font_char=CH_G;default:font_char=CH_SPACE; endcase
                    3'd3: case (ci) 2:font_char=6'd3;3:font_char=6'd0;4:font_char=CH_PCT;6:font_char=CH_C;7:font_char=CH_H;8:font_char=CH_A;9:font_char=CH_N;10:font_char=CH_C;11:font_char=CH_E;13:font_char=6'd1;14:font_char=CH_T;16:font_char=CH_S;17:font_char=CH_T;18:font_char=CH_U;19:font_char=CH_N;default:font_char=CH_SPACE; endcase
                    3'd4: case (ci) 2:font_char=CH_C;3:font_char=CH_R;4:font_char=CH_I;5:font_char=CH_T;7:font_char=CH_H;8:font_char=CH_I;9:font_char=CH_T;10:font_char=CH_S;12:font_char=6'd2;13:font_char=CH_DOT;14:font_char=6'd2;15:font_char=6'd5;16:font_char=CH_X;18:font_char=CH_D;19:font_char=CH_M;20:font_char=CH_G;default:font_char=CH_SPACE; endcase
                    3'd5: case (ci) 2:font_char=CH_W;3:font_char=CH_O;4:font_char=CH_R;5:font_char=CH_K;6:font_char=CH_S;8:font_char=CH_O;9:font_char=CH_N;11:font_char=CH_B;12:font_char=CH_O;13:font_char=CH_S;14:font_char=CH_S;16:font_char=CH_S;17:font_char=CH_I;18:font_char=CH_A;20:font_char=CH_N;21:font_char=CH_O;22:font_char=CH_O;default:font_char=CH_SPACE; endcase
                    default: case (ci) 2:font_char=CH_G;3:font_char=CH_R;4:font_char=CH_E;5:font_char=CH_A;6:font_char=CH_T;8:font_char=CH_F;9:font_char=CH_O;10:font_char=CH_R;12:font_char=CH_E;13:font_char=CH_A;14:font_char=CH_R;15:font_char=CH_L;16:font_char=CH_Y;18:font_char=CH_F;19:font_char=CH_A;20:font_char=CH_R;21:font_char=CH_M;default:font_char=CH_SPACE; endcase
                endcase
            end
        end else if (in_evo_card) begin
            // Unified 2-card text (ec_lx: 0..199, ec_ly: 0..199)
            if (ec_ly >= 10'd18 && ec_ly <= 10'd31 && ec_lx >= 10'd40 && ec_lx <= 10'd159) begin
                tx_off = ec_lx - 10'd40; ty_off = ec_ly - 10'd18; font_row = ty_off[3:1];
                for (ci = 0; ci < 10; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    if (!is_evo_t2) begin
                        if (ec_idx == 2'd0) case (ci) 2:font_char=CH_T;3:font_char=CH_H;4:font_char=CH_I;5:font_char=CH_E;6:font_char=CH_F;default:font_char=CH_SPACE; endcase
                        else                case (ci) 3:font_char=CH_T;4:font_char=CH_H;5:font_char=CH_U;6:font_char=CH_G;default:font_char=CH_SPACE; endcase
                    end else if (player_class == 2'd1) begin
                        if (ec_idx == 2'd0) case (ci) 1:font_char=CH_P;2:font_char=CH_H;3:font_char=CH_A;4:font_char=CH_N;5:font_char=CH_T;6:font_char=CH_O;7:font_char=CH_M;default:font_char=CH_SPACE; endcase
                        else                case (ci) 1:font_char=CH_S;2:font_char=CH_H;3:font_char=CH_O;4:font_char=CH_P;5:font_char=CH_L;6:font_char=CH_I;7:font_char=CH_F;8:font_char=CH_T;default:font_char=CH_SPACE; endcase
                    end else begin
                        if (ec_idx == 2'd0) case (ci) 2:font_char=CH_Y;3:font_char=CH_A;4:font_char=CH_K;5:font_char=CH_U;6:font_char=CH_Z;7:font_char=CH_A;default:font_char=CH_SPACE; endcase
                        else                case (ci) 2:font_char=CH_T;3:font_char=CH_Y;4:font_char=CH_C;5:font_char=CH_O;6:font_char=CH_O;7:font_char=CH_N;default:font_char=CH_SPACE; endcase
                    end
                end
            end else if (ec_ly >= 10'd60 && ec_ly <= 10'd73 && ec_lx >= 10'd16 && ec_lx <= 10'd183) begin
                tx_off = ec_lx - 10'd16; ty_off = ec_ly - 10'd60; font_row = ty_off[3:1];
                for (ci = 0; ci < 14; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    if (!is_evo_t2) begin
                        if (ec_idx == 2'd0) case (ci) 2:font_char=CH_S;3:font_char=CH_T;4:font_char=CH_E;5:font_char=CH_A;6:font_char=CH_L;8:font_char=CH_N;9:font_char=CH_P;10:font_char=CH_C;default:font_char=CH_SPACE; endcase
                        else                case (ci) 2:font_char=CH_H;3:font_char=CH_P;4:font_char=CH_PLUS;5:font_char=6'd8;7:font_char=CH_A;8:font_char=CH_T;9:font_char=CH_K;10:font_char=CH_PLUS;11:font_char=6'd2;default:font_char=CH_SPACE; endcase
                    end else if (player_class == 2'd1) begin
                        if (ec_idx == 2'd0) case (ci) 1:font_char=CH_M;2:font_char=CH_A;3:font_char=CH_N;4:font_char=CH_S;5:font_char=CH_I;6:font_char=CH_O;7:font_char=CH_N;9:font_char=CH_H;10:font_char=CH_E;11:font_char=CH_I;12:font_char=CH_S;13:font_char=CH_T;default:font_char=CH_SPACE; endcase
                        else                case (ci) 2:font_char=CH_R;3:font_char=CH_O;4:font_char=CH_B;6:font_char=CH_S;7:font_char=CH_T;8:font_char=CH_O;9:font_char=CH_R;10:font_char=CH_E;default:font_char=CH_SPACE; endcase
                    end else begin
                        if (ec_idx == 2'd0) case (ci) 2:font_char=CH_M;3:font_char=CH_A;4:font_char=CH_F;5:font_char=CH_I;6:font_char=CH_A;8:font_char=CH_A;9:font_char=CH_L;10:font_char=CH_L;11:font_char=CH_E;12:font_char=CH_Y;default:font_char=CH_SPACE; endcase
                        else                case (ci) 2:font_char=CH_C;3:font_char=CH_O;4:font_char=CH_M;5:font_char=CH_P;6:font_char=CH_A;7:font_char=CH_N;8:font_char=CH_Y;10:font_char=CH_PLUS;11:font_char=6'd5;12:font_char=CH_PCT;default:font_char=CH_SPACE; endcase
                    end
                end
            end else if (ec_ly >= 10'd104 && ec_ly <= 10'd117 && ec_lx >= 10'd16 && ec_lx <= 10'd183) begin
                tx_off = ec_lx - 10'd16; ty_off = ec_ly - 10'd104; font_row = ty_off[3:1];
                for (ci = 0; ci < 14; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    if (!is_evo_t2) begin
                        if (ec_idx == 2'd0) case (ci) 1:font_char=CH_S;2:font_char=CH_N;3:font_char=CH_A;4:font_char=CH_T;5:font_char=CH_C;6:font_char=CH_H;8:font_char=CH_PLUS;9:font_char=6'd2;10:font_char=CH_S;11:font_char=CH_P;12:font_char=CH_D;default:font_char=CH_SPACE; endcase
                        else                case (ci) 1:font_char=CH_S;2:font_char=CH_M;3:font_char=CH_A;4:font_char=CH_S;5:font_char=CH_H;7:font_char=CH_S;8:font_char=CH_T;9:font_char=CH_U;10:font_char=CH_N;12:font_char=CH_D;13:font_char=CH_PLUS;default:font_char=CH_SPACE; endcase
                    end else if (player_class == 2'd1) begin
                        if (ec_idx == 2'd0) case (ci) 1:font_char=CH_S;2:font_char=CH_H;3:font_char=CH_A;4:font_char=CH_D;5:font_char=CH_O;6:font_char=CH_W;8:font_char=6'd2;9:font_char=CH_DOT;10:font_char=6'd5;11:font_char=CH_X;default:font_char=CH_SPACE; endcase
                        else                case (ci) 1:font_char=CH_S;2:font_char=CH_T;3:font_char=CH_E;4:font_char=CH_A;5:font_char=CH_L;6:font_char=CH_EXCL;8:font_char=CH_R;9:font_char=CH_U;10:font_char=CH_N;11:font_char=CH_PLUS;12:font_char=CH_PLUS;default:font_char=CH_SPACE; endcase
                    end else begin
                        if (ec_idx == 2'd0) case (ci) 1:font_char=CH_S;2:font_char=CH_E;3:font_char=CH_I;4:font_char=CH_K;5:font_char=CH_E;6:font_char=CH_N;8:font_char=6'd5;9:font_char=6'd0;10:font_char=CH_PCT;11:font_char=CH_C;12:font_char=CH_R;13:font_char=CH_T;default:font_char=CH_SPACE; endcase
                        else                case (ci) 1:font_char=CH_DLR;2:font_char=CH_T;3:font_char=CH_H;4:font_char=CH_R;5:font_char=CH_O;6:font_char=CH_W;8:font_char=CH_S;9:font_char=CH_T;10:font_char=CH_U;11:font_char=CH_N;12:font_char=6'd2;default:font_char=CH_SPACE; endcase
                    end
                end
            end
        end else if (in_evo_ftr) begin
            tx_off = pixel_x - 10'd147; ty_off = pixel_y - 10'd356; font_row = ty_off[3:1];
            for (ci = 0; ci < 29; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (evo_info_open) begin
                    case (ci) 5:font_char=CH_LBRK;6:font_char=CH_A;7:font_char=CH_RBRK;8:font_char=CH_SLASH;9:font_char=CH_LBRK;10:font_char=CH_B;11:font_char=CH_RBRK;12:font_char=CH_COLON;14:font_char=CH_C;15:font_char=CH_L;16:font_char=CH_O;17:font_char=CH_S;18:font_char=CH_E;default:font_char=CH_SPACE; endcase
                end else if (super_class == 3'd0) begin
                    case (ci) 0:font_char=CH_LT;1:font_char=CH_SLASH;2:font_char=CH_GT;3:font_char=CH_COLON;4:font_char=CH_P;5:font_char=CH_I;6:font_char=CH_C;7:font_char=CH_K;
                              9:font_char=CH_LBRK;10:font_char=CH_A;11:font_char=CH_RBRK;12:font_char=CH_COLON;13:font_char=CH_G;14:font_char=CH_O;
                              17:font_char=CH_LBRK;18:font_char=CH_B;19:font_char=CH_RBRK;20:font_char=CH_COLON;21:font_char=CH_QMARK;22:font_char=CH_I;23:font_char=CH_N;24:font_char=CH_F;25:font_char=CH_O;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 6:font_char=CH_E;7:font_char=CH_V;8:font_char=CH_O;9:font_char=CH_L;10:font_char=CH_V;11:font_char=CH_E;12:font_char=CH_D;13:font_char=CH_EXCL;
                              16:font_char=CH_LBRK;17:font_char=CH_A;18:font_char=CH_RBRK;20:font_char=CH_O;21:font_char=CH_K;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_lp_hdr) begin
            tx_off = pixel_x - 10'd249; ty_off = pixel_y - 10'd156; font_row = ty_off[3:1];
            for (ci = 0; ci < 12; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (lp_is_steal) begin
                    case (ci) 1:font_char=CH_S;2:font_char=CH_T;3:font_char=CH_E;4:font_char=CH_A;5:font_char=CH_L;
                              9:font_char={4'd0,lp_stage}+6'd1;10:font_char=CH_SLASH;11:font_char=6'd3;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 0:font_char=CH_L;1:font_char=CH_O;2:font_char=CH_C;3:font_char=CH_K;4:font_char=CH_P;5:font_char=CH_I;6:font_char=CH_C;7:font_char=CH_K;
                              9:font_char={4'd0,lp_stage}+6'd1;10:font_char=CH_SLASH;11:font_char=6'd3;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_vic_hdr) begin
            tx_off = pixel_x - 10'd140; ty_off = pixel_y - 10'd66; font_row = ty_off[4:2];
            for (ci = 0; ci < 15; ci = ci + 1) if (tx_off >= ci*24 && tx_off <= ci*24+19) begin
                font_col = (tx_off - ci*24) >> 2;
                case (ci) 0:font_char=CH_P;1:font_char=CH_R;2:font_char=CH_I;3:font_char=CH_M;4:font_char=CH_E;
                          6:font_char=CH_M;7:font_char=CH_I;8:font_char=CH_N;9:font_char=CH_I;10:font_char=CH_S;11:font_char=CH_T;12:font_char=CH_E;13:font_char=CH_R;14:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
            end
        end else if (in_vic_sub) begin
            tx_off = pixel_x - 10'd158; ty_off = pixel_y - 10'd114; font_row = ty_off[3:1];
            for (ci = 0; ci < 27; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_S;1:font_char=CH_I;2:font_char=CH_A;4:font_char=CH_N;5:font_char=CH_O;6:font_char=CH_O;
                          8:font_char=CH_D;9:font_char=CH_E;10:font_char=CH_F;11:font_char=CH_E;12:font_char=CH_A;13:font_char=CH_T;14:font_char=CH_E;15:font_char=CH_D;16:font_char=CH_EXCL;
                          18:font_char=CH_Y;19:font_char=CH_O;20:font_char=CH_U;22:font_char=CH_R;23:font_char=CH_U;24:font_char=CH_L;25:font_char=CH_E;26:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
            end
        end else if (in_vic_rank) begin
            tx_off = pixel_x - 10'd268; ty_off = pixel_y - 10'd170; font_row = ty_off[3:1];
            for (ci = 0; ci < 7; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_R;1:font_char=CH_A;2:font_char=CH_N;3:font_char=CH_K;4:font_char=CH_COLON;
                          6:font_char=(victory_rank==2'd0)?CH_S:(victory_rank==2'd1)?CH_A:(victory_rank==2'd2)?CH_B:CH_C;default:font_char=CH_SPACE; endcase
            end
        end else if (in_vic_time) begin
            tx_off = pixel_x - 10'd268; ty_off = pixel_y - 10'd206; font_row = ty_off[3:1];
            for (ci = 0; ci < 10; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_T;1:font_char=CH_I;2:font_char=CH_M;3:font_char=CH_E;
                          5:font_char={2'd0,wm_t};6:font_char={2'd0,wm_o};7:font_char=CH_COLON;8:font_char={2'd0,ws_t};9:font_char={2'd0,ws_o};default:font_char=CH_SPACE; endcase
            end
        end else if (in_vic_mon) begin
            tx_off = pixel_x - 10'd268; ty_off = pixel_y - 10'd242; font_row = ty_off[3:1];
            for (ci = 0; ci < 11; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_M;1:font_char=CH_O;2:font_char=CH_N;3:font_char=CH_E;4:font_char=CH_Y;
                          6:font_char=CH_DLR;7:font_char={2'd0,mon_th};8:font_char={2'd0,mon_h};9:font_char={2'd0,mon_t};10:font_char={2'd0,mon_o};default:font_char=CH_SPACE; endcase
            end
        end else if (in_vic_lvl) begin
            tx_off = pixel_x - 10'd268; ty_off = pixel_y - 10'd278; font_row = ty_off[3:1];
            for (ci = 0; ci < 6; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_L;1:font_char=CH_V;2:font_char=CH_COLON;4:font_char={2'd0,lv_t};5:font_char={2'd0,lv_o};default:font_char=CH_SPACE; endcase
            end
        end else if (in_vic_hc) begin
            tx_off = pixel_x - 10'd268; ty_off = pixel_y - 10'd314; font_row = ty_off[3:1];
            for (ci = 0; ci < 9; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_H;1:font_char=CH_A;2:font_char=CH_R;3:font_char=CH_D;4:font_char=CH_C;5:font_char=CH_O;6:font_char=CH_R;7:font_char=CH_E;8:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
            end
        end else if (in_vic_ftr) begin
            tx_off = pixel_x - 10'd152; ty_off = pixel_y - 10'd386; font_row = ty_off[3:1];
            for (ci = 0; ci < 28; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_LBRK;1:font_char=CH_A;2:font_char=CH_RBRK;4:font_char=CH_F;5:font_char=CH_R;6:font_char=CH_E;7:font_char=CH_E;9:font_char=CH_R;10:font_char=CH_O;11:font_char=CH_A;12:font_char=CH_M;
                          16:font_char=CH_LBRK;17:font_char=CH_B;18:font_char=CH_RBRK;20:font_char=CH_N;21:font_char=CH_E;22:font_char=CH_W;24:font_char=CH_G;25:font_char=CH_A;26:font_char=CH_M;27:font_char=CH_E;default:font_char=CH_SPACE; endcase
            end
        end else if (in_int_hdr) begin
            tx_off = pixel_x - 10'd176; ty_off = pixel_y - 10'd62; font_row = ty_off[3:1];
            for (ci = 0; ci < 24; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_B;1:font_char=CH_E;2:font_char=CH_G;3:font_char=CH_G;4:font_char=CH_A;5:font_char=CH_R;
                          7:font_char=CH_T;8:font_char=CH_O;10:font_char=CH_P;11:font_char=CH_R;12:font_char=CH_I;13:font_char=CH_M;14:font_char=CH_E;
                          16:font_char=CH_M;17:font_char=CH_I;18:font_char=CH_N;19:font_char=CH_I;20:font_char=CH_S;21:font_char=CH_T;22:font_char=CH_E;23:font_char=CH_R;default:font_char=CH_SPACE; endcase
            end
        end else if (in_int_arr) begin
            tx_off = pixel_x - 10'd296; ty_off = pixel_y - 10'd154; font_row = ty_off[3:1];
            for (ci = 0; ci < 4; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0,1,2:font_char=CH_MINUS; default:font_char=CH_GT; endcase
            end
        end else if (in_int_l0) begin
            tx_off = pixel_x - 10'd158; ty_off = pixel_y - 10'd252; font_row = ty_off[3:1];
            for (ci = 0; ci < 27; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_S;1:font_char=CH_T;2:font_char=CH_A;3:font_char=CH_R;4:font_char=CH_T;6:font_char=CH_W;7:font_char=CH_I;8:font_char=CH_T;9:font_char=CH_H;
                          11:font_char=CH_DLR;12:font_char=6'd0;14:font_char=CH_I;15:font_char=CH_N;17:font_char=CH_T;18:font_char=CH_H;19:font_char=CH_E;
                          21:font_char=CH_S;22:font_char=CH_L;23:font_char=CH_U;24:font_char=CH_M;25:font_char=CH_S;26:font_char=CH_DOT;default:font_char=CH_SPACE; endcase
            end
        end else if (in_int_l1) begin
            tx_off = pixel_x - 10'd122; ty_off = pixel_y - 10'd282; font_row = ty_off[3:1];
            for (ci = 0; ci < 33; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_F;1:font_char=CH_I;2:font_char=CH_G;3:font_char=CH_H;4:font_char=CH_T;5:font_char=CH_DOT;
                          7:font_char=CH_B;8:font_char=CH_E;9:font_char=CH_G;10:font_char=CH_DOT;12:font_char=CH_S;13:font_char=CH_T;14:font_char=CH_E;15:font_char=CH_A;16:font_char=CH_L;
                          18:font_char=CH_T;19:font_char=CH_O;21:font_char=CH_G;22:font_char=CH_R;23:font_char=CH_O;24:font_char=CH_W;
                          26:font_char=CH_S;27:font_char=CH_T;28:font_char=CH_R;29:font_char=CH_O;30:font_char=CH_N;31:font_char=CH_G;32:font_char=CH_DOT;default:font_char=CH_SPACE; endcase
            end
        end else if (in_int_l2) begin
            tx_off = pixel_x - 10'd134; ty_off = pixel_y - 10'd312; font_row = ty_off[3:1];
            for (ci = 0; ci < 31; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_R;1:font_char=CH_I;2:font_char=CH_S;3:font_char=CH_E;5:font_char=CH_U;6:font_char=CH_P;8:font_char=CH_E;9:font_char=CH_V;10:font_char=CH_O;11:font_char=CH_L;12:font_char=CH_V;13:font_char=CH_E;
                          15:font_char=CH_A;16:font_char=CH_N;17:font_char=CH_D;19:font_char=CH_C;20:font_char=CH_L;21:font_char=CH_A;22:font_char=CH_I;23:font_char=CH_M;
                          25:font_char=CH_P;26:font_char=CH_O;27:font_char=CH_W;28:font_char=CH_E;29:font_char=CH_R;30:font_char=CH_DOT;default:font_char=CH_SPACE; endcase
            end
        end else if (in_int_l3) begin
            tx_off = pixel_x - 10'd152; ty_off = pixel_y - 10'd342; font_row = ty_off[3:1];
            for (ci = 0; ci < 28; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_D;1:font_char=CH_E;2:font_char=CH_F;3:font_char=CH_E;4:font_char=CH_A;5:font_char=CH_T;
                          7:font_char=CH_S;8:font_char=CH_I;9:font_char=CH_A;11:font_char=CH_N;12:font_char=CH_O;13:font_char=CH_O;
                          15:font_char=CH_T;16:font_char=CH_O;18:font_char=CH_B;19:font_char=CH_E;20:font_char=CH_C;21:font_char=CH_O;22:font_char=CH_M;23:font_char=CH_E;
                          25:font_char=CH_P;26:font_char=CH_M;27:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
            end
        end else if (in_int_ftr) begin
            tx_off = pixel_x - 10'd206; ty_off = pixel_y - 10'd394; font_row = ty_off[3:1];
            for (ci = 0; ci < 19; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_LBRK;1:font_char=CH_A;2:font_char=CH_RBRK;4:font_char=CH_B;5:font_char=CH_E;6:font_char=CH_G;7:font_char=CH_I;8:font_char=CH_N;
                          10:font_char=CH_Y;11:font_char=CH_O;12:font_char=CH_U;13:font_char=CH_R;15:font_char=CH_R;16:font_char=CH_I;17:font_char=CH_S;18:font_char=CH_E;default:font_char=CH_SPACE; endcase
            end
        end else if (in_ttl_hdr) begin
            tx_off = pixel_x - 10'd190; ty_off = pixel_y - 10'd96; font_row = ty_off[4:2];
            for (ci = 0; ci < 11; ci = ci + 1) if (tx_off >= ci*24 && tx_off <= ci*24+19) begin
                font_col = (tx_off - ci*24) >> 2;
                case (ci) 0:font_char=CH_P;1:font_char=CH_E;2:font_char=CH_N;3:font_char=CH_I;4:font_char=CH_A;5:font_char=CH_P;6:font_char=CH_H;7:font_char=CH_O;8:font_char=CH_B;9:font_char=CH_I;10:font_char=CH_A;default:font_char=CH_SPACE; endcase
            end
        end else if (in_ttl_sub) begin
            tx_off = pixel_x - 10'd219; ty_off = pixel_y - 10'd140; font_row = ty_off[3:1];
            for (ci = 0; ci < 17; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_F;1:font_char=CH_P;2:font_char=CH_G;3:font_char=CH_A;5:font_char=CH_S;6:font_char=CH_U;7:font_char=CH_R;8:font_char=CH_V;9:font_char=CH_I;10:font_char=CH_V;11:font_char=CH_A;12:font_char=CH_L;14:font_char=CH_R;15:font_char=CH_P;16:font_char=CH_G;default:font_char=CH_SPACE; endcase
            end
        end else if (in_ttl_bt0) begin
            tx_off = pixel_x - 10'd261; ty_off = pixel_y - 10'd231; font_row = ty_off[3:1];
            for (ci = 0; ci < 10; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_S;1:font_char=CH_T;2:font_char=CH_A;3:font_char=CH_R;4:font_char=CH_T;6:font_char=CH_G;7:font_char=CH_A;8:font_char=CH_M;9:font_char=CH_E;default:font_char=CH_SPACE; endcase
            end
        end else if (in_ttl_bt1) begin
            tx_off = pixel_x - 10'd273; ty_off = pixel_y - 10'd307; font_row = ty_off[3:1];
            for (ci = 0; ci < 8; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_T;1:font_char=CH_U;2:font_char=CH_T;3:font_char=CH_O;4:font_char=CH_R;5:font_char=CH_I;6:font_char=CH_A;7:font_char=CH_L;default:font_char=CH_SPACE; endcase
            end
        end else if (in_dif_hdr) begin
            tx_off = pixel_x - 10'd255; ty_off = pixel_y - 10'd78; font_row = ty_off[3:1];
            for (ci = 0; ci < 11; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_S;1:font_char=CH_E;2:font_char=CH_L;3:font_char=CH_E;4:font_char=CH_C;5:font_char=CH_T;7:font_char=CH_M;8:font_char=CH_O;9:font_char=CH_D;10:font_char=CH_E;default:font_char=CH_SPACE; endcase
            end
        end else if (in_dif_card) begin
            if (df_ly >= 10'd24 && df_ly <= 10'd37 && df_lx >= 10'd22 && df_lx <= 10'd117) begin
                tx_off = df_lx - 10'd22; ty_off = df_ly - 10'd24; font_row = ty_off[3:1];
                for (ci = 0; ci < 8; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    case (df_idx)
                        2'd0: case (ci) 2:font_char=CH_E;3:font_char=CH_A;4:font_char=CH_S;5:font_char=CH_Y;default:font_char=CH_SPACE; endcase
                        2'd1: case (ci) 1:font_char=CH_N;2:font_char=CH_O;3:font_char=CH_R;4:font_char=CH_M;5:font_char=CH_A;6:font_char=CH_L;default:font_char=CH_SPACE; endcase
                        default: case (ci) 0:font_char=CH_H;1:font_char=CH_A;2:font_char=CH_R;3:font_char=CH_D;4:font_char=CH_C;5:font_char=CH_O;6:font_char=CH_R;7:font_char=CH_E;endcase
                    endcase
                end
            end else if (df_ly >= 10'd74 && df_ly <= 10'd87 && df_lx >= 10'd28 && df_lx <= 10'd111) begin
                tx_off = df_lx - 10'd28; ty_off = df_ly - 10'd74; font_row = ty_off[3:1];
                for (ci = 0; ci < 7; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    case (ci)
                        0:font_char=(df_idx==2'd0)?6'd3:(df_idx==2'd1)?6'd2:6'd1;
                        2:font_char=CH_L;3:font_char=CH_I;4:font_char=CH_V;5:font_char=CH_E;
                        6:font_char=(df_idx==2'd2)?CH_SPACE:CH_S;
                        default:font_char=CH_SPACE;
                    endcase
                end
            end else if (df_ly >= 10'd120 && df_ly <= 10'd133 && df_lx >= 10'd22 && df_lx <= 10'd117) begin
                tx_off = df_lx - 10'd22; ty_off = df_ly - 10'd120; font_row = ty_off[3:1];
                for (ci = 0; ci < 8; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    if (df_idx == 2'd2) begin
                        case (ci) 0:font_char=6'd1;1:font_char=CH_DOT;2:font_char=6'd5;3:font_char=CH_X;5:font_char=CH_A;6:font_char=CH_T;7:font_char=CH_K;default:font_char=CH_SPACE; endcase
                    end else begin
                        case (ci) 1:font_char=CH_S;2:font_char=CH_T;3:font_char=CH_A;4:font_char=CH_N;5:font_char=CH_D;6:font_char=CH_R;7:font_char=CH_D;default:font_char=CH_SPACE; endcase
                    end
                end
            end
        end else if (in_dif_ftr) begin
            tx_off = pixel_x - 10'd171; ty_off = pixel_y - 10'd380; font_row = ty_off[3:1];
            for (ci = 0; ci < 25; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_LT;1:font_char=CH_SLASH;2:font_char=CH_GT;4:font_char=CH_P;5:font_char=CH_I;6:font_char=CH_C;7:font_char=CH_K;
                          10:font_char=CH_LBRK;11:font_char=CH_A;12:font_char=CH_RBRK;14:font_char=CH_G;15:font_char=CH_O;
                          18:font_char=CH_LBRK;19:font_char=CH_B;20:font_char=CH_RBRK;22:font_char=CH_B;23:font_char=CH_A;24:font_char=CH_C;default:font_char=CH_SPACE; endcase
            end
        end else if (in_ttl_ftr || in_go_ftr) begin
            tx_off = pixel_x - 10'd201; ty_off = (game_state == S_TITLE) ? (pixel_y - 10'd392) : (pixel_y - 10'd388); font_row = ty_off[3:1];
            for (ci = 0; ci < 20; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_U;1:font_char=CH_P;2:font_char=CH_SLASH;3:font_char=CH_D;4:font_char=CH_N;5:font_char=CH_COLON;7:font_char=CH_P;8:font_char=CH_I;9:font_char=CH_C;10:font_char=CH_K;13:font_char=CH_LBRK;14:font_char=CH_A;15:font_char=CH_RBRK;16:font_char=CH_COLON;18:font_char=CH_O;19:font_char=CH_K;default:font_char=CH_SPACE; endcase
            end
        end else if (in_tut_hdr) begin
            tx_off = pixel_x - 10'd255; ty_off = pixel_y - 10'd62; font_row = ty_off[3:1];
            for (ci = 0; ci < 11; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_H;1:font_char=CH_O;2:font_char=CH_W;4:font_char=CH_T;5:font_char=CH_O;7:font_char=CH_P;8:font_char=CH_L;9:font_char=CH_A;10:font_char=CH_Y;default:font_char=CH_SPACE; endcase
            end
        end else if (in_tut_r0) begin
            tx_off = pixel_x - 10'd152; ty_off = pixel_y - 10'd116; font_row = ty_off[3:1];
            for (ci = 0; ci < 27; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_D;1:font_char=CH_P;2:font_char=CH_A;3:font_char=CH_D;4:font_char=CH_COLON;6:font_char=CH_M;7:font_char=CH_O;8:font_char=CH_V;9:font_char=CH_E;13:font_char=CH_LBRK;14:font_char=CH_A;15:font_char=CH_RBRK;16:font_char=CH_COLON;18:font_char=CH_A;19:font_char=CH_C;20:font_char=CH_T;22:font_char=CH_SLASH;24:font_char=CH_H;25:font_char=CH_I;26:font_char=CH_T;default:font_char=CH_SPACE; endcase
            end
        end else if (in_tut_r1) begin
            tx_off = pixel_x - 10'd152; ty_off = pixel_y - 10'd162; font_row = ty_off[3:1];
            for (ci = 0; ci < 27; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_LBRK;1:font_char=CH_B;2:font_char=CH_RBRK;3:font_char=CH_COLON;4:font_char=CH_QMARK;5:font_char=CH_I;6:font_char=CH_N;7:font_char=CH_F;8:font_char=CH_O;10:font_char=CH_S;11:font_char=CH_W;12:font_char=6'd5;13:font_char=CH_COLON;14:font_char=CH_R;15:font_char=CH_U;16:font_char=CH_N;18:font_char=CH_S;19:font_char=CH_W;20:font_char=6'd1;21:font_char=CH_COLON;22:font_char=CH_S;23:font_char=CH_T;24:font_char=CH_A;25:font_char=CH_T;26:font_char=CH_S;default:font_char=CH_SPACE; endcase
            end
        end else if (in_tut_r2) begin
            tx_off = pixel_x - 10'd152; ty_off = pixel_y - 10'd208; font_row = ty_off[3:1];
            for (ci = 0; ci < 27; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_L;1:font_char=CH_O;2:font_char=CH_O;3:font_char=CH_T;5:font_char=CH_D;6:font_char=CH_U;7:font_char=CH_M;8:font_char=CH_P;9:font_char=CH_S;11:font_char=CH_PLUS;13:font_char=CH_T;14:font_char=CH_A;15:font_char=CH_L;16:font_char=CH_K;18:font_char=CH_T;19:font_char=CH_O;21:font_char=CH_N;22:font_char=CH_P;23:font_char=CH_C;24:font_char=CH_S;25:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
            end
        end else if (in_tut_r3) begin
            tx_off = pixel_x - 10'd164; ty_off = pixel_y - 10'd254; font_row = ty_off[3:1];
            for (ci = 0; ci < 26; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_N;1:font_char=CH_I;2:font_char=CH_G;3:font_char=CH_H;4:font_char=CH_T;6:font_char=CH_P;7:font_char=CH_A;8:font_char=CH_S;9:font_char=CH_S;11:font_char=CH_DLR;12:font_char=6'd5;13:font_char=6'd0;14:font_char=6'd0;16:font_char=CH_S;17:font_char=CH_W;18:font_char=6'd1;19:font_char=6'd5;21:font_char=CH_C;22:font_char=CH_H;23:font_char=CH_E;24:font_char=CH_A;25:font_char=CH_T;default:font_char=CH_SPACE; endcase
            end
        end else if (in_tut_r4) begin
            tx_off = pixel_x - 10'd152; ty_off = pixel_y - 10'd300; font_row = ty_off[3:1];
            for (ci = 0; ci < 27; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_L;1:font_char=CH_V;2:font_char=6'd5;3:font_char=CH_PLUS;4:font_char=CH_DLR;5:font_char=6'd5;6:font_char=6'd0;
                          8:font_char=CH_L;9:font_char=CH_V;10:font_char=6'd1;11:font_char=6'd2;12:font_char=CH_PLUS;13:font_char=CH_DLR;14:font_char=6'd2;15:font_char=6'd0;16:font_char=6'd0;
                          18:font_char=CH_T;19:font_char=CH_O;21:font_char=CH_E;22:font_char=CH_V;23:font_char=CH_O;24:font_char=CH_L;25:font_char=CH_V;26:font_char=CH_E;default:font_char=CH_SPACE; endcase
            end
        end else if (in_tut_ftr) begin
            tx_off = pixel_x - 10'd207; ty_off = pixel_y - 10'd388; font_row = ty_off[3:1];
            for (ci = 0; ci < 17; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_LBRK;1:font_char=CH_A;2:font_char=CH_RBRK;4:font_char=CH_SLASH;6:font_char=CH_LBRK;7:font_char=CH_B;8:font_char=CH_RBRK;9:font_char=CH_COLON;11:font_char=CH_R;12:font_char=CH_E;13:font_char=CH_T;14:font_char=CH_U;15:font_char=CH_R;16:font_char=CH_N;default:font_char=CH_SPACE; endcase
            end
        end else if (in_go_hdr) begin
            tx_off = pixel_x - 10'd214; ty_off = pixel_y - 10'd92; font_row = ty_off[4:2];
            for (ci = 0; ci < 9; ci = ci + 1) if (tx_off >= ci*24 && tx_off <= ci*24+19) begin
                font_col = (tx_off - ci*24) >> 2;
                case (ci) 0:font_char=CH_G;1:font_char=CH_A;2:font_char=CH_M;3:font_char=CH_E;5:font_char=CH_O;6:font_char=CH_V;7:font_char=CH_E;8:font_char=CH_R;default:font_char=CH_SPACE; endcase
            end
        end else if (in_go_sub) begin
            tx_off = pixel_x - 10'd237; ty_off = pixel_y - 10'd140; font_row = ty_off[3:1];
            for (ci = 0; ci < 14; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (lives > 2'd0) begin
                    case (ci) 1:font_char=CH_L;2:font_char=CH_I;3:font_char=CH_V;4:font_char=CH_E;5:font_char=CH_S;7:font_char=CH_L;8:font_char=CH_E;9:font_char=CH_F;10:font_char=CH_T;11:font_char=CH_COLON;12:font_char={4'd0,lives};default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 0:font_char=CH_N;1:font_char=CH_O;3:font_char=CH_L;4:font_char=CH_I;5:font_char=CH_V;6:font_char=CH_E;7:font_char=CH_S;9:font_char=CH_L;10:font_char=CH_E;11:font_char=CH_F;12:font_char=CH_T;13:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_go_bt0) begin
            tx_off = pixel_x - 10'd237; ty_off = pixel_y - 10'd222; font_row = ty_off[3:1];
            for (ci = 0; ci < 14; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_C;1:font_char=CH_O;2:font_char=CH_N;3:font_char=CH_T;4:font_char=CH_I;5:font_char=CH_N;6:font_char=CH_U;7:font_char=CH_E;9:font_char=6'd2;10:font_char=6'd5;11:font_char=CH_PCT;12:font_char=CH_DLR;default:font_char=CH_SPACE; endcase
            end
        end else if (in_go_bt1) begin
            tx_off = pixel_x - 10'd273; ty_off = pixel_y - 10'd298; font_row = ty_off[3:1];
            for (ci = 0; ci < 8; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_N;1:font_char=CH_E;2:font_char=CH_W;4:font_char=CH_G;5:font_char=CH_A;6:font_char=CH_M;7:font_char=CH_E;default:font_char=CH_SPACE; endcase
            end
        end else if (in_m3_hdr) begin
            tx_off = pixel_x - 10'd230; ty_off = pixel_y - 10'd108; font_row = ty_off[3:1];
            for (ci = 0; ci < 15; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (game_state == S_NPC_MENU) begin
                    case (active_npc_idx)
                        4'd0: case (ci) 3:font_char=CH_S;4:font_char=CH_L;5:font_char=CH_U;6:font_char=CH_M;8:font_char=CH_P;9:font_char=CH_U;10:font_char=CH_N;11:font_char=CH_K;default:font_char=CH_SPACE; endcase
                        4'd1: case (ci) 3:font_char=CH_S;4:font_char=CH_C;5:font_char=CH_R;6:font_char=CH_A;7:font_char=CH_P;8:font_char=CH_P;9:font_char=CH_E;10:font_char=CH_R;default:font_char=CH_SPACE; endcase
                        4'd2: case (ci) 3:font_char=CH_D;4:font_char=CH_R;5:font_char=CH_I;6:font_char=CH_F;7:font_char=CH_T;8:font_char=CH_E;9:font_char=CH_R;default:font_char=CH_SPACE; endcase
                        4'd3, 4'd4: case (ci) 2:font_char=CH_C;3:font_char=CH_I;4:font_char=CH_T;5:font_char=CH_Y;7:font_char=CH_C;8:font_char=CH_I;9:font_char=CH_T;10:font_char=CH_Z;11:font_char=CH_N;default:font_char=CH_SPACE; endcase
                        4'd5: case (ci) 4:font_char=CH_M;5:font_char=CH_A;6:font_char=CH_F;7:font_char=CH_I;8:font_char=CH_A;default:font_char=CH_SPACE; endcase
                        4'd15: case (ci) 1:font_char=CH_B;2:font_char=CH_O;3:font_char=CH_S;4:font_char=CH_S;6:font_char=CH_S;7:font_char=CH_I;8:font_char=CH_A;10:font_char=CH_N;11:font_char=CH_O;12:font_char=CH_O;13:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
                        default: case (ci) 4:font_char=(wanted_level>=3'd5)?CH_S:CH_P;5:font_char=(wanted_level>=3'd5)?CH_W:CH_O;6:font_char=(wanted_level>=3'd5)?CH_A:CH_L;7:font_char=(wanted_level>=3'd5)?CH_T:CH_I;8:font_char=(wanted_level>=3'd5)?CH_SPACE:CH_C;9:font_char=(wanted_level>=3'd5)?CH_SPACE:CH_E;default:font_char=CH_SPACE; endcase
                    endcase
                end else begin
                    case (ci) 2:font_char=CH_T;3:font_char=CH_Y;4:font_char=CH_C;5:font_char=CH_O;6:font_char=CH_O;7:font_char=CH_N;9:font_char=CH_C;10:font_char=CH_O;11:font_char=CH_R;12:font_char=CH_P;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_m3_sub) begin
            tx_off = pixel_x - 10'd230; ty_off = pixel_y - 10'd132; font_row = ty_off[3:1];
            for (ci = 0; ci < 15; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (game_state == S_COMPANY) begin
                    case (ci) 2:font_char=CH_C;3:font_char=CH_O;4:font_char=CH_O;5:font_char=CH_L;6:font_char=CH_D;7:font_char=CH_N;8:font_char=CH_COLON;
                              9:font_char=(cc_h==0)?CH_SPACE:{2'd0,cc_h};10:font_char={2'd0,cc_t};11:font_char={2'd0,cc_o};12:font_char=CH_S;default:font_char=CH_SPACE; endcase
                end else if (is_boss_conf) begin
                    case (ci) 0:font_char=CH_A;1:font_char=CH_R;2:font_char=CH_E;4:font_char=CH_Y;5:font_char=CH_O;6:font_char=CH_U;
                              8:font_char=CH_R;9:font_char=CH_E;10:font_char=CH_A;11:font_char=CH_D;12:font_char=CH_Y;13:font_char=CH_QMARK;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_m3_t0) begin
            tx_off = pixel_x - 10'd216; ty_off = pixel_y - 10'd180; font_row = ty_off[3:1];
            for (ci = 0; ci < 17; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (is_boss_conf) begin
                    case (ci) 1:font_char=CH_F;2:font_char=CH_I;3:font_char=CH_G;4:font_char=CH_H;5:font_char=CH_T;
                              7:font_char=CH_S;8:font_char=CH_I;9:font_char=CH_A;11:font_char=CH_N;12:font_char=CH_O;13:font_char=CH_O;14:font_char=CH_EXCL;default:font_char=CH_SPACE; endcase
                end else if (game_state == S_NPC_MENU) begin
                    case (ci) 6:font_char=CH_F;7:font_char=CH_I;8:font_char=CH_G;9:font_char=CH_H;10:font_char=CH_T;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 2:font_char=CH_C;3:font_char=CH_O;4:font_char=CH_L;5:font_char=CH_L;6:font_char=CH_E;7:font_char=CH_C;8:font_char=CH_T;
                              10:font_char=CH_PLUS;11:font_char=CH_DLR;12:font_char=6'd8;13:font_char=6'd0;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_m3_t1) begin
            tx_off = pixel_x - 10'd216; ty_off = pixel_y - 10'd236; font_row = ty_off[3:1];
            for (ci = 0; ci < 17; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (is_boss_conf) begin
                    case (ci) 5:font_char=CH_C;6:font_char=CH_A;7:font_char=CH_N;8:font_char=CH_C;9:font_char=CH_E;10:font_char=CH_L;default:font_char=CH_SPACE; endcase
                end else if (game_state == S_NPC_MENU) begin
                    case (ci) 4:font_char=CH_B;5:font_char=CH_E;6:font_char=CH_G;8:font_char=CH_LBRK;9:font_char=6'd6;10:font_char=6'd0;11:font_char=CH_PCT;12:font_char=CH_RBRK;default:font_char=CH_SPACE; endcase
                end else begin
                    case (ci) 1:font_char=CH_C;2:font_char=CH_L;3:font_char=CH_R;5:font_char=CH_W;6:font_char=CH_A;7:font_char=CH_N;8:font_char=CH_T;9:font_char=CH_E;10:font_char=CH_D;
                              12:font_char=CH_DLR;13:font_char=6'd1;14:font_char=6'd5;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_m3_t2) begin
            tx_off = pixel_x - 10'd216; ty_off = pixel_y - 10'd292; font_row = ty_off[3:1];
            for (ci = 0; ci < 17; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (game_state == S_NPC_MENU) begin
                    if (player_class == 2'd1) begin
                        case (ci) 4:font_char=CH_S;5:font_char=CH_T;6:font_char=CH_E;7:font_char=CH_A;8:font_char=CH_L;10:font_char=CH_LBRK;11:font_char=CH_DLR;12:font_char=CH_RBRK;default:font_char=CH_SPACE; endcase
                    end else begin
                        case (ci) 5:font_char=CH_L;6:font_char=CH_O;7:font_char=CH_C;8:font_char=CH_K;9:font_char=CH_E;10:font_char=CH_D;default:font_char=CH_SPACE; endcase
                    end
                end else begin
                    case (ci) 6:font_char=CH_E;7:font_char=CH_X;8:font_char=CH_I;9:font_char=CH_T;default:font_char=CH_SPACE; endcase
                end
            end
        end else if (in_m3_ftr) begin
            tx_off = pixel_x - 10'd207; ty_off = pixel_y - 10'd352; font_row = ty_off[3:1];
            for (ci = 0; ci < 18; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0:font_char=CH_LBRK;1:font_char=CH_A;2:font_char=CH_RBRK;4:font_char=CH_O;5:font_char=CH_K;
                          8:font_char=CH_LBRK;9:font_char=CH_B;10:font_char=CH_RBRK;12:font_char=CH_L;13:font_char=CH_E;14:font_char=CH_A;15:font_char=CH_V;16:font_char=CH_E;default:font_char=CH_SPACE; endcase
            end
        end
    end

    // -------------------------------------------------------------------------
    // 6. Composite Overlay Pixels
    // -------------------------------------------------------------------------
    always @(*) begin
        ov_active = 1'b0;
        ov_rgb    = 12'h000;

        if (in_minimap_box) begin
            ov_active = 1'b1;
            if (pixel_x == 10'd548 || pixel_x == 10'd629 || pixel_y == 10'd36 || pixel_y == 10'd97)
                ov_rgb = 12'hFFF;
            else if (hit_mm_p)
                ov_rgb = 12'hFFF;
            else if (hit_mm_npc)
                ov_rgb = hit_mm_agg ? 12'hF22 : hit_mm_cop ? 12'h39F : hit_mm_gang ? 12'hF42 : hit_mm_maf ? 12'hC5F : 12'hF72;
            else if (hit_mm_tr)
                ov_rgb = 12'h2F4;
            else if (hit_mm_shw || hit_mm_hsp || hit_mm_fnt)
                ov_rgb = 12'h2EF;
            else if (hit_mm_str || hit_mm_gear || hit_mm_mns || hit_mm_ofc || hit_mm_cmp || hit_mm_hse)
                ov_rgb = 12'hFD0;
            else if (mx == 7'd23 || mx == 7'd24)
                ov_rgb = (my >= 6'd26 && my <= 6'd29) ? (city_unlocked ? 12'h555 : 12'hF33) : 12'h844;
            else
                ov_rgb = (mx < 7'd23) ? 12'h322 : 12'h234;
        end else if (in_shop_win) begin
            ov_active = 1'b1;
            if (pixel_x <= 10'd69 || pixel_x >= 10'd570 || pixel_y <= 10'd49 || pixel_y >= 10'd438)
                ov_rgb = shop_is_gear ? 12'hF82 : (is_night ? 12'hB4F : 12'hFD0);
            else if (in_shop_hdr && font_on)
                ov_rgb = shop_is_gear ? 12'hF82 : (is_night ? 12'hD6F : 12'hFD0);
            else if (in_shop_dbox) begin
                if (pixel_x == 10'd80 || pixel_x == 10'd559 || pixel_y == 10'd296 || pixel_y == 10'd325)
                    ov_rgb = 12'h446;
                else if (in_shop_desc && font_on)
                    ov_rgb = 12'h7EF;
                else
                    ov_rgb = 12'h113;
            end else if (in_shop_ftr && font_on)
                ov_rgb = 12'hCCC;
            else if (in_shop_brb) begin
                if (pixel_x <= 10'd85 || pixel_x >= 10'd234 || pixel_y <= 10'd339 || pixel_y >= 10'd385)
                    ov_rgb = (shop_sel == 4'd6) ? 12'hFD0 : (is_night ? 12'h93D : 12'h556);
                else if (in_shop_br_t && font_on)
                    ov_rgb = has_vip_pass ? 12'h2F4 : is_night ? 12'hFF2 : 12'hF66;
                else
                    ov_rgb = (shop_sel == 4'd6) ? 12'h213 : 12'h112;
            end else if (in_shop_exit) begin
                if (pixel_x <= 10'd251 || pixel_x >= 10'd388 || pixel_y <= 10'd339 || pixel_y >= 10'd385)
                    ov_rgb = (shop_sel == 4'd7) ? 12'hFD0 : 12'h556;
                else if (in_shop_ex_t && font_on)
                    ov_rgb = (shop_sel == 4'd7) ? 12'hFD0 : 12'hFFF;
                else
                    ov_rgb = (shop_sel == 4'd7) ? 12'h223 : 12'h112;
            end else if (in_shop_rob) begin
                if (pixel_x <= 10'd405 || pixel_x >= 10'd551 || pixel_y <= 10'd339 || pixel_y >= 10'd385)
                    ov_rgb = (shop_sel == 4'd8) ? 12'hF44 : 12'h633;
                else if (in_shop_rb_t && font_on)
                    ov_rgb = (shop_sel == 4'd8) ? 12'hFF2 : 12'hF88;
                else
                    ov_rgb = (shop_sel == 4'd8) ? 12'h311 : 12'h211;
            end else if (in_shop_card) begin
                if (sc_lx <= 10'd1 || sc_lx >= 10'd148 || sc_ly <= 10'd1 || sc_ly >= 10'd92)
                    ov_rgb = (shop_sel == {1'b0, sc_idx}) ? 12'hFD0 : 12'h556;
                else if (font_on)
                    ov_rgb = (shop_sel == {1'b0, sc_idx}) ? 12'hFF2 : 12'hFFF;
                else
                    ov_rgb = (shop_sel == {1'b0, sc_idx}) ? 12'h223 : 12'h112;
            end else begin
                ov_rgb = 12'h112;
            end
        end else if (in_evo_win) begin
            ov_active = 1'b1;
            if (pixel_x <= 10'd77 || pixel_x >= 10'd562 || pixel_y <= 10'd81 || pixel_y >= 10'd398)
                ov_rgb = (super_class != 3'd0) ? 12'h1D3 : 12'hFD0;
            else if (in_evo_hdr && font_on)
                ov_rgb = (super_class != 3'd0) ? 12'h2F4 : 12'hFD0;
            else if (in_evo_ftr && font_on)
                ov_rgb = (super_class != 3'd0) ? 12'hFF2 : 12'hCCC;
            else if (in_evi_box) begin
                if (pixel_x <= 10'd97 || pixel_x >= 10'd542 || pixel_y <= 10'd131 || pixel_y >= 10'd340)
                    ov_rgb = 12'hFD0;
                else if (in_evi_t0 && font_on) ov_rgb = 12'hFD0;
                else if (in_evi_t1 && font_on) ov_rgb = 12'h2F4;
                else if (in_evi_t2 && font_on) ov_rgb = 12'h2EF;
                else if (in_evi_t3 && font_on) ov_rgb = 12'hC6F;
                else if (in_evi_t4 && font_on) ov_rgb = 12'hD8F;
                else if ((pixel_y == 10'd170 || pixel_y == 10'd244) && pixel_x >= 10'd120 && pixel_x <= 10'd519)
                    ov_rgb = 12'h446;
                else
                    ov_rgb = 12'h113;
            end else if (in_evo_card) begin
                if (ec_lx <= 10'd1 || ec_lx >= 10'd198 || ec_ly <= 10'd1 || ec_ly >= 10'd198)
                    ov_rgb = (evo_sel[0] == ec_idx[0]) ? 12'hFD0 : 12'h556;
                else if (font_on)
                    ov_rgb = (evo_sel[0] == ec_idx[0]) ? 12'hFF2 : 12'hFFF;
                else
                    ov_rgb = (evo_sel[0] == ec_idx[0]) ? 12'h224 : 12'h112;
            end else begin
                ov_rgb = 12'h112;
            end
        end else if (in_lp_win) begin
            ov_active = 1'b1;
            if (pixel_x <= 10'd171 || pixel_x >= 10'd468 || pixel_y <= 10'd141 || pixel_y >= 10'd328)
                ov_rgb = 12'hFD0;
            else if (in_lp_hdr && font_on)
                ov_rgb = 12'hFD0;
            else if (pixel_y >= 10'd184 && pixel_y <= 10'd199 &&
                     ((pixel_x >= 10'd280 && pixel_x <= 10'd295) ||
                      (pixel_x >= 10'd312 && pixel_x <= 10'd327) ||
                      (pixel_x >= 10'd344 && pixel_x <= 10'd359))) begin
                if (pixel_x <= 10'd295)      ov_rgb = (lp_stage > 2'd0) ? 12'h1D3 : 12'h556;
                else if (pixel_x <= 10'd327) ov_rgb = (lp_stage > 2'd1) ? 12'h1D3 : 12'h556;
                else                         ov_rgb = 12'h556;
            end else if (pixel_y >= 10'd216 && pixel_y <= 10'd255 && lp_cur_dist <= 10'd1)
                ov_rgb = 12'hFFF;
            else if (pixel_y >= 10'd216 && pixel_y <= 10'd255 && lp_cur_dist == 10'd2)
                ov_rgb = 12'h000;
            else if (pixel_x >= 10'd218 && pixel_x <= 10'd421 && pixel_y >= 10'd220 && pixel_y <= 10'd251) begin
                if (pixel_x < 10'd220 || pixel_x >= 10'd420 || pixel_y < 10'd222 || pixel_y >= 10'd250)
                    ov_rgb = 12'hFFF;
                else if (lp_bar_dist <= 10'd5 && super_class == 3'd1)
                    ov_rgb = 12'h2EF;
                else if (lp_bar_dist <= {2'd0, lp_half})
                    ov_rgb = 12'hFF2;
                else
                    ov_rgb = 12'h811;
            end else if (pixel_x >= 10'd219 && pixel_x <= 10'd420 && pixel_y >= 10'd274 && pixel_y <= 10'd283) begin
                if (pixel_x == 10'd219 || pixel_x == 10'd420 || pixel_y == 10'd274 || pixel_y == 10'd283)
                    ov_rgb = 12'h777;
                else if ((pixel_x - 10'd220) < {1'b0, lp_timer[8:1]})
                    ov_rgb = (lp_timer > 9'd80) ? 12'h2DF : 12'hF33;
                else
                    ov_rgb = 12'h222;
            end else begin
                ov_rgb = 12'h112;
            end
        end else if (game_state == S_VICTORY) begin
            ov_active = 1'b1;
            if (!in_vic_win)
                ov_rgb = 12'h012;
            else if (pixel_x <= 10'd41 || pixel_x >= 10'd598 || pixel_y <= 10'd37 || pixel_y >= 10'd442)
                ov_rgb = 12'hFD0;
            else if (in_vic_spr && ov_spr_opaque) ov_rgb = ov_spr_rgb;
            else if (in_vic_pod)
                ov_rgb = (pixel_x <= 10'd81 || pixel_x >= 10'd198 || pixel_y <= 10'd303 || pixel_y >= 10'd345) ? 12'hFD2 :
                         (pixel_y <= 10'd312) ? 12'hC91 : 12'h751;
            else if (in_vic_hdr && font_on)  ov_rgb = 12'hFF2;
            else if (in_vic_sub && font_on)  ov_rgb = 12'h2EF;
            else if (in_vic_rank && font_on) ov_rgb = 12'hFD0;
            else if (in_vic_time && font_on) ov_rgb = 12'h2EF;
            else if (in_vic_mon && font_on)  ov_rgb = 12'hFD0;
            else if (in_vic_lvl && font_on)  ov_rgb = 12'hFFF;
            else if (in_vic_hc && font_on)   ov_rgb = 12'hF44;
            else if (in_vic_ftr && font_on)  ov_rgb = 12'hCCC;
            else                             ov_rgb = 12'h113;
        end else if (game_state == S_INTRO) begin
            ov_active = 1'b1;
            if (!in_int_box)
                ov_rgb = 12'h012;
            else if (pixel_x <= 10'd41 || pixel_x >= 10'd598 || pixel_y <= 10'd37 || pixel_y >= 10'd442)
                ov_rgb = 12'h2DF;
            else if ((in_int_sp0 || in_int_sp1) && ov_spr_opaque) ov_rgb = ov_spr_rgb;
            else if (in_int_hdr && font_on)  ov_rgb = 12'hFD0;
            else if (in_int_arr && font_on)  ov_rgb = 12'hFF2;
            else if (in_int_l0 && font_on)   ov_rgb = 12'hFFF;
            else if (in_int_l1 && font_on)   ov_rgb = 12'h2EF;
            else if (in_int_l2 && font_on)   ov_rgb = 12'h2F4;
            else if (in_int_l3 && font_on)   ov_rgb = 12'hFD0;
            else if (in_int_ftr && font_on)  ov_rgb = 12'hFF2;
            else if (pixel_y == 10'd236 && pixel_x >= 10'd80 && pixel_x <= 10'd559) ov_rgb = 12'h446;
            else                             ov_rgb = 12'h112;
        end else if (game_state == S_TITLE) begin
            ov_active = 1'b1;
            if (!in_ttl_box)
                ov_rgb = 12'h012;
            else if (pixel_x <= 10'd41 || pixel_x >= 10'd598 || pixel_y <= 10'd37 || pixel_y >= 10'd442)
                ov_rgb = 12'hFD0;
            else if (in_ttl_hdr && font_on) ov_rgb = 12'hFF2;
            else if (in_ttl_sub && font_on) ov_rgb = 12'h2DF;
            else if (in_ttl_btn0) begin
                if (pixel_x <= 10'd201 || pixel_x >= 10'd438 || pixel_y <= 10'd211 || pixel_y >= 10'd264)
                    ov_rgb = !evo_sel[0] ? 12'hFD0 : 12'h556;
                else if (in_ttl_bt0 && font_on)
                    ov_rgb = !evo_sel[0] ? 12'hFF2 : 12'hDDD;
                else
                    ov_rgb = !evo_sel[0] ? 12'h224 : 12'h112;
            end else if (in_ttl_btn1) begin
                if (pixel_x <= 10'd201 || pixel_x >= 10'd438 || pixel_y <= 10'd287 || pixel_y >= 10'd340)
                    ov_rgb = evo_sel[0] ? 12'hFD0 : 12'h556;
                else if (in_ttl_bt1 && font_on)
                    ov_rgb = evo_sel[0] ? 12'h2EF : 12'hDDD;
                else
                    ov_rgb = evo_sel[0] ? 12'h124 : 12'h112;
            end else if (in_ttl_ftr && font_on)
                ov_rgb = 12'hCCC;
            else
                ov_rgb = 12'h112;
        end else if (game_state == S_DIFF_SEL) begin
            ov_active = 1'b1;
            if (!in_dif_box)
                ov_rgb = 12'h012;
            else if (pixel_x <= 10'd41 || pixel_x >= 10'd598 || pixel_y <= 10'd37 || pixel_y >= 10'd442)
                ov_rgb = 12'hFD0;
            else if (in_dif_hdr && font_on)
                ov_rgb = 12'hFD0;
            else if (in_dif_ftr && font_on)
                ov_rgb = 12'hCCC;
            else if (in_dif_card) begin
                if (df_lx <= 10'd1 || df_lx >= 10'd138 || df_ly <= 10'd1 || df_ly >= 10'd189)
                    ov_rgb = (evo_sel == df_idx) ? ((df_idx==2'd0)?12'h2F4:(df_idx==2'd1)?12'hFD0:12'hF44) : 12'h556;
                else if (font_on)
                    ov_rgb = (evo_sel == df_idx) ? 12'hFF2 : 12'hDDD;
                else
                    ov_rgb = (evo_sel == df_idx) ? 12'h224 : 12'h112;
            end else
                ov_rgb = 12'h112;
        end else if (game_state == S_TUTORIAL) begin
            ov_active = 1'b1;
            if (!in_tut_box)
                ov_rgb = 12'h012;
            else if (pixel_x <= 10'd41 || pixel_x >= 10'd598 || pixel_y <= 10'd37 || pixel_y >= 10'd442)
                ov_rgb = 12'h2DF;
            else if (in_tut_hdr && font_on) ov_rgb = 12'hFD0;
            else if (pixel_y == 10'd88 && pixel_x >= 10'd80 && pixel_x <= 10'd559) ov_rgb = 12'h446;
            else if (in_tut_r0 && font_on)  ov_rgb = 12'hFF2;
            else if (in_tut_r1 && font_on)  ov_rgb = 12'h2EF;
            else if (in_tut_r2 && font_on)  ov_rgb = 12'h2F4;
            else if (in_tut_r3 && font_on)  ov_rgb = 12'hFD0;
            else if (in_tut_r4 && font_on)  ov_rgb = 12'hD8F;
            else if (in_tut_ftr && font_on) ov_rgb = 12'hCCC;
            else                            ov_rgb = 12'h112;
        end else if (game_state == S_GAMEOVER) begin
            ov_active = 1'b1;
            if (!in_go_box)
                ov_rgb = 12'h200;
            else if (pixel_x <= 10'd41 || pixel_x >= 10'd598 || pixel_y <= 10'd37 || pixel_y >= 10'd442)
                ov_rgb = 12'hF33;
            else if (in_go_hdr && font_on) ov_rgb = 12'hF33;
            else if (in_go_sub && font_on) ov_rgb = 12'hFFF;
            else if (in_go_btn0) begin
                if (pixel_x <= 10'd191 || pixel_x >= 10'd448 || pixel_y <= 10'd203 || pixel_y >= 10'd254)
                    ov_rgb = !evo_sel[0] ? 12'hFD0 : 12'h544;
                else if (in_go_bt0 && font_on)
                    ov_rgb = !evo_sel[0] ? 12'hFF2 : 12'hDDD;
                else
                    ov_rgb = !evo_sel[0] ? 12'h311 : 12'h211;
            end else if (in_go_btn1) begin
                if (pixel_x <= 10'd191 || pixel_x >= 10'd448 || pixel_y <= 10'd279 || pixel_y >= 10'd330)
                    ov_rgb = (evo_sel[0] || lives == 2'd0) ? 12'hFD0 : 12'h544;
                else if (in_go_bt1 && font_on)
                    ov_rgb = (evo_sel[0] || lives == 2'd0) ? 12'h2EF : 12'hDDD;
                else
                    ov_rgb = (evo_sel[0] || lives == 2'd0) ? 12'h212 : 12'h211;
            end else if (in_go_ftr && font_on)
                ov_rgb = 12'hCCC;
            else
                ov_rgb = 12'h100;
        end else if (in_m3_win) begin
            ov_active = 1'b1;
            if (pixel_x <= 10'd141 || pixel_x >= 10'd498 || pixel_y <= 10'd91 || pixel_y >= 10'd388)
                ov_rgb = (game_state == S_COMPANY) ? 12'hFD0 : is_boss_conf ? 12'hF33 : 12'h2DF;
            else if (in_m3_hdr && font_on) ov_rgb = is_boss_conf ? 12'hF44 : 12'hFD0;
            else if (in_m3_sub && font_on) ov_rgb = is_boss_conf ? 12'hFFF : 12'h2EF;
            else if (in_m3_ftr && font_on) ov_rgb = 12'hCCC;
            else if (in_m3_b0) begin
                if (pixel_x <= 10'd181 || pixel_x >= 10'd458 || pixel_y <= 10'd165 || pixel_y >= 10'd208)
                    ov_rgb = (evo_sel == 2'd0) ? 12'hFD0 : 12'h556;
                else if (in_m3_t0 && font_on)
                    ov_rgb = (evo_sel == 2'd0) ? (is_boss_conf ? 12'hF44 : 12'hFF2) : 12'hDDD;
                else
                    ov_rgb = (evo_sel == 2'd0) ? (is_boss_conf ? 12'h311 : 12'h224) : 12'h112;
            end else if (in_m3_b1) begin
                if (pixel_x <= 10'd181 || pixel_x >= 10'd458 || pixel_y <= 10'd221 || pixel_y >= 10'd264)
                    ov_rgb = (evo_sel == 2'd1) ? 12'hFD0 : 12'h556;
                else if (in_m3_t1 && font_on)
                    ov_rgb = (evo_sel == 2'd1) ? 12'hFF2 : 12'hDDD;
                else
                    ov_rgb = (evo_sel == 2'd1) ? 12'h224 : 12'h112;
            end else if (in_m3_b2) begin
                if (pixel_x <= 10'd181 || pixel_x >= 10'd458 || pixel_y <= 10'd277 || pixel_y >= 10'd320)
                    ov_rgb = (evo_sel == 2'd2) ? 12'hFD0 : 12'h556;
                else if (in_m3_t2 && font_on)
                    ov_rgb = (evo_sel == 2'd2) ? 12'hFF2 : ((game_state==S_NPC_MENU && player_class!=2'd1) ? 12'h556 : 12'hDDD);
                else
                    ov_rgb = (evo_sel == 2'd2) ? 12'h224 : 12'h112;
            end else
                ov_rgb = 12'h112;
        end
    end

endmodule
