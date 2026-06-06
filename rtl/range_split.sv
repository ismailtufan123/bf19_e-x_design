//==============================================================================
// range_split.sv 
//------------------------------------------------------------------------------
// y'yi tam sayi (n) ve kesir (f) parcalara ayirir:  y = n + f, f in [0,1)
//
// Yapi:
//   - Genel kombinasyonel mantik assign + ternary ile
//   - Leading zero count (LZC) icin always_comb + for dongusu (okunabilir)
//
// FTZ: subnormal/sifir girdi -> n=0, f=0
//==============================================================================

module range_split
    import bf19_pkg::*;
(
    input  bf19_t              y,
    output logic signed [7:0]  n,
    output bf19_t              f
);

    //--------------------------------------------------------------------------
    // Unpack
    //--------------------------------------------------------------------------
    logic [BF19_MANT_WIDTH:0]  extended_mantissa_y;   // gizli 1 + mantissa = 11 bit
    logic                      is_zero,is_real_zero,is_tiny;
    logic signed [9:0]         actual_exp;

    assign extended_mantissa_y  = {1'b1, y.mantissa};
    assign is_real_zero         = (y.exponent == 8'd0);                    // subnormal/sifir
    assign is_tiny              = !is_real_zero && (actual_exp <= -10'sd12); // |y| cok kucuk, y~0
    assign is_zero              = is_real_zero || is_tiny;// subnormal dahil
    assign actual_exp           = $signed({2'b0, y.exponent}) - 10'sd127;

    //--------------------------------------------------------------------------
    // INTEGER buyuklugu  |n|
    //--------------------------------------------------------------------------
    logic [10:0] int_magnitude;

    assign int_magnitude =
        (is_zero)             ? 11'd0 :
        (actual_exp < 0)      ? 11'd0 :
        (actual_exp >= 10)    ? (extended_mantissa_y << (actual_exp - 10)) :
                                (extended_mantissa_y >> (10 - actual_exp));

    //--------------------------------------------------------------------------
    // KESIR ham bitleri (20-bit, sola dayali: bit19 = 0.5 hizasi)
    //--------------------------------------------------------------------------
    logic [19:0] mant_wide;
    logic [19:0] frac_raw;

    assign mant_wide = {extended_mantissa_y, 9'd0};   // bit19 = gizli 1 (=1.0)

    assign frac_raw =
        (is_zero)          ? 20'd0 :
        (actual_exp < 0)   ? (mant_wide >> (-actual_exp - 1)) :
        (actual_exp >= 10) ? 20'd0 :
                             (mant_wide << (actual_exp + 1));

    logic frac_is_zero;
    assign frac_is_zero = (frac_raw == 20'd0);

    //--------------------------------------------------------------------------
    // NEGATIF yol icin 1.0 - |f| = 2^20 - frac_raw
    //--------------------------------------------------------------------------
    logic [19:0] frac_compl;
    assign frac_compl = (20'd1 << 20) - frac_raw;

    //--------------------------------------------------------------------------
    // LEADING ZERO COUNT (always_comb + for)
    //   En soldaki 1'i bul. Tum sifir ise sonuc 20.
    //--------------------------------------------------------------------------
    logic [4:0] lzc;      // pozitif kesir icin
    logic [4:0] lzc_c;    // negatif (complement) kesir icin
    integer     i;

    always_comb begin
        lzc = 5'd20;                          // default: tum sifir
        for (i = 0; i < 20; i = i + 1) begin
            if (frac_raw[19 - i]) begin
                lzc = i[4:0];
                break;
            end
        end
    end

    integer j;
    always_comb begin
        lzc_c = 5'd20;                        // default: tum sifir
        for (j = 0; j < 20; j = j + 1) begin
            if (frac_compl[19 - j]) begin
                lzc_c = j[4:0];
                break;
            end
        end
    end

    //--------------------------------------------------------------------------
    // POZITIF kesir paketleme (LZC sonucu + round-to-nearest-even)
    //--------------------------------------------------------------------------
    logic [7:0]  fexp_pos;
    logic [19:0] fsh_pos;
    logic [9:0]  fmp_t;
    logic        fmp_g, fmp_r, fmp_s, fmp_ru;
    logic [9:0]  fmant_pos;

    assign fexp_pos  = 8'd126 - {3'b0, lzc};
    assign fsh_pos   = frac_raw << lzc;        // ilk 1 -> bit19
    assign fmp_t     = fsh_pos[18:9];          // gizli 1 sonrasi 10 bit
    assign fmp_g     = fsh_pos[8];             // guard
    assign fmp_r     = fsh_pos[7];             // round
    assign fmp_s     = |fsh_pos[6:0];          // sticky
    assign fmp_ru    = fmp_g & (fmp_r | fmp_s | fmp_t[0]);
    assign fmant_pos = fmp_t + (fmp_ru ? 10'd1 : 10'd0);

    //--------------------------------------------------------------------------
    // NEGATIF kesir paketleme (1.0 - |f|)
    //--------------------------------------------------------------------------
    logic [7:0]  fexp_neg;
    logic [19:0] fsh_neg;
    logic [9:0]  fmn_t;
    logic        fmn_g, fmn_r, fmn_s, fmn_ru;
    logic [9:0]  fmant_neg;

    assign fexp_neg  = 8'd126 - {3'b0, lzc_c};
    assign fsh_neg   = frac_compl << lzc_c;
    assign fmn_t     = fsh_neg[18:9];
    assign fmn_g     = fsh_neg[8];
    assign fmn_r     = fsh_neg[7];
    assign fmn_s     = |fsh_neg[6:0];
    assign fmn_ru    = fmn_g & (fmn_r | fmn_s | fmn_t[0]);
    assign fmant_neg = fmn_t + (fmn_ru ? 10'd1 : 10'd0);

    //--------------------------------------------------------------------------
    // CIKIS: n (isaret + floor) ve f
    //--------------------------------------------------------------------------
    assign n =
        (is_zero)      ? 8'sd0 :
        (!y.sign)      ? $signed(int_magnitude[7:0]) :
        (frac_is_zero) ? -$signed(int_magnitude[7:0]) :
                         (-$signed(int_magnitude[7:0]) - 8'sd1);

    assign f.sign = 1'b0;

    assign f.exponent =
        (is_zero)      ? 8'd0 :
        (frac_is_zero) ? 8'd0 :
        (!y.sign)      ? fexp_pos :
                         fexp_neg;

    assign f.mantissa =
        (is_zero)      ? 10'd0 :
        (frac_is_zero) ? 10'd0 :
        (!y.sign)      ? fmant_pos :
                         fmant_neg;

endmodule : range_split
