`timescale 1us/1us
`include "MultiplicationDivisionUnit.sv"

module TopLevel (
    input wire clock,
    input wire reset
);
    `include "InstructionCode.svh"
    localparam [1:0] WRITE_TO_RT = 2'd0, WRITE_TO_RA = 2'd2;
    localparam [1:0] WB_MEM = 2'd1;

    // ==================== 信号声明 ====================
    // IF 取指
    wire [31:0] instruction;
    wire [31:0] pc_value;
    reg [31:0] next_pc;

    // ID 译码和寄存器堆读口
    wire [5:0] opcode, func;
    wire [4:0] rs, rt, rd, shamt;
    wire [15:0] immediate;
    wire [25:0] jump_index;
    wire [31:0] pc_plus4;
    wire reg_write, alu_input2_src, reg_jump, b_jump, load_upper_imm;
    wire j_jump, jal_jump, syscall, shift_imm, mdu_enable, illegal;
    wire mem_read, ext_signed, mem_write, mem_unsigned, use_rs, use_rt;
    wire [1:0] write_reg_source, wb_src, mem_size;
    wire [3:0] alu_op;
    reg [4:0] read_reg_idx1, read_reg_idx2;
    wire [31:0] read_reg_data1, read_reg_data2;
    reg [31:0] id_read_data1, id_read_data2;
    reg [4:0] id_write_reg_idx;
    reg branch_taken;
    wire stall_load, stall_jump, stall_syscall;
    wire stall_id, stall_mdu;
    wire stall;

    // EX 执行
    reg [31:0] ex_read_data1, ex_read_data2;
    reg [31:0] alu_input1, alu_input2;
    wire [31:0] alu_result;
    reg [31:0] ex_result;
    wire mdu_busy;
    wire [31:0] mdu_data;
    reg mdu_start;
    mdu_operation_t mdu_op;

    // MEM 访存和 WB 写回
    wire [31:0] memory_data;
    reg [31:0] mem_data_write;
    wire [4:0] write_reg_idx;
    wire [31:0] reg_write_data;

    // ==================== 流水线寄存器 ====================
    // IF/ID 保存取出的指令、指令地址和有效位
    reg [31:0] if_id_inst, if_id_pc;
    reg        if_id_valid; // 1 表示指令有效，0 表示空泡

    // ID/EX 保存操作数、寄存器编号、立即数和后续各级的控制信号
    reg [31:0] id_ex_pc, id_ex_read_data1, id_ex_read_data2;
    reg [4:0]  id_ex_rs, id_ex_rt, id_ex_write_reg_idx, id_ex_shift_amount;
    reg [15:0] id_ex_imm;
    reg        id_ex_ext_signed, id_ex_is_lui, id_ex_alu_input2_use_imm, id_ex_shift_imm;
    reg [3:0]  id_ex_alu_op;
    reg [1:0]  id_ex_wb_src, id_ex_mem_size;
    reg        id_ex_reg_write, id_ex_mem_read, id_ex_mem_write, id_ex_mem_unsigned;
    reg        id_ex_jal_jump, id_ex_mdu_enable;
    reg [5:0]  id_ex_func;

    // EX/MEM 保存执行结果、待写入内存的数据以及访存和写回控制信号
    reg [31:0] ex_mem_pc, ex_mem_alu_result, ex_mem_read_data2;
    reg [4:0]  ex_mem_rt, ex_mem_write_reg_idx;
    reg [1:0]  ex_mem_wb_src, ex_mem_mem_size;
    reg        ex_mem_reg_write, ex_mem_mem_read, ex_mem_mem_write, ex_mem_mem_unsigned;

    // MEM/WB 保存最终写回数据、目的寄存器编号和写使能
    reg [31:0] mem_wb_pc;
    reg [31:0] mem_wb_data;      // 写回的值，供旁路直接使用
    reg [4:0]  mem_wb_write_reg_idx; // 要写入的寄存器编号，用来和源寄存器编号比较
    reg        mem_wb_reg_write;

    // ==================== 模块实例化 ====================
    ProgramCounter pc (
        .clock(clock), .reset(reset), .next_pc(next_pc), .pc(pc_value)
    );

    InstructionMemory im (
        .address(pc_value), .instruction(instruction)
    );

    ControllerUnit cu (
        .opcode(opcode), .func(func), .rt(rt), .reg_write(reg_write),
        .write_reg_source(write_reg_source), .wb_src(wb_src), .alu_input2_src(alu_input2_src),
        .alu_op(alu_op), .reg_jump(reg_jump), .mem_read(mem_read),
        .ext_signed(ext_signed), .mem_write(mem_write), .b_jump(b_jump),
        .load_upper_imm(load_upper_imm), .j_jump(j_jump), .jal_jump(jal_jump),
        .syscall(syscall), .shift_imm(shift_imm), .mem_size(mem_size),
        .mem_unsigned(mem_unsigned), .mdu_enable(mdu_enable),
        .use_rs(use_rs), .use_rt(use_rt), .illegal(illegal)
    );

    GeneralPurposeRegisters gr (
        .clock(clock), .reset(reset),
        .read_reg1(read_reg_idx1),
        .read_reg2(read_reg_idx2),
        .write_reg(write_reg_idx), .reg_write(mem_wb_reg_write), .reg_write_data(reg_write_data),
        .read_reg_data1(read_reg_data1), .read_reg_data2(read_reg_data2),
        .programCounter(mem_wb_pc)
    );

    ArithmeticLogicUnit alu (
        .a(alu_input1), .b(alu_input2), .alu_op(id_ex_alu_op),
        .result(alu_result)
    );

    MultiplicationDivisionUnit mdu (
        .clock(clock), .reset(reset), .operand1(ex_read_data1), .operand2(ex_read_data2),
        .operation(mdu_op), .start(mdu_start), .busy(mdu_busy), .dataRead(mdu_data)
    );

    DataMemory dm (
        .clock(clock), .reset(reset), .address(ex_mem_alu_result),
        .mem_read(ex_mem_mem_read), .mem_write(ex_mem_mem_write), .mem_write_data(mem_data_write),
        .mem_size(ex_mem_mem_size), .mem_unsigned(ex_mem_mem_unsigned),
        .read_data(memory_data), .programCounter(ex_mem_pc)
    );

    // ==================== IF 取指 ====================
    // PC 驱动指令存储器。下一拍取哪个地址，取决于暂停信号和 ID 的跳转判断。
    always @(*) begin
        next_pc = pc_value + 32'd4;
        // 暂停时保持 PC，与 IF/ID 同步
        if (stall) next_pc = pc_value;
        else if (if_id_valid) begin
            if (reg_jump) next_pc = id_read_data1;
            else if (j_jump) next_pc = {pc_plus4[31:28], jump_index, 2'b00};
            else if (b_jump && branch_taken)
                next_pc = pc_plus4 + {{14{immediate[15]}}, immediate, 2'b00};
        end
    end

    // IF/ID 寄存器更新
    always @(posedge clock) begin
        if (reset) begin
            if_id_inst            <= 0;
            if_id_pc              <= 0;
            if_id_valid           <= 0;
        end else begin
            // IF -> ID
            if (!stall) begin
                // 正常推进，接收 IF 取出的新指令
                if_id_inst  <= instruction;
                if_id_pc    <= pc_value;
                if_id_valid <= 1;
            end else begin
                // 流水线暂停，保留 ID 中的指令、PC 和有效位
                if_id_inst  <= if_id_inst;
                if_id_pc    <= if_id_pc;
                if_id_valid <= if_id_valid;
            end
        end
    end

    // ==================== ID 译码 ====================
    // 拆分 IF/ID 中的指令，送给控制器和寄存器堆
    assign opcode = if_id_inst[31:26];
    assign rs = if_id_inst[25:21];
    assign rt = if_id_inst[20:16];
    assign rd = if_id_inst[15:11];
    assign func = if_id_inst[5:0];
    assign immediate = if_id_inst[15:0];
    assign jump_index = if_id_inst[25:0];
    assign shamt = if_id_inst[10:6];
    assign pc_plus4 = if_id_pc + 32'd4;

    // 读口 1 平时读 rs，syscall 时读 $v0 中的功能号
    always @(*) begin
        if (syscall)
            read_reg_idx1 = 5'd2;
        else
            read_reg_idx1 = rs;
    end

    // 读口 2 平时读 rt，syscall 时读 $a0 中的参数
    always @(*) begin
        if (syscall)
            read_reg_idx2 = 5'd4;
        else
            read_reg_idx2 = rt;
    end

    // write_reg_source 决定编号从哪里取，id_write_reg_idx 要写入的寄存器编号
    always @(*) begin
        case (write_reg_source)
            WRITE_TO_RT: id_write_reg_idx = rt;
            WRITE_TO_RA: id_write_reg_idx = 5'd31; // ra
            default:     id_write_reg_idx = rd;
        endcase
    end

    // 冒险检测
    // 只有写入非零寄存器的指令才可能给后续指令提供新值
    wire ex_write = id_ex_reg_write && id_ex_write_reg_idx != 0;
    wire mem_write_reg = ex_mem_reg_write && ex_mem_write_reg_idx != 0;
    wire wb_reg_write_valid = mem_wb_reg_write && mem_wb_write_reg_idx != 0;

    // ID 要读的寄存器编号，是否等于 EX 或 MEM 将写入的寄存器编号
    wire id_rs_matches_ex_dst  = ex_write && use_rs && id_ex_write_reg_idx == rs;
    wire id_rt_matches_ex_dst  = ex_write && use_rt && id_ex_write_reg_idx == rt;
    wire id_rs_matches_mem_dst = mem_write_reg && use_rs && ex_mem_write_reg_idx == rs;
    wire id_rt_matches_mem_dst = mem_write_reg && use_rt && ex_mem_write_reg_idx == rt;

    // ID 旁路先取寄存器堆读数。两条旁路都命中时，优先使用 EX/MEM 的结果。
    always @(*) begin
        id_read_data1 = read_reg_data1;
        id_read_data2 = read_reg_data2;

        // MEM/WB -> ID，同一拍读写同一个寄存器时直接用写回值
        if (wb_reg_write_valid && mem_wb_write_reg_idx == rs) id_read_data1 = mem_wb_data;
        if (wb_reg_write_valid && mem_wb_write_reg_idx == rt) id_read_data2 = mem_wb_data;

        // EX/MEM -> ID，供分支比较和寄存器跳转使用。Load 此时只有地址。
        if (id_rs_matches_mem_dst && !ex_mem_mem_read) id_read_data1 = ex_mem_alu_result;
        if (id_rt_matches_mem_dst && !ex_mem_mem_read) id_read_data2 = ex_mem_alu_result;
    end

    // 按使用操作数的最早阶段区分冒险。分支比较和 JR/JALR 在 ID 完成。
    wire needs_in_id = reg_jump || b_jump;
    wire depends_on_ex = id_rs_matches_ex_dst || id_rt_matches_ex_dst;
    wire depends_on_mem = id_rs_matches_mem_dst || id_rt_matches_mem_dst;
    assign stall_jump = needs_in_id &&
                        (depends_on_ex || (ex_mem_mem_read && depends_on_mem));

    // Store 基址在 EX 使用，写数据到 MEM 才需要，可由 MEM/WB 直接送入。
    assign stall_load = !needs_in_id && id_ex_mem_read &&
                        (id_rs_matches_ex_dst || (id_rt_matches_ex_dst && !mem_write));

    // 等待较老的写入提交，再从寄存器堆读系统调用参数。
    // 打印整数不访问 HI/LO，可与乘除重叠。退出必须等最后一次运算完成。
    wire pending_write = id_ex_reg_write || id_ex_mem_write ||
                         ex_mem_reg_write || ex_mem_mem_write || mem_wb_reg_write;
    assign stall_syscall = syscall && (pending_write ||
                           (read_reg_data1 != 32'd1 && (id_ex_mdu_enable || mdu_busy)));

    // stall_id 让指令留在 ID，stall_mdu 让指令留在 EX，两者都保持 PC 和 IF/ID
    assign stall_id  = if_id_valid && (stall_load || stall_jump || stall_syscall);
    assign stall_mdu = id_ex_mdu_enable && mdu_busy;
    assign stall = stall_id || stall_mdu;

    // 用旁路选择后的操作数判断分支是否成立，结果反馈给 IF
    always @(*) begin
        case (opcode)
            OPCODE_BEQ: branch_taken = id_read_data1 == id_read_data2;
            OPCODE_BNE: branch_taken = id_read_data1 != id_read_data2;
            OPCODE_BLEZ: branch_taken = $signed(id_read_data1) <= 0;
            OPCODE_BGTZ: branch_taken = $signed(id_read_data1) > 0;
            OPCODE_REGIMM: branch_taken = (rt == RT_BLTZ) ? id_read_data1[31] : !id_read_data1[31];
            default: branch_taken = 0;
        endcase
    end

    // ID/EX 寄存器更新
    always @(posedge clock) begin
        if (reset) begin
            id_ex_pc              <= 0;
            id_ex_read_data1      <= 0;
            id_ex_read_data2      <= 0;
            id_ex_imm             <= 0;
            id_ex_ext_signed      <= 0;
            id_ex_rs              <= 0;
            id_ex_rt              <= 0;
            id_ex_write_reg_idx   <= 0;
            id_ex_is_lui          <= 0;
            id_ex_reg_write       <= 0;
            id_ex_alu_op          <= 0;
            id_ex_wb_src          <= 0;
            id_ex_mem_read        <= 0;
            id_ex_mem_write       <= 0;
            id_ex_mem_size        <= 0;
            id_ex_mem_unsigned    <= 0;
            id_ex_alu_input2_use_imm <= 0;
            id_ex_shift_amount    <= 0;
            id_ex_shift_imm       <= 0;
            id_ex_jal_jump        <= 0;
            id_ex_mdu_enable      <= 0;
            id_ex_func            <= 0;
        end else begin
            // ID -> EX
            if (stall_mdu) begin
                // EX 等待乘除法器时，保存本拍旁路送来的最新操作数
                id_ex_read_data1 <= ex_read_data1;
                id_ex_read_data2 <= ex_read_data2;
            end else if (stall_id || !if_id_valid) begin
                // 清除控制信号，向 ID/EX 插入空泡（bubble）
                id_ex_reg_write  <= 0;
                id_ex_mem_read   <= 0;
                id_ex_mem_write  <= 0;
                id_ex_jal_jump   <= 0;
                id_ex_mdu_enable <= 0;
            end else begin
                id_ex_pc             <= if_id_pc;
                id_ex_read_data1     <= id_read_data1;
                id_ex_read_data2     <= id_read_data2;
                id_ex_imm            <= immediate;
                id_ex_ext_signed     <= ext_signed;
                id_ex_rs             <= rs;
                id_ex_rt             <= rt;
                id_ex_write_reg_idx  <= id_write_reg_idx;
                id_ex_is_lui         <= load_upper_imm;
                id_ex_reg_write      <= reg_write;
                id_ex_alu_op         <= alu_op;
                id_ex_wb_src         <= wb_src;
                id_ex_mem_read       <= mem_read;
                id_ex_mem_write      <= mem_write;
                id_ex_mem_size       <= mem_size;
                id_ex_mem_unsigned   <= mem_unsigned;
                id_ex_alu_input2_use_imm <= alu_input2_src;
                id_ex_shift_amount   <= shamt;
                id_ex_shift_imm      <= shift_imm;
                id_ex_jal_jump       <= jal_jump;
                id_ex_mdu_enable     <= mdu_enable;
                id_ex_func           <= func;
            end
        end
    end

    // ==================== EX 执行 ====================
    // EX 旁路先取 ID/EX 保存的操作数。两条旁路都命中时，优先使用 EX/MEM 的结果。
    always @(*) begin
        ex_read_data1 = id_ex_read_data1;
        ex_read_data2 = id_ex_read_data2;

        // MEM/WB -> EX，按寄存器编号匹配，用写回值替换对应的操作数
        if (wb_reg_write_valid && mem_wb_write_reg_idx == id_ex_rs) ex_read_data1 = mem_wb_data;
        if (wb_reg_write_valid && mem_wb_write_reg_idx == id_ex_rt) ex_read_data2 = mem_wb_data;

        // EX/MEM -> EX 比如两条addu
        if (mem_write_reg && !ex_mem_mem_read) begin
            if (ex_mem_write_reg_idx == id_ex_rs) ex_read_data1 = ex_mem_alu_result;
            if (ex_mem_write_reg_idx == id_ex_rt) ex_read_data2 = ex_mem_alu_result;
        end
    end

    // 选择 ALU 的输入，按指令要求对立即数做符号扩展或零扩展
    always @(*) begin
        alu_input1 = id_ex_shift_imm ? {27'd0, id_ex_shift_amount} : ex_read_data1;
        alu_input2 = ex_read_data2;
        if (id_ex_is_lui || id_ex_alu_input2_use_imm) begin
            if (id_ex_ext_signed) alu_input2 = {{16{id_ex_imm[15]}}, id_ex_imm};
            else alu_input2 = {16'd0, id_ex_imm};
        end
    end

    // MDU 空闲时才允许操作 HI/LO 或启动乘除法
    always @(*) begin
        mdu_op = MDU_READ_HI;
        mdu_start = 0;
        if (id_ex_mdu_enable && !mdu_busy) begin
            case (id_ex_func)
                FUNC_MFHI: mdu_op = MDU_READ_HI;
                FUNC_MFLO: mdu_op = MDU_READ_LO;
                FUNC_MTHI: mdu_op = MDU_WRITE_HI;
                FUNC_MTLO: mdu_op = MDU_WRITE_LO;
                FUNC_MULT:  begin mdu_op = MDU_START_SIGNED_MUL;   mdu_start = 1; end
                FUNC_MULTU: begin mdu_op = MDU_START_UNSIGNED_MUL; mdu_start = 1; end
                FUNC_DIV:   begin mdu_op = MDU_START_SIGNED_DIV;   mdu_start = 1; end
                FUNC_DIVU:  begin mdu_op = MDU_START_UNSIGNED_DIV; mdu_start = 1; end
                default: mdu_op = MDU_READ_HI;
            endcase
        end
    end

    // 选择送往 EX/MEM 的结果
    always @(*) begin
        ex_result = alu_result;
        if (id_ex_mdu_enable) ex_result = mdu_data;
        if (id_ex_jal_jump) ex_result = id_ex_pc + 32'd8;
    end

    // EX/MEM 寄存器更新
    always @(posedge clock) begin
        if (reset) begin
            ex_mem_pc             <= 0;
            ex_mem_alu_result     <= 0;
            ex_mem_read_data2     <= 0;
            ex_mem_rt             <= 0;
            ex_mem_write_reg_idx  <= 0;
            ex_mem_reg_write      <= 0;
            ex_mem_wb_src         <= 0;
            ex_mem_mem_read       <= 0;
            ex_mem_mem_write      <= 0;
            ex_mem_mem_size       <= 0;
            ex_mem_mem_unsigned   <= 0;
        end else begin
            // EX -> MEM
            ex_mem_pc           <= id_ex_pc;
            ex_mem_alu_result   <= ex_result;
            ex_mem_read_data2   <= ex_read_data2;
            ex_mem_rt           <= id_ex_rt;
            ex_mem_write_reg_idx <= id_ex_write_reg_idx;
            ex_mem_reg_write    <= id_ex_reg_write && !stall_mdu;
            ex_mem_wb_src       <= id_ex_wb_src;
            ex_mem_mem_read     <= id_ex_mem_read && !stall_mdu;
            ex_mem_mem_write    <= id_ex_mem_write && !stall_mdu;
            ex_mem_mem_size     <= id_ex_mem_size;
            ex_mem_mem_unsigned <= id_ex_mem_unsigned;
        end
    end

    // ==================== MEM 访存 ====================
    // mem/wb 旁路
    always @(*) begin
        if (wb_reg_write_valid && mem_wb_write_reg_idx == ex_mem_rt)
            mem_data_write = mem_wb_data;
        else
            mem_data_write = ex_mem_read_data2;
    end

    // MEM/WB 寄存器更新，Load 取内存读数，其他指令取 EX 结果
    always @(posedge clock) begin
        if (reset) begin
            mem_wb_pc             <= 0;
            mem_wb_data           <= 0;
            mem_wb_write_reg_idx  <= 0;
            mem_wb_reg_write      <= 0;
        end else begin
            // MEM -> WB
            mem_wb_pc        <= ex_mem_pc;
            mem_wb_data      <= (ex_mem_wb_src == WB_MEM) ? memory_data : ex_mem_alu_result;
            mem_wb_write_reg_idx <= ex_mem_write_reg_idx;
            mem_wb_reg_write <= ex_mem_reg_write;
        end
    end

    // ==================== WB 写回 ====================
    // 寄存器堆 gr 在上升沿按 mem_wb_reg_write 写入，写入编号和数据也供旁路使用
    assign write_reg_idx = mem_wb_write_reg_idx;
    assign reg_write_data = mem_wb_data;

    // ==================== 系统调用与非法指令检查 ====================
    // 执行 syscall 时，两个读口分别读 $v0 和 $a0
    wire [31:0] syscall_code        = read_reg_data1;
    wire [31:0] syscall_print_value = read_reg_data2;

    always @(posedge clock) begin
        if (!reset && if_id_valid && !stall) begin
            if (illegal) $fatal(1, "Invalid instruction %h at %h", if_id_inst, if_id_pc);
            if (syscall) begin
                case (syscall_code)
                    1: $write("%0d", $signed(syscall_print_value));
                    10: begin
                        $display("syscall: PC=%08h，结束仿真", if_id_pc);
                        $finish;
                    end
                    default: $fatal(1, "Invalid syscall %0d at %h", syscall_code, if_id_pc);
                endcase
            end
        end
    end
endmodule
