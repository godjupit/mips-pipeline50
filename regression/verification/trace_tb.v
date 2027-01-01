`timescale 1us/1us

// 本地观测用。课程 mips_tb.v 不包含任何调试逻辑。
module trace_tb;
    reg clock = 0;
    reg reset = 1;
    integer cycle = 0;
    integer max_cycles;
    integer mdu_wait = 0;
    integer mdu_parallel = 0;
    initial begin
        if (!$value$plusargs("max_cycles=%d", max_cycles)) max_cycles = 2000;
    end

    integer trace;
    initial begin
        if ($test$plusargs("capture")) begin
            $dumpfile("pipeline50.vcd");
            $dumpvars(0, dut);
            trace = $fopen("cycles.csv", "w");
            if (!trace) $fatal(1, "Cannot open cycles.csv");
            $fdisplay(trace, "cycle,if_pc,id_pc,ex_pc,stall_load,stall_jump,mdu_start,mdu_busy,stall_mdu,reg_we,reg_dst,reg_data,mem_we,mem_addr,mem_data,stall_syscall");
        end
    end

    // 在上升沿的非阻塞赋值生效前采样，与同一拍写入日志对应。
    always @(posedge clock) begin
        if (!reset && $test$plusargs("capture"))
            $fdisplay(trace, "%0d,%08h,%08h,%08h,%b,%b,%b,%b,%b,%b,%0d,%08h,%b,%08h,%08h,%b",
                cycle, dut.pc_value, dut.if_id_pc, dut.id_ex_pc, dut.stall_load,
                dut.stall_jump, dut.mdu_start, dut.mdu_busy, dut.stall_mdu,
                dut.mem_wb_reg_write, dut.write_reg_idx, dut.reg_write_data,
                dut.ex_mem_mem_write, dut.ex_mem_alu_result, dut.dm.write_data, dut.stall_syscall);
    end

    final begin
        if ($test$plusargs("capture")) $fclose(trace);
        if ($test$plusargs("check_state")) begin
            $display("MDU wait=%0d parallel=%0d", mdu_wait, mdu_parallel);
            $writememh("registers.hex", dut.gr.registers);
            $writememh("memory.hex", dut.dm.data);
        end
    end

    TopLevel dut(.clock(clock), .reset(reset));
    always #5 clock = ~clock;

    always @(posedge clock) begin
        if (!reset && dut.stall_mdu) mdu_wait <= mdu_wait + 1;
        if (!reset && dut.mdu_busy && !dut.id_ex_mdu_enable &&
            (dut.id_ex_reg_write || dut.id_ex_mem_write)) mdu_parallel <= mdu_parallel + 1;
        if (!reset && $test$plusargs("trace_insts") && dut.if_id_valid && !dut.stall)
            $display("Inst %08h %08h", dut.if_id_pc, dut.if_id_inst);
    end

    initial begin
        repeat (2) @(negedge clock);
        reset = 0;
        forever begin
            cycle = cycle + 1;
            // 为脚本标记下一次上升沿，两种写入可能在同一周期打印。
            if ($test$plusargs("trace_cycles"))
                $display("Cycle %0d", cycle);
            @(negedge clock);
            if (cycle == max_cycles)
                $fatal(1, "Timeout after %0d cycles", cycle);
        end
    end
endmodule
