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
    
    logic   [BF19_EXP_WIDTH-1:0]        shift_count;
    logic   [BF19_MANT_WIDTH:0]         extendet_mantissa_a,extendet_mantissa_b;
    logic                               a_is_greater_or_equal_than_b;
    logic   [$clog2(BF19_MANT_WIDTH):0] leading_zero;
    logic   [BF19_MANT_WIDTH:0]         leading_zero_input;
    logic   [(BF19_MANT_WIDTH+2):0]     sum_of_mantissa;
    logic   [BF19_MANT_WIDTH:0]         input_a,input_b;
    
    assign extendet_mantissa_a = {1'b1,a.mantissa};
    assign extendet_mantissa_b = {1'b1,b.mantissa};
    
    assign input_a = extendet_mantissa_a;
    
    assign input_b = extendet_mantissa_b;
    
    assign sum_of_mantissa =    ((a.sign == b.sign) && (a.exponent >  b.exponent)) ? input_a + (input_b >> shift_count) :
                                ((a.sign == b.sign) && (a.exponent <  b.exponent)) ? (input_a >> shift_count) + input_b :
                                input_a + input_b;
    
    assign a_is_greater_or_equal_than_b = ({a.exponent,a.mantissa} >= {b.exponent,b.mantissa});
    
    assign result.sign = a_is_greater_or_equal_than_b ? a.sign : b.sign;
            
    assign result.exponent = (a.exponent == '1) &&  (b.exponent == '1)                                              ? a.exponent:   // inf + inf // inf+(-inf)
                             (a.sign != b.sign) && (a.exponent == b.exponent) && (a.mantissa == b.mantissa)         ? 'd0 :
                             (a.exponent == '0) && (b.exponent == '0) && (a.mantissa == '0) && (b.mantissa == '0)   ? 'd0 :                           
                             (a.sign == b.sign) && (a.exponent == b.exponent)                                       ? a.exponent + 1'd1 :
                            // (a.sign != b.sign) && (a.exponent == b.exponent) ? a.exponent + 1'd1 :
                             (a.sign == b.sign) && (a.exponent >  b.exponent)                                       ? a.exponent + sum_of_mantissa[BF19_MANT_WIDTH+1] : 
                             (a.sign != b.sign) && (a.exponent >  b.exponent)                                       ? a.exponent - leading_zero :
                             (a.sign != b.sign) && (a.exponent <  b.exponent)                                       ? b.exponent - leading_zero :
                             b.exponent ;
                             
    assign shift_count = (a.exponent == b.exponent) ? '0 : 
                         (a.exponent > b.exponent)  ? a.exponent - b.exponent : b.exponent - a.exponent;
    
    assign result.mantissa = (a.sign != b.sign) && (a.exponent == '1) &&  (b.exponent == '1)                                            ? {1'b1,{(BF19_MANT_WIDTH-1){1'b0}}}:   //
                             (a.exponent == {{(BF19_EXP_WIDTH-1){1'b1}},1'b0}) && (b.exponent == {{(BF19_EXP_WIDTH-1){1'b1}},1'b0})     ? '0:  // max + max
                             (a.sign == b.sign) && (a.exponent == b.exponent)                                                           ? (a.mantissa + b.mantissa) >> 1'd1 :
                             (a.sign == 1'd0 && b.sign == 1'd1) && (a.exponent == b.exponent)                                           ? a.mantissa - b.mantissa :
                             (a.sign == 1'd1 && b.sign == 1'd0) && (a.exponent == b.exponent)                                           ? b.mantissa - a.mantissa :
                             (a.sign == b.sign) && (a.exponent > b.exponent)                                                            ? {1'b1,a.mantissa} + ({1'b1,b.mantissa} >> shift_count): 
                             (a.sign == b.sign) && (a.exponent < b.exponent)                                                            ? ({1'b1,a.mantissa} >> shift_count) + {1'b1,b.mantissa}:
                             (a.sign != b.sign) && (a.exponent > b.exponent)                                                            ? (extendet_mantissa_a - ( extendet_mantissa_b >> shift_count)) << leading_zero: 
                             (a.sign != b.sign) && (a.exponent < b.exponent)                                                            ? (extendet_mantissa_b - ( extendet_mantissa_a >> shift_count)) << leading_zero:   
                             a.mantissa;
                             
    assign leading_zero_input = (a.sign != b.sign) && (a.exponent > b.exponent) ? extendet_mantissa_a - (extendet_mantissa_b >> shift_count): 
                                (a.sign != b.sign) && (a.exponent < b.exponent) ? extendet_mantissa_b - (extendet_mantissa_a >> shift_count):   
                                a.mantissa;

    always_comb begin
        casex (leading_zero_input)
            11'b1xxxxxxxxxx: leading_zero = 5'd0;
            11'b01xxxxxxxxx: leading_zero = 5'd1;
            11'b001xxxxxxxx: leading_zero = 5'd2;
            11'b0001xxxxxxx: leading_zero = 5'd3;
            11'b00001xxxxxx: leading_zero = 5'd4;
            11'b000001xxxxx: leading_zero = 5'd5;
            11'b0000001xxxx: leading_zero = 5'd6;
            11'b00000001xxx: leading_zero = 5'd7;
            11'b000000001xx: leading_zero = 5'd8;
            11'b0000000001x: leading_zero = 5'd9;
            11'b00000000001: leading_zero = 5'd10;
            default:        leading_zero = 5'd0;  // tamamen sıfır
        endcase
    end

endmodule : bf19_adder
