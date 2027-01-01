`timescale 1us/1us

module InstructionMemory (
    input wire [31:0] address,
    output wire [31:0] instruction
);
    reg [31:0] memory [0:1023];  // 1024 个字，共 4 KiB

    initial begin
        $readmemh("code.txt", memory);
    end

    // PC=0x00003000 对应 memory[0]，每条指令占4字节。
    assign instruction = memory[address[11:2]];
endmodule
