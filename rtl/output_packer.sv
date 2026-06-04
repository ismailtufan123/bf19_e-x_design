//==============================================================================
// output_packer.sv
//------------------------------------------------------------------------------
// Polinom sonucu 2^f ve tam sayi n'i birlestirip e^x'in bf19 gosterimini uretir
//   e^x = 2^n * 2^f = 2^n * mantissa_2f
//
// Polinom sonucu mantissa_2f, 1.xxx formundadir (yani 1 ile 2 arasi).
// Yani sonucun mantissasi = mantissa_2f'in mantissasi
// Sonucun ussu = mantissa_2f.exponent + n
//
// Ozel durum override:
//   special_flag != SC_NORMAL ise override_value direkt kullanilir
//
// Tasma kontrolu:
//   - final_exp >= 255 -> +Inf (overflow)
//   - final_exp <= 0   -> 0 (FTZ ile underflow)
//==============================================================================

module output_packer
    import bf19_pkg::*;
(
    // Girdiler
    input  bf19_t              mantissa_2f,      // Polinom sonucu, 2^f degeri
    input  logic signed [7:0]  n,                // Tam sayi us
    input  special_case_t      special_flag,     // Ozel durum bayragi
    input  bf19_t              override_value,   // Ozel durum sonucu

    // Cikti
    output bf19_t              result            // Nihai e^x degeri
);
    logic    [BF19_EXP_WIDTH-1:0]   sum_of_exponent;
    
    assign  sum_of_exponent = mantissa_2f.exponent + n;

    assign  result.sign =   (special_flag == SC_IS_ZERO)    ? override_value.sign:
                            (special_flag == SC_POS_INF)    ? override_value.sign:
                            (special_flag == SC_NEG_INF)    ? override_value.sign:
                            (special_flag == SC_IS_NAN)     ? override_value.sign:
                            (special_flag == SC_OVERFLOW)   ? override_value.sign:
                            (special_flag == SC_UNDERFLOW)  ? override_value.sign:
                            (special_flag == SC_NORMAL)     ? mantissa_2f.sign   : 1'd0;
    
    assign  result.exponent =   (special_flag == SC_IS_ZERO)    ? override_value.exponent:
                                (special_flag == SC_POS_INF)    ? override_value.exponent:
                                (special_flag == SC_NEG_INF)    ? override_value.exponent:
                                (special_flag == SC_IS_NAN)     ? override_value.exponent:
                                (special_flag == SC_OVERFLOW)   ? override_value.exponent:
                                (special_flag == SC_UNDERFLOW)  ? override_value.exponent:
                                (special_flag == SC_NORMAL) && (sum_of_exponent <= 'sd255)   ? sum_of_exponent :
                                (special_flag == SC_NORMAL) && (sum_of_exponent > 'sd255)    ? sum_of_exponent : 'd0;
    
    assign  result.mantissa =   (special_flag == SC_IS_ZERO)    ? override_value.mantissa:
                                (special_flag == SC_POS_INF)    ? override_value.mantissa:
                                (special_flag == SC_NEG_INF)    ? override_value.mantissa:
                                (special_flag == SC_IS_NAN)     ? override_value.mantissa:
                                (special_flag == SC_OVERFLOW)   ? override_value.mantissa:
                                (special_flag == SC_UNDERFLOW)  ? override_value.mantissa:
                                (special_flag == SC_NORMAL) && (sum_of_exponent <= 'sd255)    ? mantissa_2f.mantissa :
                                (special_flag == SC_NORMAL)     ? 'd0 : 'd0;
    
      //  SC_NORMAL    = 3'b000,  // Normal hesap, ozel durum yok
      //  SC_IS_ZERO   = 3'b001,  // x = 0  -> e^x = 1
      //  SC_POS_INF   = 3'b010,  // x = +Inf -> e^x = +Inf
      //  SC_NEG_INF   = 3'b011,  // x = -Inf -> e^x = 0
      //  SC_IS_NAN    = 3'b100,  // x = NaN -> e^x = NaN
      //  SC_OVERFLOW  = 3'b101,  // x > 88.7 -> e^x overflow -> +Inf
      //  SC_UNDERFLOW = 3'b110   // x < -87.3 -> e^x underflow -> 0 (FTZ)

endmodule : output_packer
