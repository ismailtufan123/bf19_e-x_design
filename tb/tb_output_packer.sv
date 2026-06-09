//==============================================================================
// tb_output_packer.sv
//------------------------------------------------------------------------------
// Comprehensive testbench for the output_packer module
// 24 test vectors:
//   - Normal pack operations (various n values)
//   - Irregular mantissa + n combinations
//   - Special-case override (Inf, NaN, zero, one)
//   - Overflow/underflow during packing
//   - Mantissa overflow and boundary cases
//==============================================================================

`timescale 1ns/1ps

module tb_output_packer
    import bf19_pkg::*;
();

    bf19_t              mantissa_2f;
    logic signed [7:0]  n;
    special_case_t      special_flag;
    bf19_t              override_value;
    bf19_t              result;

    output_packer dut (
        .mantissa_2f    (mantissa_2f),
        .n              (n),
        .special_flag   (special_flag),
        .override_value (override_value),
        .result         (result)
    );

    int test_num;
    int pass_count, fail_count;

    task automatic run_test (
        input bf19_t             m_in,
        input logic signed [7:0] n_in,
        input special_case_t     flag_in,
        input bf19_t             ov_in,
        input bf19_t             expected,
        input string             test_name
    );
        mantissa_2f    = m_in;
        n              = n_in;
        special_flag   = flag_in;
        override_value = ov_in;
        #1;
        test_num++;

        if (result === expected) begin
            pass_count++;
            $display("[PASS %0d] %s: result=%h", test_num, test_name, result);
        end else begin
            fail_count++;
            $display("[FAIL %0d] %s: result=%h (expected %h)",
                     test_num, test_name, result, expected);
        end
    endtask

    initial begin
        $display("\n=== output_packer testbench ===\n");
        test_num = 0;
        pass_count = 0;
        fail_count = 0;

        //======================================================================
        // GROUP 1: Normal pack with various n
        //======================================================================

        // Test 1: 1.0 * 2^0 = 1.0
        run_test(
            19'b0_01111111_0000000000,   // 1.0
            8'sd0,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_01111111_0000000000,   // 1.0
            "1.0 * 2^0 = 1.0"
        );

        // Test 2: 1.0 * 2^3 = 8.0
        run_test(
            19'b0_01111111_0000000000,   // 1.0
            8'sd3,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_10000010_0000000000,   // 8.0
            "1.0 * 2^3 = 8.0"
        );

        // Test 3: 1.0 * 2^(-2) = 0.25
        run_test(
            19'b0_01111111_0000000000,   // 1.0
            -8'sd2,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_01111101_0000000000,   // 0.25
            "1.0 * 2^(-2) = 0.25"
        );

        // Test 4: 1.5 * 2^2 = 6.0
        run_test(
            19'b0_01111111_1000000000,   // 1.5
            8'sd2,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_10000001_1000000000,   // 6.0
            "1.5 * 2^2 = 6.0"
        );

        // Test 5: 1.0 * 2^10 = 1024.0
        run_test(
            19'b0_01111111_0000000000,   // 1.0
            8'sd10,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_10001001_0000000000,   // 1024.0
            "1.0 * 2^10 = 1024.0"
        );

        // Test 6: 1.0 * 2^(-10) = ~0.000977
        run_test(
            19'b0_01111111_0000000000,   // 1.0
            -8'sd10,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_01110101_0000000000,   // 2^-10
            "1.0 * 2^(-10) = 2^-10"
        );

        //======================================================================
        // GROUP 2: Weird mantissa + n combinations
        //======================================================================

        // Test 7: 1.71875 * 2^5 = 55.0
        // 1.71875 = 0 01111111 1011100000 ; *32 = 55
        run_test(
            19'b0_01111111_1011100000,   // 1.71875
            8'sd5,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_10000100_1011100000,   // 55.0
            "1.71875 * 2^5 = 55.0"
        );

        // Test 8: 1.3330078125 * 2^7 = 170.625
        run_test(
            19'b0_01111111_0101010101,   // 1.3330078125
            8'sd7,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_10000110_0101010101,   // 170.625
            "1.333 * 2^7 = 170.625"
        );

        // Test 9: 1.9990234375 * 2^(-3) = ~0.2498
        run_test(
            19'b0_01111111_1111111111,   // 1.9990234375
            -8'sd3,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_01111100_1111111111,   // 1.999.../8
            "1.999 * 2^(-3)"
        );

        // Test 10: 1.0009765625 * 2^15
        run_test(
            19'b0_01111111_0000000001,   // 1.0009765625
            8'sd15,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_10001110_0000000001,   // *2^15
            "1.0009765625 * 2^15"
        );

        // Test 11: 1.5 * 2^(-7)
        run_test(
            19'b0_01111111_1000000000,   // 1.5
            -8'sd7,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_01111000_1000000000,   // 1.5 * 2^-7
            "1.5 * 2^(-7)"
        );

        //======================================================================
        // GROUP 3: Large valid results near boundary
        //======================================================================

        // Test 12: 1.0 * 2^127 = 2^127 (large but valid)
        run_test(
            19'b0_01111111_0000000000,   // 1.0
            8'sd127,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_11111110_0000000000,   // 2^127
            "1.0 * 2^127 (near max)"
        );

        // Test 13: 1.0 * 2^(-126) = smallest normal
        run_test(
            19'b0_01111111_0000000000,   // 1.0
            -8'sd126,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_00000001_0000000000,   // 2^-126 smallest normal
            "1.0 * 2^(-126) = smallest normal"
        );

        //======================================================================
        // GROUP 4: Special case overrides
        //======================================================================

        // Test 14: Override +Inf
        run_test(
            19'b0_01111111_0000000000,   // ignored
            8'sd5,                       // ignored
            SC_POS_INF,
            19'b0_11111111_0000000000,   // +Inf override
            19'b0_11111111_0000000000,   // +Inf
            "Override +Inf"
        );

        // Test 15: Override NaN
        run_test(
            19'b0_01111111_0000000000,   // ignored
            8'sd5,                       // ignored
            SC_IS_NAN,
            19'b0_11111111_1000000000,   // NaN override
            19'b0_11111111_1000000000,   // NaN
            "Override NaN"
        );

        // Test 16: Override 0 (from -Inf)
        run_test(
            19'b0_01111111_0000000000,   // ignored
            8'sd5,                       // ignored
            SC_NEG_INF,
            19'b0_00000000_0000000000,   // 0 override
            19'b0_00000000_0000000000,   // 0
            "Override 0 (from -Inf)"
        );

        // Test 17: Override 1.0 (from x=0)
        run_test(
            19'b0_01111111_0000000000,   // ignored
            8'sd5,                       // ignored
            SC_IS_ZERO,
            19'b0_01111111_0000000000,   // 1.0 override
            19'b0_01111111_0000000000,   // 1.0
            "Override 1.0 (from x=0)"
        );

        // Test 18: Override should ignore garbage mantissa/n
        run_test(
            19'b0_11111111_1111111111,   // garbage mantissa
            -8'sd99,                     // garbage n
            SC_OVERFLOW,
            19'b0_11111111_0000000000,   // +Inf override
            19'b0_11111111_0000000000,   // +Inf (override wins)
            "Override wins over garbage inputs"
        );

        // Test 19: Override 0 from underflow special case
        run_test(
            19'b0_01111111_0000000000,   // ignored
            8'sd0,                       // ignored
            SC_UNDERFLOW,
            19'b0_00000000_0000000000,   // 0 override
            19'b0_00000000_0000000000,   // 0
            "Override 0 (from underflow)"
        );

        //======================================================================
        // GROUP 5: Overflow / underflow during pack
        //======================================================================

        // Test 20: Pack overflow: exp pushed beyond 255
        run_test(
            19'b0_01111111_0000000000,   // 1.0
            8'sd128,                     // 128 + 127 = 255 -> Inf
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_11111111_0000000000,   // +Inf
            "Pack overflow (n=128) -> +Inf"
        );

        // Test 21: Pack big overflow
        run_test(
            19'b0_01111111_1000000000,   // 1.5
            8'sd120,                     // way over
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_11111111_0000000000,   // +Inf
            "Pack overflow (n=120, mant 1.5) -> +Inf"
        );

        // Test 22: Pack underflow with FTZ
        run_test(
            19'b0_01111111_0000000000,   // 1.0
            -8'sd128,                    // exp below 1
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_00000000_0000000000,   // 0 (FTZ)
            "Pack underflow (n=-128) -> 0"
        );

        // Test 23: Pack deep underflow
        run_test(
            19'b0_01111111_1000000000,   // 1.5
            -8'sd127,                    // 1.5 * 2^-127 below smallest normal
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_00000000_0000000000,   // 0 (FTZ)
            "Pack underflow (n=-127, mant 1.5) -> 0"
        );

        //======================================================================
        // GROUP 6: Edge mantissa
        //======================================================================

        // Test 24: Max mantissa, n=0 -> stays as is
        run_test(
            19'b0_01111111_1111111111,   // 1.9990234375
            8'sd0,
            SC_NORMAL,
            19'b0_00000000_0000000000,   // don't care
            19'b0_01111111_1111111111,   // 1.9990234375
            "max mantissa, n=0"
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
        $dumpfile("tb_output_packer.vcd");
        $dumpvars(0, tb_output_packer);
    end

endmodule : tb_output_packer
