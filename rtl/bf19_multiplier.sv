//==============================================================================
// bf19_multiplier.sv
//------------------------------------------------------------------------------
// Combinational multiplication in bf19 format: result = a * b
//
// Steps:
//   1. XOR the sign bits
//   2. Add exponents and subtract the bias
//   3. Multiply mantissas (with hidden 1, 11x11 = 22-bit)
//   4. Normalize (if result is greater than 2, shift right by 1 and increment exponent)
//   5. Reduce to a 10-bit mantissa with round-to-nearest-even
//   6. Check special cases (NaN, Inf, zero, FTZ)
//
// Subnormal inputs are handled as zero with FTZ
//==============================================================================

module bf19_multiplier
    import bf19_pkg::*;
(
    // Inputs
    input  bf19_t a,            // 19-bit multiplier
    input  bf19_t b,            // 19-bit multiplicand

    // Output
    output bf19_t result        // 19-bit product result

    // Optional debug/flag outputs (add if needed):
    // output logic overflow_flag,    // Did the result overflow to Inf?
    // output logic underflow_flag,   // Did the result become subnormal (0 with FTZ)?
    // output logic invalid_flag      // Inf*0 or NaN condition
);

    logic   [BF19_MANT_WIDTH:0]         extendet_mantissa_a,extendet_mantissa_b;
    logic   [BF19_MANT_WIDTH:0]         norm_mantissa_ext;
    logic   [BF19_MANT_WIDTH-1:0]       norm_mantissa;
    logic   [(2*BF19_MANT_WIDTH)+1:0]   product_of_mantissa;
    logic   [(2*BF19_MANT_WIDTH)+1:0]   normalized_product;
    logic   [(BF19_EXP_WIDTH):0]        sum_of_exponent;
    logic                               normalization;
    logic                               guard;
    logic                               round;
    logic                               round_up;
    logic   [BF19_MANT_WIDTH-2:0]       sticky;
    logic                               is_a_zero,is_b_zero;
    logic                               is_a_nan,is_b_nan;
    
    assign extendet_mantissa_a = {1'b1,a.mantissa};
    assign extendet_mantissa_b = {1'b1,b.mantissa};
    assign is_a_zero           = (a.exponent == 'd0);
    assign is_b_zero           = (b.exponent == 'd0);
    assign is_a_nan            = (a.exponent == 'hff) && (a.mantissa != 'd0);
    assign is_b_nan            = (b.exponent == 'hff) && (b.mantissa != 'd0);
    assign is_a_inf            = (a.exponent == 'hff) && (a.mantissa == 'd0);
    assign is_b_inf            = (b.exponent == 'hff) && (b.mantissa == 'd0);
    
    
    assign product_of_mantissa = extendet_mantissa_a * extendet_mantissa_b;
    assign normalization = product_of_mantissa[21];
    assign normalized_product = normalization ? product_of_mantissa : product_of_mantissa << 1;
    assign sum_of_exponent =    a.exponent + b.exponent ;
    assign is_exponent_overflow     = sum_of_exponent > 'd382; // 254 + 254 -127 +1
    assign is_exponent_underflow    = sum_of_exponent < 'd127;//  -1+1
    
    assign norm_mantissa    = normalized_product[20:11];
    assign guard            = normalized_product[10] ;
    assign round            = normalized_product[9];
    assign sticky           = normalized_product[8:0];
    assign round_up         = guard && (round | sticky | norm_mantissa[0]);
    assign norm_mantissa_ext= norm_mantissa + round_up;
    
    assign result.sign = a.sign ^ b.sign;
    
    assign result.exponent =    (is_a_zero  && is_b_inf) || (is_a_inf && is_b_zero) ? 'hFF:        //ans: NAN
                                (is_a_zero || is_b_zero)                            ? 'd0 :         //Ans 0: 0*x
                                (is_a_inf || is_b_inf)                              ? 'hFF:         //Ans inf: inf*x
                                (is_a_nan || is_b_nan)                              ? 'hFF:
                                is_exponent_overflow                                ? 'hFF:
                                is_exponent_underflow                               ? 'd0 :
                                sum_of_exponent - 'd127 + normalization + norm_mantissa_ext[10];
        
    assign result.mantissa =    (is_a_zero  && is_b_inf) || (is_a_inf && is_b_zero) ?   {1'b1,{(BF19_MANT_WIDTH-1){1'd0}}} :
                                (is_a_zero || is_b_zero)                            ?   'd0 : 
                                (is_a_inf || is_b_inf)                              ?   'd0:
                                (is_a_nan || is_b_nan)                              ?   {1'b1,{(BF19_MANT_WIDTH-1){1'd0}}}:
                                is_exponent_overflow                                ?   'd0:
                                is_exponent_underflow                               ?   'd0 :
                                norm_mantissa_ext[10]                               ?   'd0 : 
                                                                                        norm_mantissa_ext[9:0] ;

endmodule : bf19_multiplier
