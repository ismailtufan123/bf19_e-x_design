//==============================================================================
// bf19_adder.sv  (swap-based, single-shifter optimized version)
//------------------------------------------------------------------------------
// Combinational addition in bf19 format: result = a + b
// Subnormal -> FTZ, Inf + (-Inf) = NaN
//
// Optimization strategy:
//   1. SWAP: choose the larger/smaller operand once with one magnitude compare
//   2. Use a single alignment shifter
//   3. effective_sub = (sign_a != sign_b): shared add/sub datapath
//   4. Use one normalize stage (LZC) and one round stage
//   5. Build result.sign/exp/mantissa from shared intermediate signals
//==============================================================================

module bf19_adder
    import bf19_pkg::*;
(
    input  bf19_t a,
    input  bf19_t b,
    output bf19_t result
);
    localparam int MW = BF19_MANT_WIDTH;   // 10
    localparam int G  = 3;                  // guard area for rounding

    //--------------------------------------------------------------------------
    // 1. Special-case detection
    //--------------------------------------------------------------------------
    logic a_inf, b_inf, a_nan, b_nan, a_zero, b_zero;
    assign a_inf  = (a.exponent == '1) && (a.mantissa == '0);
    assign b_inf  = (b.exponent == '1) && (b.mantissa == '0);
    assign a_nan  = (a.exponent == '1) && (a.mantissa != '0);
    assign b_nan  = (b.exponent == '1) && (b.mantissa != '0);
    assign a_zero = (a.exponent == '0);    // FTZ: subnormal is also treated as zero
    assign b_zero = (b.exponent == '0);

    logic special;
    logic result_is_nan, result_is_inf, result_inf_sign;
    assign result_is_nan   = a_nan | b_nan | (a_inf & b_inf & (a.sign ^ b.sign));
    assign result_is_inf   = a_inf | b_inf;
    assign result_inf_sign = a_inf ? a.sign : b.sign;
    assign special         = result_is_nan | result_is_inf;

    //--------------------------------------------------------------------------
    // 2. SWAP: choose the operand with the larger magnitude
    //    big = larger operand, sml = smaller operand
    //--------------------------------------------------------------------------
    logic a_ge_b;
    assign a_ge_b = ({a.exponent, a.mantissa} >= {b.exponent, b.mantissa});

    logic [MW:0]  big_mant, sml_mant;      // includes hidden 1 (11-bit)
    logic [7:0]   big_exp,  sml_exp;
    logic         result_sign;

    assign big_mant    = a_ge_b ? {1'b1, a.mantissa} : {1'b1, b.mantissa};
    assign sml_mant    = a_ge_b ? {1'b1, b.mantissa} : {1'b1, a.mantissa};
    assign big_exp     = a_ge_b ? a.exponent : b.exponent;
    assign sml_exp     = a_ge_b ? b.exponent : a.exponent;
    assign result_sign = a_ge_b ? a.sign : b.sign;   // result sign follows the larger operand

    logic effective_sub;                   // different signs -> subtraction
    assign effective_sub = a.sign ^ b.sign;

    //--------------------------------------------------------------------------
    // 3. Single alignment shifter
    //    Keep big fixed and shift sml right by (big_exp - sml_exp).
    //    Extend with G guard bits to preserve rounding information.
    //--------------------------------------------------------------------------
    logic [7:0] exp_diff;
    assign exp_diff = big_exp - sml_exp;

    logic [MW+G:0] big_ext, sml_ext;       // (11+G) bits plus carry headroom
    assign big_ext = {1'b0, big_mant, {G{1'b0}}};   // carry bit + mantissa + guard
    assign sml_ext = {1'b0, sml_mant, {G{1'b0}}};

    // If exp_diff is too large, the smaller operand disappears except sticky.
    logic [MW+G:0] sml_shifted;
    assign sml_shifted = (exp_diff > (MW+G)) ? '0 : (sml_ext >> exp_diff);

    // Sticky bit from information lost during alignment.
    logic shift_sticky;
    assign shift_sticky = (exp_diff == 0) ? 1'b0 :
                          (exp_diff > (MW+G)) ? (|sml_ext) :
                          (|(sml_ext & ((({(MW+G+1){1'b1}}) << 0) >> ((MW+G+1) - exp_diff))));

    //--------------------------------------------------------------------------
    // 4. Shared add/sub datapath
    //--------------------------------------------------------------------------
    logic [MW+G+1:0] sum_raw;              // +1 carry bit
    assign sum_raw = effective_sub ? ({1'b0, big_ext} - {1'b0, sml_shifted})
                                   : ({1'b0, big_ext} + {1'b0, sml_shifted});

    //--------------------------------------------------------------------------
    // 5. Normalize (single LZC) and adjust exponent
    //    Addition may carry and shift right by one. Subtraction uses leading-zero
    //    normalization and shifts left.
    //--------------------------------------------------------------------------
    logic carry;
    assign carry = sum_raw[MW+G+1];

    // LZC: find the leftmost 1 in the subtraction result.
    logic [4:0] lzc;
    integer k;
    always_comb begin
        lzc = 5'd31;
        for (k = 0; k <= MW+G+1; k = k + 1)
            if (sum_raw[MW+G+1 - k]) begin lzc = k[4:0]; break; end
    end

    // Normalized mantissa target MSB position is bit(MW+G).
    logic [MW+G+1:0] mant_norm;
    logic signed [9:0] exp_adj;

    assign mant_norm = carry          ? (sum_raw >> 1) :
                       (lzc >= 1)     ? (sum_raw << (lzc-1)) :
                                        sum_raw;
    assign exp_adj   = carry          ? 10'sd1 :
                       -$signed({5'b0, lzc} - 10'sd1);

    //--------------------------------------------------------------------------
    // 6. Round-to-nearest-even
    //    mant_norm format: [carry][1.mantissa(10)][guard][round][sticky...]
    //--------------------------------------------------------------------------
    logic [9:0] mant_trunc;
    logic r_guard, r_round, r_sticky, round_up;
    assign mant_trunc = mant_norm[MW+G-1 -: MW];   // 10-bit
    assign r_guard    = mant_norm[G-1];
    assign r_round    = (G >= 2) ? mant_norm[G-2] : 1'b0;
    assign r_sticky   = ((G >= 3) ? |mant_norm[G-3:0] : 1'b0) | shift_sticky;
    assign round_up   = r_guard & (r_round | r_sticky | mant_trunc[0]);

    logic [MW:0] mant_rounded;             // may carry out by one bit
    assign mant_rounded = mant_trunc + round_up;

    //--------------------------------------------------------------------------
    // 7. Final exponent, including rounding carry, and output assembly
    //--------------------------------------------------------------------------
    logic signed [10:0] final_exp;
    assign final_exp = $signed({3'b0, big_exp}) + exp_adj + $signed({10'b0, mant_rounded[MW]});

    logic result_zero;                     // exact cancellation or two zeros
    assign result_zero = (sum_raw == '0) | (a_zero & b_zero);

    //--------------------------------------------------------------------------
    // Output priority: special > zero > overflow > underflow > normal
    //--------------------------------------------------------------------------
    assign result.sign = result_is_nan ? 1'b0 :
                         result_is_inf ? result_inf_sign :
                         result_zero   ? 1'b0 :
                                         result_sign;

    assign result.exponent = result_is_nan          ? 8'hFF :
                             result_is_inf           ? 8'hFF :
                             result_zero             ? 8'h00 :
                             (final_exp >= 11'sd255) ? 8'hFF :   // overflow
                             (final_exp <= 11'sd0)   ? 8'h00 :   // underflow (FTZ)
                                                       final_exp[7:0];

    assign result.mantissa = result_is_nan          ? {1'b1, {(MW-1){1'b0}}} :
                             result_is_inf           ? '0 :
                             result_zero             ? '0 :
                             (final_exp >= 11'sd255) ? '0 :
                             (final_exp <= 11'sd0)   ? '0 :
                                                       (mant_rounded[MW] ? '0 : mant_rounded[MW-1:0]);

endmodule : bf19_adder
