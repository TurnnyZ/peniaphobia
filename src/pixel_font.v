`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: pixel_font
// Description: Synchronous Block RAM 5x7 bitmap font ROM (512 x 5-bit row masks)
//              initialized from sprites/pixel_font.mem via $readmemh.
//              row_bits[4] is the leftmost pixel, row_bits[0] is the rightmost.
//////////////////////////////////////////////////////////////////////////////////

module pixel_font #(
    parameter MEM_FILE = "pixel_font.mem"
) (
    input  wire       clk,
    input  wire       en,
    input  wire [5:0] char_code,
    input  wire [2:0] row,
    output reg  [4:0] row_bits = 5'd0
);

    wire [8:0] rom_addr = {char_code, row};

    (* rom_style = "block" *) reg [7:0] font_rom [0:511];
    initial begin
        $readmemh(MEM_FILE, font_rom);
    end

    always @(posedge clk) begin
        if (en)
            row_bits <= font_rom[rom_addr][4:0];
    end

endmodule
