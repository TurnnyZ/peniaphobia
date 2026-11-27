`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: uart_joy_rx
// Description: UART 8N1 receiver (115200 baud) and decoder for Nintendo-format
//              USB-UART controller bridge packets (1 byte: 0x80..0xBF).
//              Packet bits: [7:6]=2'b10, [5]=B, [4]=A, [3]=R, [2]=L, [1]=D, [0]=U
//////////////////////////////////////////////////////////////////////////////////

module uart_joy_rx #(
    parameter integer CLK_FREQ_HZ  = 100_000_000,
    parameter integer BAUD_RATE    = 115_200,
    parameter integer TIMEOUT_CLKS = 50_000_000
)(
    input  wire clk,
    input  wire rst,
    input  wire rx,
    output reg  joy_up,
    output reg  joy_down,
    output reg  joy_left,
    output reg  joy_right,
    output reg  joy_a,
    output reg  joy_b,
    output reg  joy_a_pulse,
    output reg  joy_b_pulse,
    output reg  joy_connected
);

    localparam integer CLKS_PER_BIT = CLK_FREQ_HZ / BAUD_RATE;
    localparam integer HALF_BIT     = CLKS_PER_BIT / 2;

    localparam [1:0] RX_IDLE  = 2'd0,
                     RX_START = 2'd1,
                     RX_DATA  = 2'd2,
                     RX_STOP  = 2'd3;

    // 2-flip-flop synchronizer for asynchronous RX line
    reg rx_sync_0 = 1'b1;
    reg rx_sync_1 = 1'b1;

    always @(posedge clk) begin
        if (rst) begin
            rx_sync_0 <= 1'b1;
            rx_sync_1 <= 1'b1;
        end else begin
            rx_sync_0 <= rx;
            rx_sync_1 <= rx_sync_0;
        end
    end

    // UART 8N1 Receiver FSM
    reg [1:0]  rx_state = RX_IDLE;
    reg [15:0] clk_cnt  = 16'd0;
    reg [2:0]  bit_idx  = 3'd0;
    reg [7:0]  rx_shift = 8'd0;
    reg [7:0]  rx_byte  = 8'd0;
    reg        rx_valid = 1'b0;

    always @(posedge clk) begin
        if (rst) begin
            rx_state <= RX_IDLE;
            clk_cnt  <= 16'd0;
            bit_idx  <= 3'd0;
            rx_shift <= 8'd0;
            rx_byte  <= 8'd0;
            rx_valid <= 1'b0;
        end else begin
            rx_valid <= 1'b0;

            case (rx_state)
                RX_IDLE: begin
                    clk_cnt <= 16'd0;
                    bit_idx <= 3'd0;
                    if (rx_sync_1 == 1'b0) begin
                        rx_state <= RX_START;
                    end
                end

                RX_START: begin
                    if (clk_cnt >= HALF_BIT - 1) begin
                        if (rx_sync_1 == 1'b0) begin
                            clk_cnt  <= 16'd0;
                            rx_state <= RX_DATA;
                        end else begin
                            rx_state <= RX_IDLE;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 1'b1;
                    end
                end

                RX_DATA: begin
                    if (clk_cnt >= CLKS_PER_BIT - 1) begin
                        clk_cnt           <= 16'd0;
                        rx_shift[bit_idx] <= rx_sync_1;
                        if (bit_idx == 3'd7) begin
                            rx_state <= RX_STOP;
                        end else begin
                            bit_idx <= bit_idx + 1'b1;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 1'b1;
                    end
                end

                RX_STOP: begin
                    if (clk_cnt >= CLKS_PER_BIT - 1) begin
                        clk_cnt  <= 16'd0;
                        rx_state <= RX_IDLE;
                        if (rx_sync_1 == 1'b1) begin
                            rx_byte  <= rx_shift;
                            rx_valid <= 1'b1;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 1'b1;
                    end
                end

                default: rx_state <= RX_IDLE;
            endcase
        end
    end

    // Packet Decoder & Disconnect Watchdog
    reg [26:0] timeout_cnt = 27'd0;

    always @(posedge clk) begin
        if (rst) begin
            joy_up        <= 1'b0;
            joy_down      <= 1'b0;
            joy_left      <= 1'b0;
            joy_right     <= 1'b0;
            joy_a         <= 1'b0;
            joy_b         <= 1'b0;
            joy_connected <= 1'b0;
            timeout_cnt   <= 27'd0;
        end else if (rx_valid && (rx_byte[7:6] == 2'b10)) begin
            joy_up        <= rx_byte[0];
            joy_down      <= rx_byte[1];
            joy_left      <= rx_byte[2];
            joy_right     <= rx_byte[3];
            joy_a         <= rx_byte[4];
            joy_b         <= rx_byte[5];
            joy_connected <= 1'b1;
            timeout_cnt   <= 27'd0;
        end else if (joy_connected) begin
            if (timeout_cnt >= TIMEOUT_CLKS) begin
                joy_up        <= 1'b0;
                joy_down      <= 1'b0;
                joy_left      <= 1'b0;
                joy_right     <= 1'b0;
                joy_a         <= 1'b0;
                joy_b         <= 1'b0;
                joy_connected <= 1'b0;
                timeout_cnt   <= 27'd0;
            end else begin
                timeout_cnt <= timeout_cnt + 1'b1;
            end
        end
    end

    // Rising-edge pulse detection for A and B buttons
    reg joy_a_prev = 1'b0;
    reg joy_b_prev = 1'b0;

    always @(posedge clk) begin
        if (rst) begin
            joy_a_prev  <= 1'b0;
            joy_b_prev  <= 1'b0;
            joy_a_pulse <= 1'b0;
            joy_b_pulse <= 1'b0;
        end else begin
            joy_a_prev  <= joy_a;
            joy_b_prev  <= joy_b;
            joy_a_pulse <= joy_a & ~joy_a_prev;
            joy_b_pulse <= joy_b & ~joy_b_prev;
        end
    end

endmodule
