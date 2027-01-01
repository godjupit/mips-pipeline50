"""Run the same machine code against the unmodified course bench and trace bench."""
import argparse
import csv
import subprocess
import sys
from collections import Counter
from pathlib import Path
from run_test import HERE, ROOT, BUILD, split_output, writes


def compile_tb(top, dest):
    # The supplied .sv is included once by TopLevel.v.
    sources = (["-f", "files.f"] if top == "mips_tb" else
               ["-Irtl", HERE / "verification/trace_tb.v", *sorted(p.relative_to(ROOT) for p in (ROOT / "rtl").glob("*.v"))])
    with (BUILD / (top + ".compile.txt")).open("w") as warnings:
        subprocess.run(["iverilog", "-g2012", "-s", top, "-o", dest, *sources], cwd=ROOT,
                       check=True, stderr=warnings)


def compare(reference, log, words, partial=False):
    expected_out, ref = split_output(reference)
    actual_out, trace = split_output(log)
    expected = list(writes(ref))
    if not expected:
        raise ValueError("Empty reference trace")
    if not partial and (actual_out != expected_out or "syscall: PC=" not in trace):
        raise ValueError("Unexpected syscall output or no exit")
    # The unmodified course bench does not print cycle markers. MEM and WB
    # messages can appear in either order at one edge, so compare by port.
    pcs = {s.split(":")[0] for s in expected}
    actual = []
    for event in writes(trace):
        pc, action = event.split(": ")
        index = (int(pc[1:], 16) - 0x3000) // 4
        if (action == "$0 <= 00000000" and pc not in pcs and
                0 <= index < len(words) and words[index] == "00000000"):
            continue
        actual.append(event)
    counts = []
    for port in ("$", "*"):
        want = [e for e in expected if port in e]
        got = [e for e in actual if port in e]
        if partial:
            got = got[:len(want)]
        if want != got:
            i = next((j for j, (a,b) in enumerate(zip(want, got)) if a != b),
                     min(len(want), len(got)))
            raise ValueError(f"{port} write {i + 1}: {want[i:i+1]} != {got[i:i+1]}")
        counts.append(len(want))
    return counts


def run_cases(public, verilator=False):
    if verilator:
        with (BUILD / "verilate.txt").open("w") as log:
            subprocess.run(["verilator", "--binary", "--timing", "-j", "4",
                            "-Wno-fatal", "--top-module", "mips_tb", "--Mdir",
                            "build/verilator", "-f", "files.f"], cwd=ROOT,
                           stdout=log, stderr=subprocess.STDOUT, check=True)
        print(subprocess.check_output(["verilator", "--version"], text=True).strip())
    compile_tb("mips_tb", BUILD / "course.vvp")
    cases = [HERE / "tests/pipeline.asm", HERE / "tests/hazards.asm", HERE / "tests/timing.asm"]
    if public:
        cases.extend(sorted(public.glob("*.asm")))
    cases.append(HERE / "tests/pipeline50.asm")
    print(subprocess.check_output(["iverilog", "-V"], stderr=subprocess.DEVNULL,
                                  text=True).splitlines()[0])
    print("Reference: MARS (db)    Benches: trace_tb + mips_tb")
    with (BUILD / "regression.csv").open("w", newline="") as f:
        out = csv.writer(f)
        out.writerow(["program", "cycles", "register_writes", "memory_writes", "result"])
        for asm in cases:
            result = subprocess.run([sys.executable, HERE / "run_test.py", asm], cwd=ROOT,
                                    text=True, stdout=subprocess.PIPE, timeout=90)
            if result.returncode:
                sys.exit(result.stdout or f"Failed: {asm.name}")
            reference = (BUILD / "mars.log").read_text()
            course = subprocess.run(["vvp", "-n", "course.vvp"], cwd=BUILD, check=True,
                                    text=True, stdout=subprocess.PIPE, timeout=60).stdout
            (BUILD / "course.log").write_text(course)
            regs, mem = compare(reference, course, (BUILD / "code.txt").read_text().splitlines())
            if verilator:
                second = subprocess.run(["./verilator/Vmips_tb"], cwd=BUILD, check=True,
                                        text=True, stdout=subprocess.PIPE, timeout=60).stdout
                (BUILD / "verilator.log").write_text(second)
                compare(reference, second, (BUILD / "code.txt").read_text().splitlines())
            # syscall 1 prints without a newline and can share a line with a cycle marker.
            _, trace = split_output((BUILD / "cpu.log").read_text())
            cycles = sum(s.startswith("Cycle ") for s in trace.splitlines())
            print(f"PASS  {asm.name:21} {cycles:6} cycles   WB {regs:5}   MEM {mem:5}", flush=True)
            out.writerow([asm.name, cycles, regs, mem, "PASS"])
            if asm == cases[-1]:
                print(result.stdout.strip())
    if verilator:
        print(f"Verilator / mips_tb: {len(cases)}/{len(cases)} matched MARS")
    print(f"Full runs: {len(cases)}/{len(cases)} passed")


def check_random(folder):
    """Compare only the writes present in the provided, often truncated, reference."""
    scratch = BUILD / "prefix"
    scratch.mkdir(exist_ok=True)
    compile_tb("trace_tb", scratch / "trace.vvp")
    cases = sorted(folder.glob("mars_*.out"))
    if not cases:
        raise ValueError("Missing reference traces")
    totals = Counter()
    with (BUILD / "prefix.csv").open("w", newline="") as f:
        out = csv.writer(f)
        out.writerow(["case", "reference_end", "register_writes", "memory_writes", "result"])
        for path in cases:
            key = path.stem.split("_")[-1]
            ref = path.read_text()
            reason = "exit"
            if "maximum step limit" in ref:
                reason = "step_limit"
            elif "arithmetic overflow" in ref:
                reason = "overflow"
            elif "Error in " in ref:
                raise ValueError(f"{path.name}: unexpected reference error")
            words = (folder / f"code_{key}.txt").read_text().splitlines()
            if any(int(w, 16) for w in words[1024:]):
                raise ValueError("Code exceeds ROM capacity")
            (scratch / "code.txt").write_text("\n".join(words[:1024]) + "\n")
            p = subprocess.run(["vvp", "-n", "trace.vvp", "+max_cycles=8000"],
                               cwd=scratch, text=True, stdout=subprocess.PIPE, timeout=10)
            if p.returncode and (reason == "exit" or "Timeout after" not in p.stdout):
                raise ValueError(f"{path.name}: {p.stdout[-180:]}")
            try:
                regs, mem = compare(ref, p.stdout, words, reason != "exit")
            except ValueError as err:
                raise ValueError(f"{path.name}: {err}") from err
            totals[reason] += 1
            out.writerow([key, reason, regs, mem, "MATCH"])
    print(f"Public random traces: {len(cases)} matched  {dict(totals)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--public", type=Path, help="path to mips-asm-test")
    parser.add_argument("--random", action="store_true", help="also compare public reference prefixes")
    parser.add_argument("--verilator", action="store_true", help="also run the course bench with Verilator")
    args = parser.parse_args()
    if args.public and not list(args.public.glob("*.asm")):
        parser.error("No public .asm files found")
    if args.random and not args.public:
        parser.error("--random requires --public")
    BUILD.mkdir(exist_ok=True)
    run_cases(args.public, args.verilator)
    if args.random:
        check_random(args.public / "random-asms")
