`timescale 1ns/1ps

module tb_serial_tx;
    localparam DIRECTED = 8;
    localparam RANDOM_BYTES = 12000;
    localparam SYMBOLS = DIRECTED + RANDOM_BYTES;
    localparam CAPTURE_BITS = 2040;

    reg bit_clk = 0;
    always #5 bit_clk = !bit_clk;
    reg reset = 1;
    reg [7:0] data = 0;
    reg comma = 0, in_valid = 0;
    wire in_ready, tx_bit, tx_valid, tx_start;
    serial_tx dut(bit_clk, reset, data, comma, in_valid, in_ready,
                  tx_bit, tx_valid, tx_start);

    reg [7:0] directed_data [0:DIRECTED-1];
    reg [9:0] expected [0:DIRECTED-1];
    reg [31:0] prng = 32'hc0de4203;
    reg [255:0] coverage = 0;
    integer accepted = 0, received = 0, position = 0, bits = 0;
    integer run_length = 0, peak_run = 0, disparity = -1, peak_rd = 0;
    integer boundary_checks = 0, comma_count = 0, coverage_count = 0;
    integer bit_file, index, magnitude;
    reg last_bit = 0;
    reg [9:0] observed = 0;

    initial begin
        // Hand-worked from the brief. The second column is serialized MSB first.
        directed_data[0] = 8'h00; expected[0] = 10'b1001110100;
        directed_data[1] = 8'h67; expected[1] = 10'b1110001100;
        directed_data[2] = 8'hf1; expected[2] = 10'b1000110111;
        directed_data[3] = 8'heb; expected[3] = 10'b1101001000;
        directed_data[4] = 8'hbc; expected[4] = 10'b0011101010;
        directed_data[5] = 8'hbc; expected[5] = 10'b0011111010;
        directed_data[6] = 8'h67; expected[6] = 10'b0001110011;
        directed_data[7] = 8'hbc; expected[7] = 10'b1100000101;
        bit_file = $fopen("serial_bits.txt", "w");
        if (!bit_file) $fatal(1, "Cannot open serial_bits.txt");

        repeat (3) @(negedge bit_clk);
        reset = 0;
        for (index = 0; index < SYMBOLS; index = index + 1) begin
            if (index < DIRECTED)
                data = directed_data[index];
            else begin
                prng = prng ^ (prng << 13);
                prng = prng ^ (prng >> 17);
                prng = prng ^ (prng << 5);
                data = prng[7:0];
                coverage[data] = 1;
            end
            comma = index == 5 || index == 7;
            in_valid = 1;
            @(posedge bit_clk);
            while (!in_ready) @(posedge bit_clk);
            @(negedge bit_clk);
        end
        in_valid = 0;
        while (received < SYMBOLS) @(negedge bit_clk);
        repeat (12) @(negedge bit_clk);
        if (accepted != SYMBOLS || received != SYMBOLS || bits != 10*SYMBOLS)
            $fatal(1, "Accepted/received/bit count mismatch");
        for (index = 0; index < 256; index = index + 1)
            coverage_count = coverage_count + coverage[index];
        if (coverage_count != 256 || comma_count != 2)
            $fatal(1, "Missing byte or comma coverage");
        $fclose(bit_file);
        $display("PASS: %0d random bytes (seed c0de4203), %0d/256 byte values",
                 RANDOM_BYTES, coverage_count);
        $display("PASS: %0d directed wire words, including K.28.5 at both RD states",
                 DIRECTED);
        $display("PASS: %0d serialized bits, continuous framing, maximum run %0d",
                 bits, peak_run);
        $display("PASS: peak |bit disparity| = %0d; %0d symbol boundaries at +/-1",
                 peak_rd, boundary_checks);
        $display("Captured %0d verified RTL bits in serial_bits.txt", CAPTURE_BITS);
        $finish;
    end

    always @(posedge bit_clk) begin
        if (!reset && in_valid && in_ready) accepted = accepted + 1;
        #1;
        if (!reset) begin
            if (tx_valid === 1'b1) begin
                if (received >= SYMBOLS || (tx_bit !== 0 && tx_bit !== 1))
                    $fatal(1, "Unexpected or unknown serial bit");
                if (tx_start !== (position == 0))
                    $fatal(1, "Framing at symbol %0d, bit %0d", received, position);
                run_length = (bits != 0 && tx_bit == last_bit) ? run_length + 1 : 1;
                if (run_length > 5) $fatal(1, "Run length at bit %0d", bits);
                if (run_length > peak_run) peak_run = run_length;
                last_bit = tx_bit;
                disparity = disparity + (tx_bit ? 1 : -1);
                magnitude = disparity < 0 ? -disparity : disparity;
                if (magnitude > 3) $fatal(1, "Bit disparity at bit %0d", bits);
                if (magnitude > peak_rd) peak_rd = magnitude;
                if (bits < CAPTURE_BITS) $fwrite(bit_file, "%b\n", tx_bit);
                bits = bits + 1;
                observed = {observed[8:0], tx_bit};
                if (position == 9) begin
                    if (magnitude != 1) $fatal(1, "Boundary RD at symbol %0d", received);
                    boundary_checks = boundary_checks + 1;
                    if (received < DIRECTED && observed !== expected[received])
                        $fatal(1, "Symbol %0d: expected %b got %b",
                               received, expected[received], observed);
                    if (received == 5 || received == 7) comma_count = comma_count + 1;
                    received = received + 1;
                    position = 0;
                end else
                    position = position + 1;
            end else if ((bits != 0 && received < SYMBOLS) || tx_valid !== 1'b0)
                $fatal(1, "Unexpected gap or unknown valid signal");
        end
    end

    initial begin
        #(20 * SYMBOLS * 10);
        $fatal(1, "Testbench timeout");
    end
endmodule
