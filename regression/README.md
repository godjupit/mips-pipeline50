# 流水线复测

从仓库根目录运行，依赖 Python 3.10+、Java、Icarus Verilog。完整复测另需 Verilator 和 C++ 编译工具。MARS 位于 `regression/tools`，测试脚本支持两种写入日志格式。

```sh
python3 regression/verify.py
python3 regression/check_timing.py
```

公开测试使用课程指定版本。若 build/public 已存在，跳过克隆并确认版本为 405412a7611f983691e9d067b3efc4c41aaeb7bb。

```sh
git clone https://github.com/ceerRep/mips-asm-test.git build/public
git -C build/public checkout --detach 405412a7611f983691e9d067b3efc4c41aaeb7bb
python3 regression/verify.py --public build/public --random --verilator
python3 regression/check_timing.py
python3 regression/package.py
python3 regression/check_package.py build/public
```

打包脚本从当前 RTL 和课程测试台重建 `Pipeline50.zip`。工程采用示例器件 xc7a35tcpg236-1，仅用于仿真，提交包将 TopLevel、DataMemory、InstructionMemory 的文件后缀统一为 .sv，TopLevel.sv 按 SystemVerilog 处理并包含下发的乘除法器。Vivado 中仍需实际打开工程，在仿真工作目录放入 code.txt 后 Run All。实验报告单独存放。

实测记录在实验报告/实测中。before.csv 对应修改前的本地程序，timing.csv 是定向程序，cycles.csv 是综合程序。prefix.csv 的 step_limit 和 overflow 仅比较已有写入前缀。仅看 ex_pc 无法判断 EX 是否有效，空泡清控制位时仍可保留旧 PC。
