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
                                (special_flag == SC_NORMAL) && (sum_of_exponent >= 10'sd255)? 8'hFF :     // overflow → Inf
                                (special_flag == SC_NORMAL) && (sum_of_exponent <= 10'sd0)  ? 8'h00 :     // underflow → 0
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
