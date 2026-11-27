`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: debounce
// Description: Debounce pushbuttons and generate clean level & 1-cycle pulse
//////////////////////////////////////////////////////////////////////////////////

module debounce #(
    parameter CLK_FREQ_HZ = 100_000_000,
    parameter DEBOUNCE_MS = 20
)(
    input  wire clk,
    input  wire rst,
    input  wire btn_in,
    output reg  btn_state, // Debounced steady state
    output reg  btn_pulse  // 1-cycle pulse on rising edge
);

    localparam integer THRESHOLD = (CLK_FREQ_HZ / 1000) * DEBOUNCE_MS;

    reg [20:0] counter = 21'd0;
    reg btn_sync_0 = 1'b0;
    reg btn_sync_1 = 1'b0;
    reg btn_state_prev = 1'b0;

    // 2-flip-flop synchronizer to avoid metastability
    always @(posedge clk) begin
        btn_sync_0 <= btn_in;
        btn_sync_1 <= btn_sync_0;
    end

    // Counter-based debouncing
    always @(posedge clk) begin
        if (rst) begin
            counter   <= 21'd0;
            btn_state <= 1'b0;
        end else if (btn_sync_1 != btn_state) begin
            counter <= counter + 1'b1;
            if (counter >= THRESHOLD) begin
                btn_state <= btn_sync_1;
                counter   <= 21'd0;
            end
        end else begin
            counter <= 21'd0;
        end
    end

    // Rising edge detection for single press event
    always @(posedge clk) begin
        if (rst) begin
            btn_state_prev <= 1'b0;
            btn_pulse      <= 1'b0;
        end else begin
            btn_state_prev <= btn_state;
            btn_pulse      <= btn_state & ~btn_state_prev;
        end
    end

endmodule
