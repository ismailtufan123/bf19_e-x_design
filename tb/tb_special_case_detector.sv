//==============================================================================
// tb_special_case_detector.sv
//------------------------------------------------------------------------------
// Comprehensive testbench for special_case_detector
// 22 test vectors: all special cases plus many boundary values
//==============================================================================

`timescale 1ns/1ps

module tb_special_case_detector
    import bf19_pkg::*;
();

    bf19_t          x;
    special_case_t  special_flag;
    bf19_t          override_value;

    special_case_detector dut (
        .x              (x),
        .special_flag   (special_flag),
        .override_value (override_value)
    );

    int test_num;
    int pass_count, fail_count;

    task automatic run_test (
        input bf19_t          x_in,
        input special_case_t  expected_flag,
        input bf19_t          expected_value,
        input string          test_name
    );
        x = x_in;
        #1;
        test_num++;

        if (expected_flag == SC_NORMAL) begin
            // In the normal case, override_value does not matter
            if (special_flag === expected_flag) begin
                pass_count++;
                $display("[PASS %0d] %s: x=%h flag=%s",
                         test_num, test_name, x_in, special_flag.name());
            end else begin
                fail_count++;
                $display("[FAIL %0d] %s: x=%h flag=%s (expected %s)",
                         test_num, test_name, x_in, special_flag.name(),
                         expected_flag.name());
            end
        end
        else begin
            if (special_flag === expected_flag && override_value === expected_value) begin
                pass_count++;
                $display("[PASS %0d] %s: x=%h flag=%s value=%h",
                         test_num, test_name, x_in, special_flag.name(), override_value);
            end else begin
                fail_count++;
                $display("[FAIL %0d] %s: x=%h flag=%s value=%h (exp flag=%s value=%h)",
                         test_num, test_name, x_in, special_flag.name(), override_value,
                         expected_flag.name(), expected_value);
            end
        end
    endtask

    initial begin
        $display("\n=== special_case_detector testbench ===\n");
        test_num = 0;
        pass_count = 0;
        fail_count = 0;

        //======================================================================
        // GROUP 1: Zero handling (e^0 = 1)
        //======================================================================

        // Test 1: +0
        run_test(
            19'b0_00000000_0000000000,   // +0
            SC_IS_ZERO,
            19'b0_01111111_0000000000,   // 1.0
            "x = +0 -> e^0 = 1"
        );

        // Test 2: -0
        run_test(
            19'b1_00000000_0000000000,   // -0
            SC_IS_ZERO,
            19'b0_01111111_0000000000,   // 1.0
            "x = -0 -> e^0 = 1"
        );

        //======================================================================
        // GROUP 2: Infinity
        //======================================================================

        // Test 3: +Inf
        run_test(
            19'b0_11111111_0000000000,   // +Inf
            SC_POS_INF,
            19'b0_11111111_0000000000,   // +Inf
            "x = +Inf -> e^x = +Inf"
        );

        // Test 4: -Inf
        run_test(
            19'b1_11111111_0000000000,   // -Inf
            SC_NEG_INF,
            19'b0_00000000_0000000000,   // 0
            "x = -Inf -> e^x = 0"
        );

        //======================================================================
        // GROUP 3: NaN variants
        //======================================================================

        // Test 5: qNaN
        run_test(
            19'b0_11111111_1000000000,   // qNaN
            SC_IS_NAN,
            19'b0_11111111_1000000000,   // qNaN
            "x = qNaN -> e^x = NaN"
        );

        // Test 6: sNaN
        run_test(
            19'b0_11111111_0100000000,   // sNaN-like
            SC_IS_NAN,
            19'b0_11111111_1000000000,   // qNaN
            "x = sNaN -> e^x = NaN"
        );

        // Test 7: NaN with negative sign
        run_test(
            19'b1_11111111_0011010110,   // negative NaN pattern
            SC_IS_NAN,
            19'b0_11111111_1000000000,   // qNaN
            "x = -NaN -> e^x = NaN"
        );

        // Test 8: NaN with all mantissa bits set
        run_test(
            19'b0_11111111_1111111111,   // NaN, full mantissa
            SC_IS_NAN,
            19'b0_11111111_1000000000,   // qNaN
            "x = NaN(full mant) -> e^x = NaN"
        );

        //======================================================================
        // GROUP 4: Overflow boundary (x > ~88.72)
        //======================================================================

        // Test 9: x = 89.0 -> overflow
        run_test(
            19'b0_10000101_0110010000,   // 89.0
            SC_OVERFLOW,
            19'b0_11111111_0000000000,   // +Inf
            "x = 89.0 -> overflow -> +Inf"
        );

        // Test 10: x = 100.0 -> overflow
        run_test(
            19'b0_10000101_1001000000,   // 100.0
            SC_OVERFLOW,
            19'b0_11111111_0000000000,   // +Inf
            "x = 100.0 -> overflow -> +Inf"
        );

        // Test 11: x = very large -> overflow
        run_test(
            19'b0_10001000_0000000000,   // 256.0
            SC_OVERFLOW,
            19'b0_11111111_0000000000,   // +Inf
            "x = 256.0 -> overflow -> +Inf"
        );

        //======================================================================
        // GROUP 5: Underflow boundary (x < ~-87.33)
        //======================================================================

        // Test 12: x = -88.0 -> underflow
        run_test(
            19'b1_10000101_0110000000,   // -88.0
            SC_UNDERFLOW,
            19'b0_00000000_0000000000,   // 0
            "x = -88.0 -> underflow -> 0"
        );

        // Test 13: x = -100.0 -> underflow
        run_test(
            19'b1_10000101_1001000000,   // -100.0
            SC_UNDERFLOW,
            19'b0_00000000_0000000000,   // 0
            "x = -100.0 -> underflow -> 0"
        );

        // Test 14: x = very negative -> underflow
        run_test(
            19'b1_10001000_0000000000,   // -256.0
            SC_UNDERFLOW,
            19'b0_00000000_0000000000,   // 0
            "x = -256.0 -> underflow -> 0"
        );

        //======================================================================
        // GROUP 6: Normal cases (within valid range)
        //======================================================================

        // Test 15: x = 1.0
        run_test(
            19'b0_01111111_0000000000,   // 1.0
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            "x = 1.0 -> normal path"
        );

        // Test 16: x = -1.0
        run_test(
            19'b1_01111111_0000000000,   // -1.0
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            "x = -1.0 -> normal path"
        );

        // Test 17: x = 88.0 (just below overflow)
        run_test(
            19'b0_10000101_0110000000,   // 88.0
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            "x = 88.0 -> normal (boundary)"
        );

        // Test 18: x = -87.0 (just above underflow)
        run_test(
            19'b1_10000101_0101110000,   // -87.0
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            "x = -87.0 -> normal (boundary)"
        );

        // Test 19: x = 9.25 (mid range)
        run_test(
            19'b0_10000010_0010100000,   // 9.25
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            "x = 9.25 -> normal path"
        );

        // Test 20: x = 0.0739 (small normal)
        run_test(
            19'b0_01111011_0010111011,   // 0.0739
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            "x = 0.0739 -> normal path"
        );

        //======================================================================
        // GROUP 7: Subnormal -> FTZ
        //======================================================================

        // Test 21: smallest subnormal -> treated as 0 -> e^0 = 1
        run_test(
            19'b0_00000000_0000000001,   // smallest subnormal
            SC_IS_ZERO,
            19'b0_01111111_0000000000,   // 1.0
            "x = smallest subnormal -> FTZ -> e^0 = 1"
        );

        // Test 22: larger subnormal -> still FTZ -> e^0 = 1
        run_test(
            19'b0_00000000_1111111111,   // largest subnormal
            SC_IS_ZERO,
            19'b0_01111111_0000000000,   // 1.0
            "x = largest subnormal -> FTZ -> e^0 = 1"
        );

        //======================================================================
        // Test summary
        //======================================================================
        $display("\n=== Test Summary ===");
        $display("Total tests: %0d", test_num);
        $display("Passed:      %0d", pass_count);
        $display("Failed:      %0d", fail_count);
        $display("====================\n");
        $finish;
    end

    initial begin
        $dumpfile("tb_special_case_detector.vcd");
        $dumpvars(0, tb_special_case_detector);
    end

endmodule : tb_special_case_detector
