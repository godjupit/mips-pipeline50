.text
    ori   $8, $0, 7
    ori   $9, $0, 3
    addu  $10, $8, $9
    beq   $10, $0, bad
    sw    $10, 0($0)
    lw    $11, 0($0)
    beq   $11, $10, equal
    addiu $12, $0, 1
bad:
    ori   $12, $0, 0xdead
equal:
    lw    $13, 0($0)
    sw    $13, 4($0)
    lw    $14, 4($0)
    addu  $4, $14, $12
    ori   $2, $0, 1
    div   $8, $9
    syscall
    mflo  $4
    syscall
    ori   $2, $0, 10
    syscall
