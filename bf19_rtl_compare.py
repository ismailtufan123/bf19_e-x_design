#!/usr/bin/env python3
"""Compare bf19_exp RTL against a Python BF19 reference model.

Examples:
  python bf19_rtl_compare.py
  python bf19_rtl_compare.py --values 0 1 -1 0.5 88 100 -100
  python bf19_rtl_compare.py --hex 0x00000 0x1fc00 0x5fc00
  python bf19_rtl_compare.py --random 100 --min -10 --max 10 --seed 1
  python bf19_rtl_compare.py --random 1000 --max-ulp 12
  python bf19_rtl_compare.py --random 1000 --show-ulp-gt 5
"""

from __future__ import annotations

import argparse
import math
import random
import re
import shutil
import struct
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path


BF19_WIDTH = 19
BF19_MANT_WIDTH = 10
BF19_EXP_WIDTH = 8
BF19_BIAS = 127
BF19_MASK = (1 << BF19_WIDTH) - 1
BF19_SIGN_MASK = 1 << (BF19_WIDTH - 1)
BF19_EXP_MASK = (1 << BF19_EXP_WIDTH) - 1
BF19_MANT_MASK = (1 << BF19_MANT_WIDTH) - 1

BF19_POS_ZERO = 0x00000
BF19_POS_INF = 0x3FC00
BF19_NEG_INF = 0x7FC00
BF19_QNAN = 0x3FE00
BF19_ONE = 0x1FC00

DEFAULT_VALUES = [
    0.0,
    -0.0,
    1.0,
    -1.0,
    0.5,
    -0.5,
    2.0,
    5.0,
    -5.0,
    7.5,
    -7.5,
    12.34,
    -12.34,
    25.0,
    -25.0,
    44.4,
    88.0,
    100.0,
    -100.0,
]

RTL_SOURCES = [
    Path("pkg/bf19_pkg.sv"),
    Path("rtl/special_case_detector.sv"),
    Path("rtl/range_split.sv"),
    Path("rtl/output_packer.sv"),
    Path("rtl/bf19_multiplier.sv"),
    Path("rtl/bf19_adder.sv"),
    Path("rtl/bf19_exp.sv"),
]

DEFAULT_VIVADO_BIN = Path(r"C:\Xilinx\Vivado\2023.1\bin")


@dataclass
class Case:
    index: int
    label: str
    x_bits: int
    ref_bits: int
    rtl_bits: int | None = None
    ulp: int | None = None


def split_bf19(bits: int) -> tuple[int, int, int]:
    bits &= BF19_MASK
    sign = (bits >> 18) & 0x1
    exponent = (bits >> 10) & BF19_EXP_MASK
    mantissa = bits & BF19_MANT_MASK
    return sign, exponent, mantissa


def bf19_to_float(bits: int) -> float:
    sign, exponent, mantissa = split_bf19(bits)
    sign_scale = -1.0 if sign else 1.0

    if exponent == 0:
        return math.copysign(0.0, sign_scale)
    if exponent == 0xFF:
        if mantissa == 0:
            return math.copysign(math.inf, sign_scale)
        return math.nan

    significand = 1.0 + (mantissa / float(1 << BF19_MANT_WIDTH))
    return sign_scale * math.ldexp(significand, exponent - BF19_BIAS)


def float_to_f32_bits(value: float) -> int:
    try:
        return struct.unpack(">I", struct.pack(">f", float(value)))[0]
    except OverflowError:
        sign = 1 if math.copysign(1.0, value) < 0 else 0
        return (sign << 31) | 0x7F800000


def float_to_bf19(value: float) -> int:
    f32 = float_to_f32_bits(value)
    sign = (f32 >> 31) & 0x1
    exponent = (f32 >> 23) & 0xFF
    mantissa = f32 & 0x7FFFFF

    if exponent == 0:
        return sign << 18

    if exponent == 0xFF:
        if mantissa == 0:
            return (sign << 18) | (0xFF << 10)
        payload = mantissa >> 13
        if payload == 0:
            payload = 1 << (BF19_MANT_WIDTH - 1)
        return (sign << 18) | (0xFF << 10) | payload

    top = mantissa >> 13
    rem = mantissa & 0x1FFF
    half = 0x1000
    round_up = rem > half or (rem == half and (top & 1))

    if round_up:
        top += 1
        if top == (1 << BF19_MANT_WIDTH):
            top = 0
            exponent += 1
            if exponent >= 0xFF:
                return (sign << 18) | (0xFF << 10)

    return (sign << 18) | (exponent << 10) | top


def reference_exp_bf19(x_bits: int) -> int:
    sign, exponent, mantissa = split_bf19(x_bits)

    if exponent == 0xFF and mantissa != 0:
        return BF19_QNAN
    if exponent == 0xFF and sign == 0:
        return BF19_POS_INF
    if exponent == 0xFF and sign == 1:
        return BF19_POS_ZERO
    if exponent == 0:
        return BF19_ONE

    x_value = bf19_to_float(x_bits)
    try:
        y_value = math.exp(x_value)
    except OverflowError:
        return BF19_POS_INF
    return float_to_bf19(y_value)


def bf19_order_key(bits: int) -> int:
    bits &= BF19_MASK
    if bits & BF19_SIGN_MASK:
        return BF19_MASK - bits
    return BF19_SIGN_MASK + bits


def bf19_ulp_diff(a_bits: int, b_bits: int) -> int:
    a_nan = is_bf19_nan(a_bits)
    b_nan = is_bf19_nan(b_bits)
    if a_nan and b_nan:
        return 0
    if a_nan != b_nan:
        return BF19_MASK
    return abs(bf19_order_key(a_bits) - bf19_order_key(b_bits))


def is_bf19_nan(bits: int) -> bool:
    _, exponent, mantissa = split_bf19(bits)
    return exponent == 0xFF and mantissa != 0


def format_bits(bits: int) -> str:
    return f"0x{bits & BF19_MASK:05x}"


def format_value(bits: int) -> str:
    if is_bf19_nan(bits):
        return "nan"
    value = bf19_to_float(bits)
    if math.isinf(value):
        return "inf" if value > 0 else "-inf"
    return f"{value:.8g}"


def parse_raw_bf19(token: str) -> int:
    clean = token.strip().replace("_", "").lower()
    if clean.startswith("19'h"):
        clean = "0x" + clean[4:]
    if clean.startswith("0x"):
        value = int(clean, 16)
    elif re.fullmatch(r"[01]{19}", clean):
        value = int(clean, 2)
    else:
        value = int(clean, 0)

    if not 0 <= value <= BF19_MASK:
        raise argparse.ArgumentTypeError(f"{token!r} is outside 19-bit BF19 range")
    return value


def parse_decimal_value(token: str) -> float:
    lowered = token.strip().lower()
    if lowered in {"nan", "+nan", "-nan"}:
        return math.nan
    if lowered in {"inf", "+inf", "infinity", "+infinity"}:
        return math.inf
    if lowered in {"-inf", "-infinity"}:
        return -math.inf
    return float(token)


def find_tool(explicit: str | None, name: str) -> str:
    if explicit:
        return explicit

    candidate = DEFAULT_VIVADO_BIN / f"{name}.bat"
    if candidate.exists():
        return str(candidate)

    found = shutil.which(name) or shutil.which(f"{name}.bat")
    if found:
        return found

    raise FileNotFoundError(
        f"Could not find {name}. Pass --{name} or add Vivado bin directory to PATH."
    )


def build_cases(args: argparse.Namespace) -> list[Case]:
    bits: list[tuple[str, int]] = []

    for token in args.hex_values:
        raw = parse_raw_bf19(token)
        bits.append((token, raw))

    decimal_tokens = [*args.values, *args.positional_values]
    for token in decimal_tokens:
        value = parse_decimal_value(token)
        bits.append((token, float_to_bf19(value)))

    if args.random:
        rng = random.Random(args.seed)
        for i in range(args.random):
            value = rng.uniform(args.random_min, args.random_max)
            bits.append((f"rand[{i}]={value:.9g}", float_to_bf19(value)))

    if not bits:
        for value in DEFAULT_VALUES:
            bits.append((str(value), float_to_bf19(value)))

    cases: list[Case] = []
    for index, (label, x_bits) in enumerate(bits):
        cases.append(Case(index=index, label=label, x_bits=x_bits, ref_bits=reference_exp_bf19(x_bits)))
    return cases


def write_testbench(path: Path, cases: list[Case]) -> None:
    assignments = "\n".join(
        f"        tests[{case.index}] = 19'h{case.x_bits:05x};" for case in cases
    )
    text = f"""`timescale 1ns/1ps

module tb_py_bf19_exp
    import bf19_pkg::*;
();

    localparam int NUM_CASES = {len(cases)};

    bf19_t x;
    bf19_t result;
    logic [18:0] tests [0:NUM_CASES-1];

    bf19_exp dut (
        .x      (x),
        .result (result)
    );

    initial begin
{assignments}

        $display("PY_BF19_COMPARE_BEGIN");
        for (int i = 0; i < NUM_CASES; i++) begin
            x = tests[i];
            #1;
            $display("RTL_RESULT %0d %05h %05h", i, tests[i], result);
        end
        $display("PY_BF19_COMPARE_END");
        $finish;
    end

endmodule : tb_py_bf19_exp
"""
    path.write_text(text, encoding="ascii")


def run_command(cmd: list[str], cwd: Path, verbose: bool) -> subprocess.CompletedProcess[str]:
    if verbose:
        print("+ " + " ".join(cmd))
    proc = subprocess.run(cmd, cwd=str(cwd), text=True, capture_output=True)
    if proc.returncode != 0:
        if proc.stdout:
            print(proc.stdout, file=sys.stderr)
        if proc.stderr:
            print(proc.stderr, file=sys.stderr)
        raise RuntimeError(f"Command failed with exit code {proc.returncode}: {' '.join(cmd)}")
    return proc


def run_rtl(cases: list[Case], args: argparse.Namespace, root: Path) -> dict[int, int]:
    work_dir = (root / args.work_dir).resolve()
    work_dir.mkdir(parents=True, exist_ok=True)

    tb_path = work_dir / "tb_py_bf19_exp.sv"
    write_testbench(tb_path, cases)

    xvlog = find_tool(args.xvlog, "xvlog")
    xelab = find_tool(args.xelab, "xelab")
    xsim = find_tool(args.xsim, "xsim")

    sources = [str((root / source).resolve()) for source in RTL_SOURCES]
    sources.append(str(tb_path))

    run_command([xvlog, "-sv", *sources], cwd=work_dir, verbose=args.verbose)
    run_command(
        [xelab, "--timescale", "1ns/1ps", "tb_py_bf19_exp", "-s", "tb_py_bf19_exp_sim"],
        cwd=work_dir,
        verbose=args.verbose,
    )
    sim = run_command([xsim, "tb_py_bf19_exp_sim", "-R"], cwd=work_dir, verbose=args.verbose)

    results: dict[int, int] = {}
    for line in sim.stdout.splitlines():
        match = re.match(r"RTL_RESULT\s+(\d+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)", line.strip())
        if match:
            index = int(match.group(1))
            rtl_bits = int(match.group(3), 16) & BF19_MASK
            results[index] = rtl_bits

    if len(results) != len(cases):
        raise RuntimeError(f"Expected {len(cases)} RTL results, got {len(results)}")

    return results


def print_report(cases: list[Case], max_ulp: int | None, show_ulp_gt: int | None) -> int:
    print(
        "idx  input_label         x_bf19   x_value        rtl      rtl_value      "
        "ref      ref_value      ulp  status"
    )
    print("-" * 110)

    worst = 0
    total = 0
    measured = 0
    failures = 0

    shown = 0

    for case in cases:
        if case.rtl_bits is None or case.ulp is None:
            status = "REF_ONLY"
        else:
            worst = max(worst, case.ulp)
            total += case.ulp
            measured += 1
            status = "OK"
            if max_ulp is not None and case.ulp > max_ulp:
                status = "FAIL"
                failures += 1

        if show_ulp_gt is not None and (case.ulp is None or case.ulp <= show_ulp_gt):
            continue

        shown += 1
        label = case.label[:17]
        rtl_text = "-----" if case.rtl_bits is None else format_bits(case.rtl_bits)
        rtl_value = "-" if case.rtl_bits is None else format_value(case.rtl_bits)
        ulp_text = "-" if case.ulp is None else str(case.ulp)

        print(
            f"{case.index:>3}  {label:<17} "
            f"{format_bits(case.x_bits):<8} {format_value(case.x_bits):<13} "
            f"{rtl_text:<8} {rtl_value:<13} "
            f"{format_bits(case.ref_bits):<8} {format_value(case.ref_bits):<13} "
            f"{ulp_text:>5}  {status}"
        )

    mean = total / measured if measured else 0.0
    print("-" * 110)
    print(
        f"cases={len(cases)} measured={measured} shown={shown} "
        f"max_ulp={worst} mean_ulp={mean:.3f} failures={failures}"
    )
    return failures


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("positional_values", nargs="*", help="Decimal input values to convert to BF19")
    parser.add_argument("--values", nargs="*", default=[], help="Decimal input values to convert to BF19")
    parser.add_argument("--hex", dest="hex_values", nargs="*", default=[], help="Raw 19-bit BF19 inputs")
    parser.add_argument("--random", type=int, default=0, help="Add N random decimal inputs")
    parser.add_argument("--min", dest="random_min", type=float, default=-10.0, help="Random input minimum")
    parser.add_argument("--max", dest="random_max", type=float, default=10.0, help="Random input maximum")
    parser.add_argument("--seed", type=int, default=None, help="Random seed")
    parser.add_argument("--max-ulp", type=int, default=None, help="Return nonzero if any case exceeds this ULP")
    parser.add_argument("--show-ulp-gt", type=int, default=None, help="Only print rows with ULP greater than this")
    parser.add_argument("--work-dir", default="work/py_compare", help="Directory for generated xsim files")
    parser.add_argument("--skip-rtl", action="store_true", help="Only print Python reference inputs/results")
    parser.add_argument("--xvlog", default=None, help="Path to xvlog or xvlog.bat")
    parser.add_argument("--xelab", default=None, help="Path to xelab or xelab.bat")
    parser.add_argument("--xsim", default=None, help="Path to xsim or xsim.bat")
    parser.add_argument("--verbose", action="store_true", help="Print Vivado commands before running")
    return parser.parse_args(argv)


def main(argv: list[str]) -> int:
    args = parse_args(argv)
    root = Path(__file__).resolve().parent
    cases = build_cases(args)

    if not args.skip_rtl:
        rtl_results = run_rtl(cases, args, root)
        for case in cases:
            case.rtl_bits = rtl_results[case.index]
            case.ulp = bf19_ulp_diff(case.rtl_bits, case.ref_bits)

    return 1 if print_report(cases, args.max_ulp, args.show_ulp_gt) else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
