//==============================================================================
// bf19_pkg.sv
//------------------------------------------------------------------------------
// bf19 (TF32) formatinda e^x hesabi icin paylasilan tanimlar
//
// Format: 1-bit sign, 8-bit exponent, 10-bit mantissa (toplam 19 bit)
// Bias: 127
// Donanim tasariminda subnormal sayilar FTZ (flush-to-zero) ile islenir
//==============================================================================

package bf19_pkg;

    //--------------------------------------------------------------------------
    // Format parametreleri
    //--------------------------------------------------------------------------
    localparam int BF19_WIDTH      = 19;
    localparam int BF19_SIGN_WIDTH = 1;
    localparam int BF19_EXP_WIDTH  = 8;
    localparam int BF19_MANT_WIDTH = 10;
    localparam int BF19_BIAS       = 127;

    // Mantissa gizli 1 bit dahil
    localparam int BF19_MANT_FULL_WIDTH = BF19_MANT_WIDTH + 1;  // 11 bit

    //--------------------------------------------------------------------------
    // bf19 struct tanimi
    // Toplam 19 bit, packed sayesinde tek bir wire gibi davranir
    //--------------------------------------------------------------------------
    typedef struct packed {
        logic                       sign;
        logic [BF19_EXP_WIDTH-1:0]  exponent;
        logic [BF19_MANT_WIDTH-1:0] mantissa;
    } bf19_t;

    //--------------------------------------------------------------------------
    // Ozel durum enum'u
    // Hesap pipeline'inda hangi ozel kosul algilandi
    //--------------------------------------------------------------------------
    typedef enum logic [2:0] {
        SC_NORMAL    = 3'b000,  // Normal hesap, ozel durum yok
        SC_IS_ZERO   = 3'b001,  // x = 0  -> e^x = 1
        SC_POS_INF   = 3'b010,  // x = +Inf -> e^x = +Inf
        SC_NEG_INF   = 3'b011,  // x = -Inf -> e^x = 0
        SC_IS_NAN    = 3'b100,  // x = NaN -> e^x = NaN
        SC_OVERFLOW  = 3'b101,  // x > 88.7 -> e^x overflow -> +Inf
        SC_UNDERFLOW = 3'b110   // x < -87.3 -> e^x underflow -> 0 (FTZ)
    } special_case_t;

    //--------------------------------------------------------------------------
    // Onemli sabit degerler (bf19 olarak)
    //--------------------------------------------------------------------------

    // bf19'da ozel sayilarin gosterimleri
    localparam bf19_t BF19_POS_ZERO = '{sign: 1'b0, exponent: 8'd0,   mantissa: 10'd0};
    localparam bf19_t BF19_NEG_ZERO = '{sign: 1'b1, exponent: 8'd0,   mantissa: 10'd0};
    localparam bf19_t BF19_POS_INF  = '{sign: 1'b0, exponent: 8'd255, mantissa: 10'd0};
    localparam bf19_t BF19_NEG_INF  = '{sign: 1'b1, exponent: 8'd255, mantissa: 10'd0};
    localparam bf19_t BF19_QNAN     = '{sign: 1'b0, exponent: 8'd255, mantissa: 10'b1000000000};
    localparam bf19_t BF19_ONE      = '{sign: 1'b0, exponent: 8'd127, mantissa: 10'd0};

    //--------------------------------------------------------------------------
    // e^x icin sinir degerleri (bf19 olarak)
    //--------------------------------------------------------------------------
    // e^x > 2^128 olursa overflow -> x > ~88.72
    // e^x < 2^(-126) olursa underflow -> x < ~-87.33
    // Bu degerleri bf19 olarak hex temsille olarak saklarsin
    //
    // x = 88.72  ~  0 10000101 0110001011  (kod yazinca dogrula)
    // x = -87.33 ~  1 10000101 0101110101
    //
    // Bunlari uygulamada manual hesaplayip yerlestireceksin

    //--------------------------------------------------------------------------
    // Polinom katsayilari (FP32 olarak gomulu, minimax derece-4)
    // Iki secenek: ya FP32 olarak tut ya da bf19'a yuvarla
    // Tasarim kolay olsun diye katsayilari bf19 olarak saklayacagiz
    //--------------------------------------------------------------------------
    //
    // c0 = +1.0000037045  -> bf19: 0 01111111 0000000000  (~ 1.0)
    // c1 = +0.6929661227  -> bf19: 0 01111110 0110001011  (~ ln2)
    // c2 = +0.2416384457  -> bf19: 0 01111100 1110111000
    // c3 = +0.0516903582  -> bf19: 0 01111010 1010011101
    // c4 = +0.0136976645  -> bf19: 0 01111000 1100000011
    //
    // Bu degerleri kod yazinca python referans ile dogrulayacaksin

    //--------------------------------------------------------------------------
    // log2(e) sabiti = 1.4426950408...
    // bf19 olarak: 0 01111111 0111000101
    //--------------------------------------------------------------------------

endpackage : bf19_pkg
