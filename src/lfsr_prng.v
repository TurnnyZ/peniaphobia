`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: lfsr_prng
// Description: 16-bit Linear Feedback Shift Register for pseudo-random numbers
//////////////////////////////////////////////////////////////////////////////////

module lfsr_prng (
    input  wire        clk,
    input  wire        rst,
    output wire [15:0] rnd
);

    // Maximal-length 16-bit LFSR polynomial: x^16 + x^14 + x^13 + x^11 + 1
    reg [15:0] lfsr_reg = 16'hACE1;

    wire feedback = lfsr_reg[15] ^ lfsr_reg[13] ^ lfsr_reg[12] ^ lfsr_reg[10];

    always @(posedge clk) begin
        if (rst)
            lfsr_reg <= 16'hACE1;
        else
            lfsr_reg <= {lfsr_reg[14:0], feedback};
    end

    assign rnd = lfsr_reg;

endmodule
