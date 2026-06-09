//==============================================================================
// bf19_adder.sv  (round-to-nearest-even, cleaned up)
//------------------------------------------------------------------------------
// Combinational addition in bf19 format: result = a + b
// Subnormal -> FTZ,  Inf + (-Inf) = NaN
//
// Two paths:
//   - Same sign     : add mantissas; if carry exists, normalize and round
//   - Different sign: wide-precision subtraction, leading-zero normalize, round
//==============================================================================

module bf19_adder
    import bf19_pkg::*;
(
    input  bf19_t a,
    input  bf19_t b,
    output bf19_t result
);
    localparam int MW = BF19_MANT_WIDTH;   // 10
    localparam int G  = 3;                  // guard alani (round icin)

    //--------------------------------------------------------------------------
    // 1. Ozel durum tespiti (tek seferde)
    //--------------------------------------------------------------------------
    logic a_inf, b_inf, a_nan, b_nan, a_zero, b_zero;
    assign a_inf  = (a.exponent == '1) && (a.mantissa == '0);
    assign b_inf  = (b.exponent == '1) && (b.mantissa == '0);
    assign a_nan  = (a.exponent == '1) && (a.mantissa != '0);
    assign b_nan  = (b.exponent == '1) && (b.mantissa != '0);
    assign a_zero = (a.exponent == '0);    // FTZ: subnormal de sifir
    assign b_zero = (b.exponent == '0);

    logic special;
    logic result_is_nan, result_is_inf, result_inf_sign;
    assign result_is_nan   = a_nan | b_nan | (a_inf & b_inf & (a.sign ^ b.sign));
    assign result_is_inf   = a_inf | b_inf;
    assign result_inf_sign = a_inf ? a.sign : b.sign;
    assign special         = result_is_nan | result_is_inf;

    //--------------------------------------------------------------------------
    // 2. SWAP: buyuk magnitude'lu operandi sec (tek karsilastirma)
    //    big = buyuk olan, sml = kucuk olan
    //--------------------------------------------------------------------------
    logic a_ge_b;
    assign a_ge_b = ({a.exponent, a.mantissa} >= {b.exponent, b.mantissa});

    logic [MW:0]  big_mant, sml_mant;      // gizli 1 dahil (11-bit)
    logic [7:0]   big_exp,  sml_exp;
    logic         result_sign;

    assign big_mant    = a_ge_b ? {1'b1, a.mantissa} : {1'b1, b.mantissa};
    assign sml_mant    = a_ge_b ? {1'b1, b.mantissa} : {1'b1, a.mantissa};
    assign big_exp     = a_ge_b ? a.exponent : b.exponent;
    assign sml_exp     = a_ge_b ? b.exponent : a.exponent;
    assign result_sign = a_ge_b ? a.sign : b.sign;   // sonuc isareti = buyugun

    logic effective_sub;                   // farkli isaret -> cikarma
    assign effective_sub = a.sign ^ b.sign;

    //--------------------------------------------------------------------------
    // 3. TEK hizalama shifter'i
    //    big sabit, sml'yi (big_exp - sml_exp) kadar saga kaydir.
    //    G bit guard alani ile genislet (round icin bit kaybetme).
    //--------------------------------------------------------------------------
    logic [7:0] exp_diff;
    assign exp_diff = big_exp - sml_exp;

    logic [MW+G:0] big_ext, sml_ext;       // (11+G) bit
    assign big_ext = {1'b0, big_mant, {G{1'b0}}};   // taşma biti + mantissa + guard
    assign sml_ext = {1'b0, sml_mant, {G{1'b0}}};

    // kaydirma: exp_diff buyukse sml tamamen kaybolur (sticky'de toplanir)
    logic [MW+G:0] sml_shifted;
    assign sml_shifted = (exp_diff > (MW+G)) ? '0 : (sml_ext >> exp_diff);

    // kaydirmada dusen bitlerin sticky'si (round dogrulugu icin)
    logic shift_sticky;
    assign shift_sticky = (exp_diff == 0) ? 1'b0 :
                          (exp_diff > (MW+G)) ? (|sml_ext) :
                          (|(sml_ext & ((({(MW+G+1){1'b1}}) << 0) >> ((MW+G+1) - exp_diff))));

    //--------------------------------------------------------------------------
    // 4. TEK toplama/cikarma datapath
    //--------------------------------------------------------------------------
    logic [MW+G+1:0] sum_raw;              // +1 carry biti
    assign sum_raw = effective_sub ? ({1'b0, big_ext} - {1'b0, sml_shifted})
                                   : ({1'b0, big_ext} + {1'b0, sml_shifted});

    //--------------------------------------------------------------------------
    // 5. Normalize (tek LZC) + exponent ayari
    //    Toplama: carry olabilir (sola 1 kayma). Cikarma: leading zero (saga kayma).
    //--------------------------------------------------------------------------
    logic carry;
    assign carry = sum_raw[MW+G+1];        // toplamada tasma

    // LZC: cikarma sonucu icin en soldaki 1
    logic [4:0] lzc;
    integer k;
    always_comb begin
        lzc = 5'd31;
        for (k = 0; k <= MW+G+1; k = k + 1)
            if (sum_raw[MW+G+1 - k]) begin lzc = k[4:0]; break; end
    end

    // Normalize edilmis mantissa: hedef MSB pozisyonu = bit(MW+G)
    // Toplama+carry: 1 saga kaydir. Cikarma: lzc kadar sola kaydir.
    logic [MW+G+1:0] mant_norm;
    logic signed [9:0] exp_adj;            // exponent duzeltmesi

    assign mant_norm = carry          ? (sum_raw >> 1) :          // toplama tasti
                       (lzc >= 1)     ? (sum_raw << (lzc-1)) :    // cikarma normalize
                                        sum_raw;
    assign exp_adj   = carry          ? 10'sd1 :                  // +1
                       -$signed({5'b0, lzc} - 10'sd1);            // -(lzc-1)

    //--------------------------------------------------------------------------
    // 6. Round-to-nearest-even (tek round)
    //    mant_norm formati: [taşma][1.mantissa(10)][guard][round][sticky...]
    //--------------------------------------------------------------------------
    logic [9:0] mant_trunc;
    logic r_guard, r_round, r_sticky, round_up;
    assign mant_trunc = mant_norm[MW+G-1 -: MW];   // 10-bit
    assign r_guard    = mant_norm[G-1];
    assign r_round    = (G >= 2) ? mant_norm[G-2] : 1'b0;
    assign r_sticky   = ((G >= 3) ? |mant_norm[G-3:0] : 1'b0) | shift_sticky;
    assign round_up   = r_guard & (r_round | r_sticky | mant_trunc[0]);

    logic [MW:0] mant_rounded;             // +1 tasma olabilir
    assign mant_rounded = mant_trunc + round_up;

    //--------------------------------------------------------------------------
    // 7. Final exponent (round tasmasi dahil) + cikis montaji
    //--------------------------------------------------------------------------
    logic signed [10:0] final_exp;
    assign final_exp = $signed({3'b0, big_exp}) + exp_adj + $signed({10'b0, mant_rounded[MW]});

    logic result_zero;                     // tam iptal (a == -b) veya iki sifir
    assign result_zero = (sum_raw == '0) | (a_zero & b_zero);

    //--------------------------------------------------------------------------
    // Cikis: oncelik special > zero > overflow > underflow > normal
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
