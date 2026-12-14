`timescale 1ns/1ps

module encode_5b6b (
    input wire [4:0] x,
    input wire rd_positive,
    output reg [5:0] code
);
    // Course brief, p. 4. Entries are written in transmission order.
    always @* begin
        case (x)
            5'd0 : code = rd_positive ? 6'b011000 : 6'b100111;
            5'd1 : code = rd_positive ? 6'b100010 : 6'b011101;
            5'd2 : code = rd_positive ? 6'b010010 : 6'b101101;
            5'd3 : code = 6'b110001;
            5'd4 : code = rd_positive ? 6'b001010 : 6'b110101;
            5'd5 : code = 6'b101001;
            5'd6 : code = 6'b011001;
            5'd7 : code = rd_positive ? 6'b000111 : 6'b111000;
            5'd8 : code = rd_positive ? 6'b000110 : 6'b111001;
            5'd9 : code = 6'b100101;
            5'd10: code = 6'b010101;
            5'd11: code = 6'b110100;
            5'd12: code = 6'b001101;
            5'd13: code = 6'b101100;
            5'd14: code = 6'b011100;
            5'd15: code = rd_positive ? 6'b101000 : 6'b010111;
            5'd16: code = rd_positive ? 6'b100100 : 6'b011011;
            5'd17: code = 6'b100011;
            5'd18: code = 6'b010011;
            5'd19: code = 6'b110010;
            5'd20: code = 6'b001011;
            5'd21: code = 6'b101010;
            5'd22: code = 6'b011010;
            5'd23: code = rd_positive ? 6'b000101 : 6'b111010;
            5'd24: code = rd_positive ? 6'b001100 : 6'b110011;
            5'd25: code = 6'b100110;
            5'd26: code = 6'b010110;
            5'd27: code = rd_positive ? 6'b001001 : 6'b110110;
            5'd28: code = 6'b001110;
            5'd29: code = rd_positive ? 6'b010001 : 6'b101110;
            5'd30: code = rd_positive ? 6'b100001 : 6'b011110;
            5'd31: code = rd_positive ? 6'b010100 : 6'b101011;
            default: code = 6'bxxxxxx;
        endcase
    end
endmodule

module encode_3b4b (
    input wire [2:0] y,
    input wire rd_positive,
    input wire alternate_7,
    output reg [3:0] code
);
    // Course brief, p. 4. Select the column using RD after 5b/6b.
    always @* begin
        case (y)
            3'd0 : code = rd_positive ? 4'b0100 : 4'b1011;
            3'd1 : code = 4'b1001;
            3'd2 : code = 4'b0101;
            3'd3 : code = rd_positive ? 4'b0011 : 4'b1100;
            3'd4 : code = rd_positive ? 4'b0010 : 4'b1101;
            3'd5 : code = 4'b1010;
            3'd6 : code = 4'b0110;
            3'd7 : if (alternate_7)
                       code = rd_positive ? 4'b1000 : 4'b0111;
                   else
                       code = rd_positive ? 4'b0001 : 4'b1110;
            default: code = 4'bxxxx;
        endcase
    end
endmodule

module encoder_8b10b (
    input wire bit_clk,
    input wire reset,
    input wire accept,
    input wire [7:0] data,
    input wire comma,      // Assert for K.28.5. The data port is ignored.
    output reg [9:0] symbol,
    output reg rd_positive
);
    wire [4:0] x = data[4:0];
    wire [2:0] y = data[7:5];
    wire [5:0] six_data;
    wire [3:0] four_data;
    wire [5:0] six = comma ? (rd_positive ? 6'b110000 : 6'b001111)
                            : six_data;
    // Explicit extension preserves the carry in each population count.
    wire [2:0] ones6 = {2'b0,six[5]} + {2'b0,six[4]} + {2'b0,six[3]}
                     + {2'b0,six[2]} + {2'b0,six[1]} + {2'b0,six[0]};
    wire rd_mid = ones6 == 3 ? rd_positive : ones6 > 3;
    wire alternate_7 = rd_mid ? (x == 11 || x == 13 || x == 14)
                              : (x == 17 || x == 18 || x == 20);
    // K.28.5 has its own balanced suffix in the two RD columns.
    wire [3:0] four = comma ? (rd_positive ? 4'b0101 : 4'b1010)
                             : four_data;
    wire [2:0] ones4 = {2'b0,four[3]} + {2'b0,four[2]}
                     + {2'b0,four[1]} + {2'b0,four[0]};

    encode_5b6b low_table(x, rd_positive, six_data);
    encode_3b4b high_table(y, rd_mid, alternate_7, four_data);

    always @(posedge bit_clk) begin
        if (reset) begin
            rd_positive <= 1'b0;
            symbol <= 10'b0;
        end else if (accept) begin
            symbol <= {six, four};
            rd_positive <= ones4 == 2 ? rd_mid : ones4 > 2;
        end
    end
endmodule
