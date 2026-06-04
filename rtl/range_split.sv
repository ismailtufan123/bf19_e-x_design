//==============================================================================
// range_split.sv
//------------------------------------------------------------------------------
// y'yi tam sayi (n) ve kesir (f) parcalara ayirir:
//   y = n + f,  n integer,  f in [0, 1)
//
// Girdi y bf19 olarak gelir (y = x * log2(e) sonucu)
// Cikis:
//   - n: 8-bit signed integer (e^x icin gerekli range -127..+128)
//   - f: bf19 olarak [0, 1) araliginda kesir
//
// Algoritma:
//   1. y'nin uzerinden actual_exponent = exp - 127 hesapla
//   2. Mantissadaki ondalik nokta pozisyonunu bul
//   3. O noktanin solu = n (negatif ise işaretli muamele)
//   4. O noktanin sagi = f (yeniden normalize edilip bf19'a paketlenir)
//
// Kose durumlari:
//   - y = 0 -> n = 0, f = 0
//   - y negatif -> floor() davranisi: f hala [0, 1) olmali
//     ornek: y = -1.3 -> n = -2, f = 0.7  (n + f = -1.3)
//   - |y| cok kucuk (subnormal) -> n = 0, f = 0 (FTZ)
//==============================================================================

module range_split
    import bf19_pkg::*;
(
    // Girdi
    input  bf19_t              y,          // 19-bit floating-point sayi

    // Cikislar
    output logic signed [7:0]  n,          // Tam sayi kismi (signed)
    output bf19_t              f           // Kesir kismi [0, 1) araliginda
);
    logic [BF19_MANT_WIDTH:0]   extendet_mantissa_y;
    logic                       is_zero;
    
    assign extendet_mantissa_y = {1'b1,y.mantissa};
    assign is_zero           = (y.exponent == 'd0) && (y.mantissa == 'd0);
    
    assign n = extendet_mantissa_y >> (BF19_MANT_WIDTH - (y.exponent - 'd127));
    
    assign f.sign = y.sign;
    assign f.exponent = (n == 'd0)          ?   y.exponent :
                        (y.mantissa == 'd0) ?   'd0 :
                                                y.exponent - n;
                        
    assign f.mantissa = (n == 'd0)          ?   y.mantissa :
                        (y.mantissa == 'd0) ?   'd0 :
                                                'd0;//<< (y.exponent - 'd127);


endmodule : range_split
