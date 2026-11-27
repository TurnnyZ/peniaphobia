`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: vga_controller
// Description: Standard VGA 640x480 @ 60Hz timing generator.
//              Generates 25 MHz pixel clock from 100 MHz system clock.
//////////////////////////////////////////////////////////////////////////////////

module vga_controller (
    input  wire       clk,        // 100 MHz
    input  wire       rst,
    output reg        hsync = 1'b1,      // Active LOW (registered, glitch-free)
    output reg        vsync = 1'b1,      // Active LOW (registered, glitch-free)
    output reg        video_on = 1'b0,   // 1 when inside visible screen area
    output wire       p_tick,            // 25 MHz pixel clock pulse
    output wire       rom_tick,          // Mid-pixel synchronous BRAM capture pulse
    (* max_fanout = 64 *) output reg [9:0] pixel_x = 10'd0, // 0 to 639
    (* max_fanout = 64 *) output reg [9:0] pixel_y = 10'd0  // 0 to 479
);

    // Standard 640x480 @ 60Hz parameters
    localparam HD = 640; // Horizontal display area
    localparam HF = 16;  // Horizontal front porch
    localparam HB = 48;  // Horizontal back porch
    localparam HR = 96;  // Horizontal retrace (sync)
    localparam HT = 800; // Total horizontal pixels

    localparam VD = 480; // Vertical display area
    localparam VF = 10;  // Vertical front porch
    localparam VB = 33;  // Vertical back porch
    localparam VR = 2;   // Vertical retrace (sync)
    localparam VT = 525; // Total vertical lines

    // 25 MHz clock divider (100MHz / 4)
    reg [1:0] clk_div = 2'd0;
    always @(posedge clk) begin
        if (rst)
            clk_div <= 2'd0;
        else
            clk_div <= clk_div + 1'b1;
    end
    assign p_tick   = (clk_div == 2'd3);
    assign rom_tick = (clk_div == 2'd1);

    // Counters
    reg [9:0] h_count = 10'd0;
    reg [9:0] v_count = 10'd0;

    wire [9:0] h_next = (h_count == HT - 1) ? 10'd0 : (h_count + 10'd1);
    wire [9:0] v_next = (h_count == HT - 1) ?
                        ((v_count == VT - 1) ? 10'd0 : (v_count + 10'd1)) : v_count;

    always @(posedge clk) begin
        if (rst) begin
            h_count <= 10'd0;
            v_count <= 10'd0;
        end else if (p_tick) begin
            h_count <= h_next;
            v_count <= v_next;
        end
    end

    // Registered sync pulses & isolated pixel coordinates (aligned to p_tick for mid-pixel BRAM capture)
    wire hsync_next    = ~((h_next >= HD + HF) && (h_next < HD + HF + HR));
    wire vsync_next    = ~((v_next >= VD + VF) && (v_next < VD + VF + VR));
    wire video_on_next = (h_next < HD) && (v_next < VD);

    always @(posedge clk) begin
        if (rst) begin
            hsync    <= 1'b1;
            vsync    <= 1'b1;
            video_on <= 1'b0;
            pixel_x  <= 10'd0;
            pixel_y  <= 10'd0;
        end else if (p_tick) begin
            hsync    <= hsync_next;
            vsync    <= vsync_next;
            video_on <= video_on_next;
            pixel_x  <= h_next;
            pixel_y  <= v_next;
        end
    end

endmodule
