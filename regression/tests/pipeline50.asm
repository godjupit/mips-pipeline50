.text
    addiu $8, $0, -24
    ori   $9, $0, 3
    add   $10, $8, $9
    sub   $11, $9, $10
    addu  $12, $10, $11
    subu  $13, $0, $12
    sll   $14, $13, 5
    srl   $15, $14, 3
    sra   $16, $14, 3
    sllv  $17, $16, $9
    srlv  $18, $17, $9
    srav  $19, $17, $9
    xor   $20, $18, $19
    nor   $21, $20, $9
    or    $22, $21, $8
    and   $23, $22, $20
    slt   $24, $23, $9
    sltu  $25, $23, $9
    slti  $26, $8, -20
    sltiu $27, $8, -20
    lui   $10, 0x80ff
    ori   $10, $10, 0x7fab
    andi  $11, $10, 0x80ff
    xori  $12, $10, 0xf00f

    ori   $13, $0, 68
    sw    $10, -4($13)
    lb    $14, -1($13)
    addu  $14, $14, $9
    lbu   $15, -1($13)
    sb    $15, -3($13)
    lh    $16, -2($13)
    sh    $16, 0($13)
    lhu   $17, 0($13)
    sw    $17, 4($13)
    lw    $18, 4($13)
    bne   $18, $17, error
    lw    $19, -4($13)

    mult  $8, $9
    addi  $20, $9, -1
    sw    $20, 8($13)
    mflo  $21
    mfhi  $22
    multu $8, $9
    mfhi  $23
    mflo  $24
    div   $8, $20
    mflo  $25
    mfhi  $26
    divu  $8, $9
    ori   $27, $0, 0x8888
    mthi  $27
    mflo  $28
    mfhi  $29
    mtlo  $10
    div   $8, $0
    mfhi  $30
    mflo  $31

    addiu $7, $0, 2
loop:
    addiu $7, $7, -1
    bgtz  $7, loop
    addu  $6, $6, $9
    blez  $7, nonpositive
    sw    $6, 12($13)
    j error
    sll $0, $0, 0
nonpositive:
    bltz  $8, negative
    ori   $5, $0, 1
    j error
    sll $0, $0, 0
negative:
    bgez  $7, call
    addiu $5, $5, 1
    j error
    sll $0, $0, 0
call:
    jal   twice
    addu  $14, $31, $0
    la    $15, again
    jalr  $16, $15
    addu  $17, $16, $0
    beq   $16, $17, output
    sw    $17, 16($13)
error:
    ori   $4, $0, 0xdead
    j     exit
    ori   $2, $0, 1
twice:
    jr    $14
    addu  $5, $5, $5
again:
    jr    $17
    addiu $5, $5, 1
output:
    ori   $2, $0, 1
    subu  $4, $0, $5
    j     resume
    syscall
    ori   $4, $0, 0xffff
resume:
    addu  $4, $5, $6
exit:
    syscall
    ori   $2, $0, 10
    syscall
