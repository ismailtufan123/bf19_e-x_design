# BF19 e^x RTL Design

This project implements a fully combinational `e^x` datapath for a custom
19-bit floating-point format named **BF19**. BF19 uses 1 sign bit, 8 exponent
bits, and 10 mantissa bits, with IEEE-like special values and flush-to-zero
handling for subnormal numbers.

The top-level module is `bf19_exp`. It detects special cases, performs range
reduction with `log2(e)`, evaluates a degree-4 polynomial with Horner's method,
and packs the final BF19 result.

## Directory Layout

```text
.
|-- bf19_rtl_compare.py              # Python reference and RTL comparison tool
|-- constraints/
|   `-- bf19_adder_virtual_clock.xdc # Standalone timing constraints for adder
|-- pkg/
|   `-- bf19_pkg.sv                  # BF19 type, constants, and enums
|-- rtl/
|   |-- bf19_exp.sv                  # Top-level e^x datapath
|   |-- bf19_adder.sv                # BF19 combinational adder
|   |-- bf19_multiplier.sv           # BF19 combinational multiplier
|   |-- output_packer.sv             # Final exponent/mantissa packing
|   |-- range_split.sv               # y = n + f decomposition
|   `-- special_case_detector.sv     # NaN, Inf, zero, overflow, underflow logic
|-- tb/
|   |-- tb_bf19_exp.sv               # Top-level directed tests
|   |-- tb_bf19_adder.sv             # Adder directed tests
|   |-- tb_bf19_multiplier.sv        # Multiplier directed tests
|   |-- tb_output_packer.sv          # Output packer directed tests
|   |-- tb_range_split.sv            # Range split directed tests
|   `-- tb_special_case_detector.sv  # Special-case detector tests
`-- work/                            # Generated Vivado/xsim outputs
```

## Main Scripts and Usage

### Python RTL Comparison

`bf19_rtl_compare.py` converts decimal or raw BF19 inputs, computes a Python
`math.exp` reference, runs the `bf19_exp` RTL with Vivado xsim, and reports ULP
differences between RTL and reference outputs.

```powershell
python .\bf19_rtl_compare.py
python .\bf19_rtl_compare.py --values 0 1 -1 0.5 88 100 -100
python .\bf19_rtl_compare.py --hex 0x00000 0x1fc00 0x5fc00
python .\bf19_rtl_compare.py --random 100 --min -10 --max 10 --seed 1
python .\bf19_rtl_compare.py --random 1000 --max-ulp 12
python .\bf19_rtl_compare.py --random 1000 --show-ulp-gt 5
```

Useful options:

- `--skip-rtl`: print only Python reference results.
- `--max-ulp N`: return a nonzero exit code if any RTL result exceeds `N` ULP.
- `--show-ulp-gt N`: show only rows with ULP error greater than `N`.
- `--xvlog`, `--xelab`, `--xsim`: pass explicit Vivado tool paths if they are
  not available in `PATH`.

### Directed SystemVerilog Testbenches

Each file in `tb/` is a directed testbench for one RTL block. Compile the
package, the required RTL sources, and the selected testbench with Vivado
`xvlog`, elaborate with `xelab`, then run with `xsim`.

Example for the top-level testbench:

```powershell
xvlog -sv pkg\bf19_pkg.sv rtl\special_case_detector.sv rtl\range_split.sv rtl\output_packer.sv rtl\bf19_multiplier.sv rtl\bf19_adder.sv rtl\bf19_exp.sv tb\tb_bf19_exp.sv
xelab --timescale 1ns/1ps tb_bf19_exp -s tb_bf19_exp_sim
xsim tb_bf19_exp_sim -R
```

### Timing Constraint

`constraints/bf19_adder_virtual_clock.xdc` is intended for standalone timing
analysis of the combinational `bf19_adder`. Set `bf19_adder` as the synthesis
top, add the XDC file, and inspect timing reports after synthesis or
implementation.

## Notes

- `work/` contains generated simulation artifacts and can be regenerated.
- The RTL is combinational; pipeline registers are not inserted in this version.
- Subnormal inputs/results are handled with FTZ/DAZ-style behavior where noted.
