//==============================================================================
// special_case_detector.sv
//------------------------------------------------------------------------------
// Girdi x'in ozel durum olup olmadigini tespit eder
// Pipeline'in geri kalanini bypass etmek icin kullanilir
//
// Tespit edilen durumlar:
//   - x = NaN          -> e^x = NaN
//   - x = +Inf         -> e^x = +Inf
//   - x = -Inf         -> e^x = 0
//   - x = +/-0         -> e^x = 1
//   - x > +88.72       -> overflow, e^x = +Inf
//   - x < -87.33       -> underflow, e^x = 0 (FTZ)
//   - subnormal x      -> FTZ olarak sifir muamelesi -> e^x = 1
//
// Diger butun durumlar: SC_NORMAL, normal pipeline calismali
//==============================================================================

module special_case_detector
    import bf19_pkg::*;
(
    // Girdi
    input  bf19_t         x,                // Test edilen sayi

    // Cikislar
    output special_case_t special_flag,     // Tespit edilen ozel durum
    output bf19_t         override_value    // Ozel durum sonucu (mux icin hazir)
);
    logic is_zero,is_nan,is_pos_inf,is_neg_inf,is_over,is_under;
    // x = +88.72... bf19 olarak en yakin: 0 10000101 0110001011
    // x = -87.33... bf19 olarak en yakin: 1 10000101 0101110101
    localparam logic [17:0] OVERFLOW_THRESHOLD  = 18'b10000101_0110001100; // 89.0'in alt 18 biti
    localparam logic [17:0] UNDERFLOW_THRESHOLD = 18'b10000101_0101110110; // 88.0'in alt 18 biti 
    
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
    

      //  SC_NORMAL    = 3'b000,  // Normal hesap, ozel durum yok
      //  SC_IS_ZERO   = 3'b001,  // x = 0  -> e^x = 1
      //  SC_POS_INF   = 3'b010,  // x = +Inf -> e^x = +Inf
      //  SC_NEG_INF   = 3'b011,  // x = -Inf -> e^x = 0
      //  SC_IS_NAN    = 3'b100,  // x = NaN -> e^x = NaN
      //  SC_OVERFLOW  = 3'b101,  // x > 88.7 -> e^x overflow -> +Inf
      //  SC_UNDERFLOW = 3'b110   // x < -87.3 -> e^x underflow -> 0 (FTZ)


endmodule : special_case_detector
