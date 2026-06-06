//==============================================================================
// bf19_adder.sv
//------------------------------------------------------------------------------
// bf19 formatinda combinational toplama: result = a + b
// (Cikarma icin b'nin isaret bitini terslersin)
//
// Adimlar:
//   1. Usleri karsilastir, kucuk olani buyuge hizala (mantissa kaydirma)
//   2. Isaretlere gore topla veya cikar
//   3. Sonuc 0 olabilir veya leading-zero olusabilir -> normalize
//   4. Round-to-nearest-even ile 10-bit mantissaya indir
//   5. Ozel durum kontrolu
//
// Subnormal girisler FTZ ile sifir olarak islenir
// Inf + (-Inf) = NaN
//==============================================================================

module bf19_adder
    import bf19_pkg::*;
(
    // Girdiler
    input  bf19_t a,            // 19-bit toplanan
    input  bf19_t b,            // 19-bit toplanan

    // Cikti
    output bf19_t result        // 19-bit toplam sonucu

    // Opsiyonel debug/flag cikislari:
    // output logic overflow_flag,
    // output logic underflow_flag,
    // output logic invalid_flag
);

    localparam int EXT_WIDTH = BF19_MANT_FULL_WIDTH + 3; // hidden + mantissa + GRS
    localparam int SUM_WIDTH = EXT_WIDTH + 1;

    logic is_a_zero, is_b_zero;
    logic is_a_nan,  is_b_nan;
    logic is_a_inf,  is_b_inf;
    logic a_mag_greater_or_equal;

    logic result_sign;
    logic [BF19_EXP_WIDTH:0] working_exp;
    logic [BF19_EXP_WIDTH:0] exp_diff;
    logic [EXT_WIDTH-1:0]    mant_big;
    logic [EXT_WIDTH-1:0]    mant_small;
    logic [EXT_WIDTH-1:0]    mant_small_shifted;
    logic [EXT_WIDTH-1:0]    mant_norm;
    logic [SUM_WIDTH-1:0]    mant_sum;
    logic [SUM_WIDTH-1:0]    mant_diff;
    logic [BF19_MANT_FULL_WIDTH:0] rounded_mantissa;
    logic guard_bit, round_bit, sticky_bit, round_increment;
    int norm_i;

    function automatic logic [EXT_WIDTH-1:0] shift_right_jam (
        input logic [EXT_WIDTH-1:0]    value,
        input logic [BF19_EXP_WIDTH:0] shift
    );
        logic [EXT_WIDTH-1:0] shifted;
        logic sticky;
        int i;
        begin
            shifted = '0;
            sticky  = 1'b0;

            if (shift == '0) begin
                shifted = value;
            end else if (shift >= EXT_WIDTH) begin
                shifted[0] = |value;
            end else begin
                shifted = value >> shift;
                for (i = 0; i < EXT_WIDTH; i++) begin
                    if (i < shift) begin
                        sticky = sticky | value[i];
                    end
                end
                shifted[0] = shifted[0] | sticky;
            end

            shift_right_jam = shifted;
        end
    endfunction

    assign is_a_zero = (a.exponent == '0);
    assign is_b_zero = (b.exponent == '0);
    assign is_a_nan  = (a.exponent == '1) && (a.mantissa != '0);
    assign is_b_nan  = (b.exponent == '1) && (b.mantissa != '0);
    assign is_a_inf  = (a.exponent == '1) && (a.mantissa == '0);
    assign is_b_inf  = (b.exponent == '1) && (b.mantissa == '0);
    assign a_mag_greater_or_equal = ({a.exponent, a.mantissa} >= {b.exponent, b.mantissa});

    always_comb begin
        result = BF19_POS_ZERO;

        result_sign         = 1'b0;
        working_exp         = '0;
        exp_diff            = '0;
        mant_big            = '0;
        mant_small          = '0;
        mant_small_shifted  = '0;
        mant_norm           = '0;
        mant_sum            = '0;
        mant_diff           = '0;
        rounded_mantissa    = '0;
        guard_bit           = 1'b0;
        round_bit           = 1'b0;
        sticky_bit          = 1'b0;
        round_increment     = 1'b0;

        if (is_a_nan || is_b_nan || (is_a_inf && is_b_inf && (a.sign != b.sign))) begin
            result = BF19_QNAN;
        end else if (is_a_inf || is_b_inf) begin
            result.sign     = is_a_inf ? a.sign : b.sign;
            result.exponent = '1;
            result.mantissa = '0;
        end else if (is_a_zero && is_b_zero) begin
            result.sign = a.sign & b.sign;
        end else if (is_a_zero) begin
            result = b;
        end else if (is_b_zero) begin
            result = a;
        end else begin
            if (a_mag_greater_or_equal) begin
                result_sign = a.sign;
                working_exp = {1'b0, a.exponent};
                exp_diff    = {1'b0, a.exponent} - {1'b0, b.exponent};
                mant_big    = {1'b1, a.mantissa, 3'b000};
                mant_small  = {1'b1, b.mantissa, 3'b000};
            end else begin
                result_sign = b.sign;
                working_exp = {1'b0, b.exponent};
                exp_diff    = {1'b0, b.exponent} - {1'b0, a.exponent};
                mant_big    = {1'b1, b.mantissa, 3'b000};
                mant_small  = {1'b1, a.mantissa, 3'b000};
            end

            mant_small_shifted = shift_right_jam(mant_small, exp_diff);

            if (a.sign == b.sign) begin
                mant_sum = {1'b0, mant_big} + {1'b0, mant_small_shifted};

                if (mant_sum[EXT_WIDTH]) begin
                    mant_norm    = mant_sum[EXT_WIDTH:1];
                    mant_norm[0] = mant_norm[0] | mant_sum[0];
                    working_exp  = working_exp + 1'b1;
                end else begin
                    mant_norm = mant_sum[EXT_WIDTH-1:0];
                end
            end else begin
                mant_diff = {1'b0, mant_big} - {1'b0, mant_small_shifted};

                if (mant_diff == '0) begin
                    mant_norm   = '0;
                    working_exp = '0;
                    result_sign = 1'b0;
                end else begin
                    mant_norm = mant_diff[EXT_WIDTH-1:0];
                    for (norm_i = 0; norm_i < EXT_WIDTH; norm_i++) begin
                        if (!mant_norm[EXT_WIDTH-1] && (working_exp > 1)) begin
                            mant_norm   = mant_norm << 1;
                            working_exp = working_exp - 1'b1;
                        end
                    end
                end
            end

            if ((mant_norm == '0) || !mant_norm[EXT_WIDTH-1] || (working_exp == '0)) begin
                result = BF19_POS_ZERO;
            end else if (working_exp >= 9'd255) begin
                result.sign     = result_sign;
                result.exponent = '1;
                result.mantissa = '0;
            end else begin
                guard_bit        = mant_norm[2];
                round_bit        = mant_norm[1];
                sticky_bit       = mant_norm[0];
                round_increment  = guard_bit && (round_bit || sticky_bit || mant_norm[3]);
                rounded_mantissa = {1'b0, mant_norm[EXT_WIDTH-1:3]} + round_increment;

                if (rounded_mantissa[BF19_MANT_FULL_WIDTH]) begin
                    working_exp = working_exp + 1'b1;

                    if (working_exp >= 9'd255) begin
                        result.sign     = result_sign;
                        result.exponent = '1;
                        result.mantissa = '0;
                    end else begin
                        result.sign     = result_sign;
                        result.exponent = working_exp[BF19_EXP_WIDTH-1:0];
                        result.mantissa = rounded_mantissa[BF19_MANT_FULL_WIDTH-1:1];
                    end
                end else begin
                    result.sign     = result_sign;
                    result.exponent = working_exp[BF19_EXP_WIDTH-1:0];
                    result.mantissa = rounded_mantissa[BF19_MANT_WIDTH-1:0];
                end
            end
        end
    end

endmodule : bf19_adder
