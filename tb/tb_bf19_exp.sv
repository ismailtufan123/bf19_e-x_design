//==============================================================================
// tb_bf19_exp.sv
//------------------------------------------------------------------------------
// Comprehensive testbench for the top-level bf19_exp module
// 30 test vectors:
//   - Special cases (exact match): e^0, e^Inf, e^NaN
//   - Mathematical identities: e^ln2, e^ln10
//   - Irregular points: e^9.25, e^-17.625, e^12.34 ...
//   - Boundary values: overflow, underflow
//
// Normal computations use ULP tolerance because of the polynomial approximation.
// Special cases use tolerance=0 (exact match).
//==============================================================================

`timescale 1ns/1ps

module tb_bf19_exp
    import bf19_pkg::*;
();

    bf19_t x;
    bf19_t result;

    bf19_exp dut (
        .x      (x),
        .result (result)
    );

    int test_num;
    int pass_count, fail_count;
    int max_ulp_seen;
    int total_ulp;

    task automatic run_test (
        input bf19_t  x_in,
        input bf19_t  expected,
        input int     tolerance_ulp,
        input string  test_name
    );
        int ulp_diff;
        int unsigned a, b;
        x = x_in;
        #1;
        test_num++;

        // Extend the 19-bit pattern to a 32-bit int (width-clean)
        a = {13'b0, result};
        b = {13'b0, expected};
        ulp_diff = (a > b) ? (a - b) : (b - a);

        if (result === expected) begin
            pass_count++;
            $display("[PASS %0d] %s: x=%h result=%h", test_num, test_name, x_in, result);
        end
        else if (ulp_diff <= tolerance_ulp) begin
            pass_count++;
            $display("[PASS %0d] %s: x=%h result=%h (ULP diff=%0d)",
                     test_num, test_name, x_in, result, ulp_diff);
        end
        else begin
            fail_count++;
            $display("[FAIL %0d] %s: x=%h result=%h (expected %h, ULP diff=%0d)",
                     test_num, test_name, x_in, result, expected, ulp_diff);
        end

        if (ulp_diff > max_ulp_seen) max_ulp_seen = ulp_diff;
        total_ulp += ulp_diff;
    endtask

    initial begin
        $display("\n=== bf19_exp top-level testbench ===\n");
        test_num = 0;
        pass_count = 0;
        fail_count = 0;
        max_ulp_seen = 0;
        total_ulp = 0;

        //======================================================================
        // GROUP 1: Special cases (exact match, tolerance = 0)
        //======================================================================

        // Test 1: e^0 = 1.0
        run_test(
            19'b0_00000000_0000000000,   // x = 0
            19'b0_01111111_0000000000,   // 1.0
            0,
            "e^0 = 1"
        );

        // Test 2: e^(-0) = 1.0
        run_test(
            19'b1_00000000_0000000000,   // x = -0
            19'b0_01111111_0000000000,   // 1.0
            0,
            "e^(-0) = 1"
        );

        // Test 3: e^(+Inf) = +Inf
        run_test(
            19'b0_11111111_0000000000,   // +Inf
            19'b0_11111111_0000000000,   // +Inf
            0,
            "e^(+Inf) = +Inf"
        );

        // Test 4: e^(-Inf) = 0
        run_test(
            19'b1_11111111_0000000000,   // -Inf
            19'b0_00000000_0000000000,   // 0
            0,
            "e^(-Inf) = 0"
        );

        // Test 5: e^NaN = NaN
        run_test(
            19'b0_11111111_1000000000,   // NaN
            19'b0_11111111_1000000000,   // NaN
            0,
            "e^NaN = NaN"
        );

        //======================================================================
        // GROUP 2: Mathematical identities
        //======================================================================

        // Test 6: e^1 ~ 2.71828
        run_test(
            19'b0_01111111_0000000000,   // 1.0
            19'b0_10000000_0101110000,   // ~e
            5,
            "e^1 ~ 2.71828"
        );

        // Test 7: e^(-1) ~ 1/e
        run_test(
            19'b1_01111111_0000000000,   // -1.0
            19'b0_01111101_0111100011,   // ~1/e
            5,
            "e^(-1) ~ 1/e"
        );

        // Test 8: e^ln(2) = 2.0
        run_test(
            19'b0_01111110_0110001100,   // ~ln(2)
            19'b0_10000000_0000000000,   // 2.0
            5,
            "e^ln(2) = 2"
        );

        // Test 9: e^ln(10) = 10.0
        run_test(
            19'b0_10000000_0010011011,   // ~ln(10)
            19'b0_10000010_0100000000,   // 10.0
            5,
            "e^ln(10) = 10"
        );

        //======================================================================
        // GROUP 3: Mid-range positive values
        //======================================================================

        // Test 10: e^0.5 ~ 1.6487
        run_test(
            19'b0_01111110_0000000000,   // 0.5
            19'b0_01111111_1010011000,   // ~e^0.5
            5,
            "e^0.5 ~ 1.65"
        );

        // Test 11: e^2 ~ 7.389
        run_test(
            19'b0_10000000_0000000000,   // 2.0
            19'b0_10000001_1101100100,   // ~e^2
            5,
            "e^2 ~ 7.39"
        );

        // Test 12: e^5 ~ 148.4
        run_test(
            19'b0_10000001_0100000000,   // 5.0
            19'b0_10000110_0010100011,   // ~148.4
            5,
            "e^5 ~ 148"
        );

        // Test 13: e^7.5 ~ 1808
        run_test(
            19'b0_10000001_1110000000,   // 7.5
            19'b0_10001001_1100010000,   // ~1808
            8,
            "e^7.5 ~ 1808"
        );

        // Test 14: e^0.0739 ~ 1.0772
        run_test(
            19'b0_01111011_0010111011,   // 0.0739
            19'b0_01111111_0001001111,   // ~1.0772
            5,
            "e^0.0739 ~ 1.077"
        );

        // Test 15: e^0.001 ~ 1.001
        run_test(
            19'b0_01110101_0000011001,   // 0.001
            19'b0_01111111_0000000001,   // ~1.001
            5,
            "e^0.001 ~ 1.001"
        );

        //======================================================================
        // GROUP 4: Weird positive values
        //======================================================================

        // Test 16: e^9.25 ~ 10416
        run_test(
            19'b0_10000010_0010100000,   // 9.25
            19'b0_10001100_0100010110,   // ~10416
            8,
            "e^9.25 ~ 10416"
        );

        // Test 17: e^3.7 ~ 40.44
        run_test(
            19'b0_10000000_1101100110,   // 3.7
            19'b0_10000100_0100001110,   // ~40.44
            6,
            "e^3.7 ~ 40.44"
        );

        // Test 18: e^12.34 ~ 228608
        run_test(
            19'b0_10000010_1000101100,   // 12.34
            19'b0_10010000_1011111010,   // ~228608
            10,
            "e^12.34 ~ 228608"
        );

        // Test 19: e^25 ~ 7.2e10
        run_test(
            19'b0_10000011_1001000000,   // 25.0
            19'b0_10100011_0000110001,   // ~7.2e10
            10,
            "e^25 ~ 7.2e10"
        );

        // Test 20: e^44.4 ~ 1.9e19
        run_test(
            19'b0_10000100_0110001101,   // 44.4
            19'b0_10111111_0000101000,   // ~1.9e19
            12,
            "e^44.4 ~ 1.9e19"
        );

        //======================================================================
        // GROUP 5: Mid-range negative values
        //======================================================================

        // Test 21: e^(-0.5) ~ 0.6065
        run_test(
            19'b1_01111110_0000000000,   // -0.5
            19'b0_01111110_0011011010,   // ~e^-0.5
            5,
            "e^(-0.5) ~ 0.61"
        );

        // Test 22: e^(-5) ~ 0.00674
        run_test(
            19'b1_10000001_0100000000,   // -5.0
            19'b0_01110111_1011100110,   // ~0.00674
            6,
            "e^(-5) ~ 0.0067"
        );

        // Test 23: e^(-0.0739) ~ 0.9287
        run_test(
            19'b1_01111011_0010111011,   // -0.0739
            19'b0_01111110_1101101110,   // ~0.9287
            5,
            "e^(-0.0739) ~ 0.929"
        );

        // Test 24: e^(-3.7) ~ 0.0247
        run_test(
            19'b1_10000000_1101100110,   // -3.7
            19'b0_01111001_1001010100,   // ~0.0247
            6,
            "e^(-3.7) ~ 0.025"
        );

        // Test 25: e^(-7.5) ~ 0.000553
        run_test(
            19'b1_10000001_1110000000,   // -7.5
            19'b0_01110100_0010001000,   // ~0.000553
            8,
            "e^(-7.5) ~ 0.00055"
        );

        // Test 26: e^(-12.34) ~ 4.37e-6
        run_test(
            19'b1_10000010_1000101100,   // -12.34
            19'b0_01101101_0010010110,   // ~4.37e-6
            10,
            "e^(-12.34) ~ 4.4e-6"
        );

        // Test 27: e^(-25) ~ 1.39e-11
        run_test(
            19'b1_10000011_1001000000,   // -25.0
            19'b0_01011010_1110100011,   // ~1.39e-11
            10,
            "e^(-25) ~ 1.4e-11"
        );

        //======================================================================
        // GROUP 6: Boundary / extreme cases
        //======================================================================

        // Test 28: e^88 ~ 1.65e38 (near max representable)
        run_test(
            19'b0_10000101_0110000000,   // 88.0
            19'b0_11111101_1111000100,   // ~1.65e38
            12,
            "e^88 ~ 1.65e38 (near max)"
        );

        // Test 29: e^100 -> overflow -> +Inf (exact)
        run_test(
            19'b0_10000101_1001000000,   // 100.0
            19'b0_11111111_0000000000,   // +Inf
            0,
            "e^100 = Inf (overflow)"
        );

        // Test 30: e^(-100) -> underflow -> 0 (exact)
        run_test(
            19'b1_10000101_1001000000,   // -100.0
            19'b0_00000000_0000000000,   // 0
            0,
            "e^(-100) = 0 (underflow)"
        );

        //======================================================================
        // Test summary
        //======================================================================
        $display("\n=== Test Summary ===");
        $display("Total tests:        %0d", test_num);
        $display("Passed:             %0d", pass_count);
        $display("Failed:             %0d", fail_count);
        $display("Max ULP error:      %0d", max_ulp_seen);
        if (test_num > 0)
            $display("Mean ULP error:     %0d", total_ulp / test_num);
        $display("========================\n");
        $finish;
    end

    initial begin
        $dumpfile("tb_bf19_exp.vcd");
        $dumpvars(0, tb_bf19_exp);
    end

endmodule : tb_bf19_exp
