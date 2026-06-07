//==============================================================================
// bf19_exp.sv  (TOP MODULE)
//------------------------------------------------------------------------------
// Fully combinational circuit that computes e^x in bf19 format
//
// Architecture:
//   1. Special case detector (parallel, for bypass)
//   2. bf19_multiplier: y = x * log2(e)
//   3. range_split: y -> (n, f)
//   4. Polynomial computation (Horner): P(f) = ((((c4*f + c3)*f + c2)*f + c1)*f + c0)
//      4 multiplications + 4 additions chained through multiplier and adder modules
//   5. output_packer: e^x = 2^n * P(f), with special-case override
//
// Total submodule instance count:
//   - 1 special_case_detector
//   - 1 range_split
//   - 5 bf19_multiplier (1 range reduction + 4 polynomial)
//   - 4 bf19_adder (polynomial)
//   - 1 output_packer
//==============================================================================

module bf19_exp
    import bf19_pkg::*;
(
    // Input
    input  bf19_t x,            // 19-bit floating-point input

    // Output
    output bf19_t result        // 19-bit floating-point e^x result
);

    // Polynomial coefficients are imported from bf19_pkg

    bf19_t log2e_const;
    bf19_t coeff_c0, coeff_c1, coeff_c2, coeff_c3, coeff_c4;
 
    assign log2e_const = 19'b0_01111111_0111000101;  // ~1.4427
    assign coeff_c0    = 19'b0_01111111_0000000000;  // ~1.0
    assign coeff_c1    = 19'b0_01111110_0110001011;  // ~0.6930
    assign coeff_c2    = 19'b0_01111100_1110111000;  // ~0.2416
    assign coeff_c3    = 19'b0_01111010_1010011101;  // ~0.0517
    assign coeff_c4    = 19'b0_01111000_1100000011;  // ~0.0137
 
    //--------------------------------------------------------------------------
    // Internal wires
    //--------------------------------------------------------------------------
 
    // Range reduction stage
    bf19_t              y;                // x * log2(e)
    logic signed [7:0]  n;                // Integer part of y
    bf19_t              f;                // Fractional part of y
 
    // Intermediate polynomial computation results (Horner)
    // P(f) = ((((c4*f + c3)*f + c2)*f + c1)*f + c0)
    bf19_t              mul1_out;         // c4 * f
    bf19_t              add1_out;         // c4*f + c3
    bf19_t              mul2_out;         // (c4*f + c3) * f
    bf19_t              add2_out;         // (c4*f + c3)*f + c2
    bf19_t              mul3_out;         // ((c4*f + c3)*f + c2) * f
    bf19_t              add3_out;         // ((c4*f + c3)*f + c2)*f + c1
    bf19_t              mul4_out;         // (((c4*f + c3)*f + c2)*f + c1) * f
    bf19_t              mantissa_2f;      // ...*f + c0 = polynomial result = 2^f
 
    // Special-case signals
    special_case_t      special_flag;
    bf19_t              override_value;
 
    //--------------------------------------------------------------------------
    // 1. Special-case detection (runs in parallel and is applied at the final stage)
    //--------------------------------------------------------------------------
    special_case_detector u_special_case (
        .x              (x),
        .special_flag   (special_flag),
        .override_value (override_value)
    );
 
    //--------------------------------------------------------------------------
    // 2. Range reduction: y = x * log2(e)
    //--------------------------------------------------------------------------
    bf19_multiplier u_range_mul (
        .a      (x),
        .b      (log2e_const),
        .result (y)
    );
 
    //--------------------------------------------------------------------------
    // 3. Split y into (n, f)
    //    y = n + f, n integer, f in [0, 1)
    //--------------------------------------------------------------------------
    range_split u_split (
        .y  (y),
        .n  (n),
        .f  (f)
    );
 
    //--------------------------------------------------------------------------
    // 4. Polynomial computation (Horner scheme)
    //    P(f) = ((((c4*f + c3)*f + c2)*f + c1)*f + c0)
    //    Multiplier and adder chain
    //--------------------------------------------------------------------------
 
    // Step 1: c4 * f
    bf19_multiplier u_poly_mul1 (
        .a      (coeff_c4),
        .b      (f),
        .result (mul1_out)
    );
 
    // Step 2: + c3
    bf19_adder u_poly_add1 (
        .a      (mul1_out),
        .b      (coeff_c3),
        .result (add1_out)
    );
 
    // Step 3: * f
    bf19_multiplier u_poly_mul2 (
        .a      (add1_out),
        .b      (f),
        .result (mul2_out)
    );
 
    // Step 4: + c2
    bf19_adder u_poly_add2 (
        .a      (mul2_out),
        .b      (coeff_c2),
        .result (add2_out)
    );
 
    // Step 5: * f
    bf19_multiplier u_poly_mul3 (
        .a      (add2_out),
        .b      (f),
        .result (mul3_out)
    );
 
    // Step 6: + c1
    bf19_adder u_poly_add3 (
        .a      (mul3_out),
        .b      (coeff_c1),
        .result (add3_out)
    );
 
    // Step 7: * f
    bf19_multiplier u_poly_mul4 (
        .a      (add3_out),
        .b      (f),
        .result (mul4_out)
    );
 
    // Step 8: + c0 -> polynomial result = 2^f
    bf19_adder u_poly_add4 (
        .a      (mul4_out),
        .b      (coeff_c0),
        .result (mantissa_2f)
    );
 
    //--------------------------------------------------------------------------
    // 5. Combine the result: e^x = 2^n * P(f)
    //    Special-case override is applied here
    //--------------------------------------------------------------------------
    output_packer u_packer (
        .mantissa_2f    (mantissa_2f),
        .n              (n),
        .special_flag   (special_flag),
        .override_value (override_value),
        .result         (result)
    );
    
endmodule : bf19_exp
