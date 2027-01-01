.text
    # 连续写同一寄存器，再使用最新的结果
    ori  $8,  $0, 3
    addu $8,  $8, $8
    subu $9,  $8, $8
    ori  $0,  $8, 1      # 日志应记录尝试写入 7，后续读 $0 仍为 0
    lui  $10, 0xabcd
    ori  $10, $10, 0x8000

    # ALU -> sw、lw -> ALU、lw -> sw、lw -> beq
    sw   $10, 0($0)
    lw   $11, 0($0)
    subu $12, $11, $8
    sw   $12, 4($0)
    lw   $13, 4($0)
    sw   $13, 8($0)
    lw   $14, 8($0)
    beq  $14, $12, equal
    ori  $15, $0, 0x11    # taken 分支的延迟槽，必须执行
    sw   $0,  12($0)      # 跳过，日志中不应出现

equal:
    beq  $8,  $9, done    # 6 != 0，继续顺序执行
    ori  $16, $0, 0x22    # 未跳转分支的延迟槽
    jal  function
    addu $17, $31, $0     # 延迟槽里读到 jal 的 PC + 8
    j    done
    sw   $18, 16($0)      # j 的延迟槽，保存函数返回的结果

function:
    addu $18, $17, $8
    jr   $31
    subu $18, $18, $8     # jr 的延迟槽，先更新 $18 再返回

done:
    ori  $2,  $0, 10
    syscall
