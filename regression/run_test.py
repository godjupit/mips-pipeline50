"""用课程版 MARS 生成机器码与参考记录，再用 Icarus 仿真并逐条核对。"""
import argparse
import re
import subprocess
from itertools import zip_longest
from pathlib import Path


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
BUILD = ROOT / "build"
MARS = ["java", "-jar", str(HERE / "tools" / "Mars.jar"), "db", "nc",
        "ae2", "se3", "mc", "CompactDataAtZero"]
EVENT = re.compile(r"@([0-9a-f]{8}):\s*(\$\s*\d+|\*[0-9a-f]{8})\s*<=\s*([0-9a-f]{8})", re.I)


def run(command, log=None):
    result = subprocess.run(command, cwd=BUILD, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if log is not None:
        (BUILD / log).write_text(result.stdout)
    if result.returncode:
        raise SystemExit(result.stdout.strip() or f"{command[0]} 执行失败")
    return result.stdout


def prepare(asm, max_steps):
    image = BUILD / "code.txt"
    run([*MARS, "a", "dump", ".text", "HexText", image, asm])
    words = image.read_text().splitlines()
    if not 0 < len(words) <= 1024:
        raise SystemExit(f"程序含 {len(words)} 个字，超出指令存储器可加载的范围（1 至 1024）。")
    image.write_text("\n".join(words + ["00000000"] * (1024 - len(words))) + "\n")
    reference = run([*MARS, str(max_steps), asm], "mars.log")
    if "maximum step limit" in reference.lower():
        raise SystemExit(f"MARS 达到 {max_steps} 步上限，请检查测试程序。")
    return reference


def writes(log, *, clocked=False):
    # 只在同一时钟沿内把较早指令的 WB 写入排在 MEM 写入之前。
    cycle = []
    for line in log.splitlines():
        if clocked and line.startswith("Cycle "):
            yield from sorted(cycle, key=lambda row: "*" in row)
            cycle = []
        elif line.startswith("@"):
            # 指导书的整字写日志和课程 MARS 的格式不同，只转换标点。
            line = re.sub(r"^@0x([0-9a-fA-F]{8}): \*0x([0-9a-fA-F]{8}) = 0x", r"@\1: *\2 <= ", line)
            event = EVENT.fullmatch(line.strip())
            if not event:
                raise SystemExit(f"写入记录含未知值或格式错误：{line}")
            pc, dest, data = event.groups()
            row = f"@{pc}: {''.join(dest.split())} <= {data}".lower()
            if clocked:
                cycle.append(row)
            else:
                yield row
    if clocked:
        cycle.sort(key=lambda row: "*" in row)
    yield from cycle


def split_output(log):
    output = []
    trace = []
    for line in log.splitlines():
        match = re.match(r"^(-?\d+)(?=@|Cycle |Inst |syscall:|$)", line)
        if match:
            output.append(match[1])
            line = line[match.end():]
        trace.append(line)
    return "".join(output), "\n".join(trace)


def check_state(expected):
    regs = [0] * 32
    memory = [0] * 2048
    for row in expected:
        _, dest, _, value = row.split()
        if dest.startswith("*"):
            memory[int(dest[1:], 16) // 4] = int(value, 16)
        elif dest != "$0":
            regs[int(dest[1:])] = int(value, 16)
    for filename, values in [("registers.hex", regs), ("memory.hex", memory)]:
        lines = (BUILD / filename).read_text().splitlines()
        actual = [line.lower() for line in lines if line and not line.startswith("//")]
        for index, (want, got) in enumerate(zip_longest(values, actual)):
            if want is None or got != f"{want:08x}":
                raise SystemExit(f"{filename} 下标 {index} 终态不一致，期望 {want}，实际 {got}")


def check_coverage(log):
    functions = {0, 2, 3, 4, 6, 7, 8, 9, 16, 17, 18, 19, 24, 25, 26, 27,
                 32, 33, 34, 35, 36, 37, 38, 39, 42, 43}
    opcodes = {*range(2, 16), 32, 33, 35, 36, 37, 40, 41, 43}
    required = {(0, f) for f in functions} | {(op, 0) for op in opcodes} | {(1, 0), (1, 1)}
    seen = set()
    for word in re.findall(r"^Inst \w+ ([0-9a-f]{8})$", log, re.M):
        inst = int(word, 16)
        op = inst >> 26
        if inst:
            seen.add((op, inst & 63 if op == 0 else (inst >> 16) & 31 if op == 1 else 0))
    if required - seen:
        raise SystemExit(f"未执行的指令编码 {sorted(required - seen)}")
    print(f"实际执行覆盖 {len(required)}/50 条指令，另测 syscall 1、10。")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("asm", nargs="?", type=Path, default=HERE / "tests/pipeline50.asm")
    parser.add_argument("--prepare", action="store_true", help="仅生成机器码和 MARS 参考记录")
    parser.add_argument("--max-steps", type=int, default=2000000)
    args = parser.parse_args()
    BUILD.mkdir(exist_ok=True)
    asm = args.asm.resolve()
    coverage = asm == HERE / "tests/pipeline50.asm"
    want_output, reference = split_output(prepare(asm, args.max_steps))
    expected = list(writes(reference))
    print(f"{asm.name}，MARS 产生 {len(expected)} 条写入记录。", flush=True)
    if args.prepare:
        return

    rtl = Path("..") / "rtl"
    sources = sorted(rtl / p.name for p in (ROOT / "rtl").glob("*.v"))  # TopLevel 已包含下发的 .sv
    run(["iverilog", "-g2012", "-I", rtl, "-s", "trace_tb", "-o", "sim.vvp",
         HERE / "verification" / "trace_tb.v", *sources])
    command = ["vvp", "sim.vvp", "+trace_cycles", "+check_state", f"+max_cycles={args.max_steps * 16}"]
    if coverage:
        command.extend(["+trace_insts", "+capture"])
    if asm.name == "timing.asm":
        command.append("+capture")
    got_output, log = split_output(run(command, "cpu.log"))
    if "syscall: PC=" not in log:
        raise SystemExit("处理器未通过 syscall 10 正常退出")
    # MARS 的 nop 和 sll $0,$0,0 编码相同，仅显式的 sll 会报告一次写零。
    words = (BUILD / "code.txt").read_text().splitlines()
    reported = {row.split(":")[0] for row in expected}
    def actual_writes():
        for row in writes(log, clocked=True):
            pc, action = row.split(": ")
            index = (int(pc[1:], 16) - 0x3000) // 4
            if (action == "$0 <= 00000000" and pc not in reported and
                    0 <= index < len(words) and words[index] == "00000000"):
                continue
            yield row

    for number, (want, got) in enumerate(zip_longest(expected, actual_writes()), 1):
        if want != got:
            raise SystemExit(f"第 {number} 条写入不同（见 build/cpu.log）\n"
                             f"  MARS  {want or '无记录'}\n  CPU   {got or '无记录'}")
    if want_output != got_output:
        raise SystemExit(f"整数输出不同，MARS {want_output!r}，CPU {got_output!r}")
    check_state(expected)
    if asm.name == "timing.asm":
        import shutil
        shutil.copyfile(BUILD / "cycles.csv", BUILD / "timing.csv")
    if coverage:
        check_coverage(log)
        stats = re.search(r"MDU wait=(\d+) parallel=(\d+)", log)
        if not stats or min(map(int, stats.groups())) == 0:
            raise SystemExit("未覆盖乘除法等待及独立指令并行执行")
        print(f"MDU 相关等待 {stats[1]} 周期，忙时有 {stats[2]} 条独立写寄存器或存储指令进入 EX。")
    cycles = sum(line.startswith("Cycle ") for line in log.splitlines())
    print(f"通过：写入、整数输出和寄存器及内存终态一致，共 {cycles} 个时钟周期。")


if __name__ == "__main__":
    main()
