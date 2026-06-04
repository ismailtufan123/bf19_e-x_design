//==============================================================================
// bf19_exp.sv  (TOP MODULE)
//------------------------------------------------------------------------------
// bf19 formatinda e^x hesabi yapan fully combinational devre
//
// Mimari:
//   1. Special case detector (paralel, bypass icin)
//   2. bf19_multiplier: y = x * log2(e)
//   3. range_split: y -> (n, f)
//   4. Polinom hesabi (Horner): P(f) = ((((c4*f + c3)*f + c2)*f + c1)*f + c0)
//      4 carpim + 4 toplama, multiplier ve adder modulleri ile zincirleme
//   5. output_packer: e^x = 2^n * P(f), ozel durum override ile
//
// Toplam alt modul instance sayisi:
//   - 1 special_case_detector
//   - 1 range_split
//   - 5 bf19_multiplier (1 range reduction + 4 polinom)
//   - 4 bf19_adder (polinom)
//   - 1 output_packer
//==============================================================================

module bf19_exp
    import bf19_pkg::*;
(
    // Girdi
    input  bf19_t x,            // 19-bit floating-point girdi

    // Cikti
    output bf19_t result        // 19-bit floating-point e^x sonucu
);

    // Polinom katsayilari bf19_pkg'dan import edilir

    bf19_t log2e_const;
    bf19_t coeff_c0, coeff_c1, coeff_c2, coeff_c3, coeff_c4;
 
    assign log2e_const = 19'b0_01111111_0111000101;  // ~1.4427
    assign coeff_c0    = 19'b0_01111111_0000000000;  // ~1.0
    assign coeff_c1    = 19'b0_01111110_0110001011;  // ~0.6930
    assign coeff_c2    = 19'b0_01111100_1110111000;  // ~0.2416
    assign coeff_c3    = 19'b0_01111010_1010011101;  // ~0.0517
    assign coeff_c4    = 19'b0_01111000_1100000011;  // ~0.0137
 
    //--------------------------------------------------------------------------
    // Internal wire'lar
    //--------------------------------------------------------------------------
 
    // Range reduction asamasi
    bf19_t              y;                // x * log2(e)
    logic signed [7:0]  n;                // y'nin tam sayi kismi
    bf19_t              f;                // y'nin kesir kismi
 
    // Polinom hesabi ara sonuclari (Horner)
    // P(f) = ((((c4*f + c3)*f + c2)*f + c1)*f + c0)
    bf19_t              mul1_out;         // c4 * f
    bf19_t              add1_out;         // c4*f + c3
    bf19_t              mul2_out;         // (c4*f + c3) * f
    bf19_t              add2_out;         // (c4*f + c3)*f + c2
    bf19_t              mul3_out;         // ((c4*f + c3)*f + c2) * f
    bf19_t              add3_out;         // ((c4*f + c3)*f + c2)*f + c1
    bf19_t              mul4_out;         // (((c4*f + c3)*f + c2)*f + c1) * f
    bf19_t              mantissa_2f;      // ...*f + c0 = polinom sonucu = 2^f
 
    // Ozel durum sinyaller
    special_case_t      special_flag;
    bf19_t              override_value;
 
    //--------------------------------------------------------------------------
    // 1. Ozel durum tespiti (paralel calisir, sonuca son asamada uygulanir)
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
    // 3. y'yi (n, f) parcalarina ayir
    //    y = n + f, n integer, f in [0, 1)
    //--------------------------------------------------------------------------
    range_split u_split (
        .y  (y),
        .n  (n),
        .f  (f)
    );
 
    //--------------------------------------------------------------------------
    // 4. Polinom hesabi (Horner semasi)
    //    P(f) = ((((c4*f + c3)*f + c2)*f + c1)*f + c0)
    //    Multiplier ve Adder zinciri
    //--------------------------------------------------------------------------
 
    // Adim 1: c4 * f
    bf19_multiplier u_poly_mul1 (
        .a      (coeff_c4),
        .b      (f),
        .result (mul1_out)
    );
 
    // Adim 2: + c3
    bf19_adder u_poly_add1 (
        .a      (mul1_out),
        .b      (coeff_c3),
        .result (add1_out)
    );
 
    // Adim 3: * f
    bf19_multiplier u_poly_mul2 (
        .a      (add1_out),
        .b      (f),
        .result (mul2_out)
    );
 
    // Adim 4: + c2
    bf19_adder u_poly_add2 (
        .a      (mul2_out),
        .b      (coeff_c2),
        .result (add2_out)
    );
 
    // Adim 5: * f
    bf19_multiplier u_poly_mul3 (
        .a      (add2_out),
        .b      (f),
        .result (mul3_out)
    );
 
    // Adim 6: + c1
    bf19_adder u_poly_add3 (
        .a      (mul3_out),
        .b      (coeff_c1),
        .result (add3_out)
    );
 
    // Adim 7: * f
    bf19_multiplier u_poly_mul4 (
        .a      (add3_out),
        .b      (f),
        .result (mul4_out)
    );
 
    // Adim 8: + c0 -> polinom sonucu = 2^f
    bf19_adder u_poly_add4 (
        .a      (mul4_out),
        .b      (coeff_c0),
        .result (mantissa_2f)
    );
 
    //--------------------------------------------------------------------------
    // 5. Sonucu birlestir: e^x = 2^n * P(f)
    //    Ozel durum override burada uygulanir
    //--------------------------------------------------------------------------
    output_packer u_packer (
        .mantissa_2f    (mantissa_2f),
        .n              (n),
        .special_flag   (special_flag),
        .override_value (override_value),
        .result         (result)
    );
    
endmodule : bf19_exp
