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
    logic   [BF19_EXP_WIDTH-1:0]        shift_count,z_input,t_input;
    logic   [BF19_MANT_WIDTH:0]         extendet_mantissa_a,extendet_mantissa_b;
    logic                               a_is_greater_or_equal_than_b,a_exponent_is_greater,b_exponent_is_greater,a_b_exponent_is_equal,a_b_mantissa_is_equal;
    logic                               a_exponent_is_zero,b_exponent_is_zero,a_exponent_is_all_one,b_exponent_is_all_one,a_mantissa_is_zero,b_mantissa_is_zero;
    logic   [(BF19_MANT_WIDTH+2):0]     sum_of_mantissa;
    logic   [BF19_MANT_WIDTH:0]         input_a,input_b,x_input,y_input;

    assign extendet_mantissa_a = {1'b1,a.mantissa};
    assign extendet_mantissa_b = {1'b1,b.mantissa};
    assign input_a = extendet_mantissa_a;
    assign input_b = extendet_mantissa_b;
    assign a_exponent_is_greater = (a.exponent >  b.exponent);
    assign b_exponent_is_greater = (b.exponent >  a.exponent);
    assign a_b_exponent_is_equal = (b.exponent ==  a.exponent);
    assign a_b_mantissa_is_equal = (b.mantissa ==  a.mantissa);
    assign a_exponent_is_zero = (a.exponent == '0);
    assign b_exponent_is_zero = (b.exponent == '0);
    assign a_exponent_is_all_one = (a.exponent == '1);
    assign b_exponent_is_all_one = (b.exponent == '1);
    assign a_mantissa_is_zero = (a.mantissa == '0);
    assign b_mantissa_is_zero = (b.mantissa == '0);
    
    assign a_is_greater_or_equal_than_b = ({a.exponent,a.mantissa} >= {b.exponent,b.mantissa});
    
    assign x_input = ((a.sign == b.sign) && b_exponent_is_greater) ? (input_a >> shift_count) : input_a ;
    assign y_input = ((a.sign == b.sign) && a_exponent_is_greater) ? (input_b >> shift_count) : input_b ;
    
    assign sum_of_mantissa = x_input + y_input;
    
//   assign sum_of_mantissa =    ((a.sign == b.sign) && a_exponent_is_greater) ? input_a + (input_b >> shift_count) :
//                               ((a.sign == b.sign) && b_exponent_is_greater) ? (input_a >> shift_count) + input_b :
//                               input_a + input_b;

    assign result.sign = a_is_greater_or_equal_than_b ? a.sign : b.sign;

    assign shift_count = z_input - t_input;
    
    assign z_input = a_exponent_is_greater  ? a.exponent :
                     b_exponent_is_greater  ? b.exponent : 'd0;
    assign t_input = a_exponent_is_greater  ? b.exponent :
                     b_exponent_is_greater  ? a.exponent : 'd0;
    
    //assign shift_count = (a.exponent == b.exponent) ? '0 :
    //                     a_exponent_is_greater  ? a.exponent - b.exponent : b.exponent - a.exponent;

    //==========================================================================
    logic [BF19_MANT_WIDTH:0]  small_mant;       
    logic [BF19_EXP_WIDTH-1:0] sc;
    assign sc = shift_count;
    assign small_mant = a_exponent_is_greater ? extendet_mantissa_b : extendet_mantissa_a;


    logic guard, round, sticky;
    assign guard  = (sc >= 1 && sc <= 11) ? small_mant[sc-1]                : 1'b0;
    assign round  = (sc >= 2 && sc <= 12) ? small_mant[sc-2]                : 1'b0;
    assign sticky = (sc >= 3) ? (|(small_mant & ((11'b1 << (sc-2)) - 1)))   : 1'b0;


    logic carry_same;
    assign carry_same = sum_of_mantissa[BF19_MANT_WIDTH+1];
    logic [9:0] mant_same_pre;
    assign mant_same_pre = carry_same ? sum_of_mantissa[BF19_MANT_WIDTH:1]
                                      : sum_of_mantissa[BF19_MANT_WIDTH-1:0];

    logic eff_guard, eff_round, eff_sticky;
    assign eff_guard  = carry_same ? sum_of_mantissa[0]       : guard;
    assign eff_round  = carry_same ? guard                    : round;
    assign eff_sticky = carry_same ? (round | sticky)         : sticky;

    logic round_up_same;
    assign round_up_same = eff_guard & (eff_round | eff_sticky | mant_same_pre[0]);

    logic [10:0] mant_same_rounded;
    assign mant_same_rounded = mant_same_pre + (round_up_same ? 11'd1 : 11'd0);


    //==========================================================================
    localparam int GD = 4;
    logic [BF19_MANT_WIDTH+GD:0] da_w, db_w;
    assign da_w = extendet_mantissa_a << GD;
    assign db_w = extendet_mantissa_b << GD;


    logic [BF19_MANT_WIDTH+GD:0] diff_wide;
    assign diff_wide = a_exponent_is_greater ? (da_w - (db_w >> shift_count)) :
                       b_exponent_is_greater ? (db_w - (da_w >> shift_count)) :
                       (a.mantissa >= b.mantissa) ? (da_w - db_w) : (db_w - da_w);

    logic [4:0] diff_leading_zero;
    integer i;
    always_comb begin
        diff_leading_zero = 5'd31;
        for (i = 0; i <= BF19_MANT_WIDTH+GD; i = i + 1)
            if (diff_wide[BF19_MANT_WIDTH+GD - i]) begin
                diff_leading_zero = i[4:0];
                break;
            end
    end

    logic [BF19_MANT_WIDTH+GD:0] diff_norm;
    assign diff_norm = diff_wide << diff_leading_zero;

    // round-to-nearest-even
    logic [9:0] diff_mant_trunc;
    logic       diff_guard, diff_round, diff_sticky, diff_round_up;
    assign diff_mant_trunc = diff_norm[BF19_MANT_WIDTH+GD-1 -: 10];
    assign diff_guard      = diff_norm[GD-1];
    assign diff_round      = (GD >= 2) ? diff_norm[GD-2]    : 1'b0;
    assign diff_sticky     = (GD >= 3) ? |diff_norm[GD-3:0] : 1'b0;
    assign diff_round_up   = diff_guard & (diff_round | diff_sticky | diff_mant_trunc[0]);
    logic [10:0] diff_mant_rounded;
    assign diff_mant_rounded = diff_mant_trunc + (diff_round_up ? 11'd1 : 11'd0);

    //==========================================================================
    // EXPONENT
    //==========================================================================
    logic   [BF19_EXP_WIDTH-1:0]input_exponent_a;
    assign input_exponent_a =   (a_exponent_is_all_one && b_exponent_is_all_one) ||                                        
                                ((a.sign == b.sign) && a_b_exponent_is_equal) || 
                                ((a.sign == b.sign) && a_exponent_is_greater) || 
                                ((a.sign != b.sign) && a_exponent_is_greater)                                           ? a.exponent :
                                ((a.sign != b.sign) && a_b_exponent_is_equal && a_b_mantissa_is_equal) ||             
                                (a_exponent_is_zero && b_exponent_is_zero && a_mantissa_is_zero && b_mantissa_is_zero)  ? 'd0 : b.exponent; 
                                
    logic   [BF19_EXP_WIDTH-1:0]input_exponent_b;                          
    assign input_exponent_b =   (a_exponent_is_all_one &&  b_exponent_is_all_one) ||                                           
                                ((a.sign != b.sign) && a_b_exponent_is_equal && a_b_mantissa_is_equal) ||    
                                (a_exponent_is_zero && b_exponent_is_zero && a_mantissa_is_zero && b_mantissa_is_zero) ? 'd0 :
                                (a.sign == b.sign) && (a.exponent == b.exponent)                                       ? 1'd1:
                                (a.sign == b.sign) && (a.exponent >  b.exponent)                                       ? mant_same_rounded[10]+ carry_same:
                                (a.sign == b.sign) && (a.exponent <  b.exponent)                                       ? mant_same_rounded[10]+ carry_same:
                                (a.sign != b.sign) && (a.exponent >  b.exponent)                                       ? diff_mant_rounded[10]- diff_leading_zero:
                                (a.sign != b.sign) && (a.exponent <  b.exponent)                                       ? diff_mant_rounded[10]- diff_leading_zero:
                                'd0 ;                          
                                                                                  
     assign result.exponent = input_exponent_a + input_exponent_b;   
    //assign result.exponent = (a.exponent == '1) &&  (b.exponent == '1)                                              ? a.exponent:
    //                         (a.sign != b.sign) && (a.exponent == b.exponent) && (a.mantissa == b.mantissa)         ? 'd0 :
    //                         (a.exponent == '0) && (b.exponent == '0) && (a.mantissa == '0) && (b.mantissa == '0)   ? 'd0 :
    //                         (a.sign == b.sign) && (a.exponent == b.exponent)                                       ? a.exponent + 1'd1 :
    //                         (a.sign == b.sign) && (a.exponent >  b.exponent)                                       ? a.exponent + carry_same + mant_same_rounded[10] :
    //                         (a.sign == b.sign) && (a.exponent <  b.exponent)                                       ? b.exponent + carry_same + mant_same_rounded[10] :
    //                         (a.sign != b.sign) && (a.exponent >  b.exponent)                                       ? a.exponent - diff_leading_zero + diff_mant_rounded[10] :
    //                         (a.sign != b.sign) && (a.exponent <  b.exponent)                                       ? b.exponent - diff_leading_zero + diff_mant_rounded[10] :
    //                         b.exponent ;

    //==========================================================================
    // MANTISSA
    //==========================================================================
    assign result.mantissa = (a.sign != b.sign) && (a.exponent == '1) &&  (b.exponent == '1)                                            ? {1'b1,{(BF19_MANT_WIDTH-1){1'b0}}}:
                             (a.exponent == {{(BF19_EXP_WIDTH-1){1'b1}},1'b0}) && (b.exponent == {{(BF19_EXP_WIDTH-1){1'b1}},1'b0})     ? '0:
                             (a.sign == b.sign) && (a.exponent == b.exponent)                                                           ? ({1'b0,a.mantissa} + {1'b0,b.mantissa}) >> 1'd1 :
                             (a.sign == 1'd0 && b.sign == 1'd1) && (a.exponent == b.exponent)                                           ? a.mantissa - b.mantissa :
                             (a.sign == 1'd1 && b.sign == 1'd0) && (a.exponent == b.exponent)                                           ? b.mantissa - a.mantissa :
                             (a.sign == b.sign) && (a.exponent > b.exponent)                                                            ? mant_same_rounded[9:0] :
                             (a.sign == b.sign) && (a.exponent < b.exponent)                                                            ? mant_same_rounded[9:0] :
                             (a.sign != b.sign) && (a.exponent > b.exponent)                                                            ? diff_mant_rounded[9:0]:
                             (a.sign != b.sign) && (a.exponent < b.exponent)                                                            ? diff_mant_rounded[9:0]:
                             a.mantissa;

endmodule : bf19_adder
