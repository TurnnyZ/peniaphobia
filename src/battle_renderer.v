`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: battle_renderer
// Description: Full-screen 640x480 Turn-Based Battle renderer:
//              - Player & Enemy Sprites (Punk, Scrapper, City, Cop/SWAT, Sia Noo, Mafia)
//              - HP & SP bars + AMBUSH! / CHARGE! / RAGE! / STUN! badges
//              - 2x2 Menu showing actual Skill Name + [B] ? Skill/Class Info popup
//              - Timing bars: HIT, named SKILL, smaller DODGE/BLOCK, FLEE
//////////////////////////////////////////////////////////////////////////////////

module battle_renderer (
    input  wire        clk,
    input  wire        rom_tick,
    input  wire [9:0]  pixel_x,
    input  wire [9:0]  pixel_y,
    // Player & Enemy stats
    input  wire [6:0]  player_hp,
    input  wire [6:0]  player_max_hp,
    input  wire [1:0]  player_class,
    input  wire [2:0]  super_class,
    input  wire [3:0]  battle_sp,
    input  wire [3:0]  inv_bread,
    input  wire [3:0]  inv_soap,
    input  wire [3:0]  inv_smoke,
    input  wire [3:0]  inv_energy,
    input  wire [3:0]  inv_syringe,
    input  wire [7:0]  enemy_hp,
    input  wire [7:0]  enemy_max_hp,
    input  wire [2:0]  cur_enemy_id,
    input  wire [2:0]  wanted_level,
    // Battle FSM state
    input  wire [3:0]  b_state,
    input  wire        b_info_open,
    input  wire [1:0]  b_menu_sel,
    input  wire [2:0]  b_item_sel,
    input  wire [2:0]  syringe_cd,
    input  wire [7:0]  b_target,
    input  wire [7:0]  b_cursor,
    input  wire [8:0]  b_timer,
    input  wire [6:0]  b_crit_half,
    input  wire [6:0]  b_hit_half,
    input  wire [6:0]  b_dodge_half,
    input  wire [6:0]  b_flee_half,
    input  wire [3:0]  b_msg,
    input  wire [6:0]  b_last_dmg,
    input  wire [6:0]  reward_gold,
    input  wire        enemy_enraged,
    input  wire        enemy_charging,
    input  wire        enemy_stunned,
    input  wire        is_ambush,
    input  wire [1:0]  enemy_hits_left,
    input  wire [1:0]  enemy_max_hits,
    input  wire        boss_defeated,
    input  wire [1:0]  anim_tick,
    output reg  [11:0] battle_rgb
);

    localparam [3:0] B_MENU      = 4'd1,
                     B_ATK_BAR   = 4'd2,
                     B_ATK_RES   = 4'd3,
                     B_FLEE_BAR  = 4'd4,
                     B_FLEE_RES  = 4'd5,
                     B_DODGE_BAR = 4'd6,
                     B_ENEMY_RES = 4'd7,
                     B_WIN       = 4'd8,
                     B_ESCAPED   = 4'd9,
                     B_LOSE      = 4'd10,
                     B_SKILL_BAR = 4'd11,
                     B_ITEM_MENU = 4'd12;

    localparam [3:0] MSG_NONE    = 4'd0,
                     MSG_HIT     = 4'd1,
                     MSG_CRIT    = 4'd2,
                     MSG_MISS    = 4'd3,
                     MSG_DODGE   = 4'd4,
                     MSG_OUCH    = 4'd5,
                     MSG_FAIL    = 4'd6,
                     MSG_LUCKY   = 4'd7,
                     MSG_PARRY   = 4'd8,
                     MSG_STUN    = 4'd9,
                     MSG_STEAL   = 4'd10,
                     MSG_HEAL    = 4'd11,
                     MSG_ALT     = 4'd12, // B_WIN: YIELD! (Yakuza)
                     MSG_CHARGE  = 4'd13,
                     MSG_NO_SP   = 4'd14,
                     MSG_NO_FLEE = 4'd15;

    localparam [5:0] CH_A     = 6'd10, CH_B     = 6'd11, CH_C     = 6'd12, CH_D     = 6'd13,
                     CH_E     = 6'd14, CH_F     = 6'd15, CH_G     = 6'd16, CH_H     = 6'd17,
                     CH_I     = 6'd18, CH_K     = 6'd20, CH_L     = 6'd21, CH_M     = 6'd22,
                     CH_N     = 6'd23, CH_O     = 6'd24, CH_P     = 6'd25, CH_Q     = 6'd26,
                     CH_R     = 6'd27, CH_S     = 6'd28, CH_T     = 6'd29, CH_U     = 6'd30,
                     CH_V     = 6'd31, CH_W     = 6'd32, CH_X     = 6'd33, CH_Y     = 6'd34,
                     CH_Z     = 6'd35,
                     CH_PLUS  = 6'd36, CH_DLR   = 6'd37, CH_EXCL  = 6'd38,
                     CH_LBRK  = 6'd39, CH_RBRK  = 6'd40, CH_SLASH = 6'd43,
                     CH_COLON = 6'd44, CH_MINUS = 6'd45, CH_PCT   = 6'd47,
                     CH_DOT   = 6'd48, CH_QMARK = 6'd49, CH_SPACE = 6'd63;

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

    // Map (player_class, super_class) to active Skill 6-char helper
    function [5:0] skill_char;
        input [1:0] p_cls;
        input [2:0] s_cls;
        input [2:0] idx;
        begin
            case (s_cls)
                3'd1: case (idx) 3'd0:skill_char=CH_S;3'd1:skill_char=CH_H;3'd2:skill_char=CH_A;3'd3:skill_char=CH_D;3'd4:skill_char=CH_O;3'd5:skill_char=CH_W;default:skill_char=CH_SPACE; endcase // SHADOW
                3'd2: case (idx) 3'd0:skill_char=CH_S;3'd1:skill_char=CH_T;3'd2:skill_char=CH_E;3'd3:skill_char=CH_A;3'd4:skill_char=CH_L;3'd5:skill_char=CH_EXCL;default:skill_char=CH_SPACE; endcase // STEAL!
                3'd3: case (idx) 3'd0:skill_char=CH_S;3'd1:skill_char=CH_E;3'd2:skill_char=CH_I;3'd3:skill_char=CH_K;3'd4:skill_char=CH_E;3'd5:skill_char=CH_N;default:skill_char=CH_SPACE; endcase // SEIKEN
                3'd4: case (idx) 3'd0:skill_char=CH_DLR;3'd1:skill_char=CH_T;3'd2:skill_char=CH_H;3'd3:skill_char=CH_R;3'd4:skill_char=CH_O;3'd5:skill_char=CH_W;default:skill_char=CH_SPACE; endcase // $THROW
                default: begin
                    case (p_cls)
                        2'd1: case (idx) 3'd0:skill_char=CH_S;3'd1:skill_char=CH_N;3'd2:skill_char=CH_A;3'd3:skill_char=CH_T;3'd4:skill_char=CH_C;3'd5:skill_char=CH_H;default:skill_char=CH_SPACE; endcase // SNATCH
                        2'd2: case (idx) 3'd0:skill_char=CH_S;3'd1:skill_char=CH_M;3'd2:skill_char=CH_A;3'd3:skill_char=CH_S;3'd4:skill_char=CH_H;default:skill_char=CH_SPACE; endcase // SMASH
                        default: case (idx) 3'd0:skill_char=CH_P;3'd1:skill_char=CH_I;3'd2:skill_char=CH_E;3'd3:skill_char=CH_R;3'd4:skill_char=CH_C;3'd5:skill_char=CH_E;default:skill_char=CH_SPACE; endcase // PIERCE
                    endcase
                end
            endcase
        end
    endfunction

    wire [3:0] p_hp_t   = dec_tens(player_hp);
    wire [3:0] p_hp_o   = player_hp - (p_hp_t * 4'd10);
    wire [3:0] p_mhp_t  = dec_tens(player_max_hp);
    wire [3:0] p_mhp_o  = player_max_hp - (p_mhp_t * 4'd10);

    wire [3:0] e_hp_h   = (enemy_hp >= 8'd200) ? 4'd2 : (enemy_hp >= 8'd100) ? 4'd1 : 4'd0;
    wire [6:0] e_hp_rem = (enemy_hp >= 8'd200) ? (enemy_hp - 8'd200) : (enemy_hp >= 8'd100) ? (enemy_hp - 8'd100) : enemy_hp[6:0];
    wire [3:0] e_hp_t   = dec_tens(e_hp_rem);
    wire [3:0] e_hp_o   = e_hp_rem - (e_hp_t * 4'd10);

    wire [3:0] e_mhp_h   = (enemy_max_hp >= 8'd200) ? 4'd2 : (enemy_max_hp >= 8'd100) ? 4'd1 : 4'd0;
    wire [6:0] e_mhp_rem = (enemy_max_hp >= 8'd200) ? (enemy_max_hp - 8'd200) : (enemy_max_hp >= 8'd100) ? (enemy_max_hp - 8'd100) : enemy_max_hp[6:0];
    wire [3:0] e_mhp_t   = dec_tens(e_mhp_rem);
    wire [3:0] e_mhp_o   = e_mhp_rem - (e_mhp_t * 4'd10);

    wire [3:0] gold_h   = (reward_gold >= 7'd100) ? 4'd1 : 4'd0;
    wire [6:0] gold_rem = (reward_gold >= 7'd100) ? (reward_gold - 7'd100) : reward_gold;
    wire [3:0] gold_t   = dec_tens(gold_rem);
    wire [3:0] gold_o   = gold_rem - (gold_t * 4'd10);

    wire [3:0] sp_t = (battle_sp >= 4'd10) ? 4'd1 : 4'd0;
    wire [3:0] sp_o = (battle_sp >= 4'd10) ? 4'd0 : battle_sp;

    wire is_swat = (cur_enemy_id == 3'd3) && (wanted_level >= 3'd5);

    // -------------------------------------------------------------------------
    // 1. 4x Player (by Class) & Enemy Sprites (96 x 128)
    // -------------------------------------------------------------------------
    wire in_p_spr = (pixel_x >= 10'd96)  && (pixel_x <= 10'd191) &&
                    (pixel_y >= 10'd136) && (pixel_y <= 10'd263);
    wire in_e_spr = (pixel_x >= 10'd448) && (pixel_x <= 10'd543) &&
                    (pixel_y >= 10'd136) && (pixel_y <= 10'd263);

    wire [3:0] player_spr_id = boss_defeated          ? 4'd13 :
                               (super_class != 3'd0)  ? (4'd8 + {1'b0, super_class}) :
                               (player_class == 2'd0) ? 4'd0 :
                               (player_class == 2'd1) ? 4'd1 : 4'd2;

    wire [3:0] enemy_spr_id  = (cur_enemy_id == 3'd0) ? 4'd3 :
                               (cur_enemy_id == 3'd1) ? 4'd4 :
                               (cur_enemy_id == 3'd2) ? 4'd2 :
                               (cur_enemy_id == 3'd3) ? 4'd5 :
                               (cur_enemy_id == 3'd5) ? 4'd8 :
                               (cur_enemy_id == 3'd6) ? 4'd14 : 4'd7;

    wire [9:0] spr_dx = in_p_spr ? (pixel_x - 10'd96) : (pixel_x - 10'd448);
    wire [9:0] spr_dy = pixel_y - 10'd136;

    wire        spr_opaque;
    wire [11:0] spr_rgb;
    player_sprite b_spr_inst (
        .clk(clk), .en(rom_tick),
        .class_id(in_p_spr ? player_spr_id : enemy_spr_id),
        .sx((in_p_spr || in_e_spr) ? spr_dx[6:2] : 5'd0),
        .sy((in_p_spr || in_e_spr) ? spr_dy[6:2] : 5'd0),
        .face_left(in_e_spr),
        .walk_frame(in_p_spr ? {1'b0, anim_tick[0]} : {1'b0, ~anim_tick[0]}),
        .opaque(spr_opaque),
        .rgb(spr_rgb)
    );

    // -------------------------------------------------------------------------
    // 2. Font ROM & Bounding Boxes
    // -------------------------------------------------------------------------
    reg  [5:0] font_char;
    reg  [2:0] font_row;
    reg  [2:0] font_col;
    wire [4:0] font_row_bits;

    pixel_font b_font_inst (
        .clk(clk), .en(rom_tick),
        .char_code(font_char),
        .row(font_row),
        .row_bits(font_row_bits)
    );

    wire font_on = (font_col <= 3'd4) ? font_row_bits[3'd4 - font_col] : 1'b0;

    wire in_p_lbl     = (pixel_x >= 10'd91)  && (pixel_x <= 10'd196) && (pixel_y >= 10'd74)  && (pixel_y <= 10'd87);
    wire in_sp_lbl    = (pixel_x >= 10'd213) && (pixel_x <= 10'd270) && (pixel_y >= 10'd114) && (pixel_y <= 10'd127);
    wire in_e_lbl     = (pixel_x >= 10'd401) && (pixel_x <= 10'd578) && (pixel_y >= 10'd74)  && (pixel_y <= 10'd87);

    wire show_ambush  = is_ambush && (b_state == B_DODGE_BAR || b_state == B_ENEMY_RES);
    wire in_amb_box   = show_ambush && (pixel_x >= 10'd185) && (pixel_x <= 10'd278) && (pixel_y >= 10'd42) && (pixel_y <= 10'd63);
    wire in_amb_txt   = show_ambush && (pixel_x >= 10'd191) && (pixel_x <= 10'd272) && (pixel_y >= 10'd46) && (pixel_y <= 10'd59);
    wire in_chg_box   = enemy_charging && (pixel_x >= 10'd362) && (pixel_x <= 10'd455) && (pixel_y >= 10'd42) && (pixel_y <= 10'd63);
    wire in_chg_txt   = enemy_charging && (pixel_x >= 10'd368) && (pixel_x <= 10'd449) && (pixel_y >= 10'd46) && (pixel_y <= 10'd59);
    wire in_rage_box  = enemy_enraged && (pixel_x >= 10'd460) && (pixel_x <= 10'd529) && (pixel_y >= 10'd42) && (pixel_y <= 10'd63);
    wire in_rage_txt  = enemy_enraged && (pixel_x >= 10'd466) && (pixel_x <= 10'd523) && (pixel_y >= 10'd46) && (pixel_y <= 10'd59);
    wire in_stun_box  = enemy_stunned && (pixel_x >= 10'd534) && (pixel_x <= 10'd603) && (pixel_y >= 10'd42) && (pixel_y <= 10'd63);
    wire in_stun_txt  = enemy_stunned && (pixel_x >= 10'd540) && (pixel_x <= 10'd597) && (pixel_y >= 10'd46) && (pixel_y <= 10'd59);

    // 2x2 Command Menu text boxes (hidden while b_info_open is visible)
    wire show_menu    = (b_state == B_MENU) && !b_info_open;
    wire show_b_info  = (b_state == B_MENU) && b_info_open;
    wire in_btn_atk_t = show_menu && (pixel_x >= 10'd165) && (pixel_x <= 10'd234) && (pixel_y >= 10'd344) && (pixel_y <= 10'd357);
    wire in_btn_skl_t = show_menu && (pixel_x >= 10'd405) && (pixel_x <= 10'd474) && (pixel_y >= 10'd344) && (pixel_y <= 10'd357);
    wire in_btn_itm_t = show_menu && (pixel_x >= 10'd177) && (pixel_x <= 10'd222) && (pixel_y >= 10'd400) && (pixel_y <= 10'd413);
    wire in_btn_fle_t = show_menu && (pixel_x >= 10'd417) && (pixel_x <= 10'd462) && (pixel_y >= 10'd400) && (pixel_y <= 10'd413);
    wire in_menu_hint = show_menu && (pixel_x >= 10'd207) && (pixel_x <= 10'd432) && (pixel_y >= 10'd440) && (pixel_y <= 10'd453);

    // [B] ? Skill & Class Info Popup lines
    wire in_bi_hdr    = show_b_info && (pixel_x >= 10'd176) && (pixel_x <= 10'd461) && (pixel_y >= 10'd326) && (pixel_y <= 10'd339);
    wire in_bi_skl    = show_b_info && (pixel_x >= 10'd140) && (pixel_x <= 10'd497) && (pixel_y >= 10'd358) && (pixel_y <= 10'd371);
    wire in_bi_pas    = show_b_info && (pixel_x >= 10'd140) && (pixel_x <= 10'd497) && (pixel_y >= 10'd388) && (pixel_y <= 10'd401);
    wire in_bi_ftr    = show_b_info && (pixel_x >= 10'd213) && (pixel_x <= 10'd426) && (pixel_y >= 10'd428) && (pixel_y <= 10'd441);

    // 5-Item Menu boxes, text & description line
    wire in_itm_box0  = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd70)  && (pixel_x <= 10'd165) && (pixel_y >= 10'd326) && (pixel_y <= 10'd393);
    wire in_itm_box1  = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd171) && (pixel_x <= 10'd266) && (pixel_y >= 10'd326) && (pixel_y <= 10'd393);
    wire in_itm_box2  = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd272) && (pixel_x <= 10'd367) && (pixel_y >= 10'd326) && (pixel_y <= 10'd393);
    wire in_itm_box3  = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd373) && (pixel_x <= 10'd468) && (pixel_y >= 10'd326) && (pixel_y <= 10'd393);
    wire in_itm_box4  = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd474) && (pixel_x <= 10'd569) && (pixel_y >= 10'd326) && (pixel_y <= 10'd393);
    wire in_itm_t0    = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd77)  && (pixel_x <= 10'd158) && (pixel_y >= 10'd344) && (pixel_y <= 10'd357);
    wire in_itm_t1    = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd178) && (pixel_x <= 10'd259) && (pixel_y >= 10'd344) && (pixel_y <= 10'd357);
    wire in_itm_t2    = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd279) && (pixel_x <= 10'd360) && (pixel_y >= 10'd344) && (pixel_y <= 10'd357);
    wire in_itm_t3    = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd380) && (pixel_x <= 10'd461) && (pixel_y >= 10'd344) && (pixel_y <= 10'd357);
    wire in_itm_t4    = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd481) && (pixel_x <= 10'd562) && (pixel_y >= 10'd344) && (pixel_y <= 10'd357);
    wire in_itm_cd4   = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd493) && (pixel_x <= 10'd550) && (pixel_y >= 10'd368) && (pixel_y <= 10'd381);
    wire in_itm_desc  = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd129) && (pixel_x <= 10'd510) && (pixel_y >= 10'd404) && (pixel_y <= 10'd417);
    wire in_itm_hint  = (b_state == B_ITEM_MENU) && (pixel_x >= 10'd213) && (pixel_x <= 10'd426) && (pixel_y >= 10'd432) && (pixel_y <= 10'd445);

    wire is_bar_state = (b_state == B_ATK_BAR) || (b_state == B_SKILL_BAR) || (b_state == B_FLEE_BAR) || (b_state == B_DODGE_BAR);
    wire in_bar_prmpt = is_bar_state && (pixel_x >= 10'd243) && (pixel_x <= 10'd396) && (pixel_y >= 10'd328) && (pixel_y <= 10'd341);

    wire is_4x_msg    = ((b_state == B_ATK_RES || b_state == B_FLEE_RES || b_state == B_ENEMY_RES) &&
                         (b_msg == MSG_HIT   || b_msg == MSG_MISS  || b_msg == MSG_DODGE ||
                          b_msg == MSG_OUCH  || b_msg == MSG_FAIL  || b_msg == MSG_LUCKY ||
                          b_msg == MSG_PARRY || b_msg == MSG_STUN  || b_msg == MSG_STEAL ||
                          b_msg == MSG_HEAL  || b_msg == MSG_ALT)) ||
                        (b_state == B_WIN);
    wire in_4x_msg    = is_4x_msg && (pixel_x >= 10'd250) && (pixel_x <= 10'd389) && (pixel_y >= 10'd368) && (pixel_y <= 10'd395);

    wire is_2x_msg    = ((b_state == B_ATK_RES || b_state == B_ENEMY_RES) &&
                         (b_msg == MSG_CRIT || b_msg == MSG_CHARGE || b_msg == MSG_NO_SP || b_msg == MSG_NO_FLEE)) ||
                        (b_state == B_ESCAPED) || (b_state == B_LOSE);
    wire in_2x_msg    = is_2x_msg && (pixel_x >= 10'd267) && (pixel_x <= 10'd372) && (pixel_y >= 10'd376) && (pixel_y <= 10'd389);

    wire in_win_gold  = (b_state == B_WIN) && (pixel_x >= 10'd291) && (pixel_x <= 10'd348) && (pixel_y >= 10'd412) && (pixel_y <= 10'd425);

    reg        txt_gold;
    reg [9:0]  tx_off, ty_off;
    integer    ci;
    reg [1:0]  dodge_num;

    always @(*) begin
        font_char = CH_SPACE;
        font_row  = 3'd0;
        font_col  = 3'd7;
        txt_gold  = 1'b0;
        tx_off    = 10'd0;
        ty_off    = 10'd0;
        dodge_num = (enemy_max_hits >= enemy_hits_left) ? (enemy_max_hits - enemy_hits_left + 2'd1) : 2'd1;

        if (in_amb_txt) begin
            tx_off = pixel_x - 10'd191; ty_off = pixel_y - 10'd46; font_row = ty_off[3:1];
            for (ci = 0; ci < 7; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_A; 1: font_char=CH_M; 2: font_char=CH_B; 3: font_char=CH_U; 4: font_char=CH_S; 5: font_char=CH_H; 6: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase
            end
        end else if (in_chg_txt) begin
            tx_off = pixel_x - 10'd368; ty_off = pixel_y - 10'd46; font_row = ty_off[3:1];
            for (ci = 0; ci < 7; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_C; 1: font_char=CH_H; 2: font_char=CH_A; 3: font_char=CH_R; 4: font_char=CH_G; 5: font_char=CH_E; 6: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase
            end
        end else if (in_rage_txt) begin
            tx_off = pixel_x - 10'd466; ty_off = pixel_y - 10'd46; font_row = ty_off[3:1];
            for (ci = 0; ci < 5; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_R; 1: font_char=CH_A; 2: font_char=CH_G; 3: font_char=CH_E; 4: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase
            end
        end else if (in_stun_txt) begin
            tx_off = pixel_x - 10'd540; ty_off = pixel_y - 10'd46; font_row = ty_off[3:1];
            for (ci = 0; ci < 5; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_S; 1: font_char=CH_T; 2: font_char=CH_U; 3: font_char=CH_N; 4: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase
            end
        end else if (in_p_lbl) begin
            tx_off = pixel_x - 10'd91; ty_off = pixel_y - 10'd74; font_row = ty_off[3:1];
            for (ci = 0; ci < 9; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci)
                    0: font_char=CH_Y; 1: font_char=CH_O; 2: font_char=CH_U;
                    4: font_char=(p_hp_t==4'd0)?CH_SPACE:{2'd0,p_hp_t}; 5: font_char={2'd0,p_hp_o};
                    6: font_char=CH_SLASH;
                    7: font_char={2'd0,p_mhp_t}; 8: font_char={2'd0,p_mhp_o};
                    default: font_char=CH_SPACE;
                endcase
            end
        end else if (in_sp_lbl) begin
            tx_off = pixel_x - 10'd213; ty_off = pixel_y - 10'd114; font_row = ty_off[3:1];
            for (ci = 0; ci < 5; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci)
                    0: font_char=CH_S; 1: font_char=CH_P; 2: font_char=CH_COLON;
                    3: font_char=(sp_t==4'd0)?CH_SPACE:{2'd0,sp_t}; 4: font_char={2'd0,sp_o};
                    default: font_char=CH_SPACE;
                endcase
            end
        end else if (in_e_lbl) begin
            tx_off = pixel_x - 10'd401; ty_off = pixel_y - 10'd74; font_row = ty_off[3:1];
            for (ci = 0; ci < 15; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci)
                    0: font_char=(cur_enemy_id==3'd0)?CH_P:(cur_enemy_id==3'd1)?CH_S:(cur_enemy_id==3'd2)?CH_T:(cur_enemy_id==3'd3)?(is_swat?CH_S:CH_C):(cur_enemy_id==3'd5)?CH_M:(cur_enemy_id==3'd6)?CH_G:CH_S;
                    1: font_char=(cur_enemy_id==3'd0)?CH_U:(cur_enemy_id==3'd1)?CH_C:(cur_enemy_id==3'd2)?CH_H:(cur_enemy_id==3'd3)?(is_swat?CH_W:CH_O):(cur_enemy_id==3'd5)?CH_A:(cur_enemy_id==3'd6)?CH_A:CH_I;
                    2: font_char=(cur_enemy_id==3'd0)?CH_N:(cur_enemy_id==3'd1)?CH_R:(cur_enemy_id==3'd2)?CH_U:(cur_enemy_id==3'd3)?(is_swat?CH_A:CH_P):(cur_enemy_id==3'd5)?CH_F:(cur_enemy_id==3'd6)?CH_N:CH_A;
                    3: font_char=(cur_enemy_id==3'd0)?CH_K:(cur_enemy_id==3'd1)?CH_P:(cur_enemy_id==3'd2)?CH_G:(cur_enemy_id==3'd3)?(is_swat?CH_T:CH_SPACE):(cur_enemy_id==3'd5)?CH_I:(cur_enemy_id==3'd6)?CH_G:CH_SPACE;
                    4: font_char=(cur_enemy_id==3'd5)?CH_A:(cur_enemy_id==3'd6)?CH_S:(cur_enemy_id==3'd4)?CH_N:CH_SPACE;
                    5: font_char=(cur_enemy_id==3'd6)?CH_T:(cur_enemy_id==3'd4)?CH_O:CH_SPACE;
                    6: font_char=(cur_enemy_id==3'd6)?CH_R:(cur_enemy_id==3'd4)?CH_O:CH_SPACE;
                    8: font_char=(e_hp_h==4'd0)?CH_SPACE:{2'd0,e_hp_h};
                    9: font_char=(e_hp_h==4'd0&&e_hp_t==4'd0)?CH_SPACE:{2'd0,e_hp_t};
                    10: font_char={2'd0,e_hp_o};
                    11: font_char=CH_SLASH;
                    12: font_char=(e_mhp_h==4'd0)?CH_SPACE:{2'd0,e_mhp_h};
                    13: font_char=(e_mhp_h==4'd0&&e_mhp_t==4'd0)?CH_SPACE:{2'd0,e_mhp_t};
                    14: font_char={2'd0,e_mhp_o};
                    default: font_char=CH_SPACE;
                endcase
            end
        end else if (in_btn_atk_t) begin
            tx_off = pixel_x - 10'd165; ty_off = pixel_y - 10'd344; font_row = ty_off[3:1];
            for (ci = 0; ci < 6; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_A; 1: font_char=CH_T; 2: font_char=CH_T; 3: font_char=CH_A; 4: font_char=CH_C; 5: font_char=CH_K; default: font_char=CH_SPACE; endcase
            end
        end else if (in_btn_skl_t) begin
            tx_off = pixel_x - 10'd405; ty_off = pixel_y - 10'd344; font_row = ty_off[3:1];
            for (ci = 0; ci < 6; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                font_char = skill_char(player_class, super_class, ci[2:0]);
            end
        end else if (in_btn_itm_t) begin
            tx_off = pixel_x - 10'd177; ty_off = pixel_y - 10'd400; font_row = ty_off[3:1];
            for (ci = 0; ci < 4; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_I; 1: font_char=CH_T; 2: font_char=CH_E; 3: font_char=CH_M; default: font_char=CH_SPACE; endcase
            end
        end else if (in_btn_fle_t) begin
            tx_off = pixel_x - 10'd417; ty_off = pixel_y - 10'd400; font_row = ty_off[3:1];
            for (ci = 0; ci < 4; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_F; 1: font_char=CH_L; 2: font_char=CH_E; 3: font_char=CH_E; default: font_char=CH_SPACE; endcase
            end
        end else if (in_menu_hint) begin
            tx_off = pixel_x - 10'd207; ty_off = pixel_y - 10'd440; font_row = ty_off[3:1];
            for (ci = 0; ci < 19; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci)
                    0: begin font_char=CH_LBRK; txt_gold=1'b1; end
                    1: begin font_char=CH_A;    txt_gold=1'b1; end
                    2: begin font_char=CH_RBRK; txt_gold=1'b1; end
                    3: font_char=CH_COLON; 4: font_char=CH_O; 5: font_char=CH_K;
                    8: begin font_char=CH_LBRK; txt_gold=1'b1; end
                    9: begin font_char=CH_B;    txt_gold=1'b1; end
                    10: begin font_char=CH_RBRK; txt_gold=1'b1; end
                    11: font_char=CH_COLON;
                    12: begin font_char=CH_QMARK; txt_gold=1'b1; end
                    14: font_char=CH_S; 15: font_char=CH_K; 16: font_char=CH_I; 17: font_char=CH_L; 18: font_char=CH_L;
                    default: font_char=CH_SPACE;
                endcase
            end
        end else if (in_bi_hdr) begin
            tx_off = pixel_x - 10'd176; ty_off = pixel_y - 10'd326; font_row = ty_off[3:1];
            for (ci = 0; ci < 24; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (ci >= 12 && ci <= 17)
                    font_char = skill_char(player_class, super_class, ci - 12);
                else if (ci == 10) font_char = CH_MINUS;
                else if (ci == 20) font_char = (super_class == 3'd4) ? 6'd5 : (super_class == 3'd3) ? 6'd4 : 6'd3;
                else if (ci == 21) font_char = CH_S;
                else if (ci == 22) font_char = CH_P;
                else if (ci <= 8) begin
                    case (super_class)
                        3'd1: case (ci) 0:font_char=CH_P;1:font_char=CH_H;2:font_char=CH_A;3:font_char=CH_N;4:font_char=CH_T;5:font_char=CH_O;6:font_char=CH_M;default:font_char=CH_SPACE; endcase
                        3'd2: case (ci) 0:font_char=CH_S;1:font_char=CH_H;2:font_char=CH_O;3:font_char=CH_P;4:font_char=CH_L;5:font_char=CH_I;6:font_char=CH_F;7:font_char=CH_T;default:font_char=CH_SPACE; endcase
                        3'd3: case (ci) 0:font_char=CH_Y;1:font_char=CH_A;2:font_char=CH_K;3:font_char=CH_U;4:font_char=CH_Z;5:font_char=CH_A;default:font_char=CH_SPACE; endcase
                        3'd4: case (ci) 0:font_char=CH_T;1:font_char=CH_Y;2:font_char=CH_C;3:font_char=CH_O;4:font_char=CH_O;5:font_char=CH_N;default:font_char=CH_SPACE; endcase
                        default: case (player_class)
                            2'd1: case (ci) 0:font_char=CH_T;1:font_char=CH_H;2:font_char=CH_I;3:font_char=CH_E;4:font_char=CH_F;default:font_char=CH_SPACE; endcase
                            2'd2: case (ci) 0:font_char=CH_T;1:font_char=CH_H;2:font_char=CH_U;3:font_char=CH_G;default:font_char=CH_SPACE; endcase
                            default: case (ci) 0:font_char=CH_B;1:font_char=CH_E;2:font_char=CH_G;3:font_char=CH_G;4:font_char=CH_A;5:font_char=CH_R;default:font_char=CH_SPACE; endcase
                        endcase
                    endcase
                end
            end
        end else if (in_bi_skl) begin
            tx_off = pixel_x - 10'd140; ty_off = pixel_y - 10'd358; font_row = ty_off[3:1];
            for (ci = 0; ci < 30; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (super_class)
                    3'd1: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;3:font_char=CH_COLON;5:font_char=6'd2;6:font_char=CH_DOT;7:font_char=6'd5;8:font_char=CH_X;10:font_char=CH_T;11:font_char=6'd1;13:font_char=CH_E;14:font_char=CH_L;15:font_char=CH_S;16:font_char=CH_E;18:font_char=6'd1;19:font_char=CH_DOT;20:font_char=6'd5;21:font_char=CH_X;23:font_char=CH_D;24:font_char=CH_M;25:font_char=CH_G;default:font_char=CH_SPACE; endcase
                    3'd2: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;3:font_char=CH_COLON;5:font_char=CH_A;6:font_char=CH_T;7:font_char=CH_K;8:font_char=CH_PLUS;9:font_char=CH_S;10:font_char=CH_P;11:font_char=CH_D;13:font_char=CH_PLUS;14:font_char=CH_DLR;16:font_char=6'd3;17:font_char=6'd0;18:font_char=CH_PCT;20:font_char=CH_S;21:font_char=CH_T;22:font_char=CH_U;23:font_char=CH_N;default:font_char=CH_SPACE; endcase
                    3'd3: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;3:font_char=CH_COLON;5:font_char=6'd1;6:font_char=CH_DOT;7:font_char=6'd7;8:font_char=6'd5;9:font_char=CH_X;11:font_char=CH_D;12:font_char=CH_M;13:font_char=CH_G;15:font_char=6'd5;16:font_char=6'd0;17:font_char=CH_PCT;19:font_char=CH_C;20:font_char=CH_R;21:font_char=CH_I;22:font_char=CH_T;default:font_char=CH_SPACE; endcase
                    3'd4: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;3:font_char=CH_COLON;5:font_char=6'd1;6:font_char=CH_DOT;7:font_char=6'd5;8:font_char=CH_X;10:font_char=CH_D;11:font_char=CH_M;12:font_char=CH_G;14:font_char=CH_PLUS;16:font_char=6'd2;17:font_char=CH_T;19:font_char=CH_S;20:font_char=CH_T;21:font_char=CH_U;22:font_char=CH_N;default:font_char=CH_SPACE; endcase
                    default: case (player_class)
                        2'd1: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;3:font_char=CH_COLON;5:font_char=CH_A;6:font_char=CH_T;7:font_char=CH_K;8:font_char=CH_PLUS;9:font_char=CH_S;10:font_char=CH_P;11:font_char=CH_D;13:font_char=CH_S;14:font_char=CH_T;15:font_char=CH_E;16:font_char=CH_A;17:font_char=CH_L;19:font_char=CH_DLR;default:font_char=CH_SPACE; endcase
                        2'd2: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;3:font_char=CH_COLON;5:font_char=6'd1;6:font_char=CH_DOT;7:font_char=6'd5;8:font_char=CH_X;9:font_char=CH_PLUS;10:font_char=CH_D;11:font_char=CH_E;12:font_char=CH_F;14:font_char=CH_PLUS;16:font_char=6'd1;17:font_char=CH_T;19:font_char=CH_S;20:font_char=CH_T;21:font_char=CH_U;22:font_char=CH_N;default:font_char=CH_SPACE; endcase
                        default: case (ci) 0:font_char=CH_S;1:font_char=CH_K;2:font_char=CH_L;3:font_char=CH_COLON;5:font_char=CH_A;6:font_char=CH_T;7:font_char=CH_K;8:font_char=CH_PLUS;9:font_char=6'd2;11:font_char=CH_I;12:font_char=CH_G;13:font_char=CH_N;14:font_char=CH_O;15:font_char=CH_R;16:font_char=CH_E;18:font_char=CH_D;19:font_char=CH_E;20:font_char=CH_F;default:font_char=CH_SPACE; endcase
                    endcase
                endcase
            end
        end else if (in_bi_pas) begin
            tx_off = pixel_x - 10'd140; ty_off = pixel_y - 10'd388; font_row = ty_off[3:1];
            for (ci = 0; ci < 30; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (super_class)
                    3'd1: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=CH_COLON;5:font_char=CH_M;6:font_char=CH_A;7:font_char=CH_N;8:font_char=CH_S;9:font_char=CH_I;10:font_char=CH_O;11:font_char=CH_N;13:font_char=CH_PLUS;14:font_char=6'd5;15:font_char=6'd0;16:font_char=CH_PCT;18:font_char=CH_P;19:font_char=CH_E;20:font_char=CH_R;21:font_char=CH_F;default:font_char=CH_SPACE; endcase
                    3'd2: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=CH_COLON;5:font_char=CH_R;6:font_char=CH_O;7:font_char=CH_B;9:font_char=CH_S;10:font_char=CH_T;11:font_char=CH_O;12:font_char=CH_R;13:font_char=CH_E;15:font_char=CH_R;16:font_char=CH_U;17:font_char=CH_N;18:font_char=CH_PLUS;19:font_char=CH_PLUS;21:font_char=CH_S;22:font_char=CH_P;23:font_char=CH_D;24:font_char=CH_PLUS;25:font_char=6'd2;default:font_char=CH_SPACE; endcase
                    3'd3: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=CH_COLON;5:font_char=CH_M;6:font_char=CH_A;7:font_char=CH_F;8:font_char=CH_I;9:font_char=CH_A;11:font_char=CH_A;12:font_char=CH_L;13:font_char=CH_L;14:font_char=CH_E;15:font_char=CH_Y;17:font_char=6'd1;18:font_char=6'd0;19:font_char=CH_PCT;21:font_char=CH_Y;22:font_char=CH_I;23:font_char=CH_E;24:font_char=CH_L;25:font_char=CH_D;default:font_char=CH_SPACE; endcase
                    3'd4: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=CH_COLON;5:font_char=CH_PLUS;6:font_char=6'd5;7:font_char=CH_PCT;8:font_char=CH_SLASH;9:font_char=CH_M;10:font_char=CH_I;11:font_char=CH_N;13:font_char=CH_DLR;15:font_char=CH_C;16:font_char=CH_O;17:font_char=CH_R;18:font_char=CH_P;20:font_char=CH_PLUS;21:font_char=CH_DLR;22:font_char=6'd8;23:font_char=6'd0;default:font_char=CH_SPACE; endcase
                    default: case (player_class)
                        2'd1: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=CH_COLON;5:font_char=CH_S;6:font_char=CH_T;7:font_char=CH_E;8:font_char=CH_A;9:font_char=CH_L;11:font_char=CH_N;12:font_char=CH_P;13:font_char=CH_C;15:font_char=CH_PLUS;16:font_char=6'd2;18:font_char=CH_S;19:font_char=CH_P;20:font_char=CH_D;22:font_char=CH_S;23:font_char=CH_T;24:font_char=CH_L;25:font_char=CH_T;26:font_char=CH_H;default:font_char=CH_SPACE; endcase
                        2'd2: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=CH_COLON;5:font_char=CH_PLUS;6:font_char=6'd8;7:font_char=CH_H;8:font_char=CH_P;10:font_char=CH_PLUS;11:font_char=6'd2;12:font_char=CH_A;13:font_char=CH_T;14:font_char=CH_K;16:font_char=CH_PLUS;17:font_char=6'd1;18:font_char=CH_D;19:font_char=CH_E;20:font_char=CH_F;default:font_char=CH_SPACE; endcase
                        default: case (ci) 0:font_char=CH_P;1:font_char=CH_A;2:font_char=CH_S;3:font_char=CH_COLON;5:font_char=CH_E;6:font_char=CH_V;7:font_char=CH_O;8:font_char=CH_L;9:font_char=CH_V;10:font_char=CH_E;12:font_char=CH_A;13:font_char=CH_T;15:font_char=CH_L;16:font_char=CH_V;17:font_char=6'd5;19:font_char=CH_PLUS;21:font_char=CH_DLR;22:font_char=6'd5;23:font_char=6'd0;default:font_char=CH_SPACE; endcase
                    endcase
                endcase
            end
        end else if (in_bi_ftr) begin
            tx_off = pixel_x - 10'd213; ty_off = pixel_y - 10'd428; font_row = ty_off[3:1];
            for (ci = 0; ci < 18; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci)
                    0:begin font_char=CH_LBRK;txt_gold=1'b1; end 1:begin font_char=CH_A;txt_gold=1'b1; end 2:begin font_char=CH_RBRK;txt_gold=1'b1; end
                    3:font_char=CH_SLASH;
                    4:begin font_char=CH_LBRK;txt_gold=1'b1; end 5:begin font_char=CH_B;txt_gold=1'b1; end 6:begin font_char=CH_RBRK;txt_gold=1'b1; end
                    7:font_char=CH_COLON; 9:font_char=CH_C;10:font_char=CH_L;11:font_char=CH_O;12:font_char=CH_S;13:font_char=CH_E;
                    default:font_char=CH_SPACE;
                endcase
            end
        end else if (in_itm_t0) begin
            tx_off = pixel_x - 10'd77; ty_off = pixel_y - 10'd344; font_row = ty_off[3:1];
            for (ci = 0; ci < 7; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_B; 1: font_char=CH_R; 2: font_char=CH_E; 3: font_char=CH_A; 4: font_char=CH_D; 5: font_char=CH_X; 6: font_char={2'd0,inv_bread}; default: font_char=CH_SPACE; endcase
            end
        end else if (in_itm_t1) begin
            tx_off = pixel_x - 10'd178; ty_off = pixel_y - 10'd344; font_row = ty_off[3:1];
            for (ci = 0; ci < 7; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_S; 1: font_char=CH_O; 2: font_char=CH_A; 3: font_char=CH_P; 4: font_char=CH_SPACE; 5: font_char=CH_X; 6: font_char={2'd0,inv_soap}; default: font_char=CH_SPACE; endcase
            end
        end else if (in_itm_t2) begin
            tx_off = pixel_x - 10'd279; ty_off = pixel_y - 10'd344; font_row = ty_off[3:1];
            for (ci = 0; ci < 7; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_S; 1: font_char=CH_M; 2: font_char=CH_O; 3: font_char=CH_K; 4: font_char=CH_E; 5: font_char=CH_X; 6: font_char={2'd0,inv_smoke}; default: font_char=CH_SPACE; endcase
            end
        end else if (in_itm_t3) begin
            tx_off = pixel_x - 10'd380; ty_off = pixel_y - 10'd344; font_row = ty_off[3:1];
            for (ci = 0; ci < 7; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_E; 1: font_char=CH_N; 2: font_char=CH_R; 3: font_char=CH_G; 4: font_char=CH_Y; 5: font_char=CH_X; 6: font_char={2'd0,inv_energy}; default: font_char=CH_SPACE; endcase
            end
        end else if (in_itm_t4) begin
            tx_off = pixel_x - 10'd481; ty_off = pixel_y - 10'd344; font_row = ty_off[3:1];
            for (ci = 0; ci < 7; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci) 0: font_char=CH_S; 1: font_char=CH_Y; 2: font_char=CH_R; 3: font_char=CH_N; 4: font_char=CH_G; 5: font_char=CH_X; 6: font_char={2'd0,inv_syringe}; default: font_char=CH_SPACE; endcase
            end
        end else if (in_itm_cd4) begin
            tx_off = pixel_x - 10'd493; ty_off = pixel_y - 10'd368; font_row = ty_off[3:1];
            for (ci = 0; ci < 5; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if (syringe_cd > 3'd0)
                    case (ci) 0:font_char=CH_C; 1:font_char=CH_D; 2:font_char=CH_COLON; 3:font_char={3'd0,syringe_cd}; 4:font_char=CH_T; default:font_char=CH_SPACE; endcase
                else
                    case (ci) 0:font_char=CH_R; 1:font_char=CH_E; 2:font_char=CH_A; 3:font_char=CH_D; 4:font_char=CH_Y; default:font_char=CH_SPACE; endcase
            end
        end else if (in_itm_desc) begin
            tx_off = pixel_x - 10'd129; ty_off = pixel_y - 10'd404; font_row = ty_off[3:1];
            for (ci = 0; ci < 32; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (b_item_sel)
                    3'd0: case (ci) 2:font_char=CH_B;3:font_char=CH_R;4:font_char=CH_E;5:font_char=CH_A;6:font_char=CH_D;7:font_char=CH_COLON; 9:font_char=CH_H;10:font_char=CH_E;11:font_char=CH_A;12:font_char=CH_L; 14:font_char=CH_PLUS;15:font_char=6'd1;16:font_char=6'd5; 18:font_char=CH_H;19:font_char=CH_P; 21:font_char=CH_I;22:font_char=CH_N; 24:font_char=CH_B;25:font_char=CH_A;26:font_char=CH_T;27:font_char=CH_T;28:font_char=CH_L;29:font_char=CH_E; default:font_char=CH_SPACE; endcase
                    3'd1: case (ci) 1:font_char=CH_S;2:font_char=CH_O;3:font_char=CH_A;4:font_char=CH_P;5:font_char=CH_COLON; 7:font_char=CH_PLUS;8:font_char=6'd4;9:font_char=6'd0; 11:font_char=CH_C;12:font_char=CH_L;13:font_char=CH_N; 15:font_char=CH_A;16:font_char=CH_N;17:font_char=CH_D; 19:font_char=CH_C;20:font_char=CH_U;21:font_char=CH_R;22:font_char=CH_E; 24:font_char=CH_P;25:font_char=CH_O;26:font_char=CH_I;27:font_char=CH_S;28:font_char=CH_O;29:font_char=CH_N; default:font_char=CH_SPACE; endcase
                    3'd2: case (ci) 2:font_char=CH_S;3:font_char=CH_M;4:font_char=CH_O;5:font_char=CH_K;6:font_char=CH_E;7:font_char=CH_COLON; 9:font_char=6'd1;10:font_char=6'd0;11:font_char=6'd0;12:font_char=CH_PCT; 14:font_char=CH_F;15:font_char=CH_L;16:font_char=CH_E;17:font_char=CH_E; 19:font_char=CH_E;20:font_char=CH_X;21:font_char=CH_C;22:font_char=CH_E;23:font_char=CH_P;24:font_char=CH_T; 26:font_char=CH_B;27:font_char=CH_O;28:font_char=CH_S;29:font_char=CH_S; default:font_char=CH_SPACE; endcase
                    3'd3: case (ci) 2:font_char=CH_E;3:font_char=CH_N;4:font_char=CH_E;5:font_char=CH_R;6:font_char=CH_G;7:font_char=CH_Y;8:font_char=CH_COLON; 10:font_char=CH_PLUS;11:font_char=6'd5; 13:font_char=CH_S;14:font_char=CH_P; 16:font_char=CH_PLUS;17:font_char=6'd5;18:font_char=6'd0;19:font_char=CH_PCT; 21:font_char=CH_C;22:font_char=CH_R;23:font_char=CH_I;24:font_char=CH_T; 26:font_char=CH_N;27:font_char=CH_E;28:font_char=CH_X;29:font_char=CH_T; default:font_char=CH_SPACE; endcase
                    default: if (syringe_cd > 3'd0)
                                case (ci) 1:font_char=CH_S;2:font_char=CH_Y;3:font_char=CH_R;4:font_char=CH_I;5:font_char=CH_N;6:font_char=CH_G;7:font_char=CH_E;8:font_char=CH_COLON; 10:font_char=CH_C;11:font_char=CH_O;12:font_char=CH_O;13:font_char=CH_L;14:font_char=CH_D;15:font_char=CH_O;16:font_char=CH_W;17:font_char=CH_N; 19:font_char=CH_W;20:font_char=CH_A;21:font_char=CH_I;22:font_char=CH_T; 24:font_char={3'd0,syringe_cd}; 26:font_char=CH_T;27:font_char=CH_U;28:font_char=CH_R;29:font_char=CH_N;30:font_char=CH_S; default:font_char=CH_SPACE; endcase
                             else
                                case (ci) 2:font_char=CH_S;3:font_char=CH_Y;4:font_char=CH_R;5:font_char=CH_I;6:font_char=CH_N;7:font_char=CH_G;8:font_char=CH_E;9:font_char=CH_COLON; 11:font_char=CH_F;12:font_char=CH_U;13:font_char=CH_L;14:font_char=CH_L; 16:font_char=CH_H;17:font_char=CH_P; 19:font_char=CH_H;20:font_char=CH_E;21:font_char=CH_A;22:font_char=CH_L; 24:font_char=6'd5;25:font_char=CH_T; 27:font_char=CH_C;28:font_char=CH_D; default:font_char=CH_SPACE; endcase
                endcase
            end
        end else if (in_itm_hint) begin
            tx_off = pixel_x - 10'd213; ty_off = pixel_y - 10'd432; font_row = ty_off[3:1];
            for (ci = 0; ci < 18; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci)
                    0: begin font_char=CH_LBRK; txt_gold=1'b1; end 1: begin font_char=CH_A; txt_gold=1'b1; end 2: begin font_char=CH_RBRK; txt_gold=1'b1; end
                    4: font_char=CH_U; 5: font_char=CH_S; 6: font_char=CH_E;
                    9: begin font_char=CH_LBRK; txt_gold=1'b1; end 10: begin font_char=CH_B; txt_gold=1'b1; end 11: begin font_char=CH_RBRK; txt_gold=1'b1; end
                    13: font_char=CH_B; 14: font_char=CH_A; 15: font_char=CH_C; 16: font_char=CH_K;
                    default: font_char=CH_SPACE;
                endcase
            end
        end else if (in_bar_prmpt) begin
            ty_off = pixel_y - 10'd328; font_row = ty_off[3:1];
            if ((b_state == B_ATK_BAR || b_state == B_SKILL_BAR) && pixel_x >= 10'd255 && pixel_x <= 10'd384) begin
                tx_off = pixel_x - 10'd255;
                for (ci = 0; ci < 11; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    if (b_state == B_ATK_BAR) begin
                        case (ci)
                            0: font_char=CH_A; 1: font_char=CH_T; 2: font_char=CH_T; 3: font_char=CH_A; 4: font_char=CH_C; 5: font_char=CH_K; 6: font_char=CH_EXCL;
                            8: begin font_char=CH_LBRK; txt_gold=1'b1; end 9: begin font_char=CH_A; txt_gold=1'b1; end 10: begin font_char=CH_RBRK; txt_gold=1'b1; end
                            default: font_char=CH_SPACE;
                        endcase
                    end else begin
                        if (ci <= 5)      font_char = skill_char(player_class, super_class, ci[2:0]);
                        else if (ci == 6) font_char = CH_EXCL;
                        else if (ci == 8) begin font_char=CH_LBRK; txt_gold=1'b1; end
                        else if (ci == 9) begin font_char=CH_A;    txt_gold=1'b1; end
                        else if (ci ==10) begin font_char=CH_RBRK; txt_gold=1'b1; end
                        else              font_char = CH_SPACE;
                    end
                end
            end else if (b_state == B_FLEE_BAR && pixel_x >= 10'd267 && pixel_x <= 10'd372) begin
                tx_off = pixel_x - 10'd267;
                for (ci = 0; ci < 9; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                    font_col = (tx_off - ci*12) >> 1;
                    case (ci)
                        0: font_char=CH_F; 1: font_char=CH_L; 2: font_char=CH_E; 3: font_char=CH_E; 4: font_char=CH_EXCL;
                        6: begin font_char=CH_LBRK; txt_gold=1'b1; end 7: begin font_char=CH_A; txt_gold=1'b1; end 8: begin font_char=CH_RBRK; txt_gold=1'b1; end
                        default: font_char=CH_SPACE;
                    endcase
                end
            end else if (b_state == B_DODGE_BAR) begin
                if (enemy_max_hits >= 2'd2 && !is_ambush) begin
                    tx_off = pixel_x - 10'd243;
                    for (ci = 0; ci < 13; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                        font_col = (tx_off - ci*12) >> 1;
                        case (ci)
                            0: font_char=CH_D; 1: font_char=CH_O; 2: font_char=CH_D; 3: font_char=CH_G; 4: font_char=CH_E;
                            6: font_char={4'd0, dodge_num};
                            7: font_char=CH_SLASH;
                            8: font_char={4'd0, enemy_max_hits};
                            10: begin font_char=CH_LBRK; txt_gold=1'b1; end 11: begin font_char=CH_A; txt_gold=1'b1; end 12: begin font_char=CH_RBRK; txt_gold=1'b1; end
                            default: font_char=CH_SPACE;
                        endcase
                    end
                end else if (pixel_x >= 10'd261 && pixel_x <= 10'd378) begin
                    tx_off = pixel_x - 10'd261;
                    for (ci = 0; ci < 10; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                        font_col = (tx_off - ci*12) >> 1;
                        case (ci)
                            0: font_char=CH_D; 1: font_char=CH_O; 2: font_char=CH_D; 3: font_char=CH_G; 4: font_char=CH_E; 5: font_char=CH_EXCL;
                            7: begin font_char=CH_LBRK; txt_gold=1'b1; end 8: begin font_char=CH_A; txt_gold=1'b1; end 9: begin font_char=CH_RBRK; txt_gold=1'b1; end
                            default: font_char=CH_SPACE;
                        endcase
                    end
                end
            end
        end else if (in_4x_msg) begin
            ty_off = pixel_y - 10'd368; font_row = ty_off[4:2];
            if (b_state == B_WIN && b_msg == MSG_ALT) begin
                tx_off = pixel_x - 10'd250;
                for (ci = 0; ci < 6; ci = ci + 1) if (tx_off >= ci*24 && tx_off <= ci*24+19) begin
                    font_col = (tx_off - ci*24) >> 2;
                    case (ci) 0: font_char=CH_Y; 1: font_char=CH_I; 2: font_char=CH_E; 3: font_char=CH_L; 4: font_char=CH_D; 5: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase
                end
            end else if (b_state == B_WIN || b_msg == MSG_HIT) begin
                if (pixel_x >= 10'd274 && pixel_x <= 10'd365) begin
                    tx_off = pixel_x - 10'd274;
                    for (ci = 0; ci < 4; ci = ci + 1) if (tx_off >= ci*24 && tx_off <= ci*24+19) begin
                        font_col = (tx_off - ci*24) >> 2;
                        if (b_state == B_WIN) begin
                            case (ci) 0: font_char=CH_W; 1: font_char=CH_I; 2: font_char=CH_N; 3: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase
                        end else begin
                            case (ci) 0: font_char=CH_H; 1: font_char=CH_I; 2: font_char=CH_T; 3: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase
                        end
                    end
                end
            end else if (b_msg == MSG_DODGE || b_msg == MSG_LUCKY || b_msg == MSG_PARRY || b_msg == MSG_STEAL) begin
                tx_off = pixel_x - 10'd250;
                for (ci = 0; ci < 6; ci = ci + 1) if (tx_off >= ci*24 && tx_off <= ci*24+19) begin
                    font_col = (tx_off - ci*24) >> 2;
                    if      (b_msg == MSG_DODGE) begin case (ci) 0: font_char=CH_D; 1: font_char=CH_O; 2: font_char=CH_D; 3: font_char=CH_G; 4: font_char=CH_E; 5: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                    else if (b_msg == MSG_LUCKY) begin case (ci) 0: font_char=CH_L; 1: font_char=CH_U; 2: font_char=CH_C; 3: font_char=CH_K; 4: font_char=CH_Y; 5: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                    else if (b_msg == MSG_PARRY) begin case (ci) 0: font_char=CH_B; 1: font_char=CH_L; 2: font_char=CH_O; 3: font_char=CH_C; 4: font_char=CH_K; 5: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                    else                         begin case (ci) 0: font_char=CH_S; 1: font_char=CH_T; 2: font_char=CH_E; 3: font_char=CH_A; 4: font_char=CH_L; 5: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                end
            end else if (pixel_x >= 10'd262 && pixel_x <= 10'd377) begin
                tx_off = pixel_x - 10'd262;
                for (ci = 0; ci < 5; ci = ci + 1) if (tx_off >= ci*24 && tx_off <= ci*24+19) begin
                    font_col = (tx_off - ci*24) >> 2;
                    if      (b_msg == MSG_MISS) begin case (ci) 0: font_char=CH_M; 1: font_char=CH_I; 2: font_char=CH_S; 3: font_char=CH_S; 4: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                    else if (b_msg == MSG_OUCH) begin case (ci) 0: font_char=CH_O; 1: font_char=CH_U; 2: font_char=CH_C; 3: font_char=CH_H; 4: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                    else if (b_msg == MSG_STUN) begin case (ci) 0: font_char=CH_S; 1: font_char=CH_T; 2: font_char=CH_U; 3: font_char=CH_N; 4: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                    else if (b_msg == MSG_HEAL) begin case (ci) 0: font_char=CH_H; 1: font_char=CH_E; 2: font_char=CH_A; 3: font_char=CH_L; 4: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                    else                        begin case (ci) 0: font_char=CH_F; 1: font_char=CH_A; 2: font_char=CH_I; 3: font_char=CH_L; 4: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                end
            end
        end else if (in_2x_msg) begin
            tx_off = pixel_x - 10'd267; ty_off = pixel_y - 10'd376; font_row = ty_off[3:1];
            for (ci = 0; ci < 9; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                if      (b_state == B_ESCAPED)    begin case (ci) 0: font_char=CH_E; 1: font_char=CH_S; 2: font_char=CH_C; 3: font_char=CH_A; 4: font_char=CH_P; 5: font_char=CH_E; 6: font_char=CH_D; 7: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                else if (b_state == B_LOSE)       begin case (ci) 0: font_char=CH_F; 1: font_char=CH_A; 2: font_char=CH_I; 3: font_char=CH_N; 4: font_char=CH_T; 5: font_char=CH_E; 6: font_char=CH_D; 7: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                else if (b_msg == MSG_CHARGE)     begin case (ci) 0: font_char=CH_C; 1: font_char=CH_H; 2: font_char=CH_A; 3: font_char=CH_R; 4: font_char=CH_G; 5: font_char=CH_E; 6: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                else if (b_msg == MSG_NO_SP)      begin case (ci) 0: font_char=CH_N; 1: font_char=CH_O; 3: font_char=CH_S; 4: font_char=CH_P; 5: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                else if (b_msg == MSG_NO_FLEE)    begin case (ci) 0: font_char=CH_N; 1: font_char=CH_O; 3: font_char=CH_F; 4: font_char=CH_L; 5: font_char=CH_E; 6: font_char=CH_E; 7: font_char=CH_EXCL; default: font_char=CH_SPACE; endcase end
                else                              begin case (ci) 0: font_char=CH_C; 1: font_char=CH_R; 2: font_char=CH_I; 3: font_char=CH_T; 4: font_char=CH_EXCL; 6: font_char=6'd2; 7: font_char=CH_X; default: font_char=CH_SPACE; endcase end
            end
        end else if (in_win_gold) begin
            tx_off = pixel_x - 10'd291; ty_off = pixel_y - 10'd412; font_row = ty_off[3:1];
            for (ci = 0; ci < 5; ci = ci + 1) if (tx_off >= ci*12 && tx_off <= ci*12+9) begin
                font_col = (tx_off - ci*12) >> 1;
                case (ci)
                    0: font_char=CH_PLUS; 1: font_char=CH_DLR;
                    2: font_char=(gold_h==4'd0)?CH_SPACE:{2'd0,gold_h};
                    3: font_char=(gold_h==4'd0&&gold_t==4'd0)?CH_SPACE:{2'd0,gold_t};
                    4: font_char={2'd0,gold_o};
                    default: font_char=CH_SPACE;
                endcase
            end
        end
    end

    // -------------------------------------------------------------------------
    // 3. HP / SP Bars & Timing Bar Calculations (Zero Division)
    // -------------------------------------------------------------------------
    wire [14:0] p_bar_lhs = (pixel_x - 10'd80)  * player_max_hp;
    wire [14:0] p_bar_rhs = {player_hp, 7'd0};
    wire        p_hp_fill = (p_bar_lhs < p_bar_rhs);

    wire [15:0] e_bar_lhs = (pixel_x - 10'd432) * enemy_max_hp;
    wire [15:0] e_bar_rhs = {1'b0, enemy_hp, 7'd0};
    wire        e_hp_fill = (e_bar_lhs < e_bar_rhs);

    wire [7:0]  sp_width  = ({1'b0, battle_sp, 3'd0} + {2'b00, battle_sp, 2'd0} + {4'd0, battle_sp});

    wire [9:0] b_cur_x    = 10'd220 + {2'd0, b_cursor};
    wire [9:0] b_cur_dist = (pixel_x >= b_cur_x) ? (pixel_x - b_cur_x) : (b_cur_x - pixel_x);
    wire [9:0] b_bar_x    = pixel_x - 10'd220;
    wire [9:0] b_bar_dist = (b_bar_x >= {2'd0, b_target}) ? (b_bar_x - {2'd0, b_target}) : ({2'd0, b_target} - b_bar_x);

    // -------------------------------------------------------------------------
    // 4. Pixel Output Compositor
    // -------------------------------------------------------------------------
    always @(*) begin
        if (pixel_x >= 10'd60 && pixel_x <= 10'd579 && pixel_y >= 10'd310 && pixel_y <= 10'd459) begin
            if (pixel_x <= 10'd61 || pixel_x >= 10'd578 || pixel_y <= 10'd311 || pixel_y >= 10'd458) begin
                battle_rgb = show_b_info ? 12'hFD0 : 12'hFFF;
            end else if (show_b_info) begin
                if (in_bi_hdr && font_on)      battle_rgb = 12'hFD0;
                else if (in_bi_skl && font_on) battle_rgb = 12'hC6F;
                else if (in_bi_pas && font_on) battle_rgb = 12'h2EF;
                else if (in_bi_ftr && font_on) battle_rgb = txt_gold ? 12'hFD0 : 12'hCCC;
                else if (pixel_y == 10'd346 && pixel_x >= 10'd90 && pixel_x <= 10'd549) battle_rgb = 12'h446;
                else                           battle_rgb = 12'h112;
            end else if (b_state == B_MENU) begin
                if (pixel_x >= 10'd110 && pixel_x <= 10'd289 && pixel_y >= 10'd326 && pixel_y <= 10'd375) begin
                    if (pixel_x <= 10'd111 || pixel_x >= 10'd288 || pixel_y <= 10'd327 || pixel_y >= 10'd374)
                        battle_rgb = (b_menu_sel == 2'd0) ? 12'hFD0 : 12'h667;
                    else if (in_btn_atk_t && font_on)
                        battle_rgb = (b_menu_sel == 2'd0) ? 12'hFD0 : 12'hDDD;
                    else
                        battle_rgb = (b_menu_sel == 2'd0) ? 12'h223 : 12'h112;
                end else if (pixel_x >= 10'd350 && pixel_x <= 10'd529 && pixel_y >= 10'd326 && pixel_y <= 10'd375) begin
                    if (pixel_x <= 10'd351 || pixel_x >= 10'd528 || pixel_y <= 10'd327 || pixel_y >= 10'd374)
                        battle_rgb = (b_menu_sel == 2'd1) ? 12'hFD0 : 12'h667;
                    else if (in_btn_skl_t && font_on)
                        battle_rgb = (b_menu_sel == 2'd1) ? 12'hC6F : 12'hDDD;
                    else
                        battle_rgb = (b_menu_sel == 2'd1) ? 12'h213 : 12'h112;
                end else if (pixel_x >= 10'd110 && pixel_x <= 10'd289 && pixel_y >= 10'd382 && pixel_y <= 10'd431) begin
                    if (pixel_x <= 10'd111 || pixel_x >= 10'd288 || pixel_y <= 10'd383 || pixel_y >= 10'd430)
                        battle_rgb = (b_menu_sel == 2'd2) ? 12'hFD0 : 12'h667;
                    else if (in_btn_itm_t && font_on)
                        battle_rgb = (b_menu_sel == 2'd2) ? 12'h2DF : 12'hDDD;
                    else
                        battle_rgb = (b_menu_sel == 2'd2) ? 12'h123 : 12'h112;
                end else if (pixel_x >= 10'd350 && pixel_x <= 10'd529 && pixel_y >= 10'd382 && pixel_y <= 10'd431) begin
                    if (pixel_x <= 10'd351 || pixel_x >= 10'd528 || pixel_y <= 10'd383 || pixel_y >= 10'd430)
                        battle_rgb = (b_menu_sel == 2'd3) ? 12'hFD0 : 12'h667;
                    else if (in_btn_fle_t && font_on)
                        battle_rgb = (b_menu_sel == 2'd3) ? 12'hFD0 : 12'hDDD;
                    else
                        battle_rgb = (b_menu_sel == 2'd3) ? 12'h223 : 12'h112;
                end else if (in_menu_hint && font_on) begin
                    battle_rgb = txt_gold ? 12'hFD0 : 12'hCCC;
                end else begin
                    battle_rgb = 12'h112;
                end
            end else if (b_state == B_ITEM_MENU) begin
                if (in_itm_box0) begin
                    if (pixel_x <= 10'd71 || pixel_x >= 10'd164 || pixel_y <= 10'd327 || pixel_y >= 10'd392)
                        battle_rgb = (b_item_sel == 3'd0) ? 12'hFD0 : 12'h667;
                    else if (in_itm_t0 && font_on)
                        battle_rgb = (inv_bread > 4'd0) ? ((b_item_sel == 3'd0) ? 12'h1D3 : 12'hFFF) : 12'h666;
                    else
                        battle_rgb = (b_item_sel == 3'd0) ? 12'h223 : 12'h112;
                end else if (in_itm_box1) begin
                    if (pixel_x <= 10'd172 || pixel_x >= 10'd265 || pixel_y <= 10'd327 || pixel_y >= 10'd392)
                        battle_rgb = (b_item_sel == 3'd1) ? 12'hFD0 : 12'h667;
                    else if (in_itm_t1 && font_on)
                        battle_rgb = (inv_soap > 4'd0) ? ((b_item_sel == 3'd1) ? 12'h2DF : 12'hFFF) : 12'h666;
                    else
                        battle_rgb = (b_item_sel == 3'd1) ? 12'h223 : 12'h112;
                end else if (in_itm_box2) begin
                    if (pixel_x <= 10'd273 || pixel_x >= 10'd366 || pixel_y <= 10'd327 || pixel_y >= 10'd392)
                        battle_rgb = (b_item_sel == 3'd2) ? 12'hFD0 : 12'h667;
                    else if (in_itm_t2 && font_on)
                        battle_rgb = (inv_smoke > 4'd0) ? ((b_item_sel == 3'd2) ? 12'hFD0 : 12'hFFF) : 12'h666;
                    else
                        battle_rgb = (b_item_sel == 3'd2) ? 12'h223 : 12'h112;
                end else if (in_itm_box3) begin
                    if (pixel_x <= 10'd374 || pixel_x >= 10'd467 || pixel_y <= 10'd327 || pixel_y >= 10'd392)
                        battle_rgb = (b_item_sel == 3'd3) ? 12'hFD0 : 12'h667;
                    else if (in_itm_t3 && font_on)
                        battle_rgb = (inv_energy > 4'd0) ? ((b_item_sel == 3'd3) ? 12'h39F : 12'hFFF) : 12'h666;
                    else
                        battle_rgb = (b_item_sel == 3'd3) ? 12'h223 : 12'h112;
                end else if (in_itm_box4) begin
                    if (pixel_x <= 10'd475 || pixel_x >= 10'd568 || pixel_y <= 10'd327 || pixel_y >= 10'd392)
                        battle_rgb = (b_item_sel == 3'd4) ? 12'hFD0 : 12'h667;
                    else if (in_itm_t4 && font_on)
                        battle_rgb = (inv_syringe > 4'd0 && syringe_cd == 3'd0) ? ((b_item_sel == 3'd4) ? 12'hF55 : 12'hFFF) : 12'h666;
                    else if (in_itm_cd4 && font_on)
                        battle_rgb = (syringe_cd > 3'd0) ? 12'hF80 : ((inv_syringe > 4'd0) ? 12'h2F4 : 12'h666);
                    else
                        battle_rgb = (b_item_sel == 3'd4) ? 12'h223 : 12'h112;
                end else if (in_itm_desc && font_on) begin
                    battle_rgb = (b_item_sel == 3'd4 && syringe_cd > 3'd0) ? 12'hF80 : 12'h7EF;
                end else if (in_itm_hint && font_on) begin
                    battle_rgb = txt_gold ? 12'hFD0 : 12'hCCC;
                end else begin
                    battle_rgb = 12'h112;
                end
            end else if (is_bar_state) begin
                if (in_bar_prmpt && font_on)
                    battle_rgb = txt_gold ? 12'hFD0 : 12'hFFF;
                else if (pixel_y >= 10'd362 && pixel_y <= 10'd401 && b_cur_dist <= 10'd1)
                    battle_rgb = 12'hFFF;
                else if (pixel_y >= 10'd362 && pixel_y <= 10'd401 && b_cur_dist == 10'd2)
                    battle_rgb = 12'h000;
                else if (pixel_x >= 10'd218 && pixel_x <= 10'd421 && pixel_y >= 10'd366 && pixel_y <= 10'd397) begin
                    if (pixel_x < 10'd220 || pixel_x >= 10'd420 || pixel_y < 10'd368 || pixel_y >= 10'd396)
                        battle_rgb = 12'hFFF;
                    else if (b_state == B_ATK_BAR) begin
                        if (b_bar_dist <= {3'd0, b_hit_half})       battle_rgb = 12'h1C3;
                        else                                        battle_rgb = 12'h811;
                    end else if (b_state == B_SKILL_BAR) begin
                        if (b_bar_dist <= {3'd0, b_hit_half})       battle_rgb = 12'hC6F;
                        else                                        battle_rgb = 12'h811;
                    end else if (b_state == B_FLEE_BAR) begin
                        battle_rgb = (b_bar_dist <= {3'd0, b_flee_half}) ? 12'h2DF : 12'h811;
                    end else begin
                        if (b_bar_dist <= {3'd0, b_dodge_half})     battle_rgb = 12'h2EF;
                        else if (b_bar_dist <= {3'd0, b_crit_half}) battle_rgb = 12'hFD2;
                        else                                        battle_rgb = 12'h811;
                    end
                end else if (pixel_x >= 10'd219 && pixel_x <= 10'd420 && pixel_y >= 10'd415 && pixel_y <= 10'd424) begin
                    if (pixel_x == 10'd219 || pixel_x == 10'd420 || pixel_y == 10'd415 || pixel_y == 10'd424)
                        battle_rgb = 12'h777;
                    else if ((pixel_x - 10'd220) < {1'b0, b_timer[8:1]})
                        battle_rgb = (b_timer > 9'd80) ? 12'h2DF : 12'hF33;
                    else
                        battle_rgb = 12'h222;
                end else begin
                    battle_rgb = 12'h112;
                end
            end else begin
                if (in_4x_msg && font_on) begin
                    if      (b_state == B_WIN || b_msg == MSG_PARRY || b_msg == MSG_LUCKY ||
                             b_msg == MSG_STEAL)                            battle_rgb = 12'hFF2;
                    else if (b_msg == MSG_HIT || b_msg == MSG_HEAL)         battle_rgb = 12'h1D3;
                    else if (b_msg == MSG_DODGE || b_msg == MSG_STUN)       battle_rgb = 12'h2EF;
                    else if (b_msg == MSG_ALT)                              battle_rgb = 12'hC6F;
                    else if (b_msg == MSG_FAIL)                             battle_rgb = 12'hF90;
                    else                                                    battle_rgb = 12'hF33;
                end else if (in_2x_msg && font_on) begin
                    if      (b_state == B_ESCAPED)                          battle_rgb = 12'h2DF;
                    else if (b_state == B_LOSE || b_msg == MSG_NO_SP || b_msg == MSG_NO_FLEE) battle_rgb = 12'hF33;
                    else if (b_msg == MSG_CHARGE)                           battle_rgb = 12'hF62;
                    else                                                    battle_rgb = 12'hFF2;
                end else if (in_win_gold && font_on) begin
                    battle_rgb = 12'hFD0;
                end else begin
                    battle_rgb = 12'h112;
                end
            end
        end else if (in_amb_box) begin
            if (pixel_x == 10'd185 || pixel_x == 10'd278 || pixel_y == 10'd42 || pixel_y == 10'd63) battle_rgb = 12'hF33;
            else if (in_amb_txt && font_on) battle_rgb = 12'hF44;
            else battle_rgb = 12'h200;
        end else if (in_chg_box) begin
            if (pixel_x == 10'd362 || pixel_x == 10'd455 || pixel_y == 10'd42 || pixel_y == 10'd63) battle_rgb = 12'hFA2;
            else if (in_chg_txt && font_on) battle_rgb = 12'hFF2;
            else battle_rgb = 12'h310;
        end else if (in_rage_box) begin
            if (pixel_x == 10'd460 || pixel_x == 10'd529 || pixel_y == 10'd42 || pixel_y == 10'd63) battle_rgb = 12'hF42;
            else if (in_rage_txt && font_on) battle_rgb = 12'hF62;
            else battle_rgb = 12'h210;
        end else if (in_stun_box) begin
            if (pixel_x == 10'd534 || pixel_x == 10'd603 || pixel_y == 10'd42 || pixel_y == 10'd63) battle_rgb = 12'h2EF;
            else if (in_stun_txt && font_on) battle_rgb = 12'hFF2;
            else battle_rgb = 12'h123;
        end else if (in_p_lbl && font_on) begin
            battle_rgb = 12'hFFF;
        end else if (pixel_x >= 10'd78 && pixel_x <= 10'd209 && pixel_y >= 10'd94 && pixel_y <= 10'd113) begin
            if (pixel_x < 10'd80 || pixel_x >= 10'd208 || pixel_y < 10'd96 || pixel_y >= 10'd112)
                battle_rgb = 12'hFFF;
            else if (p_hp_fill)
                battle_rgb = ({player_hp, 1'b0} >= player_max_hp) ? 12'h1D3 :
                             ({player_hp, 2'b00} >= player_max_hp) ? 12'hF80 : 12'hE22;
            else
                battle_rgb = 12'h222;
        end else if (in_sp_lbl && font_on) begin
            battle_rgb = 12'h8CF;
        end else if (pixel_x >= 10'd78 && pixel_x <= 10'd209 && pixel_y >= 10'd117 && pixel_y <= 10'd126) begin
            if (pixel_x < 10'd80 || pixel_x >= 10'd208 || pixel_y == 10'd117 || pixel_y == 10'd126)
                battle_rgb = 12'h39F;
            else if ((pixel_x - 10'd80) < {2'd0, sp_width})
                battle_rgb = 12'h39F;
            else
                battle_rgb = 12'h112;
        end else if (in_e_lbl && font_on) begin
            battle_rgb = (cur_enemy_id == 3'd4) ? 12'hFD0 : (cur_enemy_id == 3'd5) ? 12'hD6F : 12'hFFF;
        end else if (pixel_x >= 10'd430 && pixel_x <= 10'd561 && pixel_y >= 10'd94 && pixel_y <= 10'd113) begin
            if (pixel_x < 10'd432 || pixel_x >= 10'd560 || pixel_y < 10'd96 || pixel_y >= 10'd112)
                battle_rgb = 12'hFFF;
            else if (e_hp_fill)
                battle_rgb = (cur_enemy_id == 3'd4) ? 12'hC2F : 12'hE22;
            else
                battle_rgb = 12'h222;
        end else if ((in_p_spr || in_e_spr) && spr_opaque) begin
            battle_rgb = spr_rgb;
        end else if (pixel_y >= 10'd240) begin
            battle_rgb = (pixel_y <= 10'd243) ? 12'h556 : 12'h334;
        end else begin
            battle_rgb = (pixel_y < 10'd140) ? 12'h113 : 12'h124;
        end
    end

endmodule
