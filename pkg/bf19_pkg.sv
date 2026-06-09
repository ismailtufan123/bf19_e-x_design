//==============================================================================
// bf19_pkg.sv
//------------------------------------------------------------------------------
// Shared definitions for e^x computation in bf19 (TF32-like) format
//
// Format: 1-bit sign, 8-bit exponent, 10-bit mantissa (19 bits total)
// Bias: 127
// In the hardware design, subnormal numbers are handled with FTZ (flush-to-zero)
//==============================================================================

package bf19_pkg;

    //--------------------------------------------------------------------------
    // Format parameters
    //--------------------------------------------------------------------------
    localparam int BF19_WIDTH      = 19;
    localparam int BF19_SIGN_WIDTH = 1;
    localparam int BF19_EXP_WIDTH  = 8;
    localparam int BF19_MANT_WIDTH = 10;
    localparam int BF19_BIAS       = 127;

    // Mantissa including the hidden 1 bit
    localparam int BF19_MANT_FULL_WIDTH = BF19_MANT_WIDTH + 1;  // 11 bits

    //--------------------------------------------------------------------------
    // bf19 struct definition
    // 19 bits total; packed representation lets it behave like a single wire
    //--------------------------------------------------------------------------
    typedef struct packed {
        logic                       sign;
        logic [BF19_EXP_WIDTH-1:0]  exponent;
        logic [BF19_MANT_WIDTH-1:0] mantissa;
    } bf19_t;

    //--------------------------------------------------------------------------
    // Special-case enum
    // Indicates which special condition was detected in the compute pipeline
    //--------------------------------------------------------------------------
    typedef enum logic [2:0] {
        SC_NORMAL    = 3'b000,  // Normal computation, no special case
        SC_IS_ZERO   = 3'b001,  // x = 0  -> e^x = 1
        SC_POS_INF   = 3'b010,  // x = +Inf -> e^x = +Inf
        SC_NEG_INF   = 3'b011,  // x = -Inf -> e^x = 0
        SC_IS_NAN    = 3'b100,  // x = NaN -> e^x = NaN
        SC_OVERFLOW  = 3'b101,  // x > 88.7 -> e^x overflow -> +Inf
        SC_UNDERFLOW = 3'b110   // x < -87.3 -> e^x underflow -> 0 (FTZ)
    } special_case_t;

    //--------------------------------------------------------------------------
    // Important constant values (as bf19)
    //--------------------------------------------------------------------------

    // Encodings of special numbers in bf19
    localparam bf19_t BF19_POS_ZERO = '{sign: 1'b0, exponent: 8'd0,   mantissa: 10'd0};
    localparam bf19_t BF19_NEG_ZERO = '{sign: 1'b1, exponent: 8'd0,   mantissa: 10'd0};
    localparam bf19_t BF19_POS_INF  = '{sign: 1'b0, exponent: 8'd255, mantissa: 10'd0};
    localparam bf19_t BF19_NEG_INF  = '{sign: 1'b1, exponent: 8'd255, mantissa: 10'd0};
    localparam bf19_t BF19_QNAN     = '{sign: 1'b0, exponent: 8'd255, mantissa: 10'b1000000000};
    localparam bf19_t BF19_ONE      = '{sign: 1'b0, exponent: 8'd127, mantissa: 10'd0};

    //--------------------------------------------------------------------------
    // Boundary values for e^x (as bf19)
    //--------------------------------------------------------------------------
    // e^x > 2^128 causes overflow -> x > ~88.72
    // e^x < 2^(-126) causes underflow -> x < ~-87.33
    // These values are stored as bf19 hex encodings
    //
    // x = 88.72  ~  0 10000101 0110001011  (verify after implementation)
    // x = -87.33 ~  1 10000101 0101110101
    //
    // These are manually calculated and placed in the implementation

    //--------------------------------------------------------------------------
    // Polynomial coefficients (embedded as FP32 values, degree-4 minimax)
    // Two options: keep them as FP32 or round them to bf19
    // For design simplicity, coefficients are stored as bf19
    //--------------------------------------------------------------------------
    //
    // c0 = +1.0000037045  -> bf19: 0 01111111 0000000000  (~ 1.0)
    // c1 = +0.6929661227  -> bf19: 0 01111110 0110001011  (~ ln2)
    // c2 = +0.2416384457  -> bf19: 0 01111100 1110111000
    // c3 = +0.0516903582  -> bf19: 0 01111010 1010011101
    // c4 = +0.0136976645  -> bf19: 0 01111000 1100000011
    //
    // Verify these values against the Python reference after implementation

    //--------------------------------------------------------------------------
    // log2(e) constant = 1.4426950408...
    // As bf19: 0 01111111 0111000101
    //--------------------------------------------------------------------------

endpackage : bf19_pkg
