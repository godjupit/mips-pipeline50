`timescale 1us/1us

module GeneralPurposeRegisters (
    input wire clock,
    input wire reset,
    input wire [4:0] read_reg1,
    input wire [4:0] read_reg2,
    input wire [4:0] write_reg,
    input wire reg_write, // 写信号
    input wire [31:0] reg_write_data,
    output wire [31:0] read_reg_data1,
    output wire [31:0] read_reg_data2,
    input wire [31:0] programCounter // WB 阶段写寄存器的指令 PC
);
    // MIPS 通用寄存器对照表
    // 编号     名称          用途
    // 0        $zero         常数 0
    // 1        $at           保留给汇编器使用
    // 2~3      $v0~$v1       结果值和表达式求值
    // 4~7      $a0~$a3       参数
    // 8~15     $t0~$t7       临时变量
    // 16~23    $s0~$s7       数据寄存器
    // 24~25    $t8~$t9       其他临时变量
    // 26~27    $k0~$k1       保留给操作系统使用
    // 28       $gp           全局指针
    // 29       $sp           栈指针
    // 30       $fp           帧指针
    // 31       $ra           返回地址
    reg [31:0] registers [0:31];
    integer i;
    initial begin
        for (i = 0; i < 32; i = i + 1) begin
            registers[i] = 32'b0;
        end
    end


    assign read_reg_data1 = (read_reg1 == 0) ? 32'b0 : registers[read_reg1];
    assign read_reg_data2 = (read_reg2 == 0) ? 32'b0 : registers[read_reg2];

    
    always @(posedge clock) begin
        if (reset) begin
            for (i = 0; i < 32; i = i + 1) begin
                registers[i] <= 32'b0;
            end
        end else if (reg_write) begin
            // 课程版 MARS 也记录对 $0 的写入尝试，寄存器本身仍然恒为 0。
            $display("@%h: $%d <= %h", programCounter, write_reg, reg_write_data);
            if (write_reg != 0) begin
                registers[write_reg] <= reg_write_data;
            end
        end
    end
endmodule
