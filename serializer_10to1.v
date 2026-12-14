`timescale 1ns/1ps

module serializer_10to1 (
    input wire bit_clk,
    input wire reset,
    input wire [9:0] symbol,
    input wire symbol_valid,
    output wire symbol_ready,
    output reg tx_bit,
    output reg tx_valid,
    output reg tx_start
);
    reg [8:0] shift;
    reg [3:0] remaining;
    assign symbol_ready = !reset && remaining == 0;

    always @(posedge bit_clk) begin
        if (reset) begin
            shift <= 9'b0;
            remaining <= 0;
            tx_bit <= 1'b0;
            tx_valid <= 1'b0;
            tx_start <= 1'b0;
        end else begin
            tx_start <= 1'b0;
            tx_valid <= 1'b0;
            if (remaining != 0) begin
                tx_bit <= shift[8];
                shift <= {shift[7:0], 1'b0};
                remaining <= remaining - 1'b1;
                tx_valid <= 1'b1;
            end else if (symbol_valid) begin
                tx_bit <= symbol[9]; // a is first, j is last.
                shift <= symbol[8:0];
                remaining <= 4'd9;
                tx_valid <= 1'b1;
                tx_start <= 1'b1;
            end
        end
    end
endmodule

module serial_tx (
    input wire bit_clk,
    input wire reset,
    input wire [7:0] data,
    input wire comma,
    input wire in_valid,
    output wire in_ready,
    output wire tx_bit,
    output wire tx_valid,
    output wire tx_start
);
    wire [9:0] symbol;
    wire symbol_ready;
    wire rd_positive;
    reg pending;

    // One pending symbol may be loaded as the previous one begins shifting.
    assign in_ready = !reset && (!pending || symbol_ready);
    wire accept = in_ready && in_valid;

    encoder_8b10b encoder(bit_clk, reset, accept, data, comma, symbol, rd_positive);
    serializer_10to1 serializer(bit_clk, reset, symbol, pending, symbol_ready,
                                tx_bit, tx_valid, tx_start);

    always @(posedge bit_clk) begin
        if (reset)
            pending <= 1'b0;
        else if (in_ready)
            pending <= in_valid;
    end
endmodule
