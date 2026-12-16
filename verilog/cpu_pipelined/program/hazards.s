.option norvc
.text
.globl _start
.align 2

# Hazard tests, one per hazard type.
# x30 = number of the running test
# end: x31 = 1 all passed, x31 = ffffffff failed (x30 = failing test)
# x2 = result, x3 = expected value

_start:
    la   x20, data

# 1: read after write, distance 1 (writer in EX)
    addi x30, x0, 1
    addi x3, x0, 10
    addi x1, x0, 5
    add  x2, x1, x1
    bne  x2, x3, fail

# 2: read after write, distance 2 (writer in MEM)
    addi x30, x0, 2
    addi x3, x0, 7
    addi x1, x0, 7
    nop
    add  x2, x1, x0
    bne  x2, x3, fail

# 3: read after write, distance 3 (writer in WB, regfile writes on negedge)
    addi x30, x0, 3
    addi x3, x0, 9
    addi x1, x0, 9
    nop
    nop
    add  x2, x1, x0
    bne  x2, x3, fail

# 4: load-use (lw result used by next instruction)
    addi x30, x0, 4
    addi x3, x0, 0x123
    lw   x1, 0(x20)
    add  x2, x1, x0
    bne  x2, x3, fail

# 5: store data (sw stores a value written just before)
    addi x30, x0, 5
    addi x3, x0, 0x55
    addi x1, x0, 0x55
    sw   x1, 8(x20)
    lw   x2, 8(x20)
    bne  x2, x3, fail

# 6: memory address (lw base register written just before)
    addi x30, x0, 6
    addi x3, x0, 0x456
    addi x1, x20, 4
    lw   x2, 0(x1)
    bne  x2, x3, fail

# 7: branch operands (branch resolved in FD, both operands just written)
    addi x30, x0, 7
    addi x1, x0, 3
    addi x2, x0, 3
    bne  x1, x2, fail

# 8: control (taken branch must skip the next instruction)
    addi x30, x0, 8
    beq  x0, x0, skip
    addi x2, x0, 1        # must not execute
skip:
    bne  x2, x1, fail     # x1 = x2 = 3 from test 7

# 9: jump (jalr target uses the link register jal just wrote)
    addi x30, x0, 9
    la   x1, fail         # stale x1 would jump to fail
    jal  x1, jump_back
    jal  x0, test10
jump_back:
    jalr x0, 0(x1)

# 10: write after write (newest value must win)
test10:
    addi x30, x0, 10
    addi x3, x0, 2
    addi x1, x0, 1
    addi x1, x0, 2
    add  x2, x1, x0
    bne  x2, x3, fail

# 11: x0 (write to x0 must be ignored)
    addi x30, x0, 11
    addi x0, x0, 5
    add  x2, x0, x0
    bne  x2, x0, fail

pass:
    addi x31, x0, 1
    ebreak

fail:
    addi x31, x0, -1
    ebreak

.data
.align 2
data:
    .word 0x123           # test 4
    .word 0x456           # test 6
    .word 0               # test 5
