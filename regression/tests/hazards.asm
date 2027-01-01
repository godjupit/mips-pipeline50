.text
    ori   $8, $0, 7
    ori   $9, $0, 3
    mult  $8, $9
    addu  $10, $8, $9
    multu $10, $8
    mflo  $11
    sw    $11, 0($0)
    lw    $12, 0($0)
    sb    $12, 3($0)
    lb    $12, 3($0)
    addu  $12, $12, $11
    sw    $12, 4($0)
    lw    $13, 4($0)
    beq   $12, $13, equal
    ori   $14, $0, 24
    sw    $0, 4($0)
equal:
    lw    $13, 0($0)
    ori   $13, $0, 0
    beq   $13, $0, second
    addiu $14, $14, -1
    ori   $14, $0, 0xdead
second:
    la    $15, target
    sw    $15, 8($0)
    lw    $16, 8($0)
    jr    $16
    addiu $14, $14, -1
    sw    $0, 4($0)
target:
    div   $14, $9
    lw    $17, 4($0)
    mtlo  $17
    mflo  $4
    ori   $2, $0, 1
    syscall
    ori   $2, $0, 10
    sw    $4, 12($0)
    syscall
    sw    $0, 12($0)
