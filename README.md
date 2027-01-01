# 50 条指令五级流水线 MIPS CPU

[实验报告](实验报告/report.pdf) · [RTL 源码](rtl) · [Vivado 仿真工程](Pipeline50.zip) · [复测说明](regression/README.md)

处理器采用取指、译码、执行、访存和写回五级流水线。分支在译码阶段判断，执行时保留一个延迟槽。旁路逻辑优先选择最新结果，数据尚未就绪时插入停顿。乘除法器独立工作，流水线可继续执行不依赖 HI 和 LO 的指令。

| 文件 | 内容 |
| --- | --- |
| [TopLevel.v](rtl/TopLevel.v) | 流水级寄存器、旁路、停顿与分支控制 |
| [ControllerUnit.v](rtl/ControllerUnit.v) | 指令译码与控制信号 |
| [mips_tb.v](mips_tb.v) 和 [files.f](files.f) | 仿真测试台和编译清单 |
| [regression](regression) | 汇编程序、MARS、仿真及打包脚本 |
| [实验报告](实验报告) | LaTeX 源码、时序图、实测 CSV 和波形 |

## 运行测试

在仓库根目录运行以下命令。本地测试依赖 Python 3、Java 和 Icarus Verilog，完整回归另需 Verilator 和 C++ 工具链。

```sh
python3 regression/verify.py
python3 regression/check_timing.py
python3 regression/check_package.py
```

使用 Icarus Verilog、Verilator 对照 MARS 复测，4 个本地程序及 9 个公开程序均通过。[综合程序](regression/tests/pipeline50.asm) 执行了 50 种指令和两种系统调用，共 143 周期，产生 62 次寄存器写入与 7 次内存写入。另有 100 组随机记录，其中 4 组正常退出，96 组只对照参考日志已有的写入前缀。

[实验明细](实验报告/实测/regression.csv) · [随机测试明细](实验报告/实测/prefix.csv) · [MARS 授权声明](regression/tools/MARSlicense.txt)

## 工程与报告

`Pipeline50.zip` 内含 Vivado 仿真工程、源文件、测试台与 `meta.json`。已完成静态检查和 Icarus 回归。Vivado 内运行仿真和 FPGA 板级验证尚未进行。

在安装中文 TeX 环境及 ElegantPaper 后，可运行以下命令编译报告。

```sh
cd 实验报告
xelatex report.tex
xelatex report.tex
```
