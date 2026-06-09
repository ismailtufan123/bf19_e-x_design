//==============================================================================
// special_case_detector.sv
//------------------------------------------------------------------------------
// Detects whether input x is a special case
// Used to bypass the rest of the pipeline
//
// Detected cases:
//   - x = NaN          -> e^x = NaN
//   - x = +Inf         -> e^x = +Inf
//   - x = -Inf         -> e^x = 0
//   - x = +/-0         -> e^x = 1
//   - x > +88.72       -> overflow, e^x = +Inf
//   - x < -87.33       -> underflow, e^x = 0 (FTZ)
//   - subnormal x      -> treated as zero with FTZ -> e^x = 1
//
// All other cases: SC_NORMAL, normal pipeline should run
//==============================================================================

module special_case_detector
    import bf19_pkg::*;
(
    // Input
    input  bf19_t         x,                // Number under test

    // Outputs
    output special_case_t special_flag,     // Detected special case
    output bf19_t         override_value    // Special-case result (ready for muxing)
);
    logic is_zero,is_nan,is_pos_inf,is_neg_inf,is_over,is_under;
    // Closest bf19 encoding for x = +88.72...: 0 10000101 0110001011
    // Closest bf19 encoding for x = -87.33...: 1 10000101 0101110101
    localparam logic [17:0] OVERFLOW_THRESHOLD  = 18'b10000101_0110001100; // Lower 18 bits of 89.0
    localparam logic [17:0] UNDERFLOW_THRESHOLD = 18'b10000101_0101110110; // Lower 18 bits of 88.0
    
    assign is_zero           = (x.exponent == 'd0) && (x.mantissa == 'd0);
    assign is_nan            = (x.exponent == 'hff) && (x.mantissa != 'd0); //
    assign is_pos_inf        = !(x.sign) && (x.exponent == 'hff) && (x.mantissa == 'd0);
    assign is_neg_inf        = (x.sign) && (x.exponent == 'hff) && (x.mantissa == 'd0);
    assign is_over           = !(x.sign) && ({x.exponent,x.mantissa} >= OVERFLOW_THRESHOLD);
    assign is_under          = (x.sign)  && ({x.exponent,x.mantissa} >= UNDERFLOW_THRESHOLD);

    
    assign special_flag = is_nan                            ? SC_IS_NAN :
                          is_zero || (x.exponent == 'd0)    ? SC_IS_ZERO :
                          is_pos_inf                        ? SC_POS_INF :
                          is_neg_inf                        ? SC_NEG_INF :
                          is_over                           ? SC_OVERFLOW :
                          is_under                          ? SC_UNDERFLOW : 
                                                            SC_NORMAL;
    
    assign override_value.sign = 1'd0 ; 
        
    assign override_value.exponent = (is_nan || is_pos_inf || is_over)  ? 'hFF : 
                                     (is_zero || (x.exponent == 'd0))   ? 'h7F: 'd0;
    
    assign override_value.mantissa = is_nan ? {1'b1,{(BF19_MANT_WIDTH-1){1'd0}}} : // 100000000
                                     (is_zero || is_pos_inf || is_neg_inf || is_over || is_under || (x.exponent == 'd0)) ? 'd0 : 'd1;
    

      //  SC_NORMAL    = 3'b000,  // Normal computation, no special case
      //  SC_IS_ZERO   = 3'b001,  // x = 0  -> e^x = 1
      //  SC_POS_INF   = 3'b010,  // x = +Inf -> e^x = +Inf
      //  SC_NEG_INF   = 3'b011,  // x = -Inf -> e^x = 0
      //  SC_IS_NAN    = 3'b100,  // x = NaN -> e^x = NaN
      //  SC_OVERFLOW  = 3'b101,  // x > 88.7 -> e^x overflow -> +Inf
      //  SC_UNDERFLOW = 3'b110   // x < -87.3 -> e^x underflow -> 0 (FTZ)


endmodule : special_case_detector
