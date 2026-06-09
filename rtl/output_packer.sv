//==============================================================================
// output_packer.sv
//------------------------------------------------------------------------------
// Combines polynomial result 2^f and integer n to produce the bf19 encoding of e^x
//   e^x = 2^n * 2^f = 2^n * mantissa_2f
//
// Polynomial result mantissa_2f is in 1.xxx form (between 1 and 2).
// Therefore, the result mantissa = mantissa_2f.mantissa
// The result exponent = mantissa_2f.exponent + n
//
// Special-case override:
//   If special_flag != SC_NORMAL, override_value is used directly
//
// Overflow/underflow checks:
//   - final_exp >= 255 -> +Inf (overflow)
//   - final_exp <= 0   -> 0 (underflow with FTZ)
//==============================================================================

module output_packer
    import bf19_pkg::*;
(
    // Inputs
    input  bf19_t              mantissa_2f,      // Polynomial result, 2^f value
    input  logic signed [7:0]  n,                // Integer exponent
    input  special_case_t      special_flag,     // Special-case flag
    input  bf19_t              override_value,   // Special-case result

    // Output
    output bf19_t              result            // Final e^x value
);
  
    logic signed [9:0] sum_of_exponent;
    assign sum_of_exponent = $signed({2'b00, mantissa_2f.exponent}) + $signed({{2{n[7]}}, n});

    assign  result.sign =   (special_flag == SC_IS_ZERO)    ? override_value.sign:
                            (special_flag == SC_POS_INF)    ? override_value.sign:
                            (special_flag == SC_NEG_INF)    ? override_value.sign:
                            (special_flag == SC_IS_NAN)     ? override_value.sign:
                            (special_flag == SC_OVERFLOW)   ? override_value.sign:
                            (special_flag == SC_UNDERFLOW)  ? override_value.sign:
                            (special_flag == SC_NORMAL)     ? mantissa_2f.sign   : 1'd0;
    
    assign  result.exponent =   (special_flag == SC_IS_ZERO)                                ? override_value.exponent:
                                (special_flag == SC_POS_INF)                                ? override_value.exponent:
                                (special_flag == SC_NEG_INF)                                ? override_value.exponent:
                                (special_flag == SC_IS_NAN)                                 ? override_value.exponent:
                                (special_flag == SC_OVERFLOW)                               ? override_value.exponent:
                                (special_flag == SC_UNDERFLOW)                              ? override_value.exponent:
                                (special_flag == SC_NORMAL) && (sum_of_exponent >= 10'sd255)? 8'hFF :     // overflow -> Inf
                                (special_flag == SC_NORMAL) && (sum_of_exponent <= 10'sd0)  ? 8'h00 :     // underflow -> 0
                                (special_flag == SC_NORMAL)                                 ? sum_of_exponent[7:0] : '0;
    
    assign  result.mantissa =   (special_flag == SC_IS_ZERO)                                ? override_value.mantissa:
                                (special_flag == SC_POS_INF)                                ? override_value.mantissa:
                                (special_flag == SC_NEG_INF)                                ? override_value.mantissa:
                                (special_flag == SC_IS_NAN)                                 ? override_value.mantissa:
                                (special_flag == SC_OVERFLOW)                               ? override_value.mantissa:
                                (special_flag == SC_UNDERFLOW)                              ? override_value.mantissa:
                                (special_flag == SC_NORMAL) && (sum_of_exponent >= 10'sd255)? '0 :         // Inf mantissa = 0
                                (special_flag == SC_NORMAL) && (sum_of_exponent <= 10'sd0)  ? '0 :         // 0 mantissa = 0
                                (special_flag == SC_NORMAL)                                 ? mantissa_2f.mantissa : '0;

endmodule : output_packer
