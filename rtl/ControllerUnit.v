`timescale 1us/1us

module ControllerUnit (
    input wire [5:0] opcode,
    input wire [5:0] func,
    input wire [4:0] rt,
    output reg reg_write,
    output reg [1:0] write_reg_source,
    output reg [1:0] wb_src,
    output reg alu_input2_src,
    output reg [3:0] alu_op,
    output reg reg_jump,
    output reg mem_read,
    output reg ext_signed,
    output reg mem_write,
    output reg b_jump,
    output reg load_upper_imm,
    output reg j_jump,
    output reg jal_jump,
    output reg syscall,
    output reg shift_imm,
    output reg [1:0] mem_size,
    output reg mem_unsigned,
    output reg mdu_enable,
    output reg use_rs,
    output reg use_rt,
    output reg illegal
);
    `include "InstructionCode.svh"
    `include "AluCode.svh"

    localparam [1:0] WRITE_TO_RT = 2'd0, WRITE_TO_RD = 2'd1, WRITE_TO_RA = 2'd2;
    localparam [1:0] WB_ALU = 2'd0, WB_MEM = 2'd1;
    localparam [1:0] MEM_BYTE = 2'd0, MEM_HALF = 2'd1, MEM_WORD = 2'd2;
    localparam ALU_INPUT2_REG = 1'b0, ALU_INPUT2_IMM = 1'b1;
    localparam EXT_ZERO = 1'b0, EXT_SIGNED = 1'b1;

    always @(*) begin
        reg_write = 0;
        write_reg_source = WRITE_TO_RT;
        wb_src = WB_ALU;
        alu_input2_src = ALU_INPUT2_REG;
        alu_op = ALU_ADD;
        reg_jump = 0;
        mem_read = 0;
        ext_signed = EXT_ZERO;
        mem_write = 0;
        b_jump = 0;
        load_upper_imm = 0;
        j_jump = 0;
        jal_jump = 0;
        syscall = 0;
        shift_imm = 0;
        mem_size = MEM_WORD;
        mem_unsigned = 0;
        mdu_enable = 0;
        use_rs = 0;
        use_rt = 0;
        illegal = 0;

        case (opcode)
            OPCODE_R_TYPE: begin
                write_reg_source = WRITE_TO_RD;
                case (func)
                    // addu $t0, $t1, $t2     读 $t1(rs) 和 $t2(rt)，相加后写入 $t0(rd)
                    FUNC_ADD, FUNC_ADDU, FUNC_SUB, FUNC_SUBU, FUNC_AND,
                    FUNC_OR, FUNC_XOR, FUNC_NOR, FUNC_SLT, FUNC_SLTU: begin
                        reg_write = 1;
                        use_rs = 1;
                        use_rt = 1;
                        case (func)
                            FUNC_SUB, FUNC_SUBU: alu_op = ALU_SUB;
                            FUNC_AND:  alu_op = ALU_AND;
                            FUNC_OR:   alu_op = ALU_OR;
                            FUNC_XOR:  alu_op = ALU_XOR;
                            FUNC_NOR:  alu_op = ALU_NOR;
                            FUNC_SLT:  alu_op = ALU_SLT;
                            FUNC_SLTU: alu_op = ALU_SLTU;
                            default:   alu_op = ALU_ADD;
                        endcase
                    end

                    // sll $t0, $t1, 3        把 $t1(rt) 左移 3 位，移位量来自 shamt，结果写入 $t0(rd)
                    // sllv $t0, $t1, $t2     移位量改用 $t2(rs) 的低 5 位，所以还要读 rs
                    FUNC_SLL, FUNC_SRL, FUNC_SRA, FUNC_SLLV, FUNC_SRLV, FUNC_SRAV: begin
                        reg_write = 1;
                        shift_imm = (func == FUNC_SLL || func == FUNC_SRL || func == FUNC_SRA);
                        use_rs = !shift_imm;
                        use_rt = 1;
                        case (func)
                            FUNC_SRL, FUNC_SRLV: alu_op = ALU_SRL;
                            FUNC_SRA, FUNC_SRAV: alu_op = ALU_SRA;
                            default: alu_op = ALU_SLL;
                        endcase
                    end

                    // jr $ra                 跳到 $ra(rs) 中的地址，不写寄存器
                    // jalr $t0, $t1          跳到 $t1(rs) 中的地址，并把 PC+8 写入 $t0(rd)
                    FUNC_JR, FUNC_JALR: begin
                        reg_jump = 1;
                        use_rs = 1;
                        jal_jump = (func == FUNC_JALR);
                        reg_write = jal_jump;
                    end

                    // mult $t1, $t2          读 rs 和 rt，乘积高 32 位存入 HI，低 32 位存入 LO
                    // div $t1, $t2           用 $t1(rs) 除以 $t2(rt)，商存入 LO，余数存入 HI
                    FUNC_MULT, FUNC_MULTU, FUNC_DIV, FUNC_DIVU: begin
                        mdu_enable = 1;
                        use_rs = 1;
                        use_rt = 1;
                    end

                    // mflo $t0               从 LO 读出结果，写入 $t0(rd)，不读 rs 和 rt
                    FUNC_MFHI, FUNC_MFLO: begin
                        mdu_enable = 1;
                        reg_write = 1;
                    end

                    // mthi $t1               把 $t1(rs) 写入 HI，不写通用寄存器
                    FUNC_MTHI, FUNC_MTLO: begin
                        mdu_enable = 1;
                        use_rs = 1;
                    end

                    // syscall                读 $v0 选功能，1 打印 $a0 中的整数，10 结束仿真
                    FUNC_SYSCALL: syscall = 1;
                    default: illegal = 1;
                endcase
            end

            // addiu $t0, $t1, -1     读 $t1(rs)，加上符号扩展后的 -1，写入 $t0(rt)
            // ori $t0, $t1, 0xFF     读 $t1(rs)，与零扩展后的 0xFF 按位或，写入 $t0(rt)
            OPCODE_ADDI, OPCODE_ADDIU, OPCODE_SLTI, OPCODE_SLTIU,
            OPCODE_ANDI, OPCODE_ORI, OPCODE_XORI: begin
                reg_write = 1;
                use_rs = 1;
                alu_input2_src = ALU_INPUT2_IMM;
                ext_signed = EXT_SIGNED;
                case (opcode)
                    OPCODE_SLTI:  alu_op = ALU_SLT;
                    OPCODE_SLTIU: alu_op = ALU_SLTU;
                    OPCODE_ANDI: begin alu_op = ALU_AND; ext_signed = EXT_ZERO; end
                    OPCODE_ORI:  begin alu_op = ALU_OR;  ext_signed = EXT_ZERO; end
                    OPCODE_XORI: begin alu_op = ALU_XOR; ext_signed = EXT_ZERO; end
                    default: alu_op = ALU_ADD;
                endcase
            end

            // lui $t0, 0x1234        把 0x12340000 写入 $t0(rt)，不读源寄存器
            OPCODE_LUI: begin
                load_upper_imm = 1;
                reg_write = 1;
                alu_op = ALU_LUI;
            end

            // lw $t0, 4($t1)         从地址 $t1(rs) + 4 读一个字，写入 $t0(rt)
            // sw $t0, 4($t1)         把 $t0(rt) 存到地址 $t1(rs) + 4，所以还要读 rt
            OPCODE_LB, OPCODE_LBU, OPCODE_LH, OPCODE_LHU, OPCODE_LW,
            OPCODE_SB, OPCODE_SH, OPCODE_SW: begin
                use_rs = 1;
                alu_input2_src = ALU_INPUT2_IMM;
                ext_signed = EXT_SIGNED;
                mem_write = (opcode == OPCODE_SB || opcode == OPCODE_SH || opcode == OPCODE_SW);
                mem_read = !mem_write;
                use_rt = mem_write;
                reg_write = mem_read;
                if (mem_read) wb_src = WB_MEM;
                mem_unsigned = (opcode == OPCODE_LBU || opcode == OPCODE_LHU);
                case (opcode)
                    OPCODE_LB, OPCODE_LBU, OPCODE_SB: mem_size = MEM_BYTE;
                    OPCODE_LH, OPCODE_LHU, OPCODE_SH: mem_size = MEM_HALF;
                    default: mem_size = MEM_WORD;
                endcase
            end

            // beq $t1, $t2, label    比较 $t1(rs) 和 $t2(rt)，相等就跳到 label
            // bgez $t1, label        只读 $t1(rs)，非负就跳转，rt 字段用于区分指令
            OPCODE_BEQ, OPCODE_BNE, OPCODE_BLEZ, OPCODE_BGTZ, OPCODE_REGIMM: begin
                b_jump = 1;
                use_rs = 1;
                use_rt = (opcode == OPCODE_BEQ || opcode == OPCODE_BNE);
                if (opcode == OPCODE_REGIMM && rt != RT_BLTZ && rt != RT_BGEZ)
                    illegal = 1;
            end

            // j label                直接跳到 label，不写寄存器
            // jal label              跳到 label，并把返回地址 PC+8 写入 $ra
            OPCODE_J, OPCODE_JAL: begin
                j_jump = 1;
                jal_jump = (opcode == OPCODE_JAL);
                reg_write = jal_jump;
                write_reg_source = WRITE_TO_RA;
            end
            default: illegal = 1;
        endcase
    end
endmodule
