//==============================================================================
// bf19_multiplier.sv
//------------------------------------------------------------------------------
// bf19 formatinda combinational carpim: result = a * b
//
// Adimlar:
//   1. Isaret bitlerini XOR
//   2. Usleri topla, bias cikar
//   3. Mantissalari carp (gizli 1 ile, 11x11 = 22-bit)
//   4. Normalize (sonuc 2'den buyukse 1 sag kaydir, usu artir)
//   5. Round-to-nearest-even ile 10-bit mantissaya indir
//   6. Ozel durum kontrolu (NaN, Inf, sifir, FTZ)
//
// Subnormal girisler FTZ ile sifir olarak islenir
//==============================================================================

module bf19_multiplier
    import bf19_pkg::*;
(
    // Girdiler
    input  bf19_t a,            // 19-bit carpan
    input  bf19_t b,            // 19-bit carpilan

    // Cikti
    output bf19_t result        // 19-bit carpim sonucu

    // Opsiyonel debug/flag cikislari (istersen ekle):
    // output logic overflow_flag,    // Sonuc Inf'e tasti mi
    // output logic underflow_flag,   // Sonuc subnormal'a dustu mu (FTZ ile 0)
    // output logic invalid_flag      // Inf*0, NaN durumu
);

    logic   [BF19_MANT_WIDTH:0]         extendet_mantissa_a,extendet_mantissa_b;
    logic   [(2*BF19_MANT_WIDTH)+1:0]   product_of_mantissa;
    logic   [(BF19_EXP_WIDTH):0]        sum_of_exponent;
    logic                               guard;
    logic                               round;
    logic   [BF19_MANT_WIDTH-2:0]       sticky;
    logic                               is_a_zero,is_b_zero;
    logic                               is_a_nan,is_b_nan;
    
    assign extendet_mantissa_a = {1'b1,a.mantissa};
    assign extendet_mantissa_b = {1'b1,b.mantissa};
    assign is_a_zero           = (a.exponent == 'd0) && (a.mantissa == 'd0);
    assign is_b_zero           = (b.exponent == 'd0) && (b.mantissa == 'd0);
    assign is_a_nan            = (a.exponent == 'hff) && (a.mantissa != 'd0);
    assign is_b_nan            = (b.exponent == 'hff) && (b.mantissa != 'd0);
    assign is_a_inf            = (a.exponent == 'hff) && (a.mantissa == 'd0);
    assign is_b_inf            = (b.exponent == 'hff) && (b.mantissa == 'd0);
    
    
    assign product_of_mantissa = extendet_mantissa_a * extendet_mantissa_b;
    assign sum_of_exponent =    a.exponent + b.exponent ;
    assign is_exponent_overflow     = sum_of_exponent > 'd382; // 254 + 254 -127 +1
    assign is_exponent_underflow    = sum_of_exponent < 'd127;//  -1+1
    
    assign guard    = product_of_mantissa [BF19_MANT_WIDTH*2] ? product_of_mantissa[10] :product_of_mantissa[10] ;
    assign round    = product_of_mantissa [BF19_MANT_WIDTH*2] ? product_of_mantissa[9] : product_of_mantissa[9];
    assign sticky   = product_of_mantissa [BF19_MANT_WIDTH*2] ? product_of_mantissa[8:0]:product_of_mantissa[8:0];
    
    assign result.sign = a.sign ^ b.sign;
    
    assign result.exponent =    (is_a_zero  && is_b_inf) || (is_a_inf && is_b_zero) ? 'hFF:        //ans: NAN
                                (is_a_zero || is_b_zero)                            ? 'd0 :         //Ans 0: 0*x
                                (is_a_inf || is_b_inf)                              ? 'hFF:         //Ans inf: inf*x
                                (is_a_nan || is_b_nan)                              ? 'hFF:
                                is_exponent_overflow                                ? 'hFF:
                                is_exponent_underflow                               ? 'd0 :
                                sum_of_exponent - 'd127 + product_of_mantissa[BF19_MANT_WIDTH*2 +1];
        
    assign result.mantissa =    (is_a_zero  && is_b_inf) || (is_a_inf && is_b_zero) ? {1'b1,{(BF19_MANT_WIDTH-1){1'd0}}} :
                                (is_a_zero || is_b_zero)                            ? 'd0 : 
                                (is_a_inf || is_b_inf)                              ? 'd0:
                                (is_a_nan || is_b_nan)                              ? {1'b1,{(BF19_MANT_WIDTH-1){1'd0}}}:
                                is_exponent_overflow                                ? 'd0:
                                is_exponent_underflow                               ? 'd0 :
                                product_of_mantissa [BF19_MANT_WIDTH*2]? product_of_mantissa[(BF19_MANT_WIDTH*2-1):BF19_MANT_WIDTH] : (product_of_mantissa[(BF19_MANT_WIDTH*2):BF19_MANT_WIDTH+1] + (guard && (round|sticky | product_of_mantissa[BF19_MANT_WIDTH+1])));


endmodule : bf19_multiplier
